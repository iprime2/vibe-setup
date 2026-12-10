#!/usr/bin/env bash
# Install path: flags, dry run, user scope, idempotence, pin enforcement, fail-open hooks,
# project scope and project-init.sh. Run via tests/run.sh.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

NSKILLS=$(( $(lockvar "$REPO" AGENT_SKILLS_LIST | wc -w) + 5 ))   # the lock's skills, ponytail, production-readiness, skill-scout, reel-watch and frontend-design
NCMDS=$(lockvar "$REPO" AGENT_COMMANDS | wc -w | tr -d ' ')
REFS=$(lockvar "$REPO" AGENT_SKILLS_REFERENCES)
PIN_PT=$(lockvar "$REPO" PONYTAIL_SKILL_SHA256)
PIN_PTL=$(lockvar "$REPO" PONYTAIL_LICENSE_SHA256)
count() { ls "$1" 2>/dev/null | wc -l | tr -d ' '; }

echo "== flags"
mkdir -p "$W/cwd0"; cd "$W/cwd0" || exit 2
if command -v timeout >/dev/null 2>&1; then
  timeout 10 bash "$REPO/bootstrap.sh" --scope >/dev/null 2>&1; rc=$?
  if [ "$rc" -eq 2 ]; then ok "--scope without a value exits 2 (no hang)"; else bad "--scope without a value: rc=$rc"; fi
else
  echo "SKIP: 'timeout' is not installed, so the no-hang check for '--scope' was not run"
fi
capture bash "$REPO/bootstrap.sh" --bogus
expect_rc "an unknown flag exits 2" 2
capture bash "$REPO/bootstrap.sh" --profile x --dry-run
expect_out "a profile at user scope is refused" "needs --scope project"

echo "== dry run changes nothing"
capture bash "$REPO/bootstrap.sh" --dry-run
expect_rc "dry run exits 0" 0
expect_out "graphify's dependencies are date-pinned" "uv tool install graphifyy==[0-9.]* --exclude-newer 20"
expect_out "Anthropic's skills are fetched by default, contents only for the listed folders" "fetch -q --depth 1 --filter=blob:none origin $(lockvar "$REPO" ANTHROPIC_SKILLS_SHA)"
expect_out "the production bar is planned by default" "append_block.py $HOME/.claude/CLAUDE.md $REPO/rules/production.md production"
expect_out "the shared reference files are planned" "cp .*/references/security-checklist.md $HOME/.claude/references/security-checklist.md"
check "dry run created no ~/.claude" test ! -e "$HOME/.claude"

echo "== user-scope install"
capture bash "$REPO/bootstrap.sh" --with-rules
expect_rc "install exits 0" 0
C="$HOME/.claude"
n=$(count "$C/skills")
if [ "$n" -eq $((NSKILLS + 1)) ]; then ok "skills: $NSKILLS from the lock plus graphify"; else bad "skills: $n, wanted $((NSKILLS + 1))"; fi
n=$(count "$C/commands")
if [ "$n" -eq "$NCMDS" ]; then ok "commands: $NCMDS"; else bad "commands: $n, wanted $NCMDS"; fi
n=$(count "$C/agents")
if [ "$n" -gt 0 ]; then ok "agents installed ($n)"; else bad "no agents installed"; fi
if [ "$(sha256_of "$C/skills/ponytail/SKILL.md")" = "$PIN_PT" ]; then ok "ponytail SKILL.md matches the pinned sha256"; else bad "ponytail SKILL.md differs from the pin"; fi
if [ "$(sha256_of "$C/skills/ponytail/LICENSE" 2>/dev/null)" = "$PIN_PTL" ]; then ok "ponytail LICENSE matches the pinned sha256"; else bad "ponytail LICENSE missing or differs from the pin"; fi
lic=""; for s in ponytail $(lockvar "$REPO" AGENT_SKILLS_LIST); do grep -q "MIT License" "$C/skills/$s/LICENSE" 2>/dev/null || lic="$lic $s"; done
if [ -z "$lic" ]; then ok "every Ponytail and Agent Skills skill folder has its upstream MIT LICENSE"; else bad "no LICENSE in:$lic"; fi
miss=""; for r in $REFS; do [ -f "$C/references/$r.md" ] || miss="$miss $r"; done
if [ -n "$REFS" ] && [ -z "$miss" ]; then ok "every reference file in AGENT_SKILLS_REFERENCES is installed in references/"; else bad "reference files missing:$miss"; fi
check "references/ has the upstream MIT LICENSE" grep -q "MIT License" "$C/references/LICENSE"
links=0 broken=""
while IFS= read -r hit; do
  links=$((links + 1)); f="${hit%%:*}"; [ -f "$(dirname "$f")/${hit#*:}" ] || broken="$broken $hit"
