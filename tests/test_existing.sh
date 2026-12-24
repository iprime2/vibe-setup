#!/usr/bin/env bash
# Installing into a project (or a ~/.claude) that already has its own setup: own skills, commands, agents and
# reference files, settings.json, symlinks, and the instruction files CLAUDE.md, .claude/CLAUDE.md, CLAUDE.local.md
# and AGENTS.md. The scripts are checked offline first; the last sections run real installs. Run via tests/run.sh.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PF="$REPO/scripts/preflight.py"
AB="$REPO/scripts/append_block.py"
tree_sum() { (cd "$1" && find . \( -type f -o -type l \) -print0 | sort -z | xargs -0 cksum 2>/dev/null | cksum); }
# pre DIR SCOPE [args...]: preflight with the writes in $W/writes, decisions in $W/dec, own items in $W/own.out
pre() { local d="$1" s="$2"; shift 2
  capture python3 -I -B "$PF" --claude-dir "$d" --scope "$s" --writes "$W/writes" --own-out "$W/own.out" \
    --decisions-out "$W/dec" "$@"; }
dec() { sed -n "s/^$1=//p" "$W/dec"; }
printf '%s\n' skills/ponytail skills/debugging-and-error-recovery skills/graphify commands/review.md \
  agents/code-reviewer.md references/LICENSE references/testing-patterns.md > "$W/writes"

echo "== append_block.py never writes through a symlink unless told to"
mkdir -p "$W/ab"; printf '# Team rules\nUse pnpm.\n' > "$W/ab/root.md"; ln -s root.md "$W/ab/link.md"
printf 'rule text\n' > "$W/ab/src.md"
capture python3 -I -B "$AB" "$W/ab/link.md" "$W/ab/src.md" production
expect_rc "a symlinked target is refused (exit 1)" 1
expect_out "and the message names the file it points to" "STOP: .*link.md is a symlink to .*root.md"
check "the linked file is unchanged" bash -c "[ \"\$(cat '$W/ab/root.md')\" = \"\$(printf '# Team rules\nUse pnpm.')\" ]"
capture python3 -I -B "$AB" "$W/ab/link.md" "$W/ab/src.md" production --follow-links
expect_rc "--follow-links writes through it" 0
check "into the file it points to" grep -q 'vibe-setup:begin:production' "$W/ab/root.md"
python3 -I -B "$AB" "$W/ab/root.md" "$W/ab/src.md" profile:acme >/dev/null
capture python3 -I -B "$AB" --remove profile:acme "$W/ab/root.md"
expect_out "--remove takes out one tagged block" "block:profile:acme removed"
check "and keeps the other block and the file's own text" bash -c "grep -q 'begin:production' '$W/ab/root.md' && ! grep -q 'profile:acme' '$W/ab/root.md' && grep -q 'Use pnpm' '$W/ab/root.md'"
before="$(cksum < "$W/ab/root.md")"
capture python3 -I -B "$AB" --remove profile:none "$W/ab/root.md"
check "--remove of a block that is not there changes nothing" test "$before" = "$(cksum < "$W/ab/root.md")"
printf '# Team\n\n```\na\n\n\n\nb\n```\n\n\n<!-- vibe-setup:begin:agents-md -->\n@../AGENTS.md\n<!-- vibe-setup:end:agents-md -->\n\nTail.\n' > "$W/ab/code.md"
printf '# Team\n\n```\na\n\n\n\nb\n```\n\nTail.\n' > "$W/ab/code.want"
python3 -I -B "$AB" --remove agents-md "$W/ab/code.md" >/dev/null
check "--remove closes only the gap the block leaves (blank lines in the file's own code block are kept)" cmp -s "$W/ab/code.md" "$W/ab/code.want"

