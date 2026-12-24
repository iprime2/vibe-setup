#!/usr/bin/env bash
# Install the vibe-coding toolkit (Graphify, Ponytail, Agent Skills, and optional packs) from the
# pinned, allow-listed sources in sources.lock. Idempotent. Never commits, never reads secrets.
#
#   bash bootstrap.sh [--scope user|project] [--pack NAME[,NAME]] [--profile NAME] [--with-rules] [--force] [--dry-run]
#
# --scope user      (default) install into ~/.claude; keeps project repos clean
# --scope project   install into ./.claude of the current directory; also keeps a pristine
#                   snapshot in .claude/.vibe-setup/ so tailoring can be captured (profile_save.sh)
# --pack NAME[,..]  also install optional packs from packs.conf, or "all"; may be repeated.
#                   Without it, only the base toolkit is installed.
# --profile NAME    after installing, apply profiles/NAME (tailored skills for one product).
#                   Needs --scope project: user-level copies of the same skills could shadow it.
#                   The packs the profile was saved with are installed as well. The profile's PROJECT.md goes
#                   into ./AGENTS.md, which other coding agents (Cursor) read, and into .claude/CLAUDE.md unless
#                   Claude Code already reads AGENTS.md there (it would load twice).
# --with-rules      also append rules/CLAUDE.md to <scope>/.claude/CLAUDE.md (between markers)
# --force           re-install even when it would overwrite tailoring that no profile holds, replace a skill, command,
#                   agent or reference file of the project's own (or your own, at user scope) with the same name, or
#                   write through a symlink; scripts/preflight.py lists each of these first
# --dry-run         print every command, change nothing
#
# Every pinned source is fetched and checked before anything is installed, so a pin mismatch
# stops the run with nothing installed. So does scripts/preflight.py, which checks the setup already in .claude/
# (the project's own skills, commands, agents, CLAUDE.md, AGENTS.md and settings.json) first.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=sources.lock
. "$HERE/sources.lock"
# shellcheck source=packs.conf
. "$HERE/packs.conf"

SCOPE=user DRY=0 RULES=0 FORCE=0 PROFILE="" PACK_ARGS=""
usage() { echo "usage: bootstrap.sh [--scope user|project] [--pack NAME[,NAME]] [--profile NAME] [--with-rules] [--force] [--dry-run]"; }
need_value() { [ "$1" -ge 2 ] || { usage >&2; exit 2; }; }
while [ $# -gt 0 ]; do
  case "$1" in
    --scope) need_value $#; SCOPE="$2"; shift 2 ;;
    --pack) need_value $#; PACK_ARGS="${PACK_ARGS:+$PACK_ARGS,}$2"; shift 2 ;;
    --profile) need_value $#; PROFILE="$2"; shift 2 ;;
    --with-rules) RULES=1; shift ;;
    --force) FORCE=1; shift ;;
    --dry-run) DRY=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
case "$SCOPE" in
  user) CLAUDE_DIR="$HOME/.claude" ;;
  project) CLAUDE_DIR="$PWD/.claude" ;;
  *) usage >&2; exit 2 ;;
esac

run() { echo "+ $*"; if [ "$DRY" != 1 ]; then "$@"; fi; }
die() { echo "STOP: $*" >&2; exit 1; }
sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
has() { case " $1 " in *" $2 "*) return 0 ;; esac; return 1; }
# append_block.py refuses to write through a symlink; at user scope a linked ~/.claude/CLAUDE.md (dotfiles) is the
# user's own choice, and at project scope only --force allows it (preflight.py stops first and says why).
FOLLOW=""; if [ "$SCOPE" = user ] || [ "$FORCE" = 1 ]; then FOLLOW=1; fi
# path_of LIST NAME: the repo-relative path in LIST whose last part is NAME
path_of() { local e; for e in $1; do if [ "${e##*/}" = "$2" ]; then echo "$e"; return 0; fi; done; return 1; }

