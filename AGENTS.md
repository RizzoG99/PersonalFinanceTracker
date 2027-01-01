# AGENTS.md

## Project

Personal Finance Tracker is a SwiftUI iOS app for income, expense, budget, insight, import/export, and security workflows.

- Open `PersonalFinanceTraker/PersonalFinanceTraker.xcodeproj` in Xcode for normal development.
- The app directory and target are intentionally spelled `PersonalFinanceTraker` with one `c`.
- Deployment target is iOS 26.0.
- Language and UI stack: Swift (Swift 5 language mode, `SWIFT_VERSION = 5.0`), SwiftUI, SwiftData, MVVM.
- Tests use Swift Testing (`@Test`, `#expect`) with `@testable import PersonalFinanceTraker`.
- Third-party packages currently include ZIPFoundation and CoreXLSX.
- Stored schema: every change to a stored `@Model` property or to the model list needs a new `VersionedSchema`, a `MigrationStage` and an on-disk test in `SchemaMigrationTests`; the steps are in `Models/AppSchema.swift`. Never edit a released version.

## Codex Workflow

- Read this file before making changes; Claude Code reads `CLAUDE.md`, which should stay aligned with these project facts.
- Shared project skills live canonically in `.agents/skills`; `.codex/skills` and `.claude/skills` contain relative symlinks for native discovery. Edit only the canonical copy and add a symlink for each supported agent when adding a skill.
- Use the shared project skills when the task matches them:
  - `$swiftui-pro`: SwiftUI code writing, review, architecture, performance, accessibility.
  - `$feature-brainstorm`: interactive product brainstorming and concise handoff docs.
  - `$ux-audit`: screenshot-based mobile UX/UI audits.
  - `$graphify`: codebase architecture, relationships, and knowledge graph tasks.
  - `$diagnosing-bugs`: feedback-loop-first diagnosis for uncertain bugs and performance regressions.
  - `$performance-audit`: audit-only, project-wide performance investigations with persistent findings and independent validation.
  - `$performance-profiling`: bound one specific iOS slowness complaint, instrument it, and analyze saved Instruments runs.
  - `$retro`: user-invoked retrospective that proposes evidence-backed environment improvements.
  - `$writing-for-agents`: creation and maintenance of skills and agent-facing steering docs.
  - `$pft-pr-lifecycle`: user-invoked delivery from issue/worktree through verified PR and authorized cleanup.
  - `$testflight-feedback`: user-invoked triage of unresolved TestFlight feedback into GitHub issues, merged comments, or an already-fixed report.
  - `$pft-task-pipeline`: user-invoked end-to-end delivery of one task. It has one owner gate after the brainstorm, then a critic-reviewed plan, red-first scenario tests on iPhone and iPad, a code review, and a PR. Issue bodies follow `.github/ISSUE_TEMPLATE/{bug,feature}.md`.
  - `$pft-android-pipeline`: the Android twin of `$pft-task-pipeline`. It drives a parity capability or gap through a frozen-iOS analysis, one owner gate, red-first emulator tests, and a parity verdict. Issue bodies follow the capability template in #75.
- Prefer `rg` and graphify queries before broad source browsing.
- Run one shell command per call from the worktree root, with paths instead of `cd`; put multi-step logic in a scratch script run with one `bash <script>`. Plain commands are what approval rules can match, so they run without asking the owner. Read another branch's files with `git show <branch>:<path>`, not from its worktree. This rule wins over the generated RTK block at the end of this file: don't chain commands, and use the `rtk` prefix only when `rtk` is on the PATH and you don't need the raw output.
- Preserve unrelated user changes in the working tree.
- Keep implementation scoped to the relevant feature folder, model, utility, and test files.
- For every new or materially changed user-facing view, use `$swiftui-pro` before implementation, inspect the two closest existing screens/components, and follow its `references/design.md` preflight and quality gate.
- Do not call UI work complete without checking app-theme consistency, relevant UI states, light/dark appearance, compact and wide layouts, accessibility Dynamic Type, and VoiceOver semantics. Report any check that could not be run.

## Changelog

Before opening a PR for a user-facing feature or fix, append one bullet to the
`## Unreleased` section of `CHANGELOG.md`, in plain language a tester would
understand (what changed for them, not implementation detail). Skip it only
for changes with no visible effect (refactors, tooling, tests).

`scripts/xcb release-notes` sends that section to TestFlight as "What to
Test" and archives it under the shipped build number — the changelog is the
only source for that, so a skipped bullet means testers get no notes.

## Automation