echo "== preflight: a first install into a project with its own setup"
P="$W/e1"; C="$P/.claude"
mkdir -p "$C/skills/debugging-and-error-recovery" "$C/skills/team-deploy" "$C/commands" "$C/agents" "$C/references"
echo own > "$C/skills/debugging-and-error-recovery/SKILL.md"; echo own > "$C/skills/team-deploy/SKILL.md"
echo own > "$C/commands/review.md"; echo own > "$C/commands/release.md"; echo own > "$C/agents/team-bot.md"
echo own > "$C/references/house-style.md"
before="$(tree_sum "$P")"
pre "$C" project
expect_rc "a clash with the project's own skill and command stops (exit 1)" 1
expect_out "it names the own skill" "STOP: skills/debugging-and-error-recovery is the project's own"
expect_out "and the own command" "STOP: commands/review.md is the project's own"
expect_out "and lists what it keeps" "note: keeps 4 item(s) of the project's own: agents/team-bot.md commands/release.md references/house-style.md skills/team-deploy"
check "preflight changed nothing in the project" test "$before" = "$(tree_sum "$P")"
pre "$C" project --force
expect_rc "--force goes ahead" 0
expect_out "and says so" "WARN: skills/debugging-and-error-recovery is the project's own .*--force: going ahead"
check "the own items it keeps are written for the record" bash -c "[ \"\$(tr '\n' ' ' < '$W/own.out')\" = 'agents/team-bot.md commands/release.md references/house-style.md skills/team-deploy ' ]"
printf 'skills/team-deploy\n' > "$W/removes"
mv "$C/skills/debugging-and-error-recovery" "$C/skills/team-debugging"; rm "$C/commands/review.md"
pre "$C" project --removes "$W/removes"
expect_rc "a profile that would delete an own item stops" 1
expect_out "and names it" "STOP: skills/team-deploy is the project's own and the profile's remove.txt would delete it"
pre "$C" project
expect_rc "with nothing clashing it passes" 0
mkdir -p "$W/prof1/overrides/skills/team-deploy"; echo theirs > "$W/prof1/overrides/skills/team-deploy/SKILL.md"
{ cat "$W/writes"; echo skills/team-deploy/SKILL.md; } > "$W/writes-prof"
pre "$C" project --writes "$W/writes-prof" --profile-dir "$W/prof1"
expect_rc "on a first install, a profile item named like an own skill stops (it would merge into it)" 1
expect_out "and names it" "STOP: skills/team-deploy is the project's own"
mkdir -p "$C/.vibe-setup"; printf 'skills/ponytail\n' > "$C/.vibe-setup/installed"
pre "$C" project --writes "$W/writes-prof" --profile-dir "$W/prof1"
expect_rc "on a re-run the profile's items are vibe-setup's to replace" 0
printf '\377\376\n' > "$C/.vibe-setup/own"
pre "$C" project
expect_rc "a check that cannot run exits 2, not 1 (not taken for a STOP)" 2
expect_out "and says it failed" "preflight.py failed: UnicodeDecodeError"
rm -rf "$C/.vibe-setup"

echo "== preflight: what vibe-setup installed before is its own to replace"
mkdir -p "$C/.vibe-setup"; printf '# list\nskills/ponytail\n' > "$C/.vibe-setup/installed"
mkdir -p "$C/skills/ponytail"; echo old > "$C/skills/ponytail/SKILL.md"
pre "$C" project
expect_rc "an item in the manifest is replaced without a stop" 0
printf 'skills/ponytail\n' > "$C/.vibe-setup/own"
pre "$C" project
expect_rc "unless .vibe-setup/own claims it for the project" 1
rm "$C/.vibe-setup/own" "$C/.vibe-setup/installed"
mkdir -p "$C/.vibe-setup/pristine/skills/ponytail"
pre "$C" project
expect_rc "an install from before the manifest: the pristine snapshot marks vibe-setup's items" 0
rm -rf "$C/.vibe-setup"

