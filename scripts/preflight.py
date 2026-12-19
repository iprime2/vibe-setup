#!/usr/bin/env python3
"""Check a .claude folder before bootstrap.sh installs into it, so a project's own setup is never lost. Read-only.

usage: preflight.py --claude-dir DIR --scope user|project --writes FILE [--removes FILE] [--profile-dir DIR]
                    [--graphify] [--force] [--own-out FILE] [--decisions-out FILE]

--writes lists the top-level items this run installs (skills/NAME, commands/NAME.md, agents/NAME.md,
references/NAME), one per line; --removes the items a profile's remove.txt deletes. The project directory is
the parent of DIR at project scope.

An item is vibe-setup's when the pristine snapshot, the manifest (.vibe-setup/installed) or the profile being
applied holds it. Anything else in skills/, commands/, agents/ or references/ is the project's own (or the
user's own, at user scope), and so is everything listed in .vibe-setup/own. Prints:
  STOP: an own item this run would replace or delete, a symlink it would write through, a settings.json that
        graphify could not merge into. --force turns these into WARN lines (except an invalid settings.json).
  WARN: something to look at that does not block the install.
  note: what was found: the project's own items that are kept, the instruction files (CLAUDE.md, AGENTS.md,
        CLAUDE.local.md) and what this run adds to them.
--own-out gets the project's own items (one per line); --decisions-out gets AGENTS_IMPORT=0|1 (import AGENTS.md
from .claude/CLAUDE.md so Claude Code keeps reading it) and AGENTS_READ=0|1 (Claude Code reads AGENTS.md after the
install). Exit 1 when there is a STOP line, 0 otherwise.
"""
import argparse
import json
import os
import pathlib
import re
import subprocess
import sys

SIZE_WARN = 40_000  # Claude Code's /status warns at this many characters per CLAUDE.md file (200K context)
VS_BLOCK = re.compile(r"<!-- vibe-setup:begin((?::\S+)?) -->.*?<!-- vibe-setup:end\1 -->\n?", re.S)
VS_MARKER = re.compile(r"<!-- vibe-setup:(?:begin|end)(?::\S+)? -->")
IMPORTS_AGENTS = re.compile(r"(?:^|\s)@(?:\./|\.\./)?AGENTS\.md(?:\s|$)")

ap = argparse.ArgumentParser(add_help=False)
ap.add_argument("--claude-dir", required=True)
ap.add_argument("--scope", choices=("user", "project"), required=True)
ap.add_argument("--writes", required=True)
ap.add_argument("--removes")
ap.add_argument("--profile-dir")
ap.add_argument("--graphify", action="store_true")
ap.add_argument("--force", action="store_true")
ap.add_argument("--own-out")
ap.add_argument("--decisions-out")
a = ap.parse_args()

claude = pathlib.Path(a.claude_dir)
project = claude.parent
vs = claude / ".vibe-setup"
stops, warns, notes = [], [], []


def blocking(msg):
    (warns if a.force else stops).append(f"{msg}{' (--force: going ahead)' if a.force else ''}")


def lines(path):
    if not path or not pathlib.Path(path).is_file():
        return []
    out = []
    for ln in pathlib.Path(path).read_text(encoding="utf-8").splitlines():
        ln = ln.strip().rstrip("/")
        if ln and not ln.startswith("#"):
            out.append(ln)
    return out


def top(rel):
    """The top-level item a path belongs to: skills/NAME for anything inside a skill folder, else the file."""
    parts = rel.split("/")
    return "/".join(parts[:2]) if len(parts) >= 2 else rel


def present(root):
    """Top-level items in skills/, commands/, agents/ and references/ under root (links included)."""
    out = set()
    for d in ("skills", "commands", "agents", "references"):
        base = root / d
        if base.is_dir():
            for p in base.iterdir():
                if p.name.startswith(".") or p.name == "__pycache__":
                    continue
                out.add(f"{d}/{p.name}")
    return out


def read(path):
    try:
        return path.read_text(encoding="utf-8")
    except (OSError, UnicodeDecodeError):
        return ""


def shown(path):
    return f"{path.relative_to(project) if path.is_relative_to(project) else path}"


