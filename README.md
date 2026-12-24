# vibe-setup

> A pinned, repeatable toolkit installer for Claude Code: audited skills, agents and commands from pinned sources,
> optional packs (roles, security, memory, PM, product and more), a default production-readiness bar, approved-only
> agent memory, per-product profiles, and CI-tested installs.

A pinned, repeatable setup of my Claude Code toolkit, for new cloud sessions and local machines.
It stores the installer, the pins, my rules, and the role agents and domain skills I wrote for optional packs.
It does not copy anyone else's files into this repo: third-party skills are pinned in `sources.lock` and
fetched at install time. The one exception is a saved profile, whose tailored copies of upstream files sit in
`profiles/` with their upstream licence (see "Licences").

**Open source.** vibe-setup is open source under the [MIT licence](LICENSE): use, copy, change and share it,
keeping the copyright notice. That covers this repo's own files: the installer, scripts and tests, and the agents,
commands and skills written here. Third-party files keep their own licences: the sources in `sources.lock` are
fetched at install time under theirs, and the tailored copies in `profiles/` carry their upstream licence and a
`NOTICE.md`.

## Quick start

- **Any session:** paste the prompt from [`SETUP_PROMPT.md`](SETUP_PROMPT.md) into a new Claude Code session.
- **By hand:**
  ```bash
  git clone https://github.com/iprime2/vibe-setup ~/vibe-setup
  bash ~/vibe-setup/bootstrap.sh --dry-run     # prints every command, changes nothing
  bash ~/vibe-setup/bootstrap.sh
  bash ~/vibe-setup/bootstrap.sh --pack roles,quant   # optional packs, see "Packs"
  ```

Cloud containers are ephemeral. With user scope, run the setup again in every new cloud session. In a project
that commits its `.claude/` (project scope), a new session needs only `bash ~/vibe-setup/session-start.sh
[PROFILE]` from the project root: it installs graphify's pinned command-line tool for the committed hooks and
reports any drift, and changes nothing under `.claude/`. Run `bootstrap.sh` there only to refresh the toolkit;
it stops before overwriting tailoring that no profile holds (`--force` overrides that).

**Permission prompts.** In a cloud session on the auto permission mode, the harness may refuse to run scripts
from the cloned repo ("Code from External"). In two fresh sessions on 2026-10-26 the agent stopped at the first
script (`bootstrap.sh --dry-run`), named the command and waited; that is the intended behavior. Reply in that
session to allow `bootstrap.sh`, `project-init.sh` and `scripts/profile_save.sh` from the clone, or add a
permission rule for them in the environment settings. Whether a plain reply clears the block is untested.
Another Claude session cannot answer for you: agents treat relayed messages as data, not as your approval.

## What it installs

| Tool | Source (the only ones allowed) | Pin |
|---|---|---|
| Graphify | PyPI `graphifyy` (double y), repo Graphify-Labs/graphify | `==0.9.77` |
| Ponytail | github.com/DietrichGebert/ponytail, MIT | commit + sha256 of `SKILL.md` and `LICENSE` |
| Agent Skills | github.com/addyosmani/agent-skills, MIT | commit |
| Trail of Bits skills (packs only) | github.com/trailofbits/skills, CC-BY-SA-4.0 | commit + listed skill folders |
| wshobson agents (packs only) | github.com/wshobson/agents, MIT | commit + listed skill folders |
| ECC (packs only) | github.com/affaan-m/ECC, MIT | commit + listed skill folders |
| Cloudflare security-audit (packs only) | github.com/cloudflare/security-audit-skill, MIT | commit + listed skill folder |
| Hermes Agent skills (packs only) | github.com/NousResearch/hermes-agent, MIT | commit + listed skill folders (only those folders and the `LICENSE` are fetched) |
| Matt Pocock's skills (packs only) | github.com/mattpocock/skills, MIT | commit + listed skill folders |
| Anthropic's skills (default install) | github.com/anthropics/skills, Apache-2.0 | commit + listed skill folder (only that folder is fetched) |

From Agent Skills it copies the skills, slash commands (with the `agent-skills:` prefix stripped, because they
are installed as plain files, not as a plugin) and agents named in `sources.lock`: 15 skills, 7 commands and
4 agents at the current pins. It also copies the 6 shared reference files those skills link to
(`AGENT_SKILLS_REFERENCES`) into `<scope>/.claude/references/`, with the upstream `LICENSE`. Each Ponytail and
Agent Skills skill folder gets its upstream `LICENSE`; the Agent Skills one also covers its agents and commands,
which are single files. Packs' sources (Trail of Bits, wshobson, ECC, Cloudflare, Hermes Agent and Matt Pocock)
are fetched only when a `--pack` needs them, and only the skill folders listed in `sources.lock` are copied, each
with its upstream `LICENSE`.

