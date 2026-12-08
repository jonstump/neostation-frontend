# CLAUDE.md

@AGENTS.md

`AGENTS.md` is the upstream-maintained guide (commands, cross-cutting rules, conventions, commit rules) and is authoritative; this file imports it. Everything below is fork-only: it must never be sent upstream, so it lives here and not in `AGENTS.md`.
Personal, machine-specific notes belong in an untracked `CLAUDE.local.md` (already gitignored via `*.local.md`).

## Architecture Context

This project uses the [SDD plugin](https://github.com/joestump/claude-plugin-sdd) for architecture governance.

- Architecture Decision Records are in `sdd/adrs/`
- Specifications are in `sdd/specs/`

### qmd Dependency

Starting with SDD plugin v5.0.0, [qmd](https://github.com/tobi/qmd) is a hard dependency — `/sdd:init` enforces qmd presence at setup, and every qmd-aware consumer skill (`/sdd:prime`, `/sdd:check`, `/sdd:audit`, `/sdd:discover`, `/sdd:adr`, `/sdd:spec`, `/sdd:plan`, `/sdd:work`, `/sdd:review`) MAY assume qmd is installed and MUST NOT include conditional fallback paths. If a skill needs to handle "qmd installed but this repo not yet indexed", it routes to `/sdd:index` rather than silently degrading. This invariant lets every skill be designed for hybrid retrieval rather than around its absence.

### SDD Skills

| Skill | Purpose |
|-------|---------|
| `/sdd:adr` | Create a new Architecture Decision Record (ADR) using MADR format |
| `/sdd:spec` | Create a specification with requirements, scenarios, and design rationale |
| `/sdd:list` | List all architecture decisions and specs with their status |
| `/sdd:status` | Change the status of an ADR or spec (e.g., proposed to accepted, draft to… |
| `/sdd:docs` | Generate a documentation site from your ADRs and specs |
| `/sdd:init` | Set up CLAUDE.md with SDD plugin references for architecture-aware sessions |
| `/sdd:prime` | Load ADR and spec context into the session for architecture-aware responses |
| `/sdd:check` | Quick-check code against ADRs and specs for drift |
| `/sdd:audit` | Comprehensive audit of design artifact alignment across the project |
| `/sdd:discover` | Discover implicit architectural decisions and spec-worthy subsystems in an… |
| `/sdd:plan` | Break an existing spec into trackable issues in your issue tracker |
| `/sdd:organize` | Retroactively group existing issues into tracker-native projects |
| `/sdd:enrich` | Retroactively add branch naming and PR convention sections to existing issue… |
| `/sdd:work` | Pick up tracker issues and implement them in parallel using git worktrees |
| `/sdd:review` | Review and merge PRs produced by /sdd:work using reviewer-responder agent pairs |
| `/sdd:graph` | Build and query the SDD artifact graph |
| `/sdd:index` | Index a repository's ADRs, OpenSpec specs, and source code into qmd collections… |
| `/sdd:report-friction` | File a feedback issue against the SDD plugin (joestump/claude-plugin-sdd) when… |
| `/sdd:respond` | Respond to review feedback on a PR — gather review comments, requested changes… |
| `/sdd:search` | Unified semantic exploration skill combining qmd hybrid retrieval with cgg call… |

<!--
  AUTHORING NOTE: The skills table above is generated at runtime by /sdd:init
  from `skills/*/SKILL.md` frontmatter (name + first sentence of description),
  ordered by the canonical lifecycle list maintained in `skills/init/SKILL.md`
  under "Skills Table Generation". When /sdd:init materializes a fresh
  CLAUDE.md, it replaces the `| Skill | Purpose |
|-------|---------|
| `/sdd:adr` | Create a new Architecture Decision Record (ADR) using MADR format |
| `/sdd:spec` | Create a specification with requirements, scenarios, and design rationale |
| `/sdd:list` | List all architecture decisions and specs with their status |
| `/sdd:status` | Change the status of an ADR or spec (e.g., proposed to accepted, draft to… |
| `/sdd:docs` | Generate a documentation site from your ADRs and specs |
| `/sdd:init` | Set up CLAUDE.md with SDD plugin references for architecture-aware sessions |
| `/sdd:prime` | Load ADR and spec context into the session for architecture-aware responses |
| `/sdd:check` | Quick-check code against ADRs and specs for drift |
| `/sdd:audit` | Comprehensive audit of design artifact alignment across the project |
| `/sdd:discover` | Discover implicit architectural decisions and spec-worthy subsystems in an… |
| `/sdd:plan` | Break an existing spec into trackable issues in your issue tracker |
| `/sdd:organize` | Retroactively group existing issues into tracker-native projects |
| `/sdd:enrich` | Retroactively add branch naming and PR convention sections to existing issue… |
| `/sdd:work` | Pick up tracker issues and implement them in parallel using git worktrees |
| `/sdd:review` | Review and merge PRs produced by /sdd:work using reviewer-responder agent pairs |
| `/sdd:graph` | Build and query the SDD artifact graph |
| `/sdd:index` | Index a repository's ADRs, OpenSpec specs, and source code into qmd collections… |
| `/sdd:report-friction` | File a feedback issue against the SDD plugin (joestump/claude-plugin-sdd) when… |
| `/sdd:respond` | Respond to review feedback on a PR — gather review comments, requested changes… |
| `/sdd:search` | Unified semantic exploration skill combining qmd hybrid retrieval with cgg call… |` marker with the
  generated GFM table. When converging an existing CLAUDE.md, it merges the
  generated rows into the user's existing table additively.

  Do NOT hand-edit a table into this file. Adding a new skill is a single
  drop-in: create `skills/<name>/SKILL.md` with `name` and `description`
  frontmatter, and the row will appear on the next `/sdd:init` run.

  The static row list that used to live here was kept only as authoring
  reference; it has been removed to prevent the two sources from drifting
  out of sync.
-->


Run `/sdd:prime [topic]` at the start of a session to load relevant ADRs and specs into context.

### Governing Comments

When implementing code governed by ADRs or specs, leave comments referencing the governing artifacts:

```
// Governing: ADR-0001 (chose JWT over sessions), SPEC-0003 REQ "Token Validation"
```

These comments help future sessions (and `/sdd:check`) trace implementation back to decisions.

### Workflow

1. **Decide**: `/sdd:adr` — record the architectural decision
2. **Specify**: `/sdd:spec` — formalize requirements with RFC 2119 language
3. **Plan**: `/sdd:plan` — break the spec into trackable issues in your tracker
4. **Enrich**: `/sdd:organize` and `/sdd:enrich` — add projects and branch conventions
5. **Build**: `/sdd:work` — pick up issues and implement in parallel using git worktrees
6. **Review**: `/sdd:review` — review and merge PRs with spec-aware code review
7. **Validate**: `/sdd:check` and `/sdd:audit` to catch drift

### Session Coordination

When orchestrating multiple SDD plugin skills in a single session (e.g., running `/sdd:work` on several issues), use `TeamCreate` to coordinate agents. Do not spawn ad-hoc background agents for work that requires coordination — `SendMessage` only works within a Team, and isolated agents cannot see sibling file claims or type creations.

### SDD Configuration

#### Tracker
- **Type**: github
- **Owner**: jonstump
- **Repo**: neostation-frontend

#### Projects
- **Default Mode**: per-epic
- **SPEC-0001 Project**: 21 (https://github.com/users/jonstump/projects/21)
- **SPEC-0002 Project**: 22 (https://github.com/users/jonstump/projects/22)
- **SPEC-0003 Project**: 23 (https://github.com/users/jonstump/projects/23)
- **SPEC-0004 Project**: 24 (https://github.com/users/jonstump/projects/24)
- **SPEC-0005 Project**: 25 (https://github.com/users/jonstump/projects/25)
- **SPEC-0006 Project**: 26 (https://github.com/users/jonstump/projects/26)
- **SPEC-0007 Project**: 27 (https://github.com/users/jonstump/projects/27)
- **SPEC-0008 Project**: 28 (https://github.com/users/jonstump/projects/28)
- **SPEC-0009 Project**: 29 (https://github.com/users/jonstump/projects/29)
- **SPEC-0010 Project**: 30 (https://github.com/users/jonstump/projects/30)
- **SPEC-0011 Project**: 31 (https://github.com/users/jonstump/projects/31)
- **SPEC-0012 Project**: 32 (https://github.com/users/jonstump/projects/32)
- **SPEC-0013 Project**: 33 (https://github.com/users/jonstump/projects/33)
- **SPEC-0014 Project**: 34 (https://github.com/users/jonstump/projects/34)
- **SPEC-0015 Project**: 35 (https://github.com/users/jonstump/projects/35)
- **SPEC-0016 Project**: 36 (https://github.com/users/jonstump/projects/36)
- **SPEC-0017 Project**: 37 (https://github.com/users/jonstump/projects/37)
- **SPEC-0018 Project**: 38 (https://github.com/users/jonstump/projects/38)
- **SPEC-0019 Project**: 39 (https://github.com/users/jonstump/projects/39)
- **SPEC-0020 Project**: 40 (https://github.com/users/jonstump/projects/40)
- **SPEC-0021 Project**: 41 (https://github.com/users/jonstump/projects/41)
- **SPEC-0022 Project**: 42 (https://github.com/users/jonstump/projects/42)
- **SPEC-0023 Project**: 43 (https://github.com/users/jonstump/projects/43)
- **SPEC-0024 Project**: 44 (https://github.com/users/jonstump/projects/44)

#### Fork Rules
- This repository is a fork of `misobadev/neostation-frontend`. Never open issues or PRs against upstream, and never push to the `upstream` remote (its push URL is disabled). All issues and PRs go to the fork above.
- SDD artifacts live under `sdd/` (not `docs/`, which is the Jekyll wiki source). For an upstream PR, rebase the feature branch with `git rebase --onto upstream/main main <branch>` so SDD commits drop out; only the maintainer of this fork opens upstream PRs.

#### Working On This Fork

Rules that are not derivable from the code, learned the hard way. They apply to every agent and every model.

- **Every `gh` call passes `--repo jonstump/neostation-frontend`.** Two agents once posted review comments on upstream PRs because the default repo resolved to upstream. Set it with `gh repo set-default jonstump/neostation-frontend` as well, but still pass the flag.
- **PR bodies use `.github/PULL_REQUEST_TEMPLATE.md` verbatim**, every section filled in or marked n/a with a reason. Squash merges pass `--body` carrying the commit trailers; a merge of `upstream/main` is never squashed (a merge commit keeps upstream an ancestor).
- **The `AI-Assisted:` trailer names the model doing the work** (`AI-Assisted: Claude:Fable-5.1`, `AI-Assisted: Claude:Opus-5.5`, …). Never `git commit -s`.
- **Migration slots.** The next free slot is one above the highest `_migrateToVersionNNN` on `main` *and on every open branch*; `lib/data/datasources/CLAUDE.md` has the renumber-and-backfill rule.
- **Test baseline on a macOS host:** `test/ra_dashboard_week_card_test.dart` always fails there (a host font issue), and `test/ra_offline_session_revalidation_test.dart` is flaky (a used-after-dispose race in the test). Everything else must pass. A widget test that taps a control which plays a sound must call `SfxService().setEnabled(false)` in `setUp`, or CI fails with no audio library.
- **Local Flutter may differ from the pin in `.fvmrc`.** `dart format` output can differ between patch versions; CI is the authority.
- **RomM instance details are private.** No library counts, server names, hostnames or screenshots of a real server anywhere that leaves the machine: not in code, tests, fixtures, PR bodies or issues. Grep the diff before pushing.
- **No large native dependencies.** PR #112 (a PDF renderer, ~18 MB of APK) was closed over size despite an approving review. Measure the binary cost of a new dependency or asset set and state it in the PR before asking for review.
- **Findings are batched, not auto-filed.** Finish the work, then present a single list of candidate issues for the maintainer to pick from. Never open an issue unprompted.
- **Worktrees live under `.claude/worktrees/<branch>`.** The main checkout may be on another session's branch: never `checkout` or `pull` there; refresh `main` with `git fetch origin main:main`.
- **Test builds for the device** are the two commits on `test/android-side-by-side` (a `.test` application-id suffix and a stable debug keystore) rebased onto `main` and pushed as a fresh `test/<name>` branch, then `build-and-deploy.yml` dispatched on it; the artifact is per-ABI, `arm64-v8a` for the Nova. The maintainer installs it.
- **Upstream-first branches** (`scripts/fork/new-upstream-branch.sh <branch>`): cut the feature branch from `upstream/main` via the script, build it there, merge into fork `main` afterwards with a **merge commit** (never squash — the branch history must stay an ancestor so the next upstream merge sees identical content on both sides). Gotchas: (1) a worktree off `upstream/main` has upstream's CLAUDE.md — no fork rules, no `sdd/` — hand them to the agent in the prompt, don't copy them in; (2) nothing fork-only lands in an upstream-shaped branch (no `sdd/`, no fork rules in CLAUDE.md, no `HANDOFF*.local.md`, no `test/android-side-by-side` commits); (3) a feature needing fork-only code (e.g. `link_source` from ADR-0001/0004) can't be cut from `upstream/main` — stack it on the upstream-shaped branch carrying the dependency, or ship the dependency first; (4) migration slots still collide — after merging into fork `main`, re-check the version against `lib/data/datasources/CLAUDE.md` (the branch uses upstream's next slot; fork `main` may need a different one); (5) `flutter test` baseline as above; (6) `dart format` may differ from CI by Flutter patch version — CI is the authority.
