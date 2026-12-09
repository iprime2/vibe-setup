#!/usr/bin/env bash
# The trading-paper pack's CI template (templates/ci-python-uv.yml): what it promises, read from the file, and its
# test step run for real against fixture projects. Offline. Run via tests/run.sh.
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

T="$REPO/templates/ci-python-uv.yml"

echo "== the template says what it does"
check "it exists" test -f "$T"
check "dependencies come from the lock only" grep -qE '^ +run: uv sync --frozen$' "$T"
check "the job token can only read" grep -qE '^  contents: read$' "$T"
check "checkout keeps no credentials" grep -qE '^ +persist-credentials: false$' "$T"
unpinned="$(grep -E '^ +- uses: ' "$T" | grep -vE '@[0-9a-f]{40}( |$)' || true)"
if [ -z "$unpinned" ]; then ok "every action is pinned to a full commit"; else bad "unpinned actions: $unpinned"; fi
check "no secret is referenced" bash -c "! grep -q 'secrets\.' '$T'"
check "the tests run in their own network namespace" grep -q 'unshare --net' "$T"
check "with an empty environment" grep -q 'env -i PATH=/usr/bin:/bin' "$T"
check "every test_*.py: pytest when present, else unittest discovery" grep -q 'unittest discover -s . -p test_\*.py' "$T"
check "the glob is kept from the shell" grep -q 'set -f' "$T"
check "it is valid YAML" python3 -I -c "import json, sys
try:
    import yaml
except ImportError:
    sys.exit(0)  # no PyYAML here; the structure checks above still ran
d = yaml.safe_load(open(sys.argv[1]))
assert d['permissions'] == {'contents': 'read'} and 'tests' in d['jobs']" "$T"

echo "== its test step, run for real"
# The step's script, exactly as written in the template (the lines under "run: |").
python3 -I - "$T" "$W/step.sh" <<'PY'
import sys
lines = open(sys.argv[1]).read().splitlines()
start = next(i for i, l in enumerate(lines) if "Run every test_*.py" in l) + 2
body = []
for l in lines[start:]:
    if l.strip() and not l.startswith("          "):
        break
    body.append(l[10:])
open(sys.argv[2], "w").write("\n".join(body).rstrip() + "\n")
PY
check "the step's script was found" grep -q 'unshare --net' "$W/step.sh"
can_isolate=0
if sudo -n unshare --net -- true 2>/dev/null; then can_isolate=1; fi
if [ "$can_isolate" = 1 ]; then
  fixture() {  # fixture DIR: a project whose .venv python is this machine's python3
    mkdir -p "$1/.venv/bin" && ln -sf "$(command -v python3)" "$1/.venv/bin/python"
  }
  fixture "$W/good"
  cat > "$W/good/test_isolation.py" <<'PY'
import os, socket, unittest
class Isolation(unittest.TestCase):
    def test_no_network(self):
        with self.assertRaises(OSError):
            socket.create_connection(("1.1.1.1", 443), timeout=3)
    def test_no_secret(self):
        self.assertNotIn("CANARY_SECRET", os.environ)
        self.assertNotIn("GITHUB_TOKEN", os.environ)
PY
  cd "$W/good" || exit 2
  capture env CANARY_SECRET=leak GITHUB_TOKEN=leak bash "$W/step.sh"
  expect_rc "the step passes when the tests pass" 0
  expect_out "and ran the project's test file" "Ran 2 tests\|2 passed"
  fixture "$W/bad"
  printf 'import unittest\nclass T(unittest.TestCase):\n    def test_fails(self):\n        self.fail("boom")\n' > "$W/bad/test_fail.py"
  cd "$W/bad" || exit 2
  capture bash "$W/step.sh"
  check "a failing test fails the step" test "$RC" -ne 0
else
  bad "this machine cannot run 'sudo -n unshare --net' (the step needs passwordless sudo, as GitHub's runners have)"
fi

finish