done < <(grep -roE '(\.\./)+references/[A-Za-z0-9._-]+\.md' "$C/skills" "$C/commands" "$C/agents")
if [ "$links" -gt 0 ] && [ -z "$broken" ]; then ok "all $links links to shared reference files resolve"; else bad "links: $links, broken:$broken"; fi
check "no 'agent-skills:' prefix is left in the commands" bash -c "! grep -rq 'agent-skills:' '$C/commands'"
check "the production-readiness skill is installed by default" test -f "$C/skills/production-readiness/SKILL.md"
check "frontend-design is installed by default" test -f "$C/skills/frontend-design/SKILL.md"
check "skill-scout is installed by default, with its script" test -f "$C/skills/skill-scout/scout.py"
check "reel-watch is installed by default, with its unpack script" test -f "$C/skills/reel-watch/unpack.py"
check "and carries Anthropic's Apache-2.0 licence as LICENSE" grep -q "Apache License" "$C/skills/frontend-design/LICENSE"
check "its upstream LICENSE.txt is kept too" test -f "$C/skills/frontend-design/LICENSE.txt"
check "and the production bar rule is in CLAUDE.md" grep -q "Everything built here is meant to reach production" "$C/CLAUDE.md"
if printf '%s\n' "$OUT" | grep -q '^WARN'; then
  bad "dangling-reference warnings were printed"; printf '%s\n' "$OUT" | grep '^WARN' | sed 's/^/    /'
else ok "no dangling-reference warnings"; fi

echo "== re-running is idempotent"
echo "my own notes" > "$C/references/my-notes.md"
capture bash "$REPO/bootstrap.sh" --with-rules
expect_rc "second run exits 0" 0
check "a file of the user's own in references/ is kept" grep -qx "my own notes" "$C/references/my-notes.md"
if [ "$(grep -c 'vibe-setup:begin -->' "$C/CLAUDE.md")" -eq 1 ]; then ok "rules block appears once"; else bad "rules block count"; fi
if [ "$(grep -c 'vibe-setup:begin:production -->' "$C/CLAUDE.md")" -eq 1 ]; then ok "production bar block appears once"; else bad "production bar block count"; fi
e="$(grep -n 'vibe-setup:end' "$C/CLAUDE.md" | cut -d: -f1)"; g="$(grep -n '^# graphify$' "$C/CLAUDE.md" | cut -d: -f1)"
last="$(printf '%s\n' "$e" | tail -1)"
if [ "$(printf '%s\n' "$e" | grep -c .)" -eq 2 ] && [ -n "$g" ] && [ "$last" -lt "$g" ]; then
  ok "the rules and production blocks have one end marker each and sit above graphify's section"
else bad "block end markers or position"; fi
if [ "$(grep -cE '^#{1,2} graphify' "$C/CLAUDE.md")" -eq 1 ]; then ok "graphify section appears once"; else bad "graphify section count"; fi

echo "== a changed Ponytail file is refused"
copy_repo "$W/tamper"
sed -i.bak 's/^PONYTAIL_SKILL_SHA256=.*/PONYTAIL_SKILL_SHA256="0000000000000000000000000000000000000000000000000000000000000000"/' "$W/tamper/sources.lock"
H2="$W/home2"; mkdir -p "$H2"
capture env HOME="$H2" bash "$W/tamper/bootstrap.sh"
expect_rc "exits 1" 1
expect_out "prints STOP with the reason" "STOP: ponytail SKILL.md differs"
check "ponytail was not installed" test ! -e "$H2/.claude/skills/ponytail"
check "agent skills were not installed" test ! -e "$H2/.claude/skills/interview-me"

echo "== a changed Ponytail LICENSE is refused"
copy_repo "$W/tamper-lic"
sed -i.bak 's/^PONYTAIL_LICENSE_SHA256=.*/PONYTAIL_LICENSE_SHA256="0000000000000000000000000000000000000000000000000000000000000000"/' "$W/tamper-lic/sources.lock"
H4="$W/home4"; mkdir -p "$H4"
capture env HOME="$H4" bash "$W/tamper-lic/bootstrap.sh"
expect_rc "exits 1" 1
expect_out "prints STOP with the reason" "STOP: ponytail LICENSE differs"
check "nothing was installed" test ! -e "$H4/.claude/skills"