# fetch_commit REPO SHA DIR: shallow fetch of exactly one commit; STOP unless HEAD is that commit.
fetch_commit() {
  run git init -q "$3"
  run git -C "$3" remote add origin "https://github.com/$1"
  run git -C "$3" fetch -q --depth 1 origin "$2" || die "could not fetch $1 at the pinned commit $2. Not installing."
  run git -C "$3" checkout -q FETCH_HEAD
  if [ "$DRY" != 1 ]; then
    [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || die "$1 checkout is not the pinned commit. Not installing."
  fi
}

# fetch_sparse REPO SHA DIR PATHS: like fetch_commit, but only the root LICENSE and the listed folders are checked
# out, and file contents are fetched only for those (for a large repository whose skills are a small part).
fetch_sparse() {
  local p sp=(/LICENSE)
  for p in $4; do sp+=("/$p/"); done
  run git init -q "$3"
  run git -C "$3" remote add origin "https://github.com/$1"
  run git -C "$3" fetch -q --depth 1 --filter=blob:none origin "$2" || die "could not fetch $1 at the pinned commit $2. Not installing."
  run git -C "$3" sparse-checkout set --no-cone "${sp[@]}"
  run git -C "$3" checkout -q FETCH_HEAD
  if [ "$DRY" != 1 ]; then
    [ "$(git -C "$3" rev-parse HEAD)" = "$2" ] || die "$1 checkout is not the pinned commit. Not installing."
  fi
}

# check_pinned_skills LABEL SRC PATHS NAMES: each selected skill exists at the pin, has no symlinks,
# and needs no plugin-only feature; the repo has a LICENSE to copy next to it, or, where it has none at its
# root (anthropics/skills), each skill folder carries its own LICENSE.txt.
check_pinned_skills() {
  local n p d
  if [ "$DRY" = 1 ]; then return 0; fi
  for n in $4; do
    p="$(path_of "$3" "$n")"
    d="$2/$p"
    [ -f "$d/SKILL.md" ] || die "$1 skill missing at the pinned commit: $p"
    [ -f "$2/LICENSE" ] || [ -f "$d/LICENSE.txt" ] || die "$1 has no LICENSE at the pinned commit (neither at its root nor in $p). Not installing."
    [ -z "$(find "$d" -type l)" ] || die "$1 skill $n contains symlinks. Not installing."
    if grep -rqE 'CLAUDE_PLUGIN_ROOT|mcp__' "$d" || [ -n "$(find "$d" -name .mcp.json -o -name hooks.json)" ]; then
      die "$1 skill $n needs plugin-only features (CLAUDE_PLUGIN_ROOT, MCP or hooks). Not installing."
    fi
  done
}

# install_pinned_skills SRC PATHS NAMES: copy each skill folder, then the upstream LICENSE into it (the root
# LICENSE, or the folder's own LICENSE.txt where the repository has none at its root).
install_pinned_skills() {
  local n p
  for n in $3; do
    p="$(path_of "$2" "$n")"
    run rm -rf "${CLAUDE_DIR:?}/skills/$n"
    run cp -R "$1/$p" "$CLAUDE_DIR/skills/$n"
    if [ -f "$1/LICENSE" ] || [ ! -f "$1/$p/LICENSE.txt" ]; then
      run cp "$1/LICENSE" "$CLAUDE_DIR/skills/$n/LICENSE"
    else
      run cp "$1/$p/LICENSE.txt" "$CLAUDE_DIR/skills/$n/LICENSE"
    fi
  done
}

# Validate the profile before anything is installed, so a bad profile cannot leave a half-install.
if [ -n "$PROFILE" ]; then
  [[ "$PROFILE" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "invalid profile name: $PROFILE"
  [ "$SCOPE" = project ] || die "--profile needs --scope project"
  pdir="$HERE/profiles/$PROFILE"
  [ -f "$pdir/profile.lock" ] || die "profile '$PROFILE' not found (expected $pdir/profile.lock)"
  if [ -d "$pdir/overrides" ]; then
    while IFS= read -r e; do
      case "$(basename "$e")" in skills|commands|agents) ;; *) die "profile overrides may only contain skills/, commands/ and agents/ (found $(basename "$e"))" ;; esac
    done < <(find "$pdir/overrides" -mindepth 1 -maxdepth 1)
    [ -z "$(find "$pdir/overrides" -type l)" ] || die "profile overrides must not contain symlinks"
    [ ! -e "$pdir/overrides/skills/graphify" ] || die "profile overrides must not change graphify's skill"
  fi
  if [ -f "$pdir/remove.txt" ]; then
    while IFS= read -r rel || [ -n "$rel" ]; do
      case "$rel" in ''|'#'*) continue ;; esac
      # One named item only: a bare "skills/" (or "skills//", "skills/.") would delete the whole folder.
      case "$rel" in
        /*|*..*|*//*|*/|*/.|*/./*) die "unsafe path in remove.txt: $rel" ;;
        skills/graphify|skills/graphify/*) die "remove.txt must not name graphify's skill: $rel" ;;
        skills/?*|commands/?*|agents/?*) ;;
        *) die "remove.txt may only name skills/, commands/ or agents/ paths: $rel" ;;
      esac
    done < "$pdir/remove.txt"
  fi
  # shellcheck disable=SC1091
  . "$pdir/profile.lock"
  if [ -n "${PROFILE_PACKS:-}" ]; then
    echo "profile '$PROFILE' was saved with packs: $PROFILE_PACKS (installing them too)"
    PACK_ARGS="${PACK_ARGS:+$PACK_ARGS,}${PROFILE_PACKS// /,}"
  fi
fi

# A project-scope re-run replaces every installed skill, command and agent. Stop before anything changes if
# that would overwrite tailoring: a file that differs from the pristine snapshot and is not exactly what the
# profile being applied puts back. Save it first (scripts/profile_save.sh NAME) or pass --force.
if [ "$SCOPE" = project ] && [ -d "$CLAUDE_DIR/.vibe-setup/pristine" ]; then
  drift="$(python3 -I "$HERE/scripts/tailoring_drift.py" "$CLAUDE_DIR" "${pdir:-}")"
  if [ -n "$drift" ]; then
    if [ "$FORCE" = 1 ]; then
      echo "WARN: --force: overwriting tailoring in $CLAUDE_DIR:"; printf '%s\n' "$drift" | sed 's/^/  /'
    else
      printf '%s\n' "$drift" | sed 's/^/  /' >&2
      die "tailoring in $CLAUDE_DIR would be lost (listed above); save it with scripts/profile_save.sh NAME, list the project's own items in $CLAUDE_DIR/.vibe-setup/own, or re-run with --force"
    fi
  fi
fi

# Resolve packs into items before anything is installed. Pack names are checked against packs.conf,
# third-party skills against the pins in sources.lock, and a skill name may come from one source only.
SEL_PACKS="" FP_SKILLS="" FP_AGENTS="" FP_COMMANDS="" TOB_SEL="" WSH_SEL="" ECC_SEL="" CF_SEL="" HM_SEL="" MP_SEL=""
for p in ${PACK_ARGS//,/ }; do
  # "all" is every pack except the opt-in ones, which change the base install and must be named.
  if [ "$p" = all ]; then p=""; for q in $PACKS; do has "${PACKS_OPT_IN:-}" "$q" || p="$p $q"; done; fi
  for q in $p; do
    has "$PACKS" "$q" || die "unknown pack: $q (known: $PACKS, all)"
    has "$SEL_PACKS" "$q" || SEL_PACKS="${SEL_PACKS:+$SEL_PACKS }$q"
  done
done
taken="ponytail graphify $AGENT_SKILLS_LIST"
take_skill() { if has "$taken" "$1"; then die "pack skill '$1' clashes with a skill from another source"; fi; taken="$taken $1"; }
for p in $SEL_PACKS; do
  v="PACK_${p//-/_}"
  [ -n "${!v:-}" ] || die "packs.conf lists pack '$p' in PACKS but has no $v line"
  for it in ${!v}; do
    n="${it#*:}"
    case "$it" in
      skill:*)
        if has "$FP_SKILLS" "$n"; then continue; fi
        [ -f "$HERE/skills/$n/SKILL.md" ] || die "pack $p: skills/$n/SKILL.md is missing"
        take_skill "$n"; FP_SKILLS="${FP_SKILLS:+$FP_SKILLS }$n" ;;
      agent:*)
        if has "$FP_AGENTS" "$n"; then continue; fi
        [ -f "$HERE/agents/$n.md" ] || die "pack $p: agents/$n.md is missing"
        FP_AGENTS="${FP_AGENTS:+$FP_AGENTS }$n" ;;
      command:*)
        if has "$FP_COMMANDS" "$n"; then continue; fi
        [ -f "$HERE/commands/$n.md" ] || die "pack $p: commands/$n.md is missing"
        if has "$AGENT_COMMANDS" "$n"; then die "pack command '$n' clashes with an Agent Skills command"; fi
        FP_COMMANDS="${FP_COMMANDS:+$FP_COMMANDS }$n" ;;
      tob:*)
        if has "$TOB_SEL" "$n"; then continue; fi
        path_of "$TOB_SKILL_PATHS" "$n" >/dev/null || die "pack $p: $n is not pinned in TOB_SKILL_PATHS"
        take_skill "$n"; TOB_SEL="${TOB_SEL:+$TOB_SEL }$n" ;;
      wsh:*)
        if has "$WSH_SEL" "$n"; then continue; fi
        path_of "$WSHOBSON_SKILL_PATHS" "$n" >/dev/null || die "pack $p: $n is not pinned in WSHOBSON_SKILL_PATHS"
        take_skill "$n"; WSH_SEL="${WSH_SEL:+$WSH_SEL }$n" ;;
      ecc:*)
        if has "$ECC_SEL" "$n"; then continue; fi
        path_of "$ECC_SKILL_PATHS" "$n" >/dev/null || die "pack $p: $n is not pinned in ECC_SKILL_PATHS"
        take_skill "$n"; ECC_SEL="${ECC_SEL:+$ECC_SEL }$n" ;;
      cf:*)
        if has "$CF_SEL" "$n"; then continue; fi
        path_of "$CLOUDFLARE_SKILL_PATHS" "$n" >/dev/null || die "pack $p: $n is not pinned in CLOUDFLARE_SKILL_PATHS"
        take_skill "$n"; CF_SEL="${CF_SEL:+$CF_SEL }$n" ;;
      hm:*)
        if has "$HM_SEL" "$n"; then continue; fi
        path_of "$HERMES_SKILL_PATHS" "$n" >/dev/null || die "pack $p: $n is not pinned in HERMES_SKILL_PATHS"
        take_skill "$n"; HM_SEL="${HM_SEL:+$HM_SEL }$n" ;;
      mp:*)
        if has "$MP_SEL" "$n"; then continue; fi
        path_of "$MATTPOCOCK_SKILL_PATHS" "$n" >/dev/null || die "pack $p: $n is not pinned in MATTPOCOCK_SKILL_PATHS"
        take_skill "$n"; MP_SEL="${MP_SEL:+$MP_SEL }$n" ;;
      *) die "pack $p: unknown item '$it' (expected skill:, agent:, command:, tob:, wsh:, ecc:, cf:, hm: or mp:)" ;;
    esac
  done
done

echo "== detect"
echo "os: $(uname -srm) | user: $(id -un) | cloud: ${CLAUDE_CODE_REMOTE:-no} | scope: $SCOPE -> $CLAUDE_DIR | packs: ${SEL_PACKS:-none} | profile: ${PROFILE:-none} | cwd: $PWD"
for t in git curl python3 uv node claude; do
  printf '%s: ' "$t"
  if command -v "$t" >/dev/null 2>&1; then "$t" --version 2>&1 | head -1; else echo "missing"; fi
done
for t in git curl python3 uv; do
  command -v "$t" >/dev/null 2>&1 || die "$t is required but missing (this script does not install it)"
done

# Per-pack settings (packs.conf): parts of the base install to leave out, a rule for CLAUDE.md, a CI workflow.
# They describe one project, so they need --scope project: at user scope they would apply to every repo.
EXCLUDE="" PACK_RULES="" PACK_CI="" PACK_CI_FROM=""
for p in $SEL_PACKS; do
  u="${p//-/_}"
  for k in EXCLUDE RULE CI; do
    v="PACK_${u}_$k"
    [ -z "${!v:-}" ] || [ "$SCOPE" = project ] || die "pack $p sets up one project (its CLAUDE.md rule, CI or left-out parts); run it with --scope project in that project"
  done
  v="PACK_${u}_EXCLUDE"
  for x in ${!v:-}; do
    case "$x" in graphify|production-rule) ;; *) die "pack $p: unknown exclusion '$x' (expected graphify or production-rule)" ;; esac
    has "$EXCLUDE" "$x" || EXCLUDE="${EXCLUDE:+$EXCLUDE }$x"
  done
  v="PACK_${u}_RULE"
  if [ -n "${!v:-}" ]; then
    f="${!v}"
    [[ "$f" =~ ^rules/[a-z0-9-]+\.md$ ]] || die "pack $p: its rule must be a rules/NAME.md file (got $f)"
    [ -f "$HERE/$f" ] && [ ! -L "$HERE/$f" ] || die "pack $p: $f is missing"
    PACK_RULES="${PACK_RULES:+$PACK_RULES }$p=$f"
  fi
  v="PACK_${u}_CI"
  if [ -n "${!v:-}" ]; then
    f="${!v}"
    [[ "$f" =~ ^templates/[a-z0-9-]+\.yml$ ]] || die "pack $p: its CI workflow must be a templates/NAME.yml file (got $f)"
    [ -f "$HERE/$f" ] && [ ! -L "$HERE/$f" ] || die "pack $p: $f is missing"
    [ -z "$PACK_CI" ] || [ "$PACK_CI" = "$f" ] || die "packs $PACK_CI_FROM and $p both install a CI workflow; pick one"
    PACK_CI="$f" PACK_CI_FROM="$p"
  fi
done

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
src="$tmp/agent-skills" tobsrc="$tmp/trailofbits" wshsrc="$tmp/wshobson" eccsrc="$tmp/ecc" cfsrc="$tmp/cloudflare" hmsrc="$tmp/hermes" mpsrc="$tmp/mattpocock" antsrc="$tmp/anthropic"

echo "== fetch and check the pinned sources (nothing is installed until all pass)"
echo "-- ponytail @ ${PONYTAIL_SHA:0:8}"
run curl -fsSL -o "$tmp/ponytail.md" "https://raw.githubusercontent.com/$PONYTAIL_REPO/$PONYTAIL_SHA/skills/ponytail/SKILL.md"
if [ "$DRY" != 1 ]; then
  got="$(sha256 "$tmp/ponytail.md")"
  [ "$got" = "$PONYTAIL_SKILL_SHA256" ] || die "ponytail SKILL.md differs from the reviewed version (sha256 $got). Not installing."
fi
run curl -fsSL -o "$tmp/ponytail.LICENSE" "https://raw.githubusercontent.com/$PONYTAIL_REPO/$PONYTAIL_SHA/LICENSE"
if [ "$DRY" != 1 ]; then
  got="$(sha256 "$tmp/ponytail.LICENSE")"
  [ "$got" = "$PONYTAIL_LICENSE_SHA256" ] || die "ponytail LICENSE differs from the reviewed version (sha256 $got). Not installing."
fi
echo "-- agent-skills @ ${AGENT_SKILLS_SHA:0:8}"
fetch_commit "$AGENT_SKILLS_REPO" "$AGENT_SKILLS_SHA" "$src"
if [ "$DRY" != 1 ]; then
  [ -f "$src/LICENSE" ] || die "$AGENT_SKILLS_REPO has no LICENSE at the pinned commit. Not installing."
  for s in $AGENT_SKILLS_LIST; do
    [ -d "$src/skills/$s" ] || die "upstream skill missing at the pinned commit: $s"
  done
  for r in $AGENT_SKILLS_REFERENCES; do
    [ -f "$src/references/$r.md" ] && [ ! -L "$src/references/$r.md" ] || die "upstream reference file missing at the pinned commit: references/$r.md"
  done
  for a in $FP_AGENTS; do
    [ ! -e "$src/agents/$a.md" ] || die "pack agent '$a' clashes with an Agent Skills agent"
  done
fi
# Anthropic's skills are part of the default install (frontend-design); only the listed folders are fetched.
ANT_SEL=""; for p in $ANTHROPIC_SKILL_PATHS; do ANT_SEL="${ANT_SEL:+$ANT_SEL }${p##*/}"; done
echo "-- anthropics/skills @ ${ANTHROPIC_SKILLS_SHA:0:8} (listed folders only)"
fetch_sparse "$ANTHROPIC_SKILLS_REPO" "$ANTHROPIC_SKILLS_SHA" "$antsrc" "$ANTHROPIC_SKILL_PATHS"
check_pinned_skills "$ANTHROPIC_SKILLS_REPO" "$antsrc" "$ANTHROPIC_SKILL_PATHS" "$ANT_SEL"
if [ -n "$TOB_SEL" ]; then
  echo "-- trailofbits/skills @ ${TOB_SHA:0:8}"
  fetch_commit "$TOB_REPO" "$TOB_SHA" "$tobsrc"
  check_pinned_skills "$TOB_REPO" "$tobsrc" "$TOB_SKILL_PATHS" "$TOB_SEL"
