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
check "with an empty environment" grep -q 'env -i PATH=' "$T"
check "every tracked test_*.py is passed by path" grep -qF "git ls-files -z -- ':(glob)**/test_*.py'" "$T"
check "uv itself is pinned" grep -qE '^ +version: "[0-9]+\.[0-9]+\.[0-9]+"$' "$T"
check "the steps run under bash" grep -qE '^ +shell: bash$' "$T"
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
  PY3="$(command -v python3)"
  fixture() {  # fixture DIR [nopytest]: a project whose .venv/bin/python is a launcher script for this python3
    # A fresh file, never a symlink: writing through a link to the real python3 would overwrite it.
    mkdir -p "$1/.venv/bin"; rm -f "$1/.venv/bin/python"
    opt=""; [ "${2:-}" != nopytest ] || opt="-S "  # -S hides site-packages, so pytest cannot be imported
    printf '#!/bin/sh\nexec %s %s"$@"\n' "$PY3" "$opt" > "$1/.venv/bin/python"; chmod +x "$1/.venv/bin/python"
  }
  track() { (cd "$1" && git init -q && git add -A -- ':!.venv'); }
  step() { capture env CANARY_SECRET=leak GITHUB_TOKEN=leak bash -eo pipefail "$W/step.sh"; }
  good() {  # good DIR [nopytest]: two passing test files, one in a folder without __init__.py
    fixture "$1" "${2:-}"; mkdir -p "$1/tests"
    cat > "$1/test_isolation.py" <<'PY'
import os, shutil, socket, threading, unittest
class Isolation(unittest.TestCase):
    def test_no_network(self):
        with self.assertRaises(OSError):
            socket.create_connection(("1.1.1.1", 443), timeout=3)
    def test_no_secret(self):
        self.assertNotIn("CANARY_SECRET", os.environ)
        self.assertNotIn("GITHUB_TOKEN", os.environ)
    def test_localhost(self):
        srv = socket.socket(); srv.bind(("127.0.0.1", 0)); srv.listen()
        threading.Thread(target=lambda: srv.accept()[0].sendall(b"ok"), daemon=True).start()
        with socket.create_connection(srv.getsockname(), timeout=3) as c:
            self.assertEqual(c.recv(2), b"ok")
    def test_venv_on_path(self):
        self.assertTrue(shutil.which("python").startswith(os.getcwd() + "/.venv/bin/"))
PY
    printf 'import unittest\nclass Nested(unittest.TestCase):\n    def test_runs(self):\n        pass\n' > "$1/tests/test_nested.py"
    track "$1"
  }
  good "$W/good"; cd "$W/good" || exit 2; step
  expect_rc "the step passes when the tests pass" 0
  expect_out "and ran every test, including tests/ without __init__.py (no network, no secrets, localhost up)" "Ran 5 tests\|5 passed"
  good "$W/good-ut" nopytest; cd "$W/good-ut" || exit 2; step
  expect_rc "without pytest, the unittest fallback passes too" 0
  expect_out "and says so" "pytest is not in uv.lock"
  expect_out "and ran every test" "Ran 5 tests"
  bad() {  # bad DIR [nopytest]: one failing test in a folder without __init__.py
    fixture "$1" "${2:-}"; mkdir -p "$1/tests"
    printf 'import unittest\nclass T(unittest.TestCase):\n    def test_fails(self):\n        self.fail("boom")\n' > "$1/tests/test_fail.py"
    track "$1"
  }
  bad "$W/bad"; cd "$W/bad" || exit 2; step
  check "a failing test in tests/ without __init__.py fails the step" test "$RC" -ne 0
  bad "$W/bad-ut" nopytest; cd "$W/bad-ut" || exit 2; step
  check "and fails it under the unittest fallback too" test "$RC" -ne 0
  fixture "$W/empty"; track "$W/empty"; cd "$W/empty" || exit 2; step
  check "no test files fails the step" test "$RC" -ne 0
  expect_out "with an error naming why" "no test_\*.py file is tracked"
else
  bad "this machine cannot run 'sudo -n unshare --net' (the step needs passwordless sudo, as GitHub's runners have)"
fi

finish