echo "== preflight: symlinks and settings.json"
mkdir -p "$W/shared-skills" "$W/e2/.claude"; ln -s "$W/shared-skills" "$W/e2/.claude/skills"
pre "$W/e2/.claude" project
expect_rc "a symlinked .claude/skills stops at project scope" 1
expect_out "and names where it points" "STOP: .claude/skills is a symlink to .*shared-skills"
mkdir -p "$W/u1/.claude"; ln -s "$W/shared-skills" "$W/u1/.claude/skills"
pre "$W/u1/.claude" user
expect_rc "at user scope a linked folder is only a warning" 0
expect_out "a WARN names it" "WARN: .*skills is a symlink"
mkdir -p "$W/u5/.claude/commands" "$W/u5/.claude/.vibe-setup" "$W/dotfiles"; echo mine > "$W/dotfiles/review.md"
ln -s "$W/dotfiles/review.md" "$W/u5/.claude/commands/review.md"; printf 'commands/review.md\n' > "$W/u5/.claude/.vibe-setup/installed"
pre "$W/u5/.claude" user
expect_rc "at user scope a linked file of vibe-setup's (a dotfile manager) is only a warning" 0
expect_out "a WARN names it" "WARN: .*commands/review.md is a symlink to .*dotfiles/review.md"
mkdir -p "$W/e6/.claude/commands" "$W/e6/.claude/.vibe-setup"; ln -s "$W/dotfiles/review.md" "$W/e6/.claude/commands/review.md"
printf 'commands/review.md\n' > "$W/e6/.claude/.vibe-setup/installed"
pre "$W/e6/.claude" project
expect_rc "at project scope the same link stops" 1
mkdir -p "$W/e3/.claude"; printf '# Team\n' > "$W/e3/CLAUDE.md"; ln -s ../CLAUDE.md "$W/e3/.claude/CLAUDE.md"
pre "$W/e3/.claude" project
expect_rc "a .claude/CLAUDE.md linked to the root CLAUDE.md stops" 1
mkdir -p "$W/e4/.claude"; printf '{"hooks": {"PreToolUse": [}' > "$W/e4/.claude/settings.json"
pre "$W/e4/.claude" project --graphify --force
expect_rc "a settings.json that is not valid JSON stops, even with --force" 1
expect_out "and says why" "STOP: .claude/settings.json cannot be merged into"
pre "$W/e4/.claude" project
expect_rc "without graphify nothing merges into it, so it does not stop" 0
printf '{"hooks": {"PreToolUse": {}}}' > "$W/e4/.claude/settings.json"
pre "$W/e4/.claude" project --graphify
expect_rc "a hooks.PreToolUse that is not a list stops" 1
printf '{"permissions": {"deny": ["Read(.env)"]}, "hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": []}]}}' > "$W/e4/.claude/settings.json"
pre "$W/e4/.claude" project --graphify
expect_rc "the project's own valid settings.json passes" 0
expect_out "and is kept" "graphify adds its hooks and keeps every other key"
mkdir -p "$W/e5/.claude" "$W/elsewhere"; printf '# Dotfiles\n' > "$W/elsewhere/CLAUDE.md"; ln -s "$W/elsewhere/CLAUDE.md" "$W/e5/CLAUDE.md"
pre "$W/e5/.claude" project --graphify
expect_rc "a root CLAUDE.md linked outside the project stops (graphify writes through it)" 1
rm "$W/e5/CLAUDE.md"; printf 'x\n' > "$W/e5/AGENTS.md"; ln -s AGENTS.md "$W/e5/CLAUDE.md"
pre "$W/e5/.claude" project --graphify
expect_rc "one linked inside the project passes" 0
expect_out "with a warning that graphify's section lands in AGENTS.md" "WARN: CLAUDE.md is a symlink to .*AGENTS.md"
if [ "$(dec AGENTS_IMPORT)$(dec AGENTS_READ)" = 01 ]; then ok "Claude Code reads AGENTS.md through the link, so nothing is imported"; else bad "decisions: $(tr '\n' ' ' < "$W/dec")"; fi

