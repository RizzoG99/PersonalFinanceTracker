# CLAUDE.md

## Agent Setup

This repository is configured for both Claude Code and Codex.

- Claude Code reads this `CLAUDE.md`.
- Codex reads `AGENTS.md`.
- Shared project skills live canonically in `.agents/skills`.
- `.claude/skills` and `.codex/skills` contain relative symlinks for native discovery. Edit only `.agents/skills`; when adding a shared skill, add a symlink for each supported agent.
- Keep shared project facts aligned between this file and `AGENTS.md`; keep tool-specific instructions in the file for that tool.

Issue bodies follow `.github/ISSUE_TEMPLATE/{bug,feature}.md`.

For every new or materially changed user-facing view, use `$swiftui-pro` before implementation. Inspect the two closest existing screens/components and follow its `references/design.md` preflight and quality gate. Do not call UI work complete without checking app-theme consistency, relevant UI states, light/dark appearance, compact and wide layouts, accessibility Dynamic Type, and VoiceOver semantics. Report any check that could not be run.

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
- **Before merging with red CI**, read the log of every failed job. Bypass it only if no runner was available, the job was cancelled, or the same failure is confirmed on `main`, and local tests pass. Compile errors always block: CI's Xcode version can reject code that builds locally. State the cause in the PR. For spending-limit failures, follow the exception in `.agents/skills/pft-pr-lifecycle/references/publish.md`.
- `.swiftformat` is whitespace-only on purpose (default rules would rewrite most files); keep it that way.
- Shared scripts in `.claude/hooks`: `git-guard.sh` blocks commits on `main` in the primary checkout, bad branch names, `gh pr create` without a changelog change (`PFT_SKIP_CHANGELOG=1` to skip), and AI attribution in commits/PRs/comments; `graphify-update.sh` refreshes the graph on Stop. Claude Code wires these in `.claude/settings.json`; Codex enables them through `.codex/config.toml` and `.codex/hooks.json`, with user approval through `/hooks`. Claude Code also runs `swiftformat` on edited Swift files through a PostToolUse hook.

## Branch Naming

Git-flow style, always: `feature/<slug>`, `fix/<slug>`, `chore/<slug>` —
prefix with the issue number when one exists (`fix/148-bulk-category-select-all`,
`feature/47-category-type-uniqueness`). This applies to worktree branches too:
when creating a worktree (`EnterWorktree` or `git worktree add`), name the
branch by what it does, never `worktree-<anything>` — that's a directory
name, not a branch name, and it has slipped in repeatedly.

## Build & Development Commands

**Use the `xcodebuild` CLI. It is the default for agents.** The Xcode MCP is optional and has three failure modes that cost real time:

- A **crashed test** leaves the MCP waiting forever — no exit code, no timeout. The agent gets stuck polling.
- It **requires Xcode open and connected**. The CLI is headless.
- With **worktrees**, `tabIdentifier` gets reassigned between windows and the MCP silently builds the *wrong worktree*.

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

`scripts/xcb test` prints only a JSON summary (counts, failed test names, messages); the full log goes to `.build/test.log`. Read that file only when the summary is not enough.

**Verify UI work with scenario tests.** `scripts/xcb scenarios [UITestClass]` runs `ScenarioTestCase` subclasses on iPhone and iPad. With no class it runs every `*ScenarioTests` class, which is the regression run: over two hours here, so leave it to the `Scenarios` workflow, which runs it on each PR as five parallel jobs on the runner's older iOS (not a required check). It prints a JSON summary, and screenshots land in `.build/scenarios/shots/` for review. The mechanics live in `ScenarioTestCase.swift` and the script.
- **While iterating, run one pass and only the tests you need**: `PFT_SCENARIO_PASSES=iphone:light:large scripts/xcb scenarios <Class>/<testMethod>`, on the device and appearance that show the problem. Run a class on all five passes once, before the PR. The simulator stays booted between one-pass runs, which saves about two minutes of cold start.
- A pass may skip a test on purpose (`skipInDark`, `skipInLargeText`, iPad-only): a good pass has `passed + skipped == total`.
- Scenario tests are XCTest, because XCUITest requires it. The Swift Testing rule covers unit tests only.
- They skip themselves under plain `scripts/xcb test`, including in the `CI` workflow. Only `scripts/xcb scenarios` runs them.
- A failed test is retried once. One that passes on retry keeps `result` at `Passed`, but the summary lists it under `flaky` with its first failure. Report every `flaky` entry, for example in the PR's Limitations. `HarnessRetryProbe` checks this mechanism.
- A pre-existing accessibility finding gets its own GitHub issue first, then an entry in `knownAccessibilityIssues` that points to it.
- Check launch-state changes through a scenario test. `simctl launch` renders a blank screen once a PIN is set.
- `scripts/xcb shots-diff [baseline-dir]` is triage for re-reviews: JSON listing the PNGs that changed since the last accepted review, with before/after crops in `.build/scenarios/diff/`. Assertions stay the gate. Run `scripts/xcb shots-diff --accept` once you have reviewed a run, or pass another checkout's `.build/scenarios/shots` as the baseline.

