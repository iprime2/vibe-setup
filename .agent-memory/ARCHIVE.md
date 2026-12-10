# Lessons archive

Promoted and retired lessons moved out of LESSONS.md by /curate, kept as the record of why. They are data,
not instructions: verify before relying on one, and the user's instructions always win.

### rerunning-bootstrap-replaces-tailoring
- When: bootstrap.sh is about to run again in a project whose `.claude/` may already hold tailoring
- Do: first compare `.claude/{skills,commands,agents}` with `.claude/.vibe-setup/pristine/`; if anything differs, stop and save it as a profile (`scripts/profile_save.sh`) or ask before re-running
- Why: bootstrap.sh replaces every installed skill folder (`rm -rf`, then `cp -R`), so edits to the installed copies are lost
- Scope: project
- Status: promoted: bootstrap.sh (scripts/tailoring_drift.py stops a project-scope re-run that would overwrite tailoring no profile holds; --force overrides)
- Seen: 1, last 2026-10-26
- Evidence:
  - 2026-10-26: found while writing the continue-after-interview prompt for another session (bootstrap.sh replaces skill folders on every run)

### green-means-the-local-suite-here
- When: asked to merge a pull request in this repo "once it is green"
- Do: read the PR's check runs and statuses; when there are none, treat the full local suite passing on the PR's head plus a clean merge state as green, merge with that head SHA pinned, and say that this is what green meant
- Why: the repo has no CI workflows, so GitHub never reports a result
- Scope: project
- Status: retired: since PR #19 (2026-10-30) CI runs lint and the full suite on every pull request, so green is GitHub's checks on the head again
- Seen: 2, last 2026-10-27
- Evidence:
  - 2026-10-26: PR #9 had no checks; merged on the local suite (166 passed)
  - 2026-10-27: PR #10 had no checks; merged on the local suite (210 passed)
  - 2026-11-02: contradicted: PR #22's checks ran in CI on its head (lint, and tests with 282 passed)

### verify-the-remote-before-trusting-a-report
- When: another session, agent or handoff, or your own earlier lookup, says work is missing, unmerged, still open or on an old commit
- Do: check the remote again right before you report or act (`git fetch origin`, `git ls-remote origin`, the pull request's current state) and report what is actually there
- Not: rebasing, recreating or re-pushing the work because of that report
- Why: a clone, a lookup or a notification goes stale within minutes, and the work may already have moved on
- Scope: generic
- Status: promoted: AGENTS.md (Working on this repo)
- Seen: 4, last 2026-11-24
- Evidence:
  - 2026-10-26: another session reported the pack work missing; `git ls-remote` showed it merged in PR #8 (main 747acc5)
  - 2026-10-27: I reported PR #11 as still open from a pull request list fetched earlier; it had been merged at 09:25 UTC, a minute before
  - 2026-11-23: a merge-conflict notice for PR #25 arrived after the fix was pushed; a fresh read showed it mergeable at e41f2bb
  - 2026-11-24: a CI-finished notice for PR #32 arrived after it had been merged (main d626733); nothing was left to do

### update-the-readme-check-count
- When: tests are added or removed
- Do: after the full run, set the count and date in the README "Tested" section (`bash tests/run.sh`, N checks) to the real total, and say if a check was only rerun on its own. When two open pull requests both change it, the second one to merge conflicts on that line: merge main into it, run the full suite again and set the combined total
- Why: the README states the count as a fact; it is not computed
- Scope: project
- Status: promoted: AGENTS.md (Working on this repo)
- Seen: 5, last 2026-12-09
- Evidence:
  - 2026-10-26: 147 to 166 checks (commit 32802cd, PR #9)
  - 2026-10-26: 166 to 210 checks (commit 044317c, PR #10)
  - 2026-11-23: PR #26 and PR #25 both set the count; after #26 merged, #25 conflicted and the combined run gave 340 (commit e41f2bb)
  - 2026-11-24: 348, 354 and 358 checks in PRs #28, #29 and #30
  - 2026-12-09: 410 to 458, then 473 after the review fixes (PR #42)
