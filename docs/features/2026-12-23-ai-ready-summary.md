# Feature: AI-ready financial summary

Issue: [#510](https://github.com/RizzoG99/PersonalFinanceTracker/issues/510). Wider AI integration: [#511](https://github.com/RizzoG99/PersonalFinanceTracker/issues/511).

## Decision summary
From Settings, the user previews a short text summary of their finances, adjusts which names it shows, then copies or shares it with an AI assistant of their choice. It opens with a ready-made request for a general check-up: "How am I doing, and what could I improve?"

This direction won because it answers that question with the least work, works with any assistant, needs no server, and lets the user read exactly what leaves the device.

## Rejected directions
- **Start from the question** (pick a question, export only the data it needs): every question is another version to design and verify. Can be added on top later.
- **Monthly report inside the app**: much larger, and may repeat existing charts and insights.
- **Percentages instead of amounts**: hides income but makes the advice vague. Offering both means two versions to build and verify.
- **Names hidden by default**: safer, but the AI understands less. The owner chose visible names with a warning.
- **Recurring item names visible by default**: ruled out by the cold read. A recurring rule has no name of its own, only a note, which can be raw bank text.
- **Including the health score**: ruled out by the cold read. It is the app's own formula, and it gives full budget marks to users with no budgets.

## Problem and outcome
Someone who wants an AI's opinion on their finances can only share the CSV/XLSX export today. It exposes every date, exact amount and note, and lacks recurring rules, budgets, goals and trends.

Outcome: the user gets specific, useful advice without handing over a list of their transactions.

## User experience
1. Settings → "Summary for AI".
2. The preview shows the exact text and a warning: check the names before sharing; amounts are rounded but still show roughly how much you earn.
3. The user hides personal names one by one or all at once, and can add the name to individual recurring items.
4. Copy or Share. The result matches the preview exactly.
5. If the user changed any name choice, the app asks whether to remember the choices for next time.

Illustrative content (invented figures):

```text
Analyse these finances: how am I doing, and what could I improve?
Amounts rounded to the nearest €10. Based on 6 complete cycles.

TREND          income   expenses   savings
Cycle 1         1,850      1,620       230
...
CATEGORIES (average per cycle)
Restaurants     310, rising, budget 250
Category 1      180, stable
Other expenses   90
PLANNED
Home            monthly, about 800, next: January
GOALS
Holiday         600 of 1,500, by June
```

## Key states and edge cases
- **No complete cycle yet:** explain when the summary will be available; produce no file.
- **Fewer than 6 complete cycles:** use those available and state how many.
- **Hide amounts on:** the preview masks amounts; copy and share stay unavailable until the user reveals them.
- **Hidden name:** replaced everywhere by a stable placeholder ("Goal 1", "Category 1"), including recurring goal transfers.
- **Choices remembered:** names created since then are visible by default, so the preview marks them as new.
- **Categories with 1 or 2 transactions in the period:** grouped into "Other expenses", except recurring ones.
- **Amounts under €10:** shown as "less than €10".

## MVP
- One check-up summary as Markdown text, with the request at the top. The request tells the AI to start from the user's budgets, suggest realistic changes and, when a name is hidden, not ask what it stands for
- Last 6 complete pay cycles: income (recurring and other shown separately), expenses, savings and trend
- Spending per category, with budget where one is set
- Planned income and expenses: category, cadence, rounded amount, next due month; items with no payment in the covered cycles are marked as not included in the averages
- A line saying the account balance is not included, and a preview hint that the user can add it by hand in the AI chat
- Goals: name, rounded target and progress, deadline month
- Preview, name controls, copy and share

## Non-goals
- Individual transactions, transaction notes (unless the user adds a recurring item's name), exact dates
- User, travel and credit card names, card digits, internal IDs
- Health score
- Calling an AI service, or showing its answers in the app
- Changes to the CSV/XLSX export; importing the summary back

## Product decisions
- **Visible names, with a warning:** the AI needs them to be useful. The UI must therefore never call the summary anonymous or free of personal details.
- **Recurring items by category, name opt-in per item:** keeps "no note leaves without your choice" true.
- **Complete cycles only:** a partial cycle looks like a drop in spending, and a short history must not be diluted.
- **Remembering is the user's choice:** asked, never automatic. Choices stay on the device, outside the backup (which holds neither categories nor goals), and "Delete all data" removes them.
- **Other currencies:** converted with the app's own conversion so figures match the rest of the app, added up, then rounded. The text names the converted currencies and calls the rates indicative.
- **Grouping small categories:** a one-transaction total reveals that transaction. Accepted cost: a large one-off loses its category.

## Technical considerations
Confirmed in code:
- `RecurrenceRule` has `note` and `category` but no name. `RecurrenceRuleSnapshot.title` shows the note, falling back to the category. `RecurrenceDetector` copies the most common raw note into suggested rules.
- `StatisticalAverageService` always divides by 6 months, so it understates users with a shorter history. Do not reuse it here.
- `FinancialHealthService` gives full adherence points when there are no budgets, and matches budgets with "category contains budget name".

Reported by the cold read, to check when planning:
- `BudgetProgressService` matches category names exactly but does not convert currencies; `CurrencyService` uses fixed rates.
- `MonthlyRecap` and `CycleSummaryService` already skip incomplete cycles and exclude goal transfers, so they are the better starting point.
- Categories have no built-in/custom flag; comparing with the default names is the only test available.
- Goal transfers store "→ goal name" as their category text. Resolve them through `goalId`.

Proposals:
- One pure builder produces the whole text, independent of the Settings screen, so #511 can reuse it.
- Key name choices by goal or category identity, not by row or text.
- Store remembered choices locally, as `DismissedRecurrencePatterns` already does, and clear them in `DataWipeService`.

## Success signals
- With realistic data, Claude and ChatGPT give specific advice and do not misread the figures.
- A hidden name appears nowhere in the final text (automated test).
- Testers share the summary without editing the text by hand.

## Open questions
None at concept level. Up-to-date exchange rates are tracked in [#513](https://github.com/RizzoG99/PersonalFinanceTracker/issues/513).

## Where to start
Write one summary by hand with invented but realistic figures, try it in Claude and ChatGPT, and adjust the content before building anything.

- **Claude Sonnet, 2026-12-23:** found all four planted issues and invented no data, with two small arithmetic slips. It led to the income split, the "not included in the averages" mark and the balance line. Not a clean run: connectors were active, and possibly a personal-finance plugin.
- **ChatGPT, 2026-12-23:** found three of the four issues in full and invented no data. It proposed cuts well below the user's own budget and asked what the hidden category contained, which led to the two instructions in the request (not tested yet).

Next: repeat both tests with the text the app really generates.