- CI (`.github/workflows`): `ci.yml` runs `scripts/xcb test` on PRs and fails unless tests actually ran; `scenarios.yml` runs the scenario regression on PRs that touch the app, one job per pass; `changelog.yml` requires a `CHANGELOG.md` change on `feature/*`/`fix/*` PRs (`no-changelog` in the PR body opts out); `deps.yml` opens an issue when ZIPFoundation or CoreXLSX has a newer release.
- `.swiftformat` is whitespace-only on purpose (default rules would rewrite most files); keep it that way.
- Codex enables repository hooks in `.codex/config.toml`; `.codex/hooks.json` reuses `.claude/hooks/git-guard.sh` before Bash commands and `.claude/hooks/graphify-update.sh` on Stop. Review and trust them through `/hooks` after adding, moving, or changing their definitions. Swift formatting remains a Claude Code hook.

## Branch Naming

Git-flow style, always: `feature/<slug>`, `fix/<slug>`, `chore/<slug>` —
prefix with the issue number when one exists (`fix/148-bulk-category-select-all`,
`feature/47-category-type-uniqueness`). This applies to worktree branches too:
name the branch by what it does, never `worktree-<anything>` — that's a
directory name, not a branch name.

## Build And Test

Use the `xcodebuild` CLI by default. The Xcode MCP hangs forever on a crashed test, requires Xcode open and connected, and silently builds the wrong worktree when `tabIdentifier` gets reassigned.

```bash
scripts/xcb build
scripts/xcb test
scripts/xcb test -only-testing:PersonalFinanceTrakerTests/SearchTests
scripts/xcb scenarios HarnessSmokeScenarioTests   # acceptance-scenario UI tests, iPhone + iPad
scripts/xcb shots-diff   # which scenario screenshots changed since the last accepted review
scripts/xcb which-sim    # print this worktree's simulator name + UDID
scripts/xcb clean-sims   # delete leftover "Clone N of ..." simulators
scripts/xcb delete-sim   # drop this worktree's dedicated simulators
```

- `scripts/xcb test` prints only a JSON summary; the full log goes to `.build/test.log`.
- **Verify UI work with scenario tests.** `scripts/xcb scenarios [UITestClass]` runs `ScenarioTestCase` subclasses on iPhone and iPad. With no class it runs every `*ScenarioTests` class, which is the regression run: over two hours here, so leave it to the `Scenarios` workflow, which runs it on each PR as five parallel jobs on the runner's older iOS (not a required check). It prints a JSON summary, and screenshots land in `.build/scenarios/shots/` for review. The mechanics live in `ScenarioTestCase.swift` and the script.
  - **While iterating, run one pass and only the tests you need**: `PFT_SCENARIO_PASSES=iphone:light:large scripts/xcb scenarios <Class>/<testMethod>`, on the device and appearance that show the problem. Run a class on all five passes once, before the PR. The simulator stays booted between one-pass runs, which saves about two minutes of cold start.
  - A pass may skip a test on purpose (`skipInDark`, `skipInLargeText`, iPad-only): a good pass has `passed + skipped == total`.
  - Scenario tests are XCTest, because XCUITest requires it. The Swift Testing rule covers unit tests only.
  - They skip themselves under plain `scripts/xcb test`, including in the `CI` workflow. Only `scripts/xcb scenarios` runs them.
  - A failed test is retried once. One that passes on retry keeps `result` at `Passed`, but the summary lists it under `flaky` with its first failure. Report every `flaky` entry, for example in the PR's Limitations. `HarnessRetryProbe` checks this mechanism.
  - A pre-existing accessibility finding gets its own GitHub issue first, then an entry in `knownAccessibilityIssues` that points to it.
  - Check launch-state changes through a scenario test. `simctl launch` renders a blank screen once a PIN is set.
  - `scripts/xcb shots-diff [baseline-dir]` is triage for re-reviews: JSON listing the PNGs that changed since the last accepted review, with before/after crops in `.build/scenarios/diff/`. Assertions stay the gate. Run `scripts/xcb shots-diff --accept` once you have reviewed a run, or pass another checkout's `.build/scenarios/shots` as the baseline.