fi
if [ -n "$WSH_SEL" ]; then
  echo "-- wshobson/agents @ ${WSHOBSON_SHA:0:8}"
  fetch_commit "$WSHOBSON_REPO" "$WSHOBSON_SHA" "$wshsrc"
  check_pinned_skills "$WSHOBSON_REPO" "$wshsrc" "$WSHOBSON_SKILL_PATHS" "$WSH_SEL"
fi
if [ -n "$ECC_SEL" ]; then
  echo "-- ECC @ ${ECC_SHA:0:8}"
  fetch_commit "$ECC_REPO" "$ECC_SHA" "$eccsrc"
  check_pinned_skills "$ECC_REPO" "$eccsrc" "$ECC_SKILL_PATHS" "$ECC_SEL"
fi
if [ -n "$CF_SEL" ]; then
  echo "-- cloudflare/security-audit-skill @ ${CLOUDFLARE_SHA:0:8}"
  fetch_commit "$CLOUDFLARE_REPO" "$CLOUDFLARE_SHA" "$cfsrc"
  check_pinned_skills "$CLOUDFLARE_REPO" "$cfsrc" "$CLOUDFLARE_SKILL_PATHS" "$CF_SEL"
fi
if [ -n "$HM_SEL" ]; then
  echo "-- Hermes Agent skills @ ${HERMES_SHA:0:8} (listed folders only)"
  fetch_sparse "$HERMES_REPO" "$HERMES_SHA" "$hmsrc" "$HERMES_SKILL_PATHS"
  check_pinned_skills "$HERMES_REPO" "$hmsrc" "$HERMES_SKILL_PATHS" "$HM_SEL"
