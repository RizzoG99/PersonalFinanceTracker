---
name: pft-task-pipeline
description: Take a PersonalFinanceTracker task (GitHub issue, TestFlight feedback, or idea) through analysis, one owner decision, a reviewed plan, red-first scenario tests on iPhone and iPad, implementation, review, and a pull request.
---

# PersonalFinanceTracker task pipeline

Deliver one task end to end with a single human **gate**: the owner decides once, after the brainstorm, and everything after it runs autonomously up to an open pull request. The GitHub issue is the **contract** and the historical record: every step reads it and writes its outcome back to it.

Run the steps in order; each ends on its completion criterion. A later step that finds the contract wrong goes back to the step that owns it rather than working around it.

## Authority

- The gate (step 2) and **escalations** are the only moments for the owner. Escalate only a genuine product question: one whose answer changes what the user sees or can do. Everything technical, decide and record in the Decision log.
- Ask with your structured-question tool (AskUserQuestion in Claude Code). Without one, ask in a plain message and stop until the owner answers.
- Explain options in plain words, defining any jargon with an example, in the owner's language, before asking.
- Creating issues, editing issues, project fields, commits on the task branch, push, and the PR are in scope. Merging, releasing, and TestFlight are not.

## 0. Intake

- GitHub issue: read it with `gh issue view <n> --comments`.
- TestFlight feedback: triage that one report with `$testflight-feedback`.
  - If it files a new issue, continue with that issue.
  - If the report is covered by an existing issue, continue with that issue.
  - If the report is already fixed, stop and report the evidence; there is no task.
- Idea: create the issue from `.github/ISSUE_TEMPLATE/feature.md` (or `bug.md`), title prefix `[iOS]`.

Make sure the issue is on the **iOS Native** project (`gh project item-add 4 --owner RizzoG99 --url <issue>`) with Status, Priority, Area, Evidence set; read field and option ids live (`gh project field-list 4 --owner RizzoG99 --format json`).

Done when exactly one issue holds the task and is on the project.

## 1. Analysis