- Run builds and tests in the background and poll for completion; a full run takes several minutes.
- One simulator run at a time, machine-wide. `scripts/xcb test` and `scenarios` take a kernel `flock` on `/tmp/pft-xcb-simulator.lock`. A run started from another worktree waits for it ("waiting for another simulator run…"). Don't kill a waiting run, and never delete the file. The lock is released when the holder's processes exit, however they exit. `test` shuts its simulator down afterwards if the run booted it. Both commands list other booted simulators, which hold memory, but they never shut those down.
- Everything is per-worktree with no configuration: `-derivedDataPath .build` is relative (`.build/` is gitignored), and the script creates a simulator named `pft-<worktree-dir>` on first use so concurrent agents never share a device. `PFT_SIM_UDID=<udid>` overrides it.
- Never hardcode a simulator OS version. `simctl`'s runtime identifier is rounded (`iOS-26-4`) while the real version is `26.4.1`, and a bare `name=iPhone 17` destination expands to `OS:latest`, which can resolve to a runtime with no such device. The script targets the device by UDID. Hand-written destinations should come from `xcodebuild -showdestinations`.
- The Xcode MCP stays available for when Xcode is already open on a single checkout. Claude tool names: `mcp__xcode__BuildProject`, `mcp__xcode__RunAllTests`, `mcp__xcode__RunSomeTests`, `mcp__xcode__GetBuildLog`, `mcp__xcode__GetTestList`; load deferred schemas first and verify the tab identifier with `mcp__xcode__XcodeListWindows`, matching on `WorkspacePath`.
- Do not invoke MCP tool names as shell commands.

## App Conventions

- Expenses are stored as negative `Decimal`; income is positive.
- Convert money to `Double` only at display or chart boundaries.
- The base currency is a user setting (`app_base_currency`, chosen in Profile); EUR is the fallback in `CurrencyService`.
- Use `SampleData.populateModelContext()` in previews and tests.
- Default categories have plain names, with a separate icon and color. Some names, such as imported ones, can start with an emoji; display them with `removingLeadingEmoji`.
- Search and filters live in the Activity tab:
  - `.searchable` handles text search.
  - Type/category/date/amount/recurring filter chips live in `FilterChipsView`.
  - Filter semantics live in `SearchFilters.matches` in `Models/TransactionRepository.swift`.
  - Coverage lives in `SearchTests`.

## Architecture Map

- App entry/composition: `PersonalFinanceTraker/PersonalFinanceTraker/App`
- Features: `PersonalFinanceTraker/PersonalFinanceTraker/Features`
- Models and repositories: `PersonalFinanceTraker/PersonalFinanceTraker/Models`
- Services and helpers: `PersonalFinanceTraker/PersonalFinanceTraker/Utilities`
- Unit tests: `PersonalFinanceTraker/PersonalFinanceTrakerTests`
- UI tests: `PersonalFinanceTraker/PersonalFinanceTrakerUITests`
- Feature ideas and handoff docs: `docs/features`
- Implementation plans/specs: `docs/superpowers`

## graphify

Graphify generates a local knowledge graph at `graphify-out/`. The directory is ignored by Git and belongs to the worktree that generated it; never stage, commit, or share it between worktrees.

- For codebase questions, first run `graphify query "<question>"` when `graphify-out/graph.json` exists.
- Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts.
- If `graphify-out/wiki/index.md` exists, use it for broad navigation instead of raw source browsing.
- Read `graphify-out/GRAPH_REPORT.md` only for broad architecture review or when query/path/explain does not surface enough context.
- On a fresh worktree without a graph, use `rg` for initial navigation or generate the graph locally.
- After modifying code, run `graphify update .` if graphify is available and the user has not asked to skip it. The update must leave Git status unchanged.
- Graphify results describe the checkout that generated them and may be stale after switching branches or commits.


<!-- headroom:rtk-instructions -->
# RTK (Rust Token Killer) - Token-Optimized Commands

When running shell commands, **always prefix with `rtk`**. This reduces context
usage by 60-90% with zero behavior change. If rtk has no filter for a command,
it passes through unchanged — so it is always safe to use.

## Key Commands
```bash
# Git (59-80% savings)
rtk git status          rtk git diff            rtk git log

# Files & Search (60-75% savings)
rtk ls <path>           rtk read <file>         rtk grep <pattern>
rtk find <pattern>      rtk diff <file>

# Test (90-99% savings) — shows failures only
rtk pytest tests/       rtk cargo test          rtk test <cmd>

# Build & Lint (80-90% savings) — shows errors only
rtk tsc                 rtk lint                rtk cargo build
rtk prettier --check    rtk mypy                rtk ruff check

# Analysis (70-90% savings)
rtk err <cmd>           rtk log <file>          rtk json <file>
rtk summary <cmd>       rtk deps                rtk env

# GitHub (26-87% savings)
rtk gh pr view <n>      rtk gh run list         rtk gh issue list

# Infrastructure (85% savings)
rtk docker ps           rtk kubectl get         rtk docker logs <c>

# Package managers (70-90% savings)
rtk pip list            rtk pnpm install        rtk npm run <script>
```

## Rules
- In command chains, prefix each segment: `rtk git add . && rtk git commit -m "msg"`
- For debugging, use raw command without rtk prefix
- `rtk proxy <cmd>` runs command without filtering but tracks usage
<!-- /headroom:rtk-instructions -->