fi
if [ -n "$MP_SEL" ]; then
  echo "-- mattpocock/skills @ ${MATTPOCOCK_SHA:0:8}"
  fetch_commit "$MATTPOCOCK_REPO" "$MATTPOCOCK_SHA" "$mpsrc"
  check_pinned_skills "$MATTPOCOCK_REPO" "$mpsrc" "$MATTPOCOCK_SKILL_PATHS" "$MP_SEL"
fi

# Before anything is installed: what is already in .claude/ that is not vibe-setup's (the project's own skills,
# commands, agents and reference files, or your own at user scope), symlinks this run would write through, a
# settings.json graphify cannot merge into, and the instruction files (CLAUDE.md, AGENTS.md, CLAUDE.local.md).
# Read-only, and run in a dry run too. Ownership is kept in .vibe-setup/installed (what vibe-setup wrote) and,
# at project scope, .vibe-setup/own (the project's own items the first install found).
echo "== preflight: the setup already in $CLAUDE_DIR"
PRISTINE_BEFORE=0; if [ -d "$CLAUDE_DIR/.vibe-setup/pristine" ]; then PRISTINE_BEFORE=1; fi
{
  for s in ponytail production-readiness skill-scout reel-watch $ANT_SEL $AGENT_SKILLS_LIST $FP_SKILLS $TOB_SEL $WSH_SEL $ECC_SEL $CF_SEL $HM_SEL $MP_SEL; do echo "skills/$s"; done
  has "$EXCLUDE" graphify || echo "skills/graphify"
  for c in $AGENT_COMMANDS $FP_COMMANDS; do echo "commands/$c.md"; done
  if [ "$DRY" != 1 ]; then for a in "$src"/agents/*.md; do echo "agents/$(basename "$a")"; done; fi
  for a in $FP_AGENTS; do echo "agents/$a.md"; done
  for r in $AGENT_SKILLS_REFERENCES; do echo "references/$r.md"; done
  echo "references/LICENSE"
  if [ -n "$PROFILE" ] && [ -d "$pdir/overrides" ]; then
    while IFS= read -r -d '' o; do echo "${o#"$pdir/overrides/"}"; done < <(find "$pdir/overrides" -mindepth 2 -maxdepth 2 -print0)
  fi
} > "$tmp/writes"
: > "$tmp/removes"
if [ -n "$PROFILE" ] && [ -f "$pdir/remove.txt" ]; then cp "$pdir/remove.txt" "$tmp/removes"; fi
pf=(python3 -I "$HERE/scripts/preflight.py" --claude-dir "$CLAUDE_DIR" --scope "$SCOPE" --writes "$tmp/writes"
    --removes "$tmp/removes" --own-out "$tmp/own" --decisions-out "$tmp/decisions")
if [ -n "$PROFILE" ]; then pf+=(--profile-dir "$pdir"); fi
has "$EXCLUDE" graphify || pf+=(--graphify)
if [ "$FORCE" = 1 ]; then pf+=(--force); fi
if [ "$DRY" = 1 ]; then pf+=(--agents-unchecked); fi
pf_rc=0; "${pf[@]}" || pf_rc=$?
if [ "$pf_rc" = 1 ]; then
  die "the setup already in $CLAUDE_DIR would be overwritten or written through (listed above); nothing was installed"
elif [ "$pf_rc" != 0 ]; then
  die "scripts/preflight.py could not check $CLAUDE_DIR (exit $pf_rc, error above; it needs Python 3.9 or newer); nothing was installed"
fi
AGENTS_IMPORT="$(sed -n 's/^AGENTS_IMPORT=\([01]\)$/\1/p' "$tmp/decisions")"
AGENTS_READ="$(sed -n 's/^AGENTS_READ=\([01]\)$/\1/p' "$tmp/decisions")"
PRODUCTION_RULE="$(sed -n 's/^PRODUCTION_RULE=\([01]\)$/\1/p' "$tmp/decisions")"
# Record what this run is about to install before copying anything, so a retry after a failed first install
# still knows those items are vibe-setup's (the list is pruned to what exists at the end of the run).
if [ "$DRY" != 1 ]; then
  mkdir -p "$CLAUDE_DIR/.vibe-setup"
  mf="$CLAUDE_DIR/.vibe-setup/installed"
  { echo "# Items vibe-setup installed here (bootstrap.sh keeps this list). Anything else is your own: a run never replaces it without --force."
    { if [ -f "$mf" ]; then sed '/^#/d' "$mf"; fi; cat "$tmp/writes"; } | sort -u | sed '/^$/d'; } > "$tmp/planned"
  cp "$tmp/planned" "$mf"
fi

if has "$EXCLUDE" graphify; then
  echo "== graphify: left out (a selected pack excludes it)"
  # Leaving it out installs nothing new; a graphify an earlier install put here stays until removed by hand.
  left=""
  [ ! -e "$CLAUDE_DIR/skills/graphify" ] || left="$left $CLAUDE_DIR/skills/graphify,"
  [ ! -f "$CLAUDE_DIR/CLAUDE.md" ] || ! grep -q '^[[:space:]]*# graphify[[:space:]]*$' "$CLAUDE_DIR/CLAUDE.md" || left="$left the '# graphify' section of $CLAUDE_DIR/CLAUDE.md,"
  [ ! -f "$CLAUDE_DIR/settings.json" ] || ! grep -q graphify "$CLAUDE_DIR/settings.json" || left="$left the graphify hooks in $CLAUDE_DIR/settings.json,"
  [ -z "$left" ] || echo "WARN: graphify from an earlier install is still here and is not removed:${left%,}; delete them by hand if this project should not use it"
else
  echo "== graphify ($GRAPHIFY_SPEC)"
  if [ "$(id -u)" = 0 ]; then export UV_TOOL_BIN_DIR="${UV_TOOL_BIN_DIR:-/usr/local/bin}"; fi
  export PATH="${UV_TOOL_BIN_DIR:-$HOME/.local/bin}:$PATH"
  run uv tool install "$GRAPHIFY_SPEC" --exclude-newer "$GRAPHIFY_EXCLUDE_NEWER"
  # graphify rewrites its CLAUDE.md section down to the next "# " heading, which cut off a vibe-setup begin
  # marker sitting below it (older runs put blocks there); move this repo's blocks above it first.
  if [ -f "$CLAUDE_DIR/CLAUDE.md" ]; then run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" ${FOLLOW:+"--follow-links"}; fi
  bak="$CLAUDE_DIR/settings.json.graphify-bak" had_bak=0
  if [ -e "$bak" ] || [ -L "$bak" ]; then had_bak=1; fi
  if [ "$SCOPE" = project ]; then
    # At project scope graphify writes its rules into the root CLAUDE.md and also adds a short "# graphify" pointer
    # to .claude/CLAUDE.md (creating that file), which repeats the skill's own trigger. Keep the pointer only where
    # an earlier install already had it, so a project that removed it or keeps one CLAUDE.md does not get it back.
    dot="$CLAUDE_DIR/CLAUDE.md" pointer=keep
    if [ -f "$dot" ] && grep -q '^[[:space:]]*# graphify[[:space:]]*$' "$dot"; then pointer=keep
    elif [ -f "$dot" ]; then pointer=restore; cp "$dot" "$tmp/dot-claude.md"
    else pointer=absent; fi
    run graphify install --project
    if [ "$DRY" != 1 ] && [ "$pointer" != keep ] && [ -f "$PWD/CLAUDE.md" ] && grep -q '^## graphify[[:space:]]*$' "$PWD/CLAUDE.md"; then
      echo "graphify: its '# graphify' pointer is left out of $dot (CLAUDE.md has graphify's section; the skill has its own trigger)"
      if [ "$pointer" = absent ]; then run rm -f "$dot"; else run cp "$tmp/dot-claude.md" "$dot"; fi
    fi
  else
    run graphify install
  fi
  if [ "$DRY" != 1 ] && [ -f "$CLAUDE_DIR/settings.json" ]; then
    run python3 -I "$HERE/scripts/failopen_hooks.py" "$CLAUDE_DIR/settings.json"
    # graphify backs up settings.json before merging its hooks. A backup this run made that is the same as the
    # result (a re-run: the hooks were already there) records nothing; one of a project's own settings is kept.
    if [ "$had_bak" = 0 ] && [ -f "$bak" ] && [ ! -L "$bak" ] && cmp -s "$bak" "$CLAUDE_DIR/settings.json"; then
      run rm -f "$bak"
    fi
  fi
fi

echo "== ponytail @ ${PONYTAIL_SHA:0:8}"
run mkdir -p "$CLAUDE_DIR/skills/ponytail"
run cp "$tmp/ponytail.md" "$CLAUDE_DIR/skills/ponytail/SKILL.md"
run cp "$tmp/ponytail.LICENSE" "$CLAUDE_DIR/skills/ponytail/LICENSE"

echo "== agent-skills @ ${AGENT_SKILLS_SHA:0:8}"
run mkdir -p "$CLAUDE_DIR/skills" "$CLAUDE_DIR/commands" "$CLAUDE_DIR/agents"
for s in $AGENT_SKILLS_LIST; do
  run rm -rf "${CLAUDE_DIR:?}/skills/$s"
  run cp -R "$src/skills/$s" "$CLAUDE_DIR/skills/$s"
  run cp "$src/LICENSE" "$CLAUDE_DIR/skills/$s/LICENSE"
done
for c in $AGENT_COMMANDS; do
  run cp "$src/.claude/commands/$c.md" "$CLAUDE_DIR/commands/$c.md"
  run sed -i.bak 's/agent-skills://g' "$CLAUDE_DIR/commands/$c.md"
  run rm -f "$CLAUDE_DIR/commands/$c.md.bak"
done
run cp "$src"/agents/*.md "$CLAUDE_DIR/agents/"
# Shared reference files the skills link to (../../references/NAME.md resolves to $CLAUDE_DIR/references/).
# Copied file by file, never by replacing the folder, so other files in it are kept.
run mkdir -p "$CLAUDE_DIR/references"
for r in $AGENT_SKILLS_REFERENCES; do run cp "$src/references/$r.md" "$CLAUDE_DIR/references/$r.md"; done
run cp "$src/LICENSE" "$CLAUDE_DIR/references/LICENSE"

echo "== anthropics/skills @ ${ANTHROPIC_SKILLS_SHA:0:8}"
install_pinned_skills "$antsrc" "$ANTHROPIC_SKILL_PATHS" "$ANT_SEL"

# The production bar is installed by default: a skill with the checklist, and a short standing rule in CLAUDE.md
# (agents read CLAUDE.md every session; a skill loads only when its description matches the task).
echo "== production bar"
run rm -rf "${CLAUDE_DIR:?}/skills/production-readiness"
run cp -R "$HERE/skills/production-readiness" "$CLAUDE_DIR/skills/production-readiness"
if has "$EXCLUDE" production-rule; then
  echo "production bar: the skill only; its CLAUDE.md rule is left out (a selected pack excludes it)"
  if [ -f "$CLAUDE_DIR/CLAUDE.md" ] && grep -q '<!-- vibe-setup:begin:production -->' "$CLAUDE_DIR/CLAUDE.md"; then
    echo "WARN: $CLAUDE_DIR/CLAUDE.md still has the production block from an earlier install; it is not removed (delete it, markers included, by hand)"
  fi
elif [ "$PRODUCTION_RULE" = 0 ]; then
  # The project's own CLAUDE.md (or AGENTS.md, or a CLAUDE.md above) already holds the rule (preflight.py decides).
  echo "production bar: the skill only; the project's own instruction file already holds the rule"
  if [ -f "$CLAUDE_DIR/CLAUDE.md" ] && grep -q '<!-- vibe-setup:begin:production -->' "$CLAUDE_DIR/CLAUDE.md"; then
    run python3 -I "$HERE/scripts/append_block.py" --remove production "$CLAUDE_DIR/CLAUDE.md" ${FOLLOW:+"--follow-links"}
    PRODUCTION_REMOVED=1
  fi
else
  run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" "$HERE/rules/production.md" production ${FOLLOW:+"--follow-links"}
fi

# Claude Code reads a project's AGENTS.md on its own only while there is no CLAUDE.md, and .claude/CLAUDE.md is one.
# When the project had no CLAUDE.md of its own, import AGENTS.md from .claude/CLAUDE.md so its rules keep loading;
# drop that import once the project's CLAUDE.md imports AGENTS.md itself, or AGENTS.md is gone (preflight.py decides).
if [ "$SCOPE" = project ]; then
  if [ "$AGENTS_IMPORT" = 1 ]; then
    echo "== AGENTS.md import"
    run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" "$HERE/rules/agents-md-import.md" agents-md ${FOLLOW:+"--follow-links"}
  elif [ -f "$CLAUDE_DIR/CLAUDE.md" ] && grep -q '<!-- vibe-setup:begin:agents-md -->' "$CLAUDE_DIR/CLAUDE.md"; then
    echo "== AGENTS.md import: no longer needed (AGENTS.md is gone, or the project's CLAUDE.md imports it)"
    run python3 -I "$HERE/scripts/append_block.py" --remove agents-md "$CLAUDE_DIR/CLAUDE.md" ${FOLLOW:+"--follow-links"}
  fi
fi
# A .claude/CLAUDE.md that held only the duplicate production block is removed, not left empty (an empty one still
# counts as a CLAUDE.md, and Claude Code then stops reading AGENTS.md on its own).
if [ "${PRODUCTION_REMOVED:-0}" = 1 ] && [ "$DRY" != 1 ] && [ -f "$CLAUDE_DIR/CLAUDE.md" ] \
  && ! grep -q '[^[:space:]]' "$CLAUDE_DIR/CLAUDE.md"; then
  run rm -f "$CLAUDE_DIR/CLAUDE.md"
fi

# skill-scout is installed by default: a read-only search of the skills.sh directory that proposes pinning a skill
# through this repo instead of installing it (the find-skills workflow installs unpinned with -y).
echo "== skill scout"
run rm -rf "${CLAUDE_DIR:?}/skills/skill-scout"
run cp -R "$HERE/skills/skill-scout" "$CLAUDE_DIR/skills/skill-scout"

# reel-watch is installed by default: it reads short videos through the user's own reel-extract API
# (docs/reel-api.md), unpacks the zip safely and never handles the API token.
echo "== reel watch"
run rm -rf "${CLAUDE_DIR:?}/skills/reel-watch"
run cp -R "$HERE/skills/reel-watch" "$CLAUDE_DIR/skills/reel-watch"

if [ -n "$SEL_PACKS" ]; then
  echo "== packs: $SEL_PACKS"
  for s in $FP_SKILLS; do
    run rm -rf "${CLAUDE_DIR:?}/skills/$s"
    run cp -R "$HERE/skills/$s" "$CLAUDE_DIR/skills/$s"
  done
  for a in $FP_AGENTS; do run cp "$HERE/agents/$a.md" "$CLAUDE_DIR/agents/$a.md"; done
  for c in $FP_COMMANDS; do run cp "$HERE/commands/$c.md" "$CLAUDE_DIR/commands/$c.md"; done
  install_pinned_skills "$tobsrc" "$TOB_SKILL_PATHS" "$TOB_SEL"
  install_pinned_skills "$wshsrc" "$WSHOBSON_SKILL_PATHS" "$WSH_SEL"
  install_pinned_skills "$eccsrc" "$ECC_SKILL_PATHS" "$ECC_SEL"
  install_pinned_skills "$cfsrc" "$CLOUDFLARE_SKILL_PATHS" "$CF_SEL"
  install_pinned_skills "$hmsrc" "$HERMES_SKILL_PATHS" "$HM_SEL"
  install_pinned_skills "$mpsrc" "$MATTPOCOCK_SKILL_PATHS" "$MP_SEL"
fi
for pr in $PACK_RULES; do
  echo "== rule for pack ${pr%%=*}"
  run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" "$HERE/${pr#*=}" "pack:${pr%%=*}" ${FOLLOW:+"--follow-links"}
done
# A pack's CI workflow goes into the project's own repo (packs with one need --scope project), never over a file
# that already says something else, and never through a symlinked folder.
if [ -n "$PACK_CI" ]; then
  echo "== CI workflow for pack $PACK_CI_FROM"
  ci="$PWD/.github/workflows/tests.yml"
  if [ -L "$PWD/.github" ] || [ -L "$PWD/.github/workflows" ]; then
    echo "WARN: pack $PACK_CI_FROM: .github or .github/workflows is a symlink; $PACK_CI not copied (copy it by hand)"
  elif [ -L "$ci" ] || { [ -e "$ci" ] && ! cmp -s "$HERE/$PACK_CI" "$ci"; }; then
    echo "WARN: pack $PACK_CI_FROM: $ci already exists and differs from $PACK_CI; left as it is (merge them by hand)"
  elif [ -e "$ci" ]; then
    echo "$ci is up to date"
  else
    run mkdir -p "$PWD/.github/workflows"
    run cp "$HERE/$PACK_CI" "$ci"
  fi
fi

# Project scope: remember exactly what upstream looked like, so tailoring can be diffed and captured.
# Pack items count as upstream too; the packs file lets profile_save.sh record them with a profile.
if [ "$SCOPE" = project ]; then
  echo "== pristine snapshot"
  snap="$CLAUDE_DIR/.vibe-setup/pristine"
  packs_file="$CLAUDE_DIR/.vibe-setup/packs"
  prev=""
  if [ -f "$packs_file" ]; then prev="$(cat "$packs_file")"; fi
  [[ "$prev" =~ ^[a-z0-9\ -]*$ ]] || prev=""
  for q in $prev; do
    has "$SEL_PACKS" "$q" || echo "WARN: pack '$q' was installed here before but is not selected now; its files stay in $CLAUDE_DIR and profile_save.sh would capture them as tailoring. Re-run with --pack $q, or delete them."
  done
  run rm -rf "${snap:?}"
  run mkdir -p "$snap/skills" "$snap/commands" "$snap/agents"
  for s in ponytail production-readiness skill-scout reel-watch $ANT_SEL $AGENT_SKILLS_LIST $FP_SKILLS $TOB_SEL $WSH_SEL $ECC_SEL $CF_SEL $HM_SEL $MP_SEL; do run cp -R "$CLAUDE_DIR/skills/$s" "$snap/skills/$s"; done
  for c in $AGENT_COMMANDS $FP_COMMANDS; do run cp "$CLAUDE_DIR/commands/$c.md" "$snap/commands/$c.md"; done
  for a in "$src"/agents/*.md; do run cp "$CLAUDE_DIR/agents/$(basename "$a")" "$snap/agents/"; done
  for a in $FP_AGENTS; do run cp "$CLAUDE_DIR/agents/$a.md" "$snap/agents/"; done
  if [ -n "$SEL_PACKS" ]; then
    echo "+ record packs '$SEL_PACKS' in $packs_file"
    if [ "$DRY" != 1 ]; then printf '%s\n' "$SEL_PACKS" > "$packs_file"; fi
  else
    run rm -f "$packs_file"
  fi
fi

if [ -n "$PROFILE" ]; then
  echo "== profile $PROFILE"
  if [ "${PROFILE_AGENT_SKILLS_SHA:-}" != "$AGENT_SKILLS_SHA" ] || [ "${PROFILE_PONYTAIL_SHA:-}" != "$PONYTAIL_SHA" ] \
     || [ "${PROFILE_ANTHROPIC_SKILLS_SHA:-$ANTHROPIC_SKILLS_SHA}" != "$ANTHROPIC_SKILLS_SHA" ] \
     || { [ -n "$TOB_SEL" ] && [ "${PROFILE_TOB_SHA:-$TOB_SHA}" != "$TOB_SHA" ]; } \
     || { [ -n "$WSH_SEL" ] && [ "${PROFILE_WSHOBSON_SHA:-$WSHOBSON_SHA}" != "$WSHOBSON_SHA" ]; } \
     || { [ -n "$ECC_SEL" ] && [ "${PROFILE_ECC_SHA:-$ECC_SHA}" != "$ECC_SHA" ]; } \
     || { [ -n "$CF_SEL" ] && [ "${PROFILE_CLOUDFLARE_SHA:-$CLOUDFLARE_SHA}" != "$CLOUDFLARE_SHA" ]; } \
     || { [ -n "$HM_SEL" ] && [ "${PROFILE_HERMES_SHA:-$HERMES_SHA}" != "$HERMES_SHA" ]; } \
     || { [ -n "$MP_SEL" ] && [ "${PROFILE_MATTPOCOCK_SHA:-$MATTPOCOCK_SHA}" != "$MATTPOCOCK_SHA" ]; }; then
    echo "WARN: profile '$PROFILE' was tailored against different pins than sources.lock now has; re-review its CHANGES.diff before relying on it"
  fi
  if [ -d "$pdir/overrides" ]; then run cp -R "$pdir/overrides/." "$CLAUDE_DIR/"; fi
  if [ -f "$pdir/remove.txt" ]; then
    while IFS= read -r rel || [ -n "$rel" ]; do
      case "$rel" in ''|'#'*) continue ;; esac
      run rm -rf "${CLAUDE_DIR:?}/$rel"
    done < "$pdir/remove.txt"
  fi
  # PROJECT.md goes where it is read once: into AGENTS.md (other coding agents read it) and, unless Claude Code
  # already reads AGENTS.md here, into .claude/CLAUDE.md as well. Never through a symlinked AGENTS.md.
  if [ -f "$pdir/PROJECT.md" ]; then
    if [ -L "$PWD/AGENTS.md" ]; then
      echo "WARN: AGENTS.md is a symlink; profile '$PROFILE' goes only to .claude/CLAUDE.md (add it to the file AGENTS.md points to by hand if other agents need it)"
      run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" "$pdir/PROJECT.md" "profile:$PROFILE" ${FOLLOW:+"--follow-links"}
    elif [ "$AGENTS_READ" = 1 ]; then
      echo "profile '$PROFILE': PROJECT.md goes to AGENTS.md only; Claude Code reads AGENTS.md here, so a copy in .claude/CLAUDE.md would load twice"
      run python3 -I "$HERE/scripts/append_block.py" "$PWD/AGENTS.md" "$pdir/PROJECT.md" "profile:$PROFILE"
      if [ -f "$CLAUDE_DIR/CLAUDE.md" ] && grep -qF "<!-- vibe-setup:begin:profile:$PROFILE -->" "$CLAUDE_DIR/CLAUDE.md"; then
        run python3 -I "$HERE/scripts/append_block.py" --remove "profile:$PROFILE" "$CLAUDE_DIR/CLAUDE.md" ${FOLLOW:+"--follow-links"}
      fi
    else
      run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" "$pdir/PROJECT.md" "profile:$PROFILE" ${FOLLOW:+"--follow-links"}
      run python3 -I "$HERE/scripts/append_block.py" "$PWD/AGENTS.md" "$pdir/PROJECT.md" "profile:$PROFILE"
    fi
  fi
fi

if [ "$DRY" != 1 ]; then
  for d in "$src"/skills/*/; do
    n="$(basename "$d")"
    [ -d "$CLAUDE_DIR/skills/$n" ] && continue
    if grep -qw -- "$n" "$CLAUDE_DIR"/commands/*.md "$CLAUDE_DIR"/agents/*.md 2>/dev/null; then
      echo "WARN: an installed command/agent references skill '$n', which is not installed (not in AGENT_SKILLS_LIST, or removed by the profile)"
    fi
  done
  # This repo's skills and agents, and every skill at the third-party pins fetched for this run:
  # warn when an installed command, agent or pack skill names one that is not installed.
  # Names are matched whole, hyphens included: "code-review" does not match "code-review-and-quality".
  # One-word names ("scan") are ordinary words in prose, so only hyphenated names are checked.
  scan=("$CLAUDE_DIR"/commands/*.md "$CLAUDE_DIR"/agents/*.md)
  for s in $FP_SKILLS $TOB_SEL $WSH_SEL $ECC_SEL $CF_SEL $HM_SEL $MP_SEL; do
    if [ -f "$CLAUDE_DIR/skills/$s/SKILL.md" ]; then scan+=("$CLAUDE_DIR/skills/$s/SKILL.md"); fi
  done
  known=""
  for d in "$HERE"/skills/*/; do known="$known skill:$(basename "$d")"; done
  for f in "$HERE"/agents/*.md; do known="$known agent:$(basename "$f" .md)"; done
  if [ -n "$TOB_SEL" ]; then for d in "$tobsrc"/plugins/*/skills/*/; do known="$known skill:$(basename "$d")"; done; fi
  if [ -n "$WSH_SEL" ]; then for d in "$wshsrc"/plugins/*/skills/*/; do known="$known skill:$(basename "$d")"; done; fi
  if [ -n "$ECC_SEL" ]; then for d in "$eccsrc"/skills/*/; do known="$known skill:$(basename "$d")"; done; fi
  if [ -n "$CF_SEL" ]; then for d in "$cfsrc"/skills/*/; do known="$known skill:$(basename "$d")"; done; fi
  if [ -n "$HM_SEL" ]; then for d in $HERMES_SKILL_PATHS; do known="$known skill:${d##*/}"; done; fi
  if [ -n "$MP_SEL" ]; then for d in "$mpsrc"/skills/*/*/; do known="$known skill:$(basename "$d")"; done; fi
  for k in $known; do
    n="${k#*:}"
    case "$n" in *-*) ;; *) continue ;; esac
    if [ "${k%%:*}" = agent ]; then
      if [ -f "$CLAUDE_DIR/agents/$n.md" ]; then continue; fi
    elif [ -d "$CLAUDE_DIR/skills/$n" ]; then continue
    fi
    hits="$(grep -lE -- "(^|[^A-Za-z0-9_-])$n([^A-Za-z0-9_-]|\$)" "${scan[@]}" 2>/dev/null | sed "s|^$CLAUDE_DIR/||" | tr '\n' ' ' || true)"
    if [ -n "$hits" ]; then echo "WARN: ${k%%:*} '$n' is mentioned by ${hits}but is not installed"; fi
  done
  # Relative links to shared reference files (../../references/NAME.md and the like), resolved from the file
  # that holds them: warn for each one that does not exist (dropped from AGENT_SKILLS_REFERENCES, or new at a pin).
  while IFS= read -r hit; do
    f="${hit%%:*}" link="${hit#*:}"
    [ -f "$(dirname "$f")/$link" ] && continue
    echo "WARN: ${f#"$CLAUDE_DIR"/} links to $link, which is not installed (add it to AGENT_SKILLS_REFERENCES)"
  done < <(grep -roE '(\.\./)+references/[A-Za-z0-9._-]+\.md' "$CLAUDE_DIR/skills" "$CLAUDE_DIR/commands" "$CLAUDE_DIR/agents" 2>/dev/null | sort -u || true)