writes = {top(w) for w in lines(a.writes)}
removes = {top(r) for r in lines(a.removes)}
manifest = set(lines(vs / "installed"))
listed_own = set(lines(vs / "own"))
pristine = present(vs / "pristine") if (vs / "pristine").is_dir() else set()
profile = present(pathlib.Path(a.profile_dir) / "overrides") if a.profile_dir else set()

ours = manifest | pristine | profile
legacy = ""
if not manifest:
    if a.scope == "project" and pristine:
        # Installed before the manifest existed: the snapshot holds skills, commands and agents, not references.
        ours |= {w for w in writes if w.startswith("references/")}
        legacy = "pristine"
    elif a.scope == "user" and (claude / "skills/ponytail/SKILL.md").is_file() \
            and (claude / "skills/production-readiness/SKILL.md").is_file():
        ours |= writes
        legacy = "user"
ours -= listed_own

# --- Symlinks this run would write through ------------------------------------------------------------------
dirs = [claude] + [claude / d for d in ("skills", "commands", "agents", "references", ".vibe-setup")]
for p in dirs + [claude / "CLAUDE.md", claude / "settings.json"]:
    if not p.is_symlink():
        continue
    if a.scope == "user" and p == claude:
        continue  # a symlinked ~/.claude (dotfiles) is the user's own choice
    msg = f"{shown(p)} is a symlink to {p.resolve()}; this run would write into that target"
    if a.scope == "project":
        blocking(msg)
    else:
        warns.append(msg)
for w in sorted(writes):
    p = claude / w
    if p.is_symlink() and not w.startswith("skills/"):
        blocking(f"{shown(p)} is a symlink to {p.resolve()}; copying over it would write into that file")