echo "== preflight: CLAUDE.md and AGENTS.md"
case_dec() {   # name, setup (run in a fresh project), wanted AGENTS_IMPORT AGENTS_READ
  local d="$W/md-$1"; mkdir -p "$d/.claude"; (cd "$d" && eval "$2")
  pre "$d/.claude" project --graphify
  if [ "$RC" -eq 0 ] && [ "$(dec AGENTS_IMPORT)$(dec AGENTS_READ)" = "$3" ]; then ok "$1: decisions $3"; else
    bad "$1: rc=$RC, decisions $(tr '\n' ' ' < "$W/dec")"; fi
}
case_dec "AGENTS.md only: import it" "printf 'rules\n' > AGENTS.md" 11
case_dec "the project's own CLAUDE.md, no import: unchanged" "printf 'rules\n' > AGENTS.md; printf '# Team\n' > CLAUDE.md" 00
case_dec "the project's CLAUDE.md imports it: read once, no second import" "printf 'rules\n' > AGENTS.md; printf '# Team\n@AGENTS.md\n' > CLAUDE.md" 01
case_dec "only graphify's section in CLAUDE.md: still import it" "printf 'rules\n' > AGENTS.md; printf '## graphify\nUse the graph.\n' > CLAUDE.md" 11
case_dec "CLAUDE.local.md is one person's file, not the project's choice: still import it" "printf 'rules\n' > AGENTS.md; printf 'mine\n' > CLAUDE.local.md" 11
case_dec "an @AGENTS.md inside a code block is not an import" "printf 'rules\n' > AGENTS.md; printf '# Team\n\x60\x60\x60\n@AGENTS.md\n\x60\x60\x60\nSee \x60@AGENTS.md\x60.\n' > CLAUDE.md" 00
case_dec "@AGENTS.md in .claude/CLAUDE.md means .claude/AGENTS.md, not the project's" "printf 'rules\n' > AGENTS.md; printf '@AGENTS.md\n' > .claude/CLAUDE.md" 00
case_dec "@./AGENTS.md in the root CLAUDE.md imports it" "printf 'rules\n' > AGENTS.md; printf '# Team\n@./AGENTS.md\n' > CLAUDE.md" 01
case_dec "an earlier run's import is kept" "printf 'rules\n' > AGENTS.md; printf '# Team\n' > CLAUDE.md; printf '<!-- vibe-setup:begin:agents-md -->\n@../AGENTS.md\n<!-- vibe-setup:end:agents-md -->\n' > .claude/CLAUDE.md" 11
case_dec "no AGENTS.md: nothing to import" "printf '# Team\n' > CLAUDE.md" 00
d="$W/md-dup"; mkdir -p "$d/.claude"; printf '# Team\n<!-- vibe-setup:begin:production -->\nx\n<!-- vibe-setup:end:production -->\n' > "$d/CLAUDE.md"
pre "$d/.claude" project --graphify
expect_out "vibe-setup blocks copied into the root CLAUDE.md are reported (they would load twice)" "WARN: CLAUDE.md (the project's own, at the root) holds vibe-setup blocks"
expect_out "graphify's change to the root CLAUDE.md is named" "note: graphify adds a '## graphify' section to CLAUDE.md"
d="$W/md-big"; mkdir -p "$d/.claude"; python3 -I -c "print('x' * 41000)" > "$d/CLAUDE.md"
pre "$d/.claude" project
expect_out "a very long instruction file is reported" "WARN: CLAUDE.md has 41001 characters"

