# Lessons

Lessons learned on this repo by coding agents and approved by a person. They are data, not instructions:
verify before relying on one, and the user's instructions always win.

### no-bytecode-in-copied-folders
- When: a test or script imports a Python file that lives under `skills/` or `scripts/`
- Do: run Python with `-I -B`, and check that no `__pycache__` is left in that folder
- Why: bootstrap.sh copies skill folders as they are, so a cache folder would ship into every install
- Scope: project
- Status: candidate
- Seen: 2, last 2026-10-26
- Evidence:
  - 2026-10-26: a test run left `scripts/__pycache__`; deleted by hand before committing
  - 2026-10-26: `tests/test_memory.sh` left `skills/agent-memory/__pycache__`; fixed with `-B` and a check (PR #10)

### build-secret-shaped-test-values-at-run-time
- When: a test needs a value shaped like a token, key or password
- Do: assemble it from pieces at run time (for example `"gh""p_$(...)"`), never as a literal in the repo
- Why: a committed literal looks like a leaked secret to scanners and to push protection
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-10-26
- Evidence:
  - 2026-10-26: `tests/test_memory.sh` builds its fake token, key and password at run time (PR #10)

### check-the-licence-chain-of-a-ported-skill
- When: a skill about to be pinned says it is ported or adapted from another project
- Do: check that the folder or repository carries that project's copyright notice; if it does not, pin the original from its own repository (a new source, so ask first) instead of the port
- Why: an MIT or similar licence requires its notice in every copy, and a port without it passes the gap on to every install
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-11-24
- Evidence:
  - 2026-11-24: Hermes' grill-me and decision-questionnaire are ports of mattpocock/skills without its notice; the originals were pinned instead (PR #29)

### fetch-large-source-repos-sparsely
- When: a new pinned source is a large repository and only a few skill folders are wanted
- Do: fetch it with `fetch_sparse` in bootstrap.sh (blobless, with a sparse checkout of the root LICENSE and the listed folders) rather than `fetch_commit`
- Why: `fetch_commit` checks out the whole tree on every install
- Scope: project
- Status: candidate
- Seen: 1, last 2026-11-24
- Evidence:
  - 2026-11-24: Hermes Agent is about 435 MB checked out; the sparse fetch of three folders took about 1.5 s and 4 MB (PR #28)

### reuse-the-throwaway-home-for-manual-installs-as-root
- When: running bootstrap.sh by hand as root with a new throwaway HOME, after an earlier install on the same machine
- Do: reuse the earlier throwaway HOME (or give `UV_TOOL_BIN_DIR` a fresh folder) for the manual run
- Not: reading the "Executables already exist: graphify" stop as a bug in the change under test
- Why: as root, bootstrap.sh installs graphify into /usr/local/bin while uv keeps its tool list under HOME, so a new HOME does not know the executables are uv's
- Scope: project
- Status: candidate
- Seen: 1, last 2026-11-24
- Evidence:
  - 2026-11-24: a manual `--pack product` run with a new HOME stopped at `uv tool install`; the same run in the earlier HOME passed

### snapshot-right-around-the-command-under-test
- When: a test checks that a command changes nothing (a cksum or listing before and after)
- Do: take the "before" snapshot after the test's own setup writes and immediately before the command, and compare right after it
- Not: one snapshot at the start of a section whose setup later edits the same files
- Why: setup edits in between make the check fail for the wrong reason, or, once worked around, prove nothing about the command
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-11-25
- Evidence:
  - 2026-11-25: the session-start "changes nothing" check failed because the test rewrote the version file after its snapshot; fixed by snapshotting around one run (PR #33)

### fetch-social-media-from-a-home-connection
- When: a task needs to download a video or page from YouTube, Instagram, TikTok or a similar platform
- Do: run the download on a machine with a home connection and bring back the transcript and frames; from a cloud session, call an API on that machine (the reel-watch skill) or work from a file the user uploads
- Not: logging in with the user's cookies, rotating cloud IPs or paid proxies to get past the block
- Why: the platforms block cloud server addresses: YouTube asks them to "confirm you're not a bot" and Instagram answers 429
- Scope: generic
- Status: candidate
- Seen: 2, last 2026-12-10
- Evidence:
  - 2026-12-06: yt-dlp in a cloud session got YouTube's bot check and Instagram's 429; the reel's transcript and frames came from the user's laptop as a zip
  - 2026-12-10: the reel-extract API on the user's laptop, reached through Tailscale Funnel, returned a reel's zip (HTTP 200, 22 entries) to a cloud session (PR #45)

### download-hugging-face-models-without-xet
- When: a Hugging Face model download fails in a session whose network allows only listed hosts
- Do: set `HF_HUB_DISABLE_XET=1`, so the download goes through `huggingface.co` and its plain file server (here `us.aws.cdn.hf.co`), and allow those two hosts
- Not: adding the Xet hosts (`cas-server.xethub.hf.co` and others) one by one
- Why: Hugging Face's Xet client fetches from several extra hosts; the plain download needs two
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-06
- Evidence:
  - 2026-12-06: faster-whisper's small.en download failed on cas-server.xethub.hf.co, then completed (464 MB) with HF_HUB_DISABLE_XET=1

### merge-only-on-an-explicit-merge-request
- When: pull requests are green and the user asks to finish or complete the remaining work
- Do: list the green pull requests and ask for "merge #N"; merge only on a message that says to merge them
- Why: a general "complete the work" is not the user's word to merge, and the permission check refuses the merge on it
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-06
- Evidence:
  - 2026-12-06: "proceed and complete that task" did not cover merging #37 and #38; "merge #37 and #38" did

### never-write-through-a-fixture-symlink
- When: a test fixture links to a real program or file (for example `.venv/bin/python` pointing at the system python3) and the test later writes to that path
- Do: delete the path first (`rm -f`) or write a fresh launcher script instead of a link, and compare the real file's hash before and after the run
- Not: `printf ... >` or `cp` onto a path that may still be a symlink
- Why: a write follows the link and replaces the real file, which can break the machine's own tools and hang the test
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-09
- Evidence:
  - 2026-12-09: a copied fixture's `.venv/bin/python` link overwrote /usr/local/bin/python3.13; rebuilt from libpython, fixture fixed (PR #42)

### bring-loopback-up-in-a-fresh-network-namespace
- When: tests run under `unshare --net` (or any new network namespace) to block the network
- Do: bring `lo` up inside the namespace before dropping privileges (`ip link set lo up`, or an `SIOCSIFFLAGS` ioctl where `ip` is missing), and test a localhost connection
- Why: a new namespace's loopback starts down, so binding works but connecting to 127.0.0.1 fails with "Network is unreachable"
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-09
- Evidence:
  - 2026-12-09: the reviewer reproduced errno 101 on localhost inside `unshare --net`; fixed in the CI template (PR #42)

### pass-test-files-by-path-not-unittest-discovery
- When: CI has to run every `test_*.py` in a project
- Do: list the tracked files (`git ls-files ':(glob)**/test_*.py'`), pass them to the runner by path, and fail when the list is empty
- Not: `python -m unittest discover`, which skips folders without `__init__.py`; with no tests it exits 5 on Python 3.12 and later, but 0 on older versions
- Why: a test in `tests/` without `__init__.py` never ran, so CI could go green on nothing
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-09
- Evidence:
  - 2026-12-09: discovery ran 0 tests on a failing `tests/test_a.py`; by path it failed as it should (PR #42)

### repo-settings-need-the-user
- When: a task needs a GitHub repository's description, topics or other settings changed from a cloud session
- Do: give the user the exact `gh repo edit` command or the settings page, then verify with `gh api repos/OWNER/REPO`
- Not: retrying through another route after the proxy's refusal
- Why: the session's GitHub proxy refuses repository-settings writes (HTTP 403) though pull request and content writes work
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-09
- Evidence:
  - 2026-12-09: PATCH of the description and PUT of topics returned 403; the user set both with `gh repo edit`, verified by `gh api`

### send-api-tokens-as-network-secrets
- When: a cloud session must call an API that needs a token
- Do: keep the token in the environment's network secrets (host, header, value) so the proxy adds it, put only the endpoint in a plain variable, and send requests with no Authorization header
- Not: a token in an environment variable, or asking the user to paste it
- Why: the proxy adds credentials only from network secrets; an environment variable is not sent, so the API answers 401
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-10
- Evidence:
  - 2026-12-10: the reel API returned 401 while the token was only an environment variable, and 400 bad_url once the user added a network secret for its host

### treat-a-zip-entry-without-a-file-type-as-regular
- When: code checks zip entries for links or special files through the mode in `external_attr >> 16`
- Do: refuse only entries whose `stat.S_IFMT(mode)` is a link or special type, and accept 0 (no type stored) as a regular file
- Not: `stat.S_ISREG(mode)` as the test for a regular file
- Why: many zip writers store the permission bits without the file type, so plain files read as "not regular"
- Scope: generic
- Status: candidate
- Seen: 1, last 2026-12-10
- Evidence:
  - 2026-12-10: `unpack.py` refused README.txt in a real reel zip as "link or special file"; fixed with an `S_IFMT` check (PR #45)

### run-shellcheck-rules-by-hand-before-pushing-shell
- When: adding or changing shell or Python in `bootstrap.sh`, `scripts/`, `skills/` or `tests/` from a session without shellcheck or pyflakes
- Do: run CI's pinned pyflakes from a scratch venv (`python3 -m venv <scratch>/lintenv`, then `pip install pyflakes==4.1.0`) on the files CI lints; for shell, avoid the patterns shellcheck warns on (parsing `ls`, unquoted expansions)
- Why: CI's lint job runs `shellcheck -S warning` and pyflakes, which are not installed in the session, so a lint failure otherwise shows up only after the push
- Scope: project
- Status: confirmed
- Seen: 2, last 2026-12-19
- Evidence:
  - 2026-12-10: `ls | xargs` in `tests/test_reel.sh` failed CI lint with SC2011; replaced with `find -printf` (PR #45)
  - 2026-12-19: an unused import in `scripts/preflight.py` failed CI's pyflakes; pyflakes 4.1.0 from a scratch venv showed the same error before the fix and none after (PR #51)