fi

if [ "$RULES" = 1 ]; then
  echo "== rules"
  run python3 -I "$HERE/scripts/append_block.py" "$CLAUDE_DIR/CLAUDE.md" "$HERE/rules/CLAUDE.md" ${FOLLOW:+"--follow-links"}
fi

# What vibe-setup installed here (.vibe-setup/installed, kept across runs), so a later run can tell its own items
# from yours; and, on a project's first install, the project's own items it found (.vibe-setup/own), which the
# drift check and profile_save.sh leave out.
if [ "$DRY" != 1 ]; then
  mf="$CLAUDE_DIR/.vibe-setup/installed"
  mkdir -p "$CLAUDE_DIR/.vibe-setup"
  {
    if [ -f "$mf" ]; then sed '/^#/d' "$mf"; fi
    cat "$tmp/writes"
  } | sort -u | while IFS= read -r i; do
    if [ -n "$i" ] && { [ -e "$CLAUDE_DIR/$i" ] || [ -L "$CLAUDE_DIR/$i" ]; }; then echo "$i"; fi
  done > "$tmp/installed"
  { echo "# Items vibe-setup installed here (bootstrap.sh keeps this list). Anything else is your own: a run never replaces it without --force."
    cat "$tmp/installed"; } > "$mf"
  own="$CLAUDE_DIR/.vibe-setup/own"
  if [ "$SCOPE" = project ] && [ "$PRISTINE_BEFORE" = 0 ] && [ ! -f "$own" ] && [ -s "$tmp/own" ]; then
    { echo "# The project's own skills, commands, agents and reference files, found by the first vibe-setup install. The drift"
      echo "# check and profile_save.sh leave these out. Add a line (skills/NAME, commands/NAME.md, agents/NAME.md) for one added later."
      cat "$tmp/own"; } > "$own"
    echo "recorded $(wc -l < "$tmp/own" | tr -d ' ') item(s) of the project's own in $own"
  fi