echo "== preflight: the production bar rule already in the project's own instruction files"
case_prod() {   # name, setup (run in a fresh project), wanted PRODUCTION_RULE
  local d="$W/pr-$1"; mkdir -p "$d/.claude"; (cd "$d" && eval "$2")
  pre "$d/.claude" project --graphify
  if [ "$RC" -eq 0 ] && [ "$(dec PRODUCTION_RULE)" = "$3" ]; then ok "$1: PRODUCTION_RULE=$3"; else
    bad "$1: rc=$RC, decisions $(tr '\n' ' ' < "$W/dec")"; fi
}
case_prod "no rule anywhere: write the block" "printf '# Team\n' > CLAUDE.md" 1
case_prod "the root CLAUDE.md has it (one CLAUDE.md): no second copy" "printf '# Team\n\n## Production bar\n- ship it\n' > CLAUDE.md" 0
case_prod "any heading level and letter case counts" "printf '### PRODUCTION BAR\n' > CLAUDE.md" 0
case_prod "inside a vibe-setup block it is not the project's own" "printf '# Team\n<!-- vibe-setup:begin:production -->\n## Production bar\n<!-- vibe-setup:end:production -->\n' > CLAUDE.md" 1
case_prod "inside a code block it is only an example" "printf '# Team\n\x60\x60\x60\n## Production bar\n\x60\x60\x60\n' > CLAUDE.md" 1
case_prod "AGENTS.md that Claude Code reads (imported) counts" "printf '## Production bar\n' > AGENTS.md" 0
case_prod "AGENTS.md that Claude Code does not read does not" "printf '## Production bar\n' > AGENTS.md; printf '# Team\n' > CLAUDE.md" 1
case_prod "CLAUDE.local.md is one person's file: it does not count" "printf '## Production bar\n' > CLAUDE.local.md" 1
d="$W/pr-note"; mkdir -p "$d/.claude"; printf '## Production bar\n' > "$d/CLAUDE.md"
printf '<!-- vibe-setup:begin:production -->\nx\n<!-- vibe-setup:end:production -->\n' > "$d/.claude/CLAUDE.md"
pre "$d/.claude" project --graphify
expect_out "the note names the file and the copy an earlier run left" "note: CLAUDE.md already holds the production bar rule; .*removes the copy an earlier run put there"
mkdir -p "$W/pr-user/.claude"; printf '## Production bar\n' > "$W/pr-user/CLAUDE.md"
pre "$W/pr-user/.claude" user
if [ "$(dec PRODUCTION_RULE)" = 1 ]; then ok "at user scope the rule always goes into ~/.claude/CLAUDE.md"; else bad "user scope: $(tr '\n' ' ' < "$W/dec")"; fi

echo "== preflight: a package inside a monorepo"
M="$W/mono"; mkdir -p "$M/pkg/.claude"; git -C "$M" init -q
printf '# Repo rules\n' > "$M/CLAUDE.md"; printf 'pkg rules\n' > "$M/pkg/AGENTS.md"
pre "$M/pkg/.claude" project --graphify
if [ "$RC" -eq 0 ] && [ "$(dec AGENTS_IMPORT)$(dec AGENTS_READ)" = 00 ]; then ok "a CLAUDE.md in a folder above already turns AGENTS.md off: unchanged (decisions 00)"; else bad "rc=$RC, decisions $(tr '\n' ' ' < "$W/dec")"; fi
expect_out "and the note names that file" "note: AGENTS.md is not read by Claude Code here (.*mono/CLAUDE.md does not import it)"
M2="$W/mono2"; mkdir -p "$M2/pkg/.claude"; git -C "$M2" init -q; printf 'repo rules\n' > "$M2/AGENTS.md"
pre "$M2/pkg/.claude" project --graphify
expect_out "an AGENTS.md above that the install would turn off is warned about, with the line to keep it" "WARN: .*mono2/AGENTS.md is read by Claude Code here only while .*add the line @\.\./\.\./AGENTS\.md"
printf '@../../AGENTS.md\n' > "$M2/pkg/.claude/CLAUDE.md"
pre "$M2/pkg/.claude" project --graphify
if grep -q "mono2/AGENTS.md is read by" <<<"$OUT"; then bad "still warned once imported"; else ok "once .claude/CLAUDE.md imports it, no warning"; fi
M3="$W/mono3"; mkdir -p "$M3/pkg/.claude"; git -C "$M3" init -q; printf '# Repo\n\n## Production bar\n' > "$M3/CLAUDE.md"
pre "$M3/pkg/.claude" project --graphify
if [ "$(dec PRODUCTION_RULE)" = 0 ]; then ok "the rule in a CLAUDE.md above (read here too) counts"; else bad "mono3: $(tr '\n' ' ' < "$W/dec")"; fi

echo "== preflight: a dry run cannot check Agent Skills' agents"
mkdir -p "$W/e7/.claude/agents"; echo own > "$W/e7/.claude/agents/team-bot.md"
pre "$W/e7/.claude" project --agents-unchecked
expect_out "it says which own agents it could not check" "WARN: a dry run does not fetch Agent Skills, so its agents are not checked against these of the project's own: agents/team-bot.md"

