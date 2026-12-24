#!/usr/bin/env python3
"""Check a .claude folder before bootstrap.sh installs into it, so a project's own setup is never lost. Read-only.

usage: preflight.py --claude-dir DIR --scope user|project --writes FILE [--removes FILE] [--profile-dir DIR]
                    [--graphify] [--force] [--agents-unchecked] [--own-out FILE] [--decisions-out FILE]

--writes lists the top-level items this run installs (skills/NAME, commands/NAME.md, agents/NAME.md,
references/NAME), one per line; --removes the items a profile's remove.txt deletes. The project directory is
the parent of DIR at project scope. --agents-unchecked: a dry run, which does not fetch Agent Skills, so its
agents are not in --writes.

An item is vibe-setup's when the pristine snapshot or the manifest (.vibe-setup/installed) holds it, or, on a
re-run, the profile being applied. Anything else in skills/, commands/, agents/ or references/ is the project's own (or the
user's own, at user scope), and so is everything listed in .vibe-setup/own. Prints:
  STOP: an own item this run would replace or delete, a symlink it would write through, a settings.json that
        graphify could not merge into. --force turns these into WARN lines (except an invalid settings.json).
  WARN: something to look at that does not block the install.
  note: what was found: the project's own items that are kept, the instruction files (CLAUDE.md, AGENTS.md,
        CLAUDE.local.md) and what this run adds to them.
--own-out gets the project's own items (one per line); --decisions-out gets AGENTS_IMPORT=0|1 (import AGENTS.md
from .claude/CLAUDE.md so Claude Code keeps reading it), AGENTS_READ=0|1 (Claude Code reads AGENTS.md after the
install) and PRODUCTION_RULE=0|1 (0: the project's own instruction files already hold the production bar rule, so
.claude/CLAUDE.md does not get a second copy). Exit 1 when there is a STOP line, 0 otherwise, and 2 when the check itself fails.

Claude Code reads CLAUDE.md files from the working directory and every folder above it, so at project scope the
folders up to the git repository's root are checked too (a package inside a monorepo).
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
IMPORT = re.compile(r"(?:^|(?<=\s))@(\S+)", re.M)
FENCE = re.compile(r"^[ \t]*(```|~~~).*?^[ \t]*\1[^\n]*$", re.M | re.S)
CODE_SPAN = re.compile(r"`[^`\n]*`")
PRODUCTION_HEADING = re.compile(r"^[ \t]*#{1,6}[ \t]+production bar\b", re.M | re.I)

if sys.version_info < (3, 9):
    print("preflight.py needs Python 3.9 or newer", file=sys.stderr)
    sys.exit(2)

ap = argparse.ArgumentParser(add_help=False)
ap.add_argument("--claude-dir", required=True)
ap.add_argument("--scope", choices=("user", "project"), required=True)
ap.add_argument("--writes", required=True)
ap.add_argument("--removes")
ap.add_argument("--profile-dir")
ap.add_argument("--graphify", action="store_true")
ap.add_argument("--force", action="store_true")
ap.add_argument("--agents-unchecked", action="store_true")
ap.add_argument("--own-out")
ap.add_argument("--decisions-out")
a = ap.parse_args()

def main():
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

    # On a first install a profile's items are checked like any other write: a profile saved before own items were
    # recorded can hold a copy of one, and replaying it would merge into the project's folder of the same name.
    ours = manifest | pristine | (profile if manifest or pristine else set())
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
        if not p.is_symlink():
            continue
        msg = f"{shown(p)} is a symlink to {p.resolve()}; this run would replace the link or write into its target"
        if a.scope == "project":
            blocking(msg)
        else:
            warns.append(msg)  # a dotfile manager's link to vibe-setup's own copy; an own item stops below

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
    own_agents = [i for i in keep if i.startswith("agents/")]
    if a.agents_unchecked and own_agents:
        warns.append("a dry run does not fetch Agent Skills, so its agents are not checked against these of "
                     f"{who}: {' '.join(own_agents)}; the install stops before copying anything if one has the same name")
    if legacy == "user":
        notes.append(f"{shown(claude)} has an earlier vibe-setup install without a manifest; its items are taken as "
                     "vibe-setup's. This run records a manifest (.vibe-setup/installed)")

    # --- Instruction files (project scope) ------------------------------------------------------------------------
    agents_import = agents_read = 0
    production_rule = 1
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

        # Claude Code reads AGENTS.md on its own only while there is no CLAUDE.md (.claude/CLAUDE.md and CLAUDE.local.md
        # count) here or in a folder above. Import it when the project had no CLAUDE.md of its own (graphify's section
        # and vibe-setup's blocks are not the project's; a CLAUDE.local.md is one person's file, not the project's
        # choice), and keep an import made by an earlier run.
        def own_text(p, heading):
            t = VS_BLOCK.sub("", read(p))
            t = re.sub(rf"^{heading}[ \t]*\n.*?(?=^#{{1,2}} |\Z)", "", t, flags=re.M | re.S)
            return t.strip()

        def imports(p, target):
            """Whether the file p imports target: an @path outside code blocks and code spans, resolved from p's folder."""
            text = CODE_SPAN.sub("", FENCE.sub("", VS_BLOCK.sub("", read(p))))
            want = os.path.normpath(os.path.abspath(target))
            base = os.path.dirname(os.path.abspath(p))
            for m in IMPORT.finditer(text):
                tok = m.group(1)
                got = os.path.expanduser(tok) if tok.startswith("~/") else os.path.join(base, tok)
                if os.path.normpath(got) == want:
                    return True
            return False

        # Folders above the project, up to the git repository's root (a package inside a monorepo).
        above = []
        try:
            out = subprocess.run(["git", "-C", str(project), "rev-parse", "--show-toplevel"], capture_output=True,
                                 text=True, timeout=10)
            top_dir = pathlib.Path(out.stdout.strip()).resolve() if out.returncode == 0 and out.stdout.strip() else None
        except (OSError, subprocess.TimeoutExpired):
            top_dir = None
        here = project.resolve()
        if top_dir and top_dir != here and here.is_relative_to(top_dir):
            d = here.parent
            while True:
                above.append(d)
                if d == top_dir:
                    break
                d = d.parent
        above_md = [f for d in above for f in (d / "CLAUDE.md", d / ".claude" / "CLAUDE.md") if f.is_file()]
        above_agents = [d / "AGENTS.md" for d in above if (d / "AGENTS.md").is_file()]
        for f in above_md + above_agents:
            notes.append(f"instruction file {f} (a folder above): {len(read(f))} characters")

        root_is_agents = root.is_symlink() and agents.exists() and root.resolve() == agents.resolve()
        readers = [root, dot] + above_md
        imported = root_is_agents or any(imports(f, agents) for f in readers)
        above_own = [f for f in above_md if own_text(f, "## graphify" if f.name == "CLAUDE.md" and
                                                      f.parent.name != ".claude" else "# graphify")]
        had_own = bool(own_text(root, "## graphify")) or bool(own_text(dot, "# graphify")) or bool(above_own)
        block = "<!-- vibe-setup:begin:agents-md -->" in read(dot)
        # A profile with PROJECT.md creates AGENTS.md when there is none: decide as a re-run would.
        creates = bool(a.profile_dir) and (pathlib.Path(a.profile_dir) / "PROJECT.md").is_file() \
            and not (agents.exists() or agents.is_symlink())
        regular = (agents.is_file() and not agents.is_symlink()) or creates
        agents_import = int(regular and not imported and (block or not had_own))
        agents_read = int(regular and (agents_import or imported))
        if agents_import and not block:
            notes.append("AGENTS.md is imported from .claude/CLAUDE.md: Claude Code reads AGENTS.md on its own only while "
                         "no CLAUDE.md exists here or above, and this install creates .claude/CLAUDE.md")
        elif regular and not agents_read:
            where = ", ".join(shown(f) for f in ([root] if own_text(root, "## graphify") else []) +
                              ([dot] if own_text(dot, "# graphify") else []) + above_own)
            notes.append(f"AGENTS.md is not read by Claude Code here ({where} does not import it); that is unchanged")
        # An AGENTS.md in a folder above: read in sessions started here only while no CLAUDE.md exists here or above.
        for f in above_agents:
            if had_own or any(imports(r, f) for r in readers):
                continue
            warns.append(f"{f} is read by Claude Code here only while no CLAUDE.md exists in this folder or above it; this "
                         "install creates .claude/CLAUDE.md, so sessions started here stop reading it. To keep it, add the "
                         f"line @{os.path.relpath(f, claude)} to .claude/CLAUDE.md, outside the vibe-setup blocks")

        # The production bar rule moved into the project's own instruction files (a project that keeps one CLAUDE.md):
        # do not write a second copy into .claude/CLAUDE.md. Only files Claude Code reads count.
        sources = [root] + above_md + ([agents] if agents_read else [])
        has_rule = [f for f in sources if f.exists()
                    and PRODUCTION_HEADING.search(FENCE.sub("", VS_BLOCK.sub("", read(f))))]
        if has_rule:
            production_rule = 0
            notes.append(f"{shown(has_rule[0])} already holds the production bar rule; this run installs the "
                         "production-readiness skill and adds no copy of the rule to .claude/CLAUDE.md"
                         + (" (and removes the copy an earlier run put there)"
                            if "<!-- vibe-setup:begin:production -->" in read(dot) else ""))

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
        pathlib.Path(a.decisions_out).write_text(f"AGENTS_IMPORT={agents_import}\nAGENTS_READ={agents_read}\n"
                                                 f"PRODUCTION_RULE={production_rule}\n", encoding="utf-8")
    sys.exit(1 if stops else 0)


try:
    main()
except Exception as e:  # the check itself failed, not the setup it checks
    print(f"preflight.py failed: {e.__class__.__name__}: {e}", file=sys.stderr)
    sys.exit(2)
