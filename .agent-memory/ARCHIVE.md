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