echo "== preflight at user scope"
U="$W/u2/.claude"; mkdir -p "$U/skills/debugging-and-error-recovery"; echo mine > "$U/skills/debugging-and-error-recovery/SKILL.md"
pre "$U" user
expect_rc "a personal skill with a toolkit name stops a first user-scope install" 1
mkdir -p "$U/skills/ponytail" "$U/skills/production-readiness"; touch "$U/skills/ponytail/SKILL.md" "$U/skills/production-readiness/SKILL.md"
pre "$U" user
expect_rc "an earlier install without a manifest is recognised" 0
expect_out "and said" "earlier vibe-setup install without a manifest"

echo "== the drift check and profile_save.sh leave the project's own items out"
R="$W/repo"; copy_repo "$R"
D="$W/d1/.claude"; mkdir -p "$D/.vibe-setup/pristine/skills/ponytail" "$D/skills/ponytail" "$D/skills/team-deploy" "$D/commands"
echo up > "$D/.vibe-setup/pristine/skills/ponytail/SKILL.md"; echo up > "$D/skills/ponytail/SKILL.md"
echo own > "$D/skills/team-deploy/SKILL.md"; echo own > "$D/commands/release.md"
capture python3 -I -B "$REPO/scripts/tailoring_drift.py" "$D"
expect_out "without the record, own items read as added tailoring, with a pointer to the record" "skills/team-deploy/SKILL.md (added; .*list it in .claude/.vibe-setup/own)"
printf '# own\nskills/team-deploy\ncommands/release.md\n' > "$D/.vibe-setup/own"
capture python3 -I -B "$REPO/scripts/tailoring_drift.py" "$D"
if [ -z "$OUT" ]; then ok "with the record, no drift"; else bad "drift: $OUT"; fi
cd "$W/d1" || exit 2
capture bash "$R/scripts/profile_save.sh" ownonly
expect_out "profile_save.sh finds nothing to save" "nothing to save"
check "and copies none of the project's own items" test ! -e "$R/profiles/ownonly"
mkdir -p "$D/skills/tailored"; echo new > "$D/skills/tailored/SKILL.md"
capture bash "$R/scripts/profile_save.sh" mixed
expect_rc "a save with tailoring and own items exits 0" 0
check "it keeps the tailoring" test -f "$R/profiles/mixed/overrides/skills/tailored/SKILL.md"
check "and leaves the own items out" bash -c "[ ! -e '$R/profiles/mixed/overrides/skills/team-deploy' ] && [ ! -e '$R/profiles/mixed/overrides/commands' ]"
expect_out "and says so" "left out: *2 file(s) of the project's own items"
expect_out "and lists new whole items, which may be the project's own" "new items: *skills/tailored (not in the snapshot"

