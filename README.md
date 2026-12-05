# Personal Finance Tracker · iOS

A personal finance app for tracking income and expenses, understanding spending patterns, and staying on top of your finances.

**Requirements:** iOS 26+

## Android and cross-platform parity

Android development lives in the private [PersonalFinanceTracker-Android repository](https://github.com/RizzoG99/PersonalFinanceTracker-Android). Start with its [project context](https://github.com/RizzoG99/PersonalFinanceTracker-Android/blob/main/docs/android/project-context.md) for the checkout, CI and parity workflow.

The [Android Native GitHub Project](https://github.com/users/RizzoG99/projects/3) tracks work across both repositories. This iOS repository hosts the [parity program and milestone trackers (#75)](https://github.com/RizzoG99/PersonalFinanceTracker/issues/75) and the [October 2026 drift tracker (#281)](https://github.com/RizzoG99/PersonalFinanceTracker/issues/281).

---

## Features

- **Dashboard** — total balance, income/expense summary for the current pay cycle, and recent transactions
- **Activity** — full transaction list with grouped history, live search with type/date/amount filters, and swipe-to-delete with undo
- **Insights** — health score, spending forecast, goal pockets, habit insights, category trends and charts
- **Categories** — customizable categories with icons and colors
- **Add / Edit transactions** — quick entry sheet with category, amount, date, and notes
- **Import / Export** — CSV and Excel import with column & category mapping; CSV/Excel export
- **Security** — Face ID / Touch ID and PIN lock; PIN-confirmed delete-all-data
- **Profile** — pay cycle configuration and personal info

## Screenshots

| Dashboard | Activity | Insights | Add transaction |
|---|---|---|---|
| ![Dashboard](docs/screenshots/iphone/light/01-dashboard.png) | ![Activity](docs/screenshots/iphone/light/02-activity.png) | ![Insights](docs/screenshots/iphone/light/04-insights.png) | ![Add transaction](docs/screenshots/iphone/light/05-add-transaction.png) |

Dark mode and the iPad sidebar layout are in [`docs/screenshots/`](docs/screenshots).
Regenerate the whole set with `scripts/screenshots` (add `--ipad` for the iPad pass).

## Tech Stack

| Layer | Technology |
|---|---|
| Language | Swift 6 |
| UI | SwiftUI |
| Persistence | SwiftData |
| Architecture | MVVM |
| Tests | Swift Testing |

## Work in Progress

- iCloud sync
- Budgeting / spending limits
- Recurring transactions
- Home-screen widgets

## Development

Open `PersonalFinanceTraker/PersonalFinanceTraker.xcodeproj` in Xcode. Build and run on a simulator or device running iOS 26+.

To install a separate testing copy alongside your personal app, select the **PersonalFinanceTraker-TEST** scheme. See [TEST app setup and performance fixture](docs/development/test-app.md).

> **Note:** The project directory is spelled `PersonalFinanceTraker` (one 'c') — this is a known typo carried throughout the Xcode project.
