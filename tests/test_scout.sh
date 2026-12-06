#!/usr/bin/env bash
# skill-scout's search script (skills/skill-scout/scout.py): ranking, notes, untrusted text, failures, and that it
# installs nothing. Offline: a saved API response or an unreachable local address, never skills.sh. Run via tests/run.sh.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

SKILL="$REPO/skills/skill-scout"
SCOUT="$SKILL/scout.py"
sc() { capture env -u SKILL_SCOUT_API HOME="$W/home" python3 -I "$SCOUT" "$@"; }
mkdir -p "$W/home" "$W/proj"; cd "$W/proj" || exit 2

python3 -I - "$W/sample.json" <<'PY'
import json, sys
esc = chr(27)
json.dump({"skills": [
  {"id": "mid/repo/app-ui-design", "name": "app-ui-design", "installs": 650, "source": "mid/repo"},
  {"id": "anthropics/skills/frontend-design", "name": "frontend-design", "installs": 955400, "source": "anthropics/skills"},
  {"id": "someone/tiny/ui-magic", "name": "ui-magic" + esc + "[31mRED", "installs": 42, "source": "someone/tiny"},
  {"id": "vercel-labs/agent-skills/web-design", "name": "web-design", "installs": 120000, "source": "vercel-labs/agent-skills"},
  "not an object"]}, open(sys.argv[1], "w"))
PY

echo "== results are ranked and labelled"
sc --json "$W/sample.json" --lock "$REPO/sources.lock" frontend design
expect_rc "exits 0" 0
first="$(printf '%s\n' "$OUT" | grep -m1 -E '^ +[0-9,]+  ')"
case "$first" in *"anthropics/skills : frontend-design"*) ok "the most installed skill comes first" ;; *) bad "order: $first" ;; esac
expect_out "an official owner is marked" "frontend-design  \[official owner"
expect_out "a source vibe-setup already pins is marked" "source pinned in sources.lock"
expect_out "below the install bar is marked" "app-ui-design  \[below 1000 installs\]"
expect_out "under 100 installs is flagged" "under 100 installs: treat with suspicion"
expect_out "each result links to skills.sh" "https://skills.sh/anthropics/skills/frontend-design"
expect_out "and the output says nothing was installed" "nothing installed"
if printf '%s' "$OUT" | grep -q "$(printf '\033')"; then bad "an escape sequence from the directory is printed"; else ok "escape sequences from the directory are stripped"; fi
sc --json "$W/sample.json" --limit 1 x
expect_out "--limit caps the list" "1 of 4 shown"
sc --json "$W/sample.json" --owner Vercel-Labs x
expect_out "--owner keeps only that owner" "1 of 1 shown"
mkdir -p "$W/home/.claude/skills/web-design"
sc --json "$W/sample.json" x
expect_out "a skill of the same name installed here is marked" "web-design  \[official owner; a skill of this name is installed here\]"

echo "== failures are reported, not hidden"
sc --json "$W/sample.json" --owner 'not an owner!' x
expect_rc "a bad --owner is a usage error" 2
printf '{"items": []}' > "$W/odd.json"
sc --json "$W/odd.json" x
expect_rc "a response without a skills list exits 2" 2
printf '{"skills": []}' > "$W/none.json"
sc --json "$W/none.json" nothing here
expect_rc "no matches exits 0" 0
expect_out "and says so" 'no skills found for "nothing here"'
capture env SKILL_SCOUT_API=http://127.0.0.1:9 HOME="$W/home" python3 -I "$SCOUT" x
expect_rc "an unreachable directory exits 2" 2
expect_out "and says the host must be allowed" "The host must be allowed (skills.sh)"

echo "== it installs nothing"
check "the script starts no process" bash -c "! grep -qE 'subprocess|os\\.system|os\\.exec|popen' '$SCOUT'"
check "the script writes no file" bash -c "! grep -qE \"open\\([^)]*['\\\"][wa]['\\\"]\" '$SCOUT'"
check "the skill forbids installing" grep -q "Never install" "$SKILL/SKILL.md"
check "no test run left a skill behind" test ! -e "$W/proj/.claude"
check "no bytecode was written into the skill folder" test ! -e "$SKILL/__pycache__"

finish