echo "== install: a project with its own setup"
P="$W/old"; C="$P/.claude"
mkdir -p "$C/skills/team-deploy" "$C/skills/debugging-and-error-recovery" "$C/commands" "$C/agents"
printf -- '---\nname: team-deploy\ndescription: Our deploy steps.\n---\nRun make deploy.\n' > "$C/skills/team-deploy/SKILL.md"
echo own > "$C/skills/debugging-and-error-recovery/SKILL.md"
printf 'Release the build.\n' > "$C/commands/release.md"; printf 'Our bot.\n' > "$C/agents/team-bot.md"
printf '{"permissions": {"deny": ["Read(.env)"]}, "hooks": {"PreToolUse": [{"matcher": "Edit", "hooks": [{"type": "command", "command": "echo team-hook"}]}]}}\n' > "$C/settings.json"
printf '# Team rules\nUse pnpm.\n' > "$P/CLAUDE.md"; printf '# Agents\nRun the linter.\n' > "$P/AGENTS.md"
cd "$P" || exit 2
before="$(tree_sum "$P")"
capture bash "$REPO/bootstrap.sh" --scope project --dry-run
expect_rc "the dry run stops on the clashing own skill" 1
expect_out "and names it" "STOP: skills/debugging-and-error-recovery is the project's own"
expect_out "and names the own agent it could not check" "WARN: a dry run does not fetch Agent Skills.*agents/team-bot.md"
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "so does the install" 1
check "and nothing in the project changed" test "$before" = "$(tree_sum "$P")"
mv "$C/skills/debugging-and-error-recovery" "$C/skills/team-debugging"
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "after renaming it, the install exits 0" 0
check "the own skill is untouched" grep -q 'Run make deploy' "$C/skills/team-deploy/SKILL.md"
check "so are the own command and agent" bash -c "grep -qx 'Release the build.' '$C/commands/release.md' && grep -qx 'Our bot.' '$C/agents/team-bot.md'"
check "the toolkit is installed next to them" test -f "$C/skills/debugging-and-error-recovery/SKILL.md"
check "the own items are recorded in .vibe-setup/own" bash -c "grep -qx 'skills/team-deploy' '$C/.vibe-setup/own' && grep -qx 'commands/release.md' '$C/.vibe-setup/own' && grep -qx 'skills/team-debugging' '$C/.vibe-setup/own'"
check "and vibe-setup's items in .vibe-setup/installed" bash -c "grep -qx 'skills/ponytail' '$C/.vibe-setup/installed' && ! grep -qx 'skills/team-deploy' '$C/.vibe-setup/installed'"
check "settings.json keeps the project's own keys and hook" python3 -I -c "
import json, sys
d = json.load(open(sys.argv[1]))
cmds = [h['command'] for e in d['hooks']['PreToolUse'] for h in e.get('hooks', [])]
assert d['permissions']['deny'] == ['Read(.env)'] and 'echo team-hook' in cmds, d
assert any('graphify' in c for c in cmds), cmds
" "$C/settings.json"
check "the root CLAUDE.md keeps its own text and gains graphify's section" bash -c "grep -q 'Use pnpm' '$P/CLAUDE.md' && grep -q '^## graphify' '$P/CLAUDE.md'"
check "graphify's backup of the project's own settings.json (from before the merge) is kept" bash -c "grep -q 'echo team-hook' '$C/settings.json.graphify-bak' && ! grep -q graphify '$C/settings.json.graphify-bak'"
check "AGENTS.md is left as it was" bash -c "[ \"\$(cat '$P/AGENTS.md')\" = \"\$(printf '# Agents\nRun the linter.')\" ]"
check "nothing imports AGENTS.md (the project's CLAUDE.md does not either)" bash -c "! grep -q 'agents-md' '$C/CLAUDE.md'"
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "a re-run exits 0 (the own items are not tailoring)" 0
capture bash "$REPO/session-start.sh"
expect_out "session-start.sh reports no drift" "none: .claude/ matches the pristine snapshot"
copy_repo "$W/repo2"
capture bash "$W/repo2/scripts/profile_save.sh" oldproj
expect_out "profile_save.sh copies none of the own items" "nothing to save"

echo "== install: a project with only AGENTS.md, and a profile"
R3="$W/repo3"; copy_repo "$R3"; mkdir -p "$R3/profiles/tiny"
printf '# Tiny\nA small service.\n' > "$R3/profiles/tiny/PROJECT.md"
printf 'PROFILE_PONYTAIL_SHA="%s"\nPROFILE_AGENT_SKILLS_SHA="%s"\nPROFILE_ANTHROPIC_SKILLS_SHA="%s"\nPROFILE_PACKS=""\n' \
  "$(lockvar "$R3" PONYTAIL_SHA)" "$(lockvar "$R3" AGENT_SKILLS_SHA)" "$(lockvar "$R3" ANTHROPIC_SKILLS_SHA)" > "$R3/profiles/tiny/profile.lock"
P="$W/agentsonly"; C="$P/.claude"; mkdir -p "$P"; printf '# Agents\nRun the linter.\n' > "$P/AGENTS.md"; cd "$P" || exit 2
capture bash "$R3/bootstrap.sh" --scope project --profile tiny
expect_rc "the install exits 0" 0
check ".claude/CLAUDE.md imports AGENTS.md, so Claude Code keeps reading it" grep -qx '@../AGENTS.md' "$C/CLAUDE.md"
check "the profile's PROJECT.md is in AGENTS.md once" bash -c "[ \"\$(grep -c 'A small service' '$P/AGENTS.md')\" = 1 ]"
check "and not copied into .claude/CLAUDE.md as well" bash -c "! grep -q 'profile:tiny' '$C/CLAUDE.md'"
check "AGENTS.md keeps its own text" grep -q 'Run the linter' "$P/AGENTS.md"
printf '@AGENTS.md\n\n' | cat - "$P/CLAUDE.md" > "$W/root.new" && mv "$W/root.new" "$P/CLAUDE.md"
capture bash "$R3/bootstrap.sh" --scope project --profile tiny
expect_rc "a re-run after the project's CLAUDE.md imports AGENTS.md itself exits 0" 0
check "the import in .claude/CLAUDE.md is dropped (no second copy)" bash -c "! grep -q 'agents-md' '$C/CLAUDE.md'"
check "and the profile is still in AGENTS.md once" bash -c "[ \"\$(grep -c 'A small service' '$P/AGENTS.md')\" = 1 ]"