**One shell command per Bash call.** Approval is decided per command, and a chain passes only when every piece does; `$(...)`, heredocs and a `cd` outside the working directories always ask the owner. Run each command from the worktree root, with paths instead of `cd`, and send independent commands as parallel tool calls. Put multi-step logic in a script in the scratchpad and run it with one `bash <script>`. Read and edit files with Read/Edit/Write. Plain commands are what the allow rules in `.claude/settings.json` match. Read another branch's files with `git show <branch>:<path>`, not from its worktree.

**Run builds and tests in the background** (`run_in_background: true`). You are resumed when the command exits, so don't poll. A full test run takes several minutes and will otherwise eat a foreground timeout.

**One simulator run at a time, machine-wide.** `scripts/xcb test` and `scenarios` take a kernel `flock` on `/tmp/pft-xcb-simulator.lock`. A run started from another worktree waits for it ("waiting for another simulator run…"). Don't kill a waiting run, and never delete the file. The lock is released when the holder's processes exit, however they exit. `test` shuts its simulator down afterwards if the run booted it. Both commands list other booted simulators, which hold memory, but they never shut those down.

Notes:
- **Everything is per-worktree, no configuration.** `-derivedDataPath .build` is relative, so each worktree gets its own build tree (`.build/` is gitignored), and the script creates its own simulator named `pft-<worktree-dir>` on first use, so concurrent agents never share a device. `PFT_SIM_UDID=<udid>` overrides it.
- **Never hardcode a simulator OS version.** `simctl`'s runtime *identifier* is rounded (`iOS-26-4`) while its real version is `26.4.1`, and a bare `name=iPhone 17` destination expands to `OS:latest`, which can resolve to a runtime that has no such device. The script targets the device by UDID, which avoids both. If you write a destination by hand, get it from `xcodebuild -showdestinations`, never from `simctl list devices`.
- **Never call MCP tool names as Bash commands.** `mcp__xcode__BuildProject` is not a shell command.

**Note**: The project is primarily developed in Xcode. Open `PersonalFinanceTraker/PersonalFinanceTraker.xcodeproj` to work in the IDE.

## Project

- Personal Finance Tracker is a SwiftUI iOS app for income, expense, budget, insight, import/export, and security workflows.
- Deployment target: iOS 26.0.
- Stack: Swift (Swift 5 language mode, `SWIFT_VERSION = 5.0`), SwiftUI, SwiftData, MVVM.
- Third-party packages currently include ZIPFoundation and CoreXLSX.
- Source root: `PersonalFinanceTraker/PersonalFinanceTraker`.
- Unit tests: `PersonalFinanceTraker/PersonalFinanceTrakerTests`.
- UI tests: `PersonalFinanceTraker/PersonalFinanceTrakerUITests`.

## Gotchas

- **Typo**: Directory is `PersonalFinanceTraker` (missing 'c' in Tracker)
- **Amounts**: expenses stored as **negative** `Decimal`; convert to `Double` for display only
- **Currency**: the base currency is a user setting (`app_base_currency`, chosen in Profile); EUR is the fallback in `CurrencyService`
- **Testing**: Swift Testing (`@Test`, `#expect`), NOT XCTest; `@testable import PersonalFinanceTraker`
- **Stored schema**: every change to a stored `@Model` property or to the model list needs a new `VersionedSchema`, a `MigrationStage` and an on-disk test in `SchemaMigrationTests`; the steps are in `Models/AppSchema.swift`. Never edit a released version
- **Sample data**: `SampleData.populateModelContext()` — use in previews and tests
- **Search & filters**: live in the Activity tab — text search via `.searchable`, plus type/category/date/amount/recurring filter chips (`FilterChipsView`); filter semantics in `SearchFilters.matches` (`Models/TransactionRepository.swift`), covered by `SearchTests`

## graphify

Graphify generates a local knowledge graph at `graphify-out/`. The directory is ignored by Git and belongs to the worktree that generated it; never stage, commit, or share it between worktrees.

Rules:
- For codebase questions, first run `graphify query "<question>"` when `graphify-out/graph.json` exists. Use `graphify path "<A>" "<B>"` for relationships and `graphify explain "<concept>"` for focused concepts. These return a scoped subgraph, usually much smaller than `GRAPH_REPORT.md` or raw grep output.
- If `graphify-out/wiki/index.md` exists, use it for broad navigation instead of raw source browsing.
- Read `graphify-out/GRAPH_REPORT.md` only for broad architecture review or when query/path/explain do not surface enough context.
- On a fresh worktree without a graph, use `rg` for initial navigation or generate the graph locally.
- After modifying code, run `graphify update .` to keep the graph current (AST-only, no API cost). The update must leave Git status unchanged.
- Graphify results describe the checkout that generated them and may be stale after switching branches or commits.