echo "== an unreachable Agent Skills commit is refused"
copy_repo "$W/badsha"
sed -i.bak 's/^AGENT_SKILLS_SHA=.*/AGENT_SKILLS_SHA="0123456789abcdef0123456789abcdef01234567"/' "$W/badsha/sources.lock"
H3="$W/home3"; mkdir -p "$H3"
capture env HOME="$H3" bash "$W/badsha/bootstrap.sh"
if [ "$RC" -ne 0 ]; then ok "exits non-zero (rc=$RC)"; else bad "an unreachable pinned commit did not fail"; fi
check "agent skills were not installed" test ! -e "$H3/.claude/skills/interview-me"

echo "== an unreachable anthropics/skills commit is refused"
copy_repo "$W/badant"
sed -i.bak 's/^ANTHROPIC_SKILLS_SHA=.*/ANTHROPIC_SKILLS_SHA="0123456789abcdef0123456789abcdef01234567"/' "$W/badant/sources.lock"
HA="$W/home-ant"; mkdir -p "$HA"
capture env HOME="$HA" bash "$W/badant/bootstrap.sh"
expect_rc "exits 1" 1
expect_out "prints STOP with the reason" "STOP: could not fetch anthropics/skills"
check "nothing was installed in that HOME" test ! -e "$HA/.claude/skills"

echo "== a reference file missing at the pin is refused"
copy_repo "$W/badref"
sed -i.bak 's/^AGENT_SKILLS_REFERENCES="/AGENT_SKILLS_REFERENCES="no-such-reference /' "$W/badref/sources.lock"
H5="$W/home5"; mkdir -p "$H5"
capture env HOME="$H5" bash "$W/badref/bootstrap.sh"
expect_rc "exits 1" 1
expect_out "prints STOP with the reason" "STOP: upstream reference file missing at the pinned commit: references/no-such-reference.md"
check "nothing was installed" test ! -e "$H5/.claude"

echo "== a reference file dropped from the lock is reported"
copy_repo "$W/dropref"
sed -i.bak 's/ testing-patterns"/"/' "$W/dropref/sources.lock"
mkdir -p "$W/dropref-proj"; cd "$W/dropref-proj" || exit 2
capture bash "$W/dropref/bootstrap.sh" --scope project
expect_rc "the install still exits 0" 0
expect_out "a WARN names the file with the dangling link" "WARN: skills/test-driven-development/SKILL.md links to ../../references/testing-patterns.md, which is not installed"