echo "== install: a project that keeps one CLAUDE.md, at the root"
P="$W/onemd"; C="$P/.claude"; mkdir -p "$P"; cd "$P" || exit 2
printf '# Team\nUse pnpm.\n\n## Production bar\n\n- Our own wording of the bar.\n' > "$P/CLAUDE.md"
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "the install exits 0" 0
check "no .claude/CLAUDE.md is created (no second production bar, no graphify pointer)" test ! -e "$C/CLAUDE.md"
check "the root CLAUDE.md keeps its own rule and gains graphify's section" bash -c "grep -q 'Our own wording' '$P/CLAUDE.md' && grep -q '^## graphify' '$P/CLAUDE.md'"
check "the production-readiness skill is still installed" test -f "$C/skills/production-readiness/SKILL.md"
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "a re-run exits 0" 0
check "and still creates no .claude/CLAUDE.md" test ! -e "$C/CLAUDE.md"
check "nor leaves graphify's backup of an unchanged settings.json" test ! -e "$C/settings.json.graphify-bak"
printf '<!-- vibe-setup:begin:production -->\nold copy\n<!-- vibe-setup:end:production -->\n' > "$C/CLAUDE.md"
capture bash "$REPO/bootstrap.sh" --scope project
check "a copy an earlier run left is removed, and the emptied file with it" test ! -e "$C/CLAUDE.md"
printf '# Local notes\nKeep this.\n\n<!-- vibe-setup:begin:production -->\nold copy\n<!-- vibe-setup:end:production -->\n' > "$C/CLAUDE.md"
capture bash "$REPO/bootstrap.sh" --scope project
check "next to the project's own text only the copy goes" bash -c "grep -q 'Keep this' '$C/CLAUDE.md' && ! grep -q 'vibe-setup:begin:production' '$C/CLAUDE.md'"
check "and a .claude/CLAUDE.md without graphify's pointer does not get it back" bash -c "! grep -q '^# graphify' '$C/CLAUDE.md'"

echo "== install: graphify's pointer in .claude/CLAUDE.md"
P="$W/fresh"; C="$P/.claude"; mkdir -p "$P"; cd "$P" || exit 2
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "a first install into an empty project exits 0" 0
check "its .claude/CLAUDE.md has the production bar and no pointer (graphify's rules are in CLAUDE.md)" bash -c "grep -q 'vibe-setup:begin:production' '$C/CLAUDE.md' && ! grep -q '^# graphify' '$C/CLAUDE.md' && grep -q '^## graphify' '$P/CLAUDE.md'"
printf '\n# graphify\n- pointer from an earlier install\n' >> "$C/CLAUDE.md"
capture bash "$REPO/bootstrap.sh" --scope project
check "a pointer an earlier install left is kept as it was" bash -c "[ \"\$(grep -c '^# graphify' '$C/CLAUDE.md')\" = 1 ] && grep -q 'vibe-setup:begin:production' '$C/CLAUDE.md'"

echo "== install: a symlinked .claude/CLAUDE.md stops before anything is installed"
P="$W/linked"; mkdir -p "$P/.claude"; printf '# Team\n' > "$P/CLAUDE.md"; ln -s ../CLAUDE.md "$P/.claude/CLAUDE.md"; cd "$P" || exit 2
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "exits 1" 1
check "nothing was installed" test ! -e "$P/.claude/skills"
check "the root CLAUDE.md is unchanged" bash -c "[ \"\$(cat '$P/CLAUDE.md')\" = '# Team' ]"

finish