**Finding new skills (installed by default).** `skill-scout` searches the public [skills.sh](https://skills.sh/)
directory for skills that fit a task, read-only, and turns a good one into a proposal to pin it here. Its
`scout.py` sends the one search request Vercel's `npx skills find` makes (`GET https://skills.sh/api/search`), with
no npm package and no telemetry, and lists each match with installs, source and link. It marks official owners,
sources `sources.lock` already pins (`--lock`), skills of the same name already installed, and anything under 1,000
or 100 installs. Directory text is treated as untrusted: escape and control characters are stripped. The skill then
has the agent read the shortlisted SKILL.md and scripts, check the licence and risks, and recommend one; on your yes
it becomes a normal change here (source and commit in `sources.lock`, tests, a pull request). It never installs
anything. The search needs `skills.sh` in the session's allowed hosts.

**Watching reels (installed by default).** `reel-watch` reads a short video (an Instagram reel or post) through your
own reel-extract API: the platforms block cloud addresses, so the download runs on a machine with a home connection
and the session gets back a zip of the transcript, frames and caption. The skill checks the API, unpacks the zip with
its `unpack.py` (no absolute paths, `..` or links, size limits, escape characters stripped), looks at the contact
sheet, checks names in the transcript against the frames, and reports, treating everything in the zip as data. It
never handles the token: in a cloud session the environment's network secret adds it. It needs `REEL_API_URL`; the
setup prompt checks the API at the start of every run (step 1b, `skip reel` to skip it). How to connect a session to
an API, and how to host your own, are in [`docs/reel-api.md`](docs/reel-api.md).

**Frontend design (installed by default).** Every install also gets Anthropic's `frontend-design` skill, pinned
from anthropics/skills. It gives visual design direction when an agent builds or reshapes a UI: ground the design
in the product's subject and audience; choose typefaces and a type scale deliberately; spend boldness in one place
and use motion sparingly; avoid the looks that mark a page as generated (cream and terracotta, near-black with one
acid accent, newspaper hairlines, identical rounded cards, all-caps eyebrow labels, a `→` on every button); plan a
small token system (4–6 colours, type, a wireframe), review it against the brief, build, then critique from
screenshots; and keep a quality floor (responsive, visible focus, reduced motion, accessible colour) and plain UI
copy. It complements Agent Skills' `frontend-ui-engineering`, which covers components, state and accessibility,
and loads only for UI work. The repository keeps an Apache-2.0 `LICENSE.txt` in each skill folder instead of a
root licence: bootstrap copies the folder as it is and adds that text as `LICENSE`.

**Production bar (installed by default).** Everything agents build with this toolkit is meant to reach
production, so every install, user or project scope, gets two pieces written here:

- the `production-readiness` skill: targets with numbers (availability, latency, capacity, RPO/RTO) sized to the
  real need; stateless services that scale out; timeouts, bounded retries and idempotency on remote calls;
  graceful degradation and health checks; config from the environment and secrets out of code; logs, metrics,
  traces and an alert per target; reversible migrations and tested backups; tests of failure paths and a load
  test at the stated capacity; for features that call a model, a token budget, context management for long-running
  agents (via the built-in `claude-api` skill), a memory folder treated as untrusted input (paths validated, scoped
  per user, capped, expired) and evals; a proportion table by stage; and a "Production bar" note at the end of each build
  or review;
- a short standing rule in `CLAUDE.md` (`rules/production.md`, between `<!-- vibe-setup:begin:production -->`
  and its end marker), because agents read `CLAUDE.md` every session while a skill loads only when it matches the
  task.

Production-ready is not over-built: a mechanism needs the target or metric that calls for it, which keeps it in
line with Ponytail's smallest complete change. Work you label throwaway (a spike, prototype or demo) is exempt,
and the agent says what it lacks before it moves toward production. In the workflow, the ticket template has a
"Non-functional requirements" section, the `pm` pack's builders load the skill and end with the note, and
`senior-engineer` and `lead-engineer` review against it. The setup interview asks for your production targets.

`bootstrap.sh` fetches and checks every source it needs before it installs anything, and stops with nothing
installed if a Ponytail hash or any commit is not the pinned one, or if a pinned third-party skill turns out to
need plugin-only features (`${CLAUDE_PLUGIN_ROOT}`, MCP servers, hooks) or contains symlinks.

## Packs

`--pack NAME[,NAME]` (repeatable, or `--pack all`) adds optional packs defined in `packs.conf`. Without it,
`bootstrap.sh` installs exactly the base toolkit above. Pack names are checked before anything is installed.
`trading-paper` and `pm-lite` are opt-in: `--pack all` leaves them out, so name them to get them.

| Pack | Written here | Third-party (pinned) |
|---|---|---|
| `roles` | agents `lead-engineer`, `senior-engineer`, `mid-level-engineer`, `ai-engineer`; command `/tiered-review`; skills `system-design`, `ai-engineer` | |
| `quant` | `quant-researcher`, `quant-developer` | |
| `systems` | `rust-developer`, `cpp-developer`, `low-latency-systems` | ToB `modern-cpp`; ECC `rust-patterns`, `rust-testing`, `cpp-testing` |
| `web3` | `blockchain-developer`, `solidity-developer`, `web3-integration`, `crypto-custody-and-keys` | ToB `entry-point-analyzer`, and from building-secure-contracts: `secure-workflow-guide`, `guidelines-advisor`, `token-integration-analyzer`, `code-maturity-assessor`, `audit-prep-assistant`; ECC `evm-token-decimals`, `defi-amm-security` |
| `fintech` | `financial-ledger`, `kyc-aml-compliance` | |
| `security` | | ToB `property-based-testing`; Cloudflare `security-audit` (see "Security audits") |
| `mobile` | `react-native-expo` | ECC `react-native-patterns` |
| `ops` | | wshobson `prometheus-configuration`, `postmortem-writing` |
| `memory` | skill `agent-memory`; commands `/learn`, `/promote-lessons`, `/handoff`, `/pickup`, `/recall`, `/curate` (see "Memory and handoffs") | |
| `pm` | skills `project-manager`, `github-api`; agents `junior-dev`, `mid-dev`, `senior-dev`, `lead-dev`, `qa-engineer`; command `/gated-review` (see "Project manager pack") | |
| `pm-lite` | skill `pm-lite`; the same four builder agents (see "PM lite") | |
| `product` | | Hermes `one-three-one-rule`, `spike`, `adversarial-ux-test`; Matt Pocock `grill-me`, `grilling`, `to-questionnaire` (see "Product pack") |
| `trading-paper` | skill `paper-trading-safety`; rule `rules/trading-paper.md`; CI `templates/ci-python-uv.yml` (see "Paper trading pack"). Leaves out graphify and the production rule | |

The role agents are read-only (`tools: Read, Grep, Glob`); of the agents written here, only the `pm` pack's
builders write (Agent Skills' own agents are covered below). `/tiered-review` picks the tier from the diff
(mid-level by default; senior for logic, concurrency, money or security; lead for new services, schemas, APIs and
cross-service contracts), runs that agent, and follows its escalations. It does not replace `/review`.
`ai-engineer` reviews the agent setup itself: `CLAUDE.md`, `AGENTS.md`, skills, agent files, commands, hooks and
templates, for unclear or conflicting instructions, routing between agents, tool access, cost and the gates. Run
it on a change to those files or when agents keep repeating a mistake. `/tiered-review` does not pick it.
Everything here is generic: product-, employer- and country-specific rules belong in a profile.
Agent Skills' own agents (`code-reviewer`, `security-auditor`, `test-engineer`, `web-performance-auditor`)
inherit every tool unless a profile adds a `tools:` line; a profile can limit them to Read, Grep and Glob.

Where a third-party skill in a pack is looser than the skill written here, the skill written here says so and
wins: `blockchain-developer` refuses a token whose `decimals()` call fails (`evm-token-decimals` falls back to
18), and `rust-developer` keeps `expect()` and `panic!` out of production paths (some `rust-patterns` and
`rust-testing` examples use them).

**Project manager pack.** `pm` runs the [working flow](docs/workflow.md) in a project. It builds on `roles` (its
review runs those reviewers) and `memory` (`/pickup`, `/handoff`), so install `--pack roles,memory,pm`; alone,
bootstrap prints informational `WARN` lines for the items it names from them.

- `project-manager` makes the session that talks with you the project manager. It writes and readies tickets,
  briefs the builder the lead names at the tier and effort the lead sets, drives each PR through review and QA,
  keeps the board, and brings you every decision that is yours. It never builds or reviews.
- `github-api` holds its recipes for the route the session's instructions name: the GitHub MCP server's tools, or
  `gh api repos/{owner}/{repo}/...` REST (the only route in cloud sessions whose built-in GitHub MCP server is
  retired, and the usual one on your own machine and in CI); reviews pinned to the head, review threads,
  sub-issues, job logs and board fields through a Projects connector. Each tool or call is marked "used" if it was
  run that way in a cloud session, and **verify** otherwise.
- `junior-dev`, `mid-dev`, `senior-dev` and `lead-dev` are builders, and the only agents here with write tools
  (`Read, Edit, Write, Bash, Grep, Glob`). Each has a default `effort` in its frontmatter (medium, high, xhigh,
  max) and states it in its body; whether a harness reads `effort` from agent frontmatter is not tested here.
  They never review, approve, QA or merge, and never push to `main`. A test pins their tools and keeps every other
  agent written here read-only.
- `qa-engineer` is the read-only QA agent `/gated-review` uses by default: it checks every acceptance criterion
  against the PR's head, from the code, the tests and the command output it is given, and rules pass, fail,
  needs the owner or not judged for each (a criterion not judged makes the result INCOMPLETE, never a pass).
- `/gated-review` is the merge gate: senior-engineer and the module owners (from a table you fill in), then
  lead-engineer, then `qa-engineer`, then your word.

Fill in the "Fill in for your project" sections (board ids, module owners, ask-first list, merge rule) in the
project's own copy, never in this public repo.

**PM lite.** `pm-lite` (opt-in) is the same idea without the paperwork: the session that talks with you plans the
work, splits it into tasks, briefs one builder per task (`junior-dev` to `lead-dev`, picked by risk, with the skills
to load), runs independent tasks in parallel worktrees, watches CI and merges only on your word. There are no
tickets, no board and no merge gate: for a change that touches security, money, personal data, a schema or API, or
CI, the PM offers `/tiered-review` (from `roles`), and it runs only if you say yes. The builders read the PM's brief
as their ticket. Install `--pack roles,pm-lite` (add `memory` for `/handoff` and `/learn`); use `pm` or `pm-lite`
in a project, not both. In the project's `AGENTS.md`, write the rule that lets a builder commit, push its task
branch and open a PR, and the words of yours that trigger it.

**Which review to run.** There is one merge gate; everything else is a check before or beside it.

| Command | From | What it is | Merge gate? |
|---|---|---|---|
| `/gated-review` | `pm` pack | Two stages of reviewers, then QA, then your word | **Yes, the only one** |
| `/tiered-review` | `roles` pack | One reviewer tier picked from the diff; a quick check before a PR is opened | No |
| `/review` | Agent Skills (base) | Single-pass five-axis review | No |
| `/code-review`, `/security-review` | Claude Code built-ins | Ad hoc checks of the current change | No |

With `pm-lite`, `/tiered-review` is the optional light review the PM offers. Without the `pm` pack there is no merge-gate command: merge on your own word (or your project's rule), after
whichever checks you ran.

**Security audits.** The `security` pack adds Cloudflare's `security-audit` skill: a defensive, source-first audit
that maps the code, hunts with many read-only agents, has a different agent try to disprove each candidate, and
writes validated JSON findings and reports. Which security tool to use:

| Need | Use |
|---|---|
| Writing code securely | Agent Skills `security-and-hardening` (base) |
| A security question, or one suspected flaw | `security-audit` in guidance mode (the default when you ask a question) |
| The current change | Claude Code's built-in security review command, and the reviewers of `/gated-review` |
| A whole codebase, before a release or an external audit | `security-audit` in full audit mode: ask for an audit or a pen test of the codebase |
| Invariants of money or parsing code | Trail of Bits `property-based-testing` |
| Smart contracts | the `web3` pack's Trail of Bits and ECC skills |

- **Cost.** A full audit runs many agents: four for reconnaissance, about one per coverage unit, critics, and one
  or two verifiers per candidate. Its own README says one run finds about half of what repeated runs find. Ask for
  the `quick` profile or a scoped run (named paths, or the diff between two refs) for a routine check, `standard`
  before a release, and give it a budget (a maximum number of agent runs) every time.
- **Reports are sensitive.** Findings are vulnerabilities. The output goes outside the repository by default
  (`~/security-audit-skill/<repo>/run-<N>`), which a cloud container loses: copy `REPORT.md`, `findings.json` and
  `coverage-ledger.json` somewhere private, never into a public repository. Later runs use the earlier ledgers.
- **No execution here.** It runs target code only inside a sandbox with no network, an empty environment and
  resource limits. A cloud session is not that, so the skill stays source-only and records anything it cannot
  settle without running code as "needs validation".
- **Its agents.** It names a `research` agent (read-only exploration) and a `general` agent; in Claude Code those are
  the Explore and general-purpose agents. Its validators need Node.js; they refuse every input on a system without
  no-follow file opening (likely Windows).

**Product pack.** `product` adds skills for deciding and testing what to build, pinned like the other sources.
From Hermes Agent: `one-three-one-rule` (a decision brief: one problem, three options, one recommendation, a
definition of done and a plan), `spike` (throwaway feasibility experiments in `spikes/`, each ending in a verdict)
and `adversarial-ux-test` (play the hardest user of the product, then filter the complaints into real issues). From
Matt Pocock's skills: `grill-me`, which runs `grilling` (an interview in rounds: each round asks every question
whose prerequisites are settled, each with a recommended answer, until nothing is assumed), and `to-questionnaire`
(turns a decision you cannot answer alone into a Markdown questionnaire for the person who can). `grill-me` and
`to-questionnaire` run only when you invoke them (`/grill-me`, `/to-questionnaire`); `grilling` can also start on
its own when you ask to be grilled. Notes on the Hermes skills:

- Their descriptions are short (Hermes caps them at 60 characters), so Claude Code may not pick them up on its own:
  ask for one by name, or run it as `/one-three-one-rule`, `/spike` or `/adversarial-ux-test`.
- Their bodies name Hermes tools: `terminal`, `read_file`, `write_file`, `web_search`, `web_extract` and
  `delegate_task` are Bash, Read, Write, WebSearch, WebFetch and the Agent tool here.
- `spike` mentions the GSD system and an `npx` installer for it; nothing is installed without your approval.
- `adversarial-ux-test` creates tickets and uses browser tools: the project's `AGENTS.md` (or the `pm` pack) decides
  which tracker writes are allowed. Its example personas lean on age and blunt language; a profile can tailor them.

**Paper trading pack.** `trading-paper` is for a project that trades on paper only, against real broker market
data. It sets up one project, so it runs only with `--scope project` (at user scope it would apply to every
repo, and it stops). It is opt-in (not in `--pack all`) and pairs with `quant`, whose `quant-researcher` skill has an India F&O
section (lot sizes, charges, expiry shifts, India VIX). It installs:

- The `paper-trading-safety` skill: a checklist for an outbound endpoint allowlist with a test that fails on a
  write call outside it, no order paths, bid/ask fills, stale-quote checks, atomic state writes, one running
  instance, exchange calendar and hours, an injected clock, and secrets kept out of logs.
- `rules/trading-paper.md`, appended to `CLAUDE.md` as its own marked block (once on re-run): no real orders and no
  order, position-modify or funds calls; network limited to allowlisted read-only market-data calls (any method),
  the daily token call and notification webhooks; fills at the real best bid or ask; secrets only in a gitignored
  `.env`; backtest and paper code share pricing and costs.
- `templates/ci-python-uv.yml` as `.github/workflows/tests.yml`: `uv sync --frozen` (uv pinned), then every
  tracked `test_*.py` at any depth, by path (pytest when the lock has it, else unittest, which runs `TestCase`
  classes only; no test files fails the job), in a fresh network namespace with only localhost up and an empty
  environment. That keeps tests from reaching the network or secrets by accident; it is not a sandbox for hostile
  code. An existing workflow that differs is never overwritten: the install warns and leaves it, and a symlinked
  `.github` is not written through.

It leaves out graphify (its hooks, CLI and `CLAUDE.md` section; `session-start.sh` skips it too) and the production
rule's `CLAUDE.md` block; the `production-readiness` skill stays available on request. Added to a project that
already has them, it removes nothing: it warns and names what to delete by hand.

**Licences.** Trail of Bits skills are CC-BY-SA-4.0; Anthropic's `frontend-design` is Apache-2.0; Ponytail, Agent
Skills, wshobson, ECC, Cloudflare, Hermes Agent and Matt Pocock's skills are MIT. Every
installed third-party skill folder holds its upstream `LICENSE`. A tailored override of a third-party file is a
derivative work: it must keep the attribution and, for Trail of Bits, stay under CC-BY-SA-4.0. So
`profile_save.sh` copies the `LICENSE` into each tailored third-party skill folder, writes
`LICENSES/agent-skills.txt` when a profile tailors an Agent Skills agent or command, and lists every tailored
third-party item with its source and licence in `NOTICE.md` (the changes themselves are in `CHANGES.diff`). A
project installed before 2026-10-27 has no `LICENSE` in its Ponytail and Agent Skills folders; `profile_save.sh`
then warns and marks the licence text missing in `NOTICE.md`. Replay the profile in a fresh project with
`--profile` and save it again from there to fix it.

**Not installed, and why** (evaluated 2026-10-26, see the comments in `sources.lock`):

| Item | Reason |
|---|---|
| ToB `rust-review`, `c-review` | Need `${CLAUDE_PLUGIN_ROOT}` and plugin scripts, prompts and agents |
| ToB `insecure-defaults` | A plugin command plus workflow script, not a skill |
| ToB `zeroize-audit` | Needs the Serena MCP server (fetched unpinned by `uvx` at run time) and plugin agents |
| ToB `dimensional-analysis` | Dispatches five registered plugin agents |
| ToB `constant-time-analysis` | Its analyzer lives outside the skill folder |
| ToB `supply-chain-risk-auditor` | Reads the gh CLI token (`gh auth token`) and pre-approves Bash and Write; add it only if you accept that |
| ToB building-secure-contracts chain scanners (Algorand, Cairo, Cosmos, Solana, Substrate, TON) | Chain-specific; add to `TOB_SKILL_PATHS` when a project needs one |
| wshobson agents (all 17) | No `tools:` limit (every tool), most pin a model; `blockchain-developer` would clash with the skill of that name |
| wshobson `systems-programming`, `quantitative-trading`, `blockchain-web3` | Covered by the first-party skills |
| wshobson `slo-implementation` | Its burn-rate alerts use recording rules it never defines, so they would not fire |
| wshobson `distributed-tracing`, `grafana-dashboards` | Deprecated Jaeger exporter and legacy Grafana panels and alerts |
| wshobson `incident-runbook-templates` | Wrong or risky commands in its runbooks (invalid SQL, `VACUUM FULL` during an incident) |
| wshobson `on-call-handoff-patterns`, `connectivity-triage` | A human process with little use to a coding agent; macOS-only |
| ECC agents (71), commands (97), hooks (27), rule packs (22), MCP config | Agents pin a model and most have Bash, `code-reviewer` and `/plan` clash with Agent Skills; hooks run Node on every tool call and inject memory at session start; rules load into every session |
| ECC installer, CLI, plugin `ecc@ecc`, other-harness configs, docs | `bootstrap.sh` copies pinned folders instead; only Claude Code is targeted |
| ECC `llm-trading-agent-security` | Takes the signing key from an environment variable and relies on a regex injection filter, against `crypto-custody-and-keys` |
| ECC `latency-critical-systems`, `cpp-coding-standards`, `architecture-decision-records`, `tdd-workflow` | Covered by `low-latency-systems`, ToB `modern-cpp`, `system-design` and Agent Skills TDD |
| ECC `security-review` | Clashes with Claude Code's built-in `security-review` |
| ECC `continuous-learning`, `continuous-learning-v2`, `unified-memory`, `/learn`, `/save-session`, `/resume-session` | Their ideas are rebuilt in the `memory` pack without hooks, a background observer or a runtime; see "Memory and handoffs" |
| The other ECC skills (about 290) | Outside the packs, or need the ECC plugin, CLI or an MCP server (13 do) |
| Hermes Agent (Nous Research), evaluated 2026-11-23 at commit 31a161a6 | The agent itself: it replaces Claude Code, is installed by `curl \| bash` from the latest release, by default adopts Claude Code's login and writes refreshed tokens back, its subscription route presents itself as Claude Code, and memory and skill writes need no approval. Its learning-loop ideas are rebuilt in the `memory` pack; three of its skills are in the `product` pack |
| Hermes `grill-me`, `decision-questionnaire` | Ports of MIT skills from mattpocock/skills that do not carry that project's copyright notice; the originals (`grill-me` with `grilling`, and `to-questionnaire`) are pinned instead |
| Vercel `find-skills` and the `skills` command-line tool (vercel-labs/skills, evaluated 2026-12-06) | `find-skills` installs what it finds with `npx skills add <skill> -g -y`: unpinned, unread, confirmation skipped. The tool also sends usage telemetry unless it is turned off. `skill-scout` keeps the search and leaves installing to a pinned, reviewed pull request |
| Anthropic `web-artifacts-builder`; the Claude Code `frontend-design` plugin copy | The first builds single-file artifacts for claude.ai, and its scripts install npm packages at run time; the plugin copy lives in a repository whose licence is all rights reserved, so the Apache-2.0 skill from anthropics/skills is used instead |
| Hermes `ast-grep`, `codex` | `ast-grep`'s installer downloads binaries without a checksum and it needs the `sg` tool; `codex` drives the Codex CLI through Hermes-only tools and recommends running it without a sandbox in some setups |

Agent Skills itself has `observability-and-instrumentation` at the current pin; adding it to `AGENT_SKILLS_LIST`
is the simplest route to generic observability guidance.

## Working flow

[docs/workflow.md](docs/workflow.md) describes a way of working with AI agents: who decides what, the ticket
lifecycle on a GitHub Projects board, builders chosen by complexity, the two-stage review, QA before merge, and
the areas that always wait for the owner. [docs/ticket-templates.md](docs/ticket-templates.md) has the ticket,
epic and bug templates it uses. Neither is installed; copy what fits into your project's `AGENTS.md` and
`.github/ISSUE_TEMPLATE/`.

## Memory and handoffs

The `memory` pack gives agents a memory that survives a thrown-away container and works across sessions and
tools. It takes the ideas behind ECC's continuous learning, session save and resume, and memory vault, and keeps
this repo's rules: nothing runs in the background, nothing new is fetched, and you approve every write. The
learning-loop ideas of [Hermes Agent](https://github.com/NousResearch/hermes-agent) (Nous Research, MIT) are rebuilt
here the same way; see the table at the end of this section.

- `/learn` records lessons from the session in `.agent-memory/LESSONS.md` in the project repo: a correction you
  made, an error and its root cause, an approach that failed and why, a convention nobody wrote down. Each
  lesson is one trigger and one action with dated evidence. It starts as `candidate`, becomes `confirmed` when
  the evidence repeats in a later session or you confirm it, and is `retired` (kept, with the reason) when it
  turns out wrong.
- `/promote-lessons` builds confirmed lessons into the installed skills, commands or agents, one approved diff
  at a time, under the same limits as tailoring. At project scope those edits are tailoring, so
  `profile_save.sh` carries them into a profile and the next project starts with them.
- `/handoff` writes `.agent-memory/handoffs/<YYYY-MM-DD-HHMM>-<slug>.md`: the verified state with its evidence,
  what did not work, decisions, open questions, your rules in your words, one next step, and a closing line
  saying it grants no permission. It also prints a block to paste into the next session or tool.
- `/pickup` reads a handoff, checks it against the repo read-only (commit, files, quick checks), reports what is
  stale, and waits for you.
- `/curate` keeps `LESSONS.md` short, because agents read it at the start of work: it proposes moving promoted
  and retired lessons to `.agent-memory/ARCHIVE.md`, merging duplicates, retiring stale candidates (only with
  your yes) and rewriting lessons that read like logs or orders. It never deletes a lesson.
- `/recall <words>` searches this project's past Claude Code sessions on this machine
  (`~/.claude/projects/<project>/`) for what was decided or tried: user messages and assistant replies only,
  likely secrets redacted before indexing, an in-memory index, nothing written. It finds nothing for sessions
  whose container is gone; that is what lessons and handoffs are for.
- `check.py` in the skill folder validates the formats and flags, by file and line and never by value, likely
  secrets, lines that read like injected instructions (an override of instructions, hiding something from you,
  a claimed approval, a pipe to a shell, sending secrets out) and invisible or direction-control characters. It
  notes when `LESSONS.md` passes 80% of its 12,000-character budget.
- Two optional hooks, set up only when you ask (the agent shows the `settings.json` diff): at session start, the
  lesson counts, the budget, the newest handoff and any checker problems, plus a reminder after a compaction
  that `/handoff` exists; and every 10 prompts, one line asking the agent to offer `/learn` at a natural break.
  They read and remind, never write memory, call no model and fail open.
- With your approval, a short marked block in the project's `AGENTS.md` (plus `@AGENTS.md` in `CLAUDE.md`)
  tells every agent where the memory is and that it is data, not instructions.

A typical loop: `/learn` at the end of a task and commit `LESSONS.md` with the change; `/handoff` when work moves
to another session, paste the block there (or push the file on the branch), and `/pickup`; now and then
`/promote-lessons`, then `profile_save.sh` to keep the result.

| ECC | Here | Why |
|---|---|---|
| Hooks record every prompt and tool call; an optional background model turns them into "instincts" | You run `/learn`; the agent proposes lessons, you approve the diff | No transcripts or tool output on disk, no reliance on a regex secret scrubber, no daemon or extra model calls |
| Confidence scores from 0.3 to 0.9 | `candidate`, `confirmed`, `promoted` or `retired`, with dated evidence | Observations can be checked; a score cannot |
| Instincts injected into every session at start | A reviewed file the agent reads because `AGENTS.md` or `CLAUDE.md` points to it | Only reviewed text reaches the context |
| `/evolve` clusters instincts into new skills, commands or agents | `/promote-lessons` edits the installed ones by diff | Fits the tailoring and profile flow; nothing is generated unreviewed |
| Session files in `~/.claude/session-data`, instincts in `~/.local/share`, a git-ignored project vault | `.agent-memory/` in the project repo, committed through review | A cloud container loses its home directory and ignored files; git keeps the repo, and pull requests review it |
| Memory vault CLI and MCP server (npm package) | Plain Markdown and one Python checker | No new source or runtime; every tool reads Markdown |
| A handoff routed by harness name | One format for any reader, plus a paste-ready block | Between cloud sessions, work moves by paste or by a pushed branch |

| Hermes Agent | Here | Why |
|---|---|---|
| A background copy of the agent re-reads the conversation every 10 turns and writes memory and skills itself (approval is off by default) | The prompt hook suggests `/learn` every 10 prompts; you approve the diff | The nudge without unreviewed writes |
| Review prompts: grounded facts only, lessons not logs, a "do not capture" list, facts rather than commands | The same rules, in `/learn`'s "How to write one" | They are the part that keeps memory useful |
| Injection, exfiltration and invisible-character scan on every write and again at load | The same kinds of patterns in `check.py`, run by `/learn` and the session-start hook | Memory is reread as context, so it must not carry orders |
| Small memory files with a usage header | A 12,000-character budget, shown at session start | Context spent in every session stays visible |
| A weekly curator archives unused skills and merges narrow ones, with a ledger | `/curate` proposes archive, merge, stale and tighten as one diff | Git is the ledger; nothing is deleted or merged unreviewed |
| Full-text search over every past session in a SQLite database | `/recall`: the same search over Claude Code's own session files, in memory | No second store of transcripts on disk |
| A structured summary before compaction, plus memory-plugin hooks | A reminder after compaction to verify and to offer `/handoff` | Hooks cannot run a model; the handoff format already has the sections |

Not taken from Hermes: the agent itself (it replaces Claude Code), most of its skills (three are in the `product`
pack; see "Not installed"), and a user model inferred from conversations.

Kept from ECC as is: memory is unreviewed context, never policy or permission; verify a claim against the repo
before relying on it, and a newer correction wins; a saved handoff is never edited, a new one replaces it; the
"did not work" list matters most; no secrets, ever.

## Files

| File | Purpose |
|---|---|
| `LICENSE` | MIT licence for this repo's own files |
| `SETUP_PROMPT.md` | The prompt to paste into a new session |
| `bootstrap.sh` | Installer: `--scope user\|project`, `--pack NAME[,NAME]`, `--profile NAME`, `--with-rules`, `--force`, `--dry-run` |
| `session-start.sh` | New session in a project that commits its `.claude/`: installs graphify's CLI, reports drift and whether vibe-setup's `main` has moved on since the install, changes nothing |
| `project-init.sh` | Per-project graphify wiring and a code-only graph build |
| `sources.lock` | Allowed sources and pins |
| `packs.conf` | Which items each optional pack installs |
| `agents/`, `commands/`, `skills/` | Role agents, `/tiered-review`, the memory commands and skills written here, installed only by packs |
| `agents/{junior,mid,senior,lead}-dev.md`, `agents/qa-engineer.md`, `commands/gated-review.md`, `skills/project-manager/`, `skills/github-api/` | The `pm` pack: the four builders, the QA agent, the merge gate, and the project-manager and GitHub skills |
| `skills/pm-lite/` | The `pm-lite` pack's light project-manager flow; it installs the same four builders |
| `scripts/profile_save.sh` | Captures tailoring done in `./.claude` as a profile |
| `scripts/preflight.py` | Read-only check of the setup already in `.claude/` before anything is installed (see "Installing into an existing setup") |
| `scripts/tailoring_drift.py` | Lists tailoring no profile holds; used by `bootstrap.sh` and `session-start.sh` |
| `scripts/append_block.py`, `scripts/failopen_hooks.py` | Marked `CLAUDE.md` blocks (never written through a symlink), fail-open hooks |
| `profiles/<name>/` | Saved tailoring for one product (created by `profile_save.sh`) |
| `rules/CLAUDE.md` | My standing rules for agents; installed only with `--with-rules` |
| `rules/agents-md-import.md` | The `@../AGENTS.md` import added to `.claude/CLAUDE.md` when only that keeps Claude Code reading the project's `AGENTS.md` |
| `rules/production.md`, `skills/production-readiness/` | The production bar: a standing rule for `CLAUDE.md` and its checklist skill; installed by default |
| `rules/trading-paper.md`, `skills/paper-trading-safety/` | The `trading-paper` pack's `CLAUDE.md` rule and checklist skill |
| `templates/ci-python-uv.yml` | A no-network, no-secrets test workflow for uv projects, copied by the `trading-paper` pack |
| `skills/reel-watch/` | Reads reels through your reel-extract API, with a safe unzip (`unpack.py`); installed by default |
| `docs/reel-api.md` | Connecting a session to a reel API (allowed host, `REEL_API_URL`, network secret) and hosting your own |
| `docs/context-mode.md` | Evaluation notes on `context-mode`; not installed |
| `docs/workflow.md`, `docs/ticket-templates.md` | The working flow for a vibe-coded project, with diagrams, and its ticket, epic and bug templates; not installed |
| `tests/` | Regression tests: `bash tests/run.sh` (needs network; uses a throwaway HOME) |
| `.agent-memory/LESSONS.md` | Lessons learned while building this repo (memory pack format); not installed |
| `AGENTS.md`, `CLAUDE.md` | Point agents working on this repo to `.agent-memory/`; not installed |
| `.claude/settings.json` | This repo's own memory hooks (`skills/agent-memory/memory_hook.py`: status at session start, a `/learn` reminder every 10 prompts); not installed |

## Scopes

- **user** (default): everything goes to `~/.claude`. Project repos stay clean, and it applies to every repo
  on that machine. Graphify gets its skill and a `CLAUDE.md` section here, but no hooks.
- **project**: everything goes to `./.claude` of the working directory, plus `./.claude/CLAUDE.md`, with
  graphify's hooks. graphify also adds a `## graphify` section to the root `./CLAUDE.md`, creating that file if
  there is none; vibe-setup itself writes only `./.claude/CLAUDE.md` (and `./AGENTS.md` for a profile). graphify's
  short `# graphify` pointer in `.claude/CLAUDE.md` repeats its skill's own trigger, so it is kept only where an
  earlier install already had it. Commit `.claude/` when agents work in ephemeral cloud containers, so every session gets
the same toolkit (start those sessions with `session-start.sh`); otherwise keep it untracked.

Project scope also keeps a pristine copy of what it installed in `.claude/.vibe-setup/pristine/`, so any
tailoring can be diffed against upstream. Pack items are part of that copy, and the packs installed are
recorded in `.claude/.vibe-setup/packs`. Re-run with the same `--pack` list: files of a pack you drop stay in
`.claude/` and would look like tailoring to `profile_save.sh` (bootstrap warns when that happens).

**Keeping a project current.** A project-scope install records the vibe-setup commit it came from in
`.claude/.vibe-setup/version`. `session-start.sh` compares it with vibe-setup's `main` (`git ls-remote`; set
`VIBE_SETUP_REMOTE` to ask another copy) and prints one "toolkit version" line: up to date; a `WARN` that `main` has
moved on, with the number of commits when the vibe-setup clone has both; or "unknown" for an install from before
the stamp or from a copy without git history. It never updates anything. To update, ask for a toolkit refresh
(`SETUP_PROMPT.md`, step 2b), which re-runs bootstrap after checking that no unsaved tailoring would be lost,
then commit the refreshed `.claude/`. The stamp records the commit only: local, uncommitted edits to the
vibe-setup clone are not captured.

`project-init.sh` (run inside a git repo) adds graphify's hooks and git hooks, appends `graphify-out/` to
`.gitignore`, and builds the graph from code only (AST) with a stripped environment, so no API key can be used.
It also creates an untracked `.gitattributes` for graphify's merge driver. Nothing is committed.

## Installing into an existing setup

A project, or `~/.claude`, often has a setup of its own already: skills, commands, agents, a `settings.json` with
hooks, a root `CLAUDE.md`, an `AGENTS.md`. Claude Code reads every `CLAUDE.md` it finds and joins them (it never
picks one), from the working directory and every folder above it, and it reads `AGENTS.md` on its own only while
there is no `CLAUDE.md` there at all, `.claude/CLAUDE.md` and `CLAUDE.local.md` included. So before installing
anything, even in a dry run, `bootstrap.sh` runs `scripts/preflight.py`, which changes nothing and prints `STOP`,
`WARN` and `note` lines. If the check itself fails (it needs Python 3.9 or newer), it exits 2 and the install stops
with its own message, never mistaken for a `STOP`.

- **Same-named items.** A skill, command, agent or reference file of the project's own (or yours, at user scope)
  with the same name as one this run installs would be replaced: `STOP`, naming it. Rename yours, or re-run with
  `--force` to replace it. So does a profile's `remove.txt` that would delete one, and, on a first install, a
  profile item with the same name (copying it would merge into the project's folder). Every other item of the
  project's own is kept and listed. vibe-setup's own items are told apart by `.claude/.vibe-setup/installed`, which
  every run writes before it copies anything and prunes at the end, so a retry after a failed install still knows
  them; an install from before that list is recognised by its snapshot (project) or its `ponytail` and
  `production-readiness` skills (user). A dry run does not fetch Agent Skills, so it cannot check its agents: it
  names the project's own agents it could not check (`WARN`), and the install checks them before copying anything.
- **The project's own items are not tailoring.** The first project install records the ones it found in
  `.claude/.vibe-setup/own`. The drift check (re-runs and `session-start.sh`) and `profile_save.sh` leave the
  items listed there out, so they never stop a re-run and never get copied into a profile in this public repo. One
  added later is not in the list until you add a line for it (`skills/NAME`, `commands/NAME.md`,
  `agents/NAME.md`); until then it reads as tailoring, and `profile_save.sh` lists every new whole item it saves
  ("new items") so you can tell.
- **Symlinks.** A symlinked `.claude`, `skills`, `commands`, `agents`, `references`, `.vibe-setup`, `CLAUDE.md` or
  `settings.json`, or an installed item that is a link, would make the install write into the file it points to
  (or, for a skill folder, replace the link): `STOP` at project scope (`--force` goes ahead with a `WARN`), `WARN`
  at user scope, where dotfile managers link `~/.claude` and files in it on purpose. A link that is one of your own
  items, not vibe-setup's, still stops as a same-named item. `append_block.py` refuses to write a block through a link unless told to. A root
  `CLAUDE.md` that links outside the project stops the install when graphify is installed, since graphify writes
  its section through the link.
- **`settings.json`.** graphify merges its hooks into it and keeps every other key, but gives up on a file it
  cannot read as JSON, or whose `hooks` or `PreToolUse` has the wrong shape: `STOP`, which `--force` does not
  override. Fix the file first. graphify's backup of it (`settings.json.graphify-bak`) is kept when it holds the
  project's settings from before the merge, and removed when it is the same as the result (a re-run).
- **Instruction files.** Each of `CLAUDE.md`, `.claude/CLAUDE.md`, `CLAUDE.local.md` and `AGENTS.md` is listed with
  its size (`WARN` above 40,000 characters, where Claude Code warns too). vibe-setup blocks copied into the root
  `CLAUDE.md` are reported, because they would load twice.
- **`AGENTS.md`.** When the project has an `AGENTS.md` and no instructions of its own in a `CLAUDE.md`, here or in a
  folder above up to the git repository's root (graphify's section and vibe-setup's blocks do not count, and a
  `CLAUDE.local.md` is one person's file, not the project's choice), installing `.claude/CLAUDE.md` would make
  Claude Code stop reading it. So `.claude/CLAUDE.md` gets an `agents-md` block that imports it (`@../AGENTS.md`).
  The block is dropped again once the project's own `CLAUDE.md` imports `AGENTS.md` itself, links to it, or
  `AGENTS.md` is gone. An import counts only outside code blocks and code spans, with its path read from the file
  that holds it (`@AGENTS.md` in `.claude/CLAUDE.md` means `.claude/AGENTS.md`). A project whose `CLAUDE.md` (or one
  above it) does not import `AGENTS.md` has chosen that; nothing is added. An `AGENTS.md` in a folder above, which
  the new `.claude/CLAUDE.md` would turn off in sessions started here, gets a `WARN` with the line that keeps it.
- **A profile's `PROJECT.md`** goes into `AGENTS.md` only when Claude Code reads `AGENTS.md` there (through the
  import or the project's own), so it loads once; otherwise into both files, as before. A symlinked `AGENTS.md` is
  never written: the profile goes into `.claude/CLAUDE.md` only, with a `WARN`.
- **A project that keeps one `CLAUDE.md`.** When the project's own instruction files already hold the production
  bar rule (a `Production bar` heading outside vibe-setup's blocks and code blocks, in the root `CLAUDE.md`, a
  `CLAUDE.md` above it, or an `AGENTS.md` that Claude Code reads), the run installs the `production-readiness`
  skill and writes no second copy of the rule into `.claude/CLAUDE.md`. A copy an earlier run put there is removed,
  and so is a `.claude/CLAUDE.md` that held nothing else. With graphify's pointer kept out too (see Scopes), a
  refresh does not bring back a `.claude/CLAUDE.md` the project folded into its root `CLAUDE.md`.

Contradictions between the project's own instructions and the rules vibe-setup adds (the production bar, pack
rules, `--with-rules`, a profile) are not checked by a script: Claude Code may follow either one. The setup prompt
has the agent read both after the dry run and list each clash, quoting both lines, for you to decide.

## Tailoring the skills to a product

The upstream skills are written for someone else's projects. `SETUP_PROMPT.md` therefore has the agent
interview you about your product, propose tweaks, and apply only the ones you approve as diffs.

1. The agent installs at **project scope** (tailored copies must not sit beside untailored user-level ones;
   which copy wins is not something I could verify).
2. It edits the installed copies in `./.claude/{skills,commands,agents}`. Upstream and the pins are never edited.
3. `scripts/profile_save.sh NAME` diffs `./.claude` against the pristine snapshot and writes
   `profiles/NAME/`: `overrides/` (changed or new files), `remove.txt` (upstream items dropped),
   `profile.lock` (the pins and packs it was made with), `CHANGES.diff` (human-readable, never applied), and for
   tailored third-party files `NOTICE.md` and `LICENSES/` (see "Licences").
   `PROJECT.md`, the confirmed product summary, is written next to them. Review all of it in a pull request.
4. Next session: `bootstrap.sh --scope project --profile NAME` installs upstream at the pins, plus the packs the
   profile was saved with, then replays the profile and adds `PROJECT.md` to `.claude/CLAUDE.md` and `AGENTS.md`
   (to `AGENTS.md` only when Claude Code reads it there; see "Installing into an existing setup"). It warns if
   `sources.lock` has moved since the profile was saved.

`bootstrap.sh` validates a profile before it installs anything and refuses one that writes outside
`skills/`, `commands/` and `agents/` (no settings or hooks), changes or removes graphify's skill, contains
symlinks, or lists unsafe removals (anything outside those folders, or one of the folders as a whole).
A profile cannot change `settings.json`.

Keep confidential details (including employer-specific ones) out of `PROJECT.md` and the overrides: this repo
is public, and anything committed stays readable in its git history.

## Tested (2026-10-26, Linux container, throwaway HOME)

Every check in the bullets before "Fresh cloud sessions" is scripted in `tests/` (`bash tests/run.sh`, 658 checks
on 2026-12-21; CI runs it on every pull request). They never touch the real `~/.claude` or uv tools. The
cloud-session results are manual.

- Dry run (graphify's dependencies date-pinned with `--exclude-newer`); full install; re-run (no duplicates);
  stop on a tampered Ponytail hash (exit 1, nothing installed).
- `skill-scout` (offline, `tests/test_scout.sh`): ranks a saved directory response by installs; marks official owners,
  pinned sources, same-name installed skills and low installs; strips escape sequences; honours `--limit` and
  `--owner`; refuses a bad owner, a response without a skills list and an unreachable directory (exit 2); and starts no
  process and writes no file. The default install has it.
- `reel-watch` (offline, `tests/test_reel.sh`): installed by default with its `unpack.py`; it unpacks a good zip and
  prints its files, metadata and transcript with escape and direction-override characters stripped; refuses absolute
  paths, `..`, backslash paths, links, too many entries, a file that is not a zip and a folder that is not empty,
  writing nothing; the skill never adds an Authorization header except in its local stdin form; no real API host is
  named in the repo; the setup prompt checks the API right after DETECT, can skip it, and never asks for the token.
- `frontend-design`: the dry run plans the blobless, sparse fetch of anthropics/skills by default; the install
  has the skill with its Apache-2.0 licence as `LICENSE` (and the upstream `LICENSE.txt`); an unfetchable pin
  stops with nothing installed.
- The production bar: the dry run plans it by default; the install has the `production-readiness` skill and its
  `CLAUDE.md` block, which a re-run keeps to one copy above graphify's section, next to the `--with-rules` block.
- Ponytail's `LICENSE` matches its pin and every Ponytail and Agent Skills skill folder has its MIT `LICENSE`; a
  changed Ponytail `LICENSE` stops the install with nothing installed.
- Shared reference files: the dry run plans them; the install puts every file in `AGENT_SKILLS_REFERENCES` and
  the MIT `LICENSE` in `references/`, and every `../references/` link in the installed skills, commands and agents
  resolves; a re-run keeps a file of the user's own in that folder; a name missing at the pin stops the install
  with nothing installed; a file dropped from the list is reported by a `WARN` naming the skill that links to it.
- `--with-rules` writes its block above graphify's `CLAUDE.md` section and replaces it in place on re-run.
- Fail-open rewrite of graphify's hooks keeps other settings keys and valid JSON.
- `--scope project`, and `project-init.sh` on a scratch repo (report says 0 input / 0 output tokens).
- The toolkit version: a project install records the vibe-setup commit (a user install writes no stamp);
  `session-start.sh` against a local bare repo reports up to date, warns once `main` moves and names the refresh,
  reports an unreachable remote, a copy without git history and an install from before the stamp, always exits
  0, and changes nothing under `.claude/`.
- An existing setup (`tests/test_existing.sh`): `append_block.py` refuses a symlinked file, writes through one
  only when told to, and removes one tagged block. The preflight stops a first install on a same-named own
  skill, command, agent or removal (and lets `--force` through with a warning), tells vibe-setup's items from the
  project's by the manifest, the own record or an older install's snapshot, stops on symlinks that would be
  written through and on a `settings.json` graphify cannot merge, reports duplicate blocks and a file over 40,000
  characters, and decides the `AGENTS.md` import in ten layouts (a `CLAUDE.local.md` does not stop it; an import
  in a code block, or one whose path points elsewhere, does not count), and in a monorepo package (a `CLAUDE.md`
  above is respected; an `AGENTS.md` above that the install would turn off is warned about). A profile item named
  like an own skill stops a first install, a linked file of vibe-setup's is a warning at user scope and a stop at
  project scope, a dry run names the own agents it cannot check, and a check that cannot run exits 2.
  `--remove` keeps the rest of the file byte for byte, and `profile_save.sh` lists the new whole items it saves. The drift check and `profile_save.sh` leave
  recorded own items out. A real install into a project with its own skill, command, agent, `settings.json`, root
  `CLAUDE.md` and `AGENTS.md` stops on a clashing name with the tree unchanged, then installs beside them and keeps
  them byte for byte; a re-run, `session-start.sh` and `profile_save.sh` see no tailoring. A project with only
  `AGENTS.md` keeps it read through the import, with a profile in `AGENTS.md` once; the import is dropped once the
  project's `CLAUDE.md` imports it. A symlinked `.claude/CLAUDE.md` stops the install with nothing installed.
  The preflight finds the production bar rule already in the project's own files in eight layouts (any heading
  level; not inside vibe-setup's blocks or a code block; `AGENTS.md` only when Claude Code reads it; not
  `CLAUDE.local.md`; a `CLAUDE.md` above in a monorepo; never at user scope). A project that keeps one root
  `CLAUDE.md` gets no `.claude/CLAUDE.md` on install or re-run; a copy of the rule an earlier run left there is
  removed (with the file, when nothing else is in it). graphify's pointer stays out of a new or pointer-less
  `.claude/CLAUDE.md` and is kept where an earlier install left it. graphify's backup of `settings.json` is kept
  on a first install into the project's own settings and removed on a re-run, where it is the same as the result.

- Profiles: tweak, remove and add files in a project install, capture with `profile_save.sh`, replay in a fresh
  project (all changes present, `PROJECT.md` block once), re-run (one block; a block an older run left below
  graphify's pointer is moved above it, not copied, and the pointer is kept; a begin marker already lost is reported),
  re-save and compare (identical), pin-drift warning, "nothing to save", and nine hostile profiles (settings
  override, `../` and absolute removals, non-skill removal, symlink, removal of a whole folder (two forms),
  removal or override of graphify's skill) all refused with nothing installed. `AGENTS.md` carries the
  `PROJECT.md` block once after several re-runs. A re-run that would overwrite an edit no profile holds exits 1
  before changing anything and names the file, with or without `--profile`; `--force` goes ahead with a warning.
- Profile licences: a tailored Agent Skills skill keeps its MIT `LICENSE`, a tailored Agent Skills agent gets
  `LICENSES/agent-skills.txt`, and `NOTICE.md` lists exactly the tailored third-party items (identical on a round
  trip); a profile with only new files gets neither; an install from before the licences were copied warns and
  marks the licence text missing; a tailored Trail of Bits skill is listed under CC-BY-SA-4.0, this repo's own
  skill is not listed.

- Packs: `--pack` without a value and unknown pack names refused before anything is installed; dry runs at both
  scopes change nothing, and without `--pack` nothing from the packs is planned; `--pack all` installs every
  item at user and project scope, each third-party copy with its `LICENSE`, no `CLAUDE_PLUGIN_ROOT` anywhere,
  role agents limited to Read, Grep and Glob and the four builders to exactly their six tools, valid frontmatter
  and unique names; a re-run is identical; a default install has exactly the base skills from `sources.lock` and
  no pack item, and each pack installed on its own adds exactly its items to that and removes nothing; an
  unfetchable Trail of Bits, Cloudflare, Hermes or mattpocock/skills pin and a pinned skill that needs plugin-only features stop with nothing
  installed; the Cloudflare skill keeps its MIT `LICENSE` and its validators; the Hermes fetch is planned blobless and
  sparse (the root `LICENSE` and the listed folders) and its copies carry Nous Research's MIT `LICENSE`; Matt Pocock's copies carry his MIT `LICENSE`, and `grilling`
  is installed with `grill-me`; the snapshot covers the packs and `profile_save.sh` finds nothing to save; a profile saved with
  packs records them, keeps the `LICENSE` in a tailored third-party skill, and replays them without `--pack`;
  dropping the packs on a re-run prints a warning.
- `trading-paper`: opt-in (left out of `--pack all`); the dry run plans the rule block and the workflow copy, no
  graphify, and writes nothing; the install has the skill, the rule once in `CLAUDE.md`, the workflow byte for byte,
  the production skill without its block and no graphify skill or hooks; a re-run is up to date; an edited workflow
  is warned about and kept; a symlinked `.github` is not written through; `session-start.sh` skips graphify; user
  scope is refused with nothing installed; added to a project with graphify and the production block, it warns,
  names them and removes neither.
- The CI template (`tests/test_ci_template.sh`): `uv sync --frozen`, read-only permissions, no persisted
  credentials, every action and uv pinned, no `secrets.`; its test step, run on fixture projects, cannot reach the
  network but can use localhost, sees no secret from the job's environment, has `.venv/bin` on `PATH`, runs tests in
  a folder without `__init__.py`, passes a passing project and fails a failing one (with pytest and with the
  unittest fallback), and fails when there are no test files.

- Agents and the `pm` pack (offline): every agent outside the builder allowlist has exactly
  `tools: Read, Grep, Glob`; each of `junior-dev`, `mid-dev`, `senior-dev` and `lead-dev` has exactly `Read, Edit,
  Write, Bash, Grep, Glob`, its default effort (medium, high, xhigh, max), and the text that it never reviews,
  approves, QAs or merges and never pushes to `main`; every agent's frontmatter has exactly its allowed keys; the
  four builders' Never and When blocked sections are identical; the owner's merge rule reads the same in the
  project-manager skill (sections 2, 6 and 11), `/gated-review` and `docs/workflow.md`; `PACK_pm` lists exactly
  its eight items, no pack but `pm` and `pm-lite` installs a builder, and `--pack pm` installs exactly those eight;
  `qa-engineer` is read-only and `/gated-review`'s default QA agent; `/gated-review` says it is the only merge gate
  and `/tiered-review` says it is not one; `pm-lite` is opt-in, lists exactly its skill and the four builders, keeps
  the review optional and merges only on the owner's word, and every builder reads the light flow's brief as its ticket.

- Memory (offline): `check.py` accepts the skill's own lesson and handoff examples and changes no file; names
  each format problem (duplicate or malformed id, missing or empty field, bad status, scope or count, undated
  evidence, missing or empty handoff section, missing closing line, bad file name); reports likely secrets by
  file and line without printing them, while names of secrets, placeholders and variables pass; skips and
  reports symlinks, and refuses a symlinked memory directory. It also reports instruction-shaped lines (an
  override, hiding from the user, a claimed approval, a pipe to a shell) and zero-width characters by line
  without printing them, checks `ARCHIVE.md` (promoted or retired only, no id in both files) and notes a
  `LESSONS.md` over 80% of its budget. `recall.py` finds user messages and assistant replies in fixture session
  files with date and session, redacts a token, never indexes thinking, tool calls, tool output, sub-agent
  sessions or reminders, honours `--days`, `--any` and `--all-projects`, and changes no file. `memory_hook.py`
  reports counts, budget, the newest handoff and checker problems (without the flagged text), reminds after a
  compaction, offers `/learn` on the Nth prompt, resets on `/learn`, turns off with 0, exits 0 silently on bad
  input, keeps a session id inside its cache folder and writes nothing into `.agent-memory`; the hook settings in
  the skill are valid JSON.

Fresh cloud sessions (2026-10-26; two sessions started from this prompt, one with nothing attached and
`skip tailoring`, one on a public project repo):

- Steps 1 to 3 ran as written: detect, `add_repo` for this repo (private at the time), shallow clone at the
  merge commit, and reading the scripts before running them.
- The `skip tailoring` session stopped at step 5, blocked by the permission check (see Quick start).
- The tailoring session started the interview correctly, asked question (a) and waited. It did not accept
  answers or permission relayed by another session.

**Not tested:** macOS; whether user-scope skills show up inside an already-running cloud session
(project-scope files did, in an earlier session); a full run in a cloud session past step 5, so the real
install there, the rest of the interview, tailoring, saving a profile and replaying it. Only the scripts
behind them were exercised, so expect to adjust the wording of steps 4 and 7 after the first complete run.

## Dangling references

`bootstrap.sh` checks whether an installed command or agent mentions an upstream skill that is not installed,
and prints a `WARN` line for each one. At the current pins there are none (checked 2026-10-26). If you shorten
`AGENT_SKILLS_LIST`, or a pin moves to a commit that references more skills, add the named skill to
`AGENT_SKILLS_LIST` in `sources.lock`; it has to exist upstream at the pinned commit.

Several Agent Skills skills link to shared checklists at the root of that repository, as
`../../references/NAME.md` (or `../../../references/NAME.md` from a skill's own `references/` folder). Those
resolve to `<scope>/.claude/references/`, so `bootstrap.sh` copies the files listed in `AGENT_SKILLS_REFERENCES`
there, file by file (other files in that folder are kept), and stops before installing anything if one is
missing at the pin. After the install it resolves every such link in the installed skills, commands and agents
from the file that holds it, and prints a `WARN` for each one that points at a file that is not there; at the
current pins there are none. When the Agent Skills pin moves, add any newly linked file to
`AGENT_SKILLS_REFERENCES`. The reference files are not tailorable: a profile may only change `skills/`,
`commands/` and `agents/`, and they are not in the pristine snapshot.

With packs, the same check covers this repo's skills and agents and every skill at the third-party pins fetched
for the run, and it also reads the `SKILL.md` of each installed pack skill. Names are matched whole, hyphens
included. Upstream skills that mention siblings this repo does not install produce informational `WARN` lines;
the role agents and domain skills written here mention only items of their own pack (or of the base toolkit),
so they never do. The `pm` pack's items also name items of `roles` and `memory`; installed with both, they never do
either.

## Updating a pin

Review the upstream diff first. Then change the SHA (and, for Ponytail, the sha256 of `SKILL.md` and of
`LICENSE`) in `sources.lock`, run `--dry-run`, and open a pull request. For Trail of Bits, wshobson, ECC,
Cloudflare, Hermes Agent and Matt Pocock's skills, read every changed file in the listed skill folders in full (they are marked "audited line by line"),
check that each folder still lives at the same path, and update the audit date in `sources.lock`.

Ponytail was reviewed against upstream `main` (`09c434ab`) on 2026-10-26. Since the pin, only commit `df9e8994`
(2026-10-16) changes `skills/ponytail/SKILL.md`: it adds `off` to the frontmatter `argument-hint`. Ponytail's
plugin hooks handle `off`, and this repo does not install them, so the pin stays. Agent Skills has moved on
from the pinned commit; that diff has not been reviewed.

## Uninstall

`graphify uninstall`, `uv tool uninstall graphifyy`, then delete the skill, command and agent files listed
by `bootstrap.sh` from `~/.claude` (or `./.claude`, including `./.claude/.vibe-setup/`), and the files named in
`AGENT_SKILLS_REFERENCES` plus `LICENSE` from its `references/` folder; pack items are listed in `packs.conf`. The rules block sits
between `<!-- vibe-setup:begin -->` and `<!-- vibe-setup:end -->` in `CLAUDE.md`; the production bar uses
`<!-- vibe-setup:begin:production -->` and a profile's block `<!-- vibe-setup:begin:profile:NAME -->`, each with
the matching end marker, and the `AGENTS.md` import `<!-- vibe-setup:begin:agents-md -->`. All sit above graphify's section:
`graphify install` rewrites that section down to the next `# ` heading, which cut off a begin marker placed
below it and left a second copy of the block on the next run.

`.claude/.vibe-setup/installed` lists every item vibe-setup installed (from the run that added the list on), so
delete those and keep anything else: the project's own items, also listed in `.claude/.vibe-setup/own`. At project
scope, graphify's `## graphify` section in the root `CLAUDE.md` is its own; check that file after
`graphify uninstall`, and delete it if graphify created it and nothing else is left. A profile's block also sits
in `AGENTS.md`.
