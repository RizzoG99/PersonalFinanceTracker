---
name: pft-android-pipeline
description: Route Android tasks from the iOS checkout to the standalone Android pipeline and the shared parity trackers.
---

# Personal Finance Tracker Android handoff

1. Open a checkout of [PersonalFinanceTracker-Android](https://github.com/RizzoG99/PersonalFinanceTracker-Android) and verify that its Git origin points to that repository. Start the task from Android main. Read its root instructions and follow its [Android task pipeline](https://github.com/RizzoG99/PersonalFinanceTracker-Android/blob/main/.agents/skills/pft-android-pipeline/SKILL.md) for planning, tests, review and publication. Use the [Android project context](https://github.com/RizzoG99/PersonalFinanceTracker-Android/blob/main/docs/android/project-context.md) for the repository layout and parity references.
2. Start from the task in the shared [Android Native GitHub Project](https://github.com/users/RizzoG99/projects/3). Use full issue URLs across checkouts. File new Android-only implementation work in the Android repository and use the existing Project.
3. Read the [parity program and milestone trackers (#75)](https://github.com/RizzoG99/PersonalFinanceTracker/issues/75) and the [October 2026 drift tracker (#281)](https://github.com/RizzoG99/PersonalFinanceTracker/issues/281) in the iOS repository. Read iOS source from this repository at the frozen commit named in the task. Use its main branch for the iOS drift comparison.

Continue implementation in the Android checkout once the task URL, parent tracker and frozen iOS commit are recorded.