# --- settings.json --------------------------------------------------------------------------------------------
settings = claude / "settings.json"
if a.graphify and settings.exists():
    try:
        data = json.loads(settings.read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise ValueError("not a JSON object")
        hooks = data.get("hooks", {})
        if not isinstance(hooks, dict) or not isinstance(hooks.get("PreToolUse", []), list):
            raise ValueError('"hooks" or "hooks.PreToolUse" has an unexpected shape')
    except (ValueError, UnicodeDecodeError) as e:
        stops.append(f"{shown(settings)} cannot be merged into ({e.__class__.__name__}: {str(e)[:80]}); graphify "
                     "would fail halfway through the install. Fix the file (it must be plain JSON) and re-run")
    else:
        notes.append(f"{shown(settings)} exists; graphify adds its hooks and keeps every other key")

# --- The project's own items ----------------------------------------------------------------------------------
existing = present(claude)
own = sorted((existing - ours) | (listed_own & existing))
for item in own:
    if item == "skills/graphify":
        if item in writes:
            notes.append("skills/graphify is already here; graphify install replaces it with the pinned version")
        continue
    if item in writes:
        blocking(f"{item} is the project's own (vibe-setup did not install it) and this run would replace it; "
                 "rename yours, or re-run with --force to replace it")
    elif item in removes:
        blocking(f"{item} is the project's own and the profile's remove.txt would delete it; rename yours, "
                 "or re-run with --force")
keep = [i for i in own if i not in writes and i not in removes and i != "skills/graphify"]
who = "the project's own" if a.scope == "project" else "your own"
if keep:
    notes.append(f"keeps {len(keep)} item(s) of {who}: {' '.join(keep)}")
if legacy == "user":
    notes.append(f"{shown(claude)} has an earlier vibe-setup install without a manifest; its items are taken as "
                 "vibe-setup's. This run records a manifest (.vibe-setup/installed)")

# --- Instruction files (project scope) ------------------------------------------------------------------------
agents_import = agents_read = 0
if a.scope == "project":
    root, dot, local, agents = (project / "CLAUDE.md", claude / "CLAUDE.md", project / "CLAUDE.local.md",
                                project / "AGENTS.md")
    for p in (root, dot, local, agents):
        if not (p.exists() or p.is_symlink()):
            continue
        text = read(p)
        link = f", a symlink to {p.resolve()}" if p.is_symlink() else ""
        notes.append(f"instruction file {shown(p)}: {len(text)} characters{link}")
        if len(text) > SIZE_WARN:
            warns.append(f"{shown(p)} has {len(text)} characters; Claude Code warns above {SIZE_WARN} per file and "
                         "long files are followed less well")
    if root.is_symlink() and a.graphify:
        target = root.resolve()
        if not target.is_relative_to(project.resolve()):
            blocking(f"CLAUDE.md is a symlink to {target}, outside the project; graphify would write its section there")
        else:
            warns.append(f"CLAUDE.md is a symlink to {shown(target)}; graphify writes its '## graphify' section "
                         "into that file")
    if root.exists() and VS_MARKER.search(read(root)):
        warns.append("CLAUDE.md (the project's own, at the root) holds vibe-setup blocks; Claude Code also reads "
                     ".claude/CLAUDE.md, so those rules load twice. Delete the copy in CLAUDE.md, markers included")
    if a.graphify:
        if root.exists() and re.search(r"^## graphify[ \t]*$", read(root), re.M):
            notes.append("graphify refreshes the '## graphify' section of CLAUDE.md; the rest of that file is kept")
        elif root.exists():
            notes.append("graphify adds a '## graphify' section to CLAUDE.md; the rest of that file is kept")
        else:
            notes.append("graphify creates CLAUDE.md at the project root with its '## graphify' section")
    if agents.is_symlink():
        warns.append(f"AGENTS.md is a symlink to {agents.resolve()}; a profile's block goes only to .claude/CLAUDE.md")

    # Claude Code reads AGENTS.md on its own only while there is no CLAUDE.md or CLAUDE.local.md; .claude/CLAUDE.md
    # counts. Import it when the project had no CLAUDE.md of its own (graphify's section and vibe-setup's blocks
    # are not the project's), and keep an import made by an earlier run.
    def own_text(p, heading):
        t = VS_BLOCK.sub("", read(p))
        t = re.sub(rf"^{heading}[ \t]*\n.*?(?=^#{{1,2}} |\Z)", "", t, flags=re.M | re.S)
        return t.strip()

    root_is_agents = root.is_symlink() and agents.exists() and root.resolve() == agents.resolve()
    imported = root_is_agents or bool(IMPORTS_AGENTS.search(read(root))) or bool(
        IMPORTS_AGENTS.search(VS_BLOCK.sub("", read(dot))))
    had_own = bool(own_text(root, "## graphify")) or bool(own_text(dot, "# graphify")) or local.exists()
    block = "<!-- vibe-setup:begin:agents-md -->" in read(dot)
    # A profile with PROJECT.md creates AGENTS.md when there is none: decide as a re-run would.
    creates = bool(a.profile_dir) and (pathlib.Path(a.profile_dir) / "PROJECT.md").is_file() \
        and not (agents.exists() or agents.is_symlink())
    regular = (agents.is_file() and not agents.is_symlink()) or creates
    agents_import = int(regular and not imported and (block or not had_own))
    agents_read = int(regular and (agents_import or imported))
    if agents_import and not block:
        notes.append("AGENTS.md is imported from .claude/CLAUDE.md: Claude Code reads AGENTS.md on its own only while "
                     "no CLAUDE.md exists, and this install creates one")
    elif regular and not agents_read:
        notes.append("AGENTS.md is not read by Claude Code here (the project's CLAUDE.md does not import it); "
                     "that is unchanged")

    user_claude = pathlib.Path.home() / ".claude"
    if (user_claude / ".vibe-setup/installed").is_file() or (user_claude / "skills/ponytail/SKILL.md").is_file():
        notes.append("vibe-setup is also installed at user scope (~/.claude); Claude Code sees both copies of the "
                     "same skills, and the project's copies are the ones to tailor")
    try:
        ignored = subprocess.run(["git", "-C", str(project), "check-ignore", "-q", ".claude/skills/ponytail/SKILL.md"],
                                 capture_output=True, timeout=10).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        ignored = False
    if ignored:
        notes.append(".claude/ is ignored by this repo's .gitignore; the toolkit stays local to this checkout")

for kind, items in (("STOP", stops), ("WARN", warns), ("note", notes)):
    for m in items:
        print(f"{kind}: {m}")
if a.own_out:
    pathlib.Path(a.own_out).write_text("".join(f"{i}\n" for i in keep), encoding="utf-8")
if a.decisions_out:
    pathlib.Path(a.decisions_out).write_text(f"AGENTS_IMPORT={agents_import}\nAGENTS_READ={agents_read}\n",
                                             encoding="utf-8")
sys.exit(1 if stops else 0)