echo "== fail-open hook rewrite"
cat > "$W/settings.json" <<'EOF'
{"model":"x","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"/usr/local/bin/graphify hook-guard search"},{"type":"command","command":"echo keep-me"}]}]},"permissions":{"deny":["Read(.env)"]}}
EOF
capture python3 -I "$REPO/scripts/failopen_hooks.py" "$W/settings.json"
expect_out "reports one rewritten hook" "1 hook(s) made fail-open"
check "result is valid JSON; other hooks and keys are kept" python3 -I -c "
import json, sys
d = json.load(open(sys.argv[1]))
cmds = [h['command'] for e in d['hooks']['PreToolUse'] for h in e['hooks']]
assert cmds[0].startswith('command -v graphify') and cmds[1] == 'echo keep-me', cmds
assert d['model'] == 'x' and d['permissions']['deny'] == ['Read(.env)']
" "$W/settings.json"
capture python3 -I "$REPO/scripts/failopen_hooks.py" "$W/settings.json"
expect_out "a second run changes nothing" "0 hook(s) made fail-open"
cmd="$(python3 -I -c "import json,sys;print(json.load(open(sys.argv[1]))['hooks']['PreToolUse'][0]['hooks'][0]['command'])" "$W/settings.json" | sed 's/graphify/nonexistent-tool-xyz/g')"
bash -c "$cmd" >/dev/null 2>&1; rc=$?
if [ "$rc" -eq 0 ]; then ok "the hook exits 0 when the binary is missing"; else bad "the hook failed with rc=$rc when the binary is missing"; fi

echo "== project scope"
mkdir -p "$W/proj"; cd "$W/proj" || exit 2
capture bash "$REPO/bootstrap.sh" --scope project
expect_rc "project install exits 0" 0
P="$W/proj/.claude"
if [ "$(grep -c 'command -v graphify' "$P/settings.json")" -eq 2 ]; then ok "graphify hooks are fail-open"; else bad "graphify hooks are not fail-open"; fi
SNAP="$P/.vibe-setup/pristine"
n=$(count "$SNAP/skills");   if [ "$n" -eq "$NSKILLS" ]; then ok "snapshot skills: $NSKILLS"; else bad "snapshot skills: $n, wanted $NSKILLS"; fi
n=$(count "$SNAP/commands"); if [ "$n" -eq "$NCMDS" ]; then ok "snapshot commands: $NCMDS"; else bad "snapshot commands: $n, wanted $NCMDS"; fi
n=$(count "$SNAP/agents");   m=$(count "$P/agents"); if [ "$n" -eq "$m" ] && [ "$n" -gt 0 ]; then ok "snapshot agents: $n"; else bad "snapshot agents: $n vs $m"; fi
check "the snapshot excludes graphify's generated skill" test ! -e "$SNAP/skills/graphify"
check "the install records the vibe-setup commit it came from" grep -qx "VIBE_SETUP_COMMIT=\"$(git -C "$REPO" rev-parse HEAD)\"" "$P/.vibe-setup/version"
check "a user-scope install writes no version file" test ! -e "$HOME/.claude/.vibe-setup/version"

echo "== session-start.sh reports the toolkit version"
RM="$W/vs-remote.git"; git init -q --bare "$RM"
git -C "$W" init -q vs-work && git -C "$W/vs-work" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m one
git -C "$W/vs-work" push -q "$RM" HEAD:refs/heads/main
one="$(git -C "$W/vs-work" rev-parse HEAD)"
cp "$P/.vibe-setup/version" "$W/version.orig"
printf 'VIBE_SETUP_COMMIT="%s"\n' "$one" > "$P/.vibe-setup/version"
cd "$W/proj" || exit 2
before="$(cd "$P" && find . -type f -exec cat {} + | cksum)"
capture env VIBE_SETUP_REMOTE="$RM" bash "$REPO/session-start.sh"
expect_rc "session-start exits 0" 0
check "session-start changes nothing under .claude/" test "$before" = "$(cd "$P" && find . -type f -exec cat {} + | cksum)"
expect_out "an install from main's head is up to date" "up to date: installed from main at ${one:0:8}"
git -C "$W/vs-work" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m two
git -C "$W/vs-work" push -q "$RM" HEAD:refs/heads/main
capture env VIBE_SETUP_REMOTE="$RM" bash "$REPO/session-start.sh"
expect_rc "still exits 0 when main has moved" 0
expect_out "it warns that main has moved and names the refresh" "WARN: the toolkit here was installed from ${one:0:8}; vibe-setup main is now .*toolkit refresh"
capture env VIBE_SETUP_REMOTE="$W/no-such-remote" bash "$REPO/session-start.sh"
expect_out "an unreachable remote is reported, not fatal" "could not reach .* to compare with main"
expect_rc "and exits 0" 0
printf 'VIBE_SETUP_COMMIT="unknown"\n' > "$P/.vibe-setup/version"
capture env VIBE_SETUP_REMOTE="$RM" bash "$REPO/session-start.sh"
expect_out "an install from a copy without git history says so" "installed from a copy of vibe-setup without git history"
rm "$P/.vibe-setup/version"
capture env VIBE_SETUP_REMOTE="$RM" bash "$REPO/session-start.sh"
expect_out "an install from before the stamp says so and points to the refresh" "unknown: this toolkit was installed before .*toolkit refresh"
cp "$W/version.orig" "$P/.vibe-setup/version"

echo "== project-init.sh"
mkdir -p "$W/nogit"; cd "$W/nogit" || exit 2
capture bash "$REPO/project-init.sh"
expect_rc "outside a git repo it exits 1" 1
expect_out "and says why" "not inside a git repository"
mkdir -p "$W/repo1"; cd "$W/repo1" || exit 2
git init -q
printf 'def a():\n    return b()\n\n\ndef b():\n    return 1\n' > m.py
printf 'node_modules/' > .gitignore    # no trailing newline, on purpose
capture bash "$REPO/project-init.sh"
expect_rc "project-init exits 0" 0
expect_out "the graph build runs with a stripped environment" '^+ env -i'
if [ "$(grep -c 'command -v graphify' .claude/settings.json)" -eq 2 ]; then ok "hooks are fail-open"; else bad "hooks are not fail-open"; fi
check "git hooks are installed" test -x .git/hooks/post-commit
if [ "$(tail -n 2 .gitignore | tr '\n' ' ')" = "node_modules/ graphify-out/ " ]; then ok ".gitignore got graphify-out/ on its own line"; else bad ".gitignore: $(tail -n 2 .gitignore | tr '\n' '|')"; fi
check "GRAPH_REPORT.md exists" test -f graphify-out/GRAPH_REPORT.md
check "the report shows zero token cost (no LLM)" grep -q 'Token cost: 0 input' graphify-out/GRAPH_REPORT.md
check "no commit was created" bash -c '! git rev-parse --verify HEAD'

finish