- **Bug**: find the mechanism. Orient with `graphify query`, then read the code. Use `$diagnosing-bugs` when the cause is uncertain. When the cause looks like an iOS or SwiftUI bug, prove it with a minimal app in the scratchpad that reproduces it outside this project (#358). The fix is then a workaround in the app, and the step ends with a Feedback for Apple drafted for the owner to file.
- **Feature, or a bug that exposes a gap in how a feature is specified**: fill the *Functional analysis* section, which both templates have (in `bug.md` it is optional). Cover prerequisites, affected screens and models, states (empty, error, first run, Hide amounts, locked), data and privacy, and iPhone vs iPad.

Done when the root cause is stated with file:line, or every functional gap is listed as an answered fact or an open question. Set project Evidence to Analyzed.

## 2. Brainstorm and gate

Present 2–3 genuinely different options with pros and cons and a recommendation (for a new or unclear feature, run `$feature-brainstorm` to get there). Propose acceptance **scenarios** S1..Sn, each *Given … when … then …*, observable on screen, on iPhone and iPad, including regressions the fix could cause. If the task depends on unmerged work, also ask how to publish (stacked PRs or one PR). Ask the owner to pick the option and approve the scenarios.

Done when the owner has chosen an option, approved the scenario list, and, for stacked work, chosen how to publish. A stacking found only later is a new escalation.

## 3. Ticket

Rewrite the issue body on the shape of `.github/ISSUE_TEMPLATE/<bug|feature>.md`: keep the report, fill root cause or functional analysis, Decision (with rejected options), the approved scenarios, and a dated Decision log entry. Set the project Status to In Progress.

Done when every template section is filled except Plan and Evidence.

## 4. Plan

Create the worktree and branch (`fix/<n>-<slug>` or `feature/<n>-<slug>`, from `main` unless the task depends on unmerged work). When the session already runs in a fresh worktree, keep it and rename its branch with `git branch -m <name>`. Write the plan to `.plan/<n>.md` in the worktree; `.plan/` is gitignored, so it never gets committed. The plan names:

- each scenario's test: class `<Topic>ScenarioTests`, the steps, the exact element queries, and which scenario is expected to go **red** on today's code;
- every file to change, tagged Create, Modify or Delete, and the change, with no design choice left to the implementer;
- side effects on behaviour that is not under test, and how each is covered or why it is accepted;
- the verification commands.

Read [references/scenario-tests.md](references/scenario-tests.md) before writing the test part.

Done when every scenario maps to a test and every change to a file.

## 5. Plan critique

Review the plan in **rounds** as in [references/critique.md](references/critique.md), which defines the self-review fallback and round limit. Then publish a short plan to the issue's Plan section, plus a Decision log entry for anything the review changed.

Done when the Plan section is published and the last round either was APPROVE or its remaining findings are recorded as decided.

## 6. Red, then green

Iterate on **one pass**: `PFT_SCENARIO_PASSES=<pass> scripts/xcb scenarios <Class>[/<testMethod>]`, with the pass that shows the problem (`iphone:light:large`, `iphone:dark:large`, `iphone:light:accessibility-extra-extra-extra-large`, `ipad:light:large` or `ipad:dark:large`). All five passes run once, when that pass is green.

1. Write the scenario tests and run them on that one pass, on the unchanged code, before any fix. At least one test must go **red** for the reason the task is about. When the scenario matching the report stays green (device-only timing), add a narrower scenario or unit test that goes red on the root cause. Only when no test can go red at all, record why and what evidence replaces it in the Decision log; it goes under the PR's Limitations. Set project Evidence to Fix in progress.
2. Implement. Use `$swiftui-pro` for UI changes.
3. Rerun that one pass until it is green, then run `scripts/xcb scenarios <Class>` once for all five. If a pass fails there, iterate on that pass alone before the next full run. Each new accessibility finding is either caused by the change (fix it) or pre-existing (file an issue per cause, then add an exact-label entry to `knownAccessibilityIssues`).

Done when `scripts/xcb scenarios <Class>` reports `"result": "Passed"`, every pass's `passed` plus `skipped` equals its `total`, `flaky` is empty, and every planned scenario has its `S<k>-<Topic>-…` screenshot in every pass it doesn't skip on purpose. A missing test method only shrinks `total`, so the screenshots are what prove every scenario ran.

## 7. Visual review

Open the screenshots in `.build/scenarios/shots/` for every scenario: iPhone light, dark and AX-XXXL, and iPad light and dark, less the passes a scenario skips on purpose. Check each against its *then*, plus:

- app-theme consistency in light and dark;
- nothing clipped or overlapping at large text sizes;
- the iPad layout;
- the contrast reports (`S*-contrast-*.txt`): report-only, but flag anything this change made worse.

Done when every scenario screenshot was checked, each problem is fixed or recorded, and `scripts/xcb shots-diff --accept` has made the reviewed run the baseline.

## 8. Code review

Review the diff in rounds as in [references/critique.md](references/critique.md), including its fallback when the critic is unavailable. After every fix, rerun the affected tests on one pass. Once the last round is done, and only if code or tests changed since step 6:
- run `scripts/xcb scenarios <Class>` for all five passes;
- run `scripts/xcb shots-diff` and repeat step 7 for every screenshot it lists under `review`.

Done when the last round was APPROVE on the final diff, or its remaining findings are recorded as decided.

## 9. Full verification and PR

1. Full verification runs in the cloud, on the PR: `CI` runs `scripts/xcb test`, and `Scenarios` runs the regression over every scenario class (step 4 reads both). The Mac runs only step 6's class: the regression takes over two hours here and blocks every other worktree. Edit no code or test after the last five-pass run; if one changes, repeat that run.
2. Add the `CHANGELOG.md` Unreleased bullet for a visible change.
3. Commit, push, and open the PR by following `$pft-pr-lifecycle` (its publish reference), with `Closes #<n>`. The Evidence table lists each scenario: red before or not, green after, and which screenshots were reviewed.
4. Stay on the task until the PR's `CI` and `Scenarios` runs end. `Scenarios` is one job per pass, on the runner's older iOS: about an hour, and not a required check. Wait for them in the background (`gh run watch <run-id> --exit-status`, or the app's PR monitor when the session has one), then fetch each scenario pass's summary, screenshots and reports with `gh run download <run-id>`. **Triage** every failure, every `flaky` entry and every `S*-dynamictype-*.txt` report yourself, without asking the owner:
   - a GitHub Actions spending-limit block before job startup: follow the [local verification and merge exception](../pft-pr-lifecycle/references/publish.md#github-actions-spending-limit-exception);
   - a `CI` failure, or one in the task's scenarios, or one caused by the change: fix it, then rerun from step 6;
   - an unrelated failure that repeats on `gh run rerun <run-id> --failed`: a defect on that iOS version. File it (below);
   - a failure gone on rerun, and every `flaky` entry: list it under the PR's Limitations;
   - a Dynamic Type report: these findings don't fail on the runner, because that audit now and then reports every element on a screen. The same few labels on several passes are a defect: file it. Many labels on one test in one pass (a report stops at 20 lines) are that noise: leave them.

   To file a defect: search the open issues first (`gh issue list --search`) and add the evidence to a match instead of duplicating it. Otherwise create it from `.github/ISSUE_TEMPLATE/bug.md` with the run, the passes and the finding text, put it on the project as in step 0, and link it under Limitations. For an audit finding, also add its `knownAccessibilityIssues` entry to the PR: the one edit allowed after step 1's runs.
5. Fill the issue's Evidence section (PR, commit, counts, what was not reproduced or not automated). Set project Evidence to Verified only when every scenario passed on every pass it doesn't skip on purpose, without a retry (none of the task's scenarios in `flaky`) and its screenshots were reviewed. An unrelated flaky test doesn't block Verified; it goes under Limitations. Otherwise leave it at Fix in progress and say why.

Done when `CI` has passed or the spending-limit exception is documented, the `Scenarios` run has ended, and the issue's Evidence names the PR and the run. Triage every failure from a job that ran, every `flaky` entry, and every Dynamic Type report as above.

## Report

Summarise for the owner, in their language:
- the PR and the issues touched or filed;
- each scenario's before/after;
- the review rounds, who ran them, and their verdicts;
- every limitation: anything not reproduced, not automated, or flaky.