fi

# Project scope: record the vibe-setup commit this toolkit came from, so session-start.sh can say when main has
# moved on. Not sourced by anything: session-start.sh parses the one line it needs.
if [ "$SCOPE" = project ]; then
  vfile="$CLAUDE_DIR/.vibe-setup/version"
  echo "+ write $vfile"
  if [ "$DRY" != 1 ]; then
    commit="$(git -C "$HERE" rev-parse HEAD 2>/dev/null || true)"
    [[ "$commit" =~ ^[0-9a-f]{40}$ ]] || commit="unknown"
    mkdir -p "$CLAUDE_DIR/.vibe-setup"
    printf '# The vibe-setup commit this toolkit was installed from. Written by bootstrap.sh, read by session-start.sh.\nVIBE_SETUP_COMMIT="%s"\nVIBE_SETUP_INSTALLED="%s"\n' \
      "$commit" "$(date -u +%Y-%m-%d)" > "$vfile"
  fi
fi

echo "== summary"
if [ "$DRY" != 1 ]; then
  if has "$EXCLUDE" graphify; then echo "graphify: left out"; else graphify --version; fi
  echo "skills:   $(ls "$CLAUDE_DIR/skills" | tr '\n' ' ')"
  echo "commands: $(ls "$CLAUDE_DIR/commands" | tr '\n' ' ')"
  echo "agents:   $(ls "$CLAUDE_DIR/agents" | tr '\n' ' ')"
fi
echo "Done. Nothing was committed. Skills, commands, agents and hooks load in a NEW session (or after a reload)."
