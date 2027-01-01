//
//  ScenarioTestCase.swift
//  PersonalFinanceTrakerUITests
//
//  Base class for acceptance-scenario tests: one test per scenario (S1..Sn) from the
//  GitHub issue, run on iPhone and iPad. Assertions are the pass/fail gate; the
//  screenshots from `shoot` are kept for agent review, never compared pixel by pixel.
//
//  XCTest, not Swift Testing: XCUITest only runs on XCTest. The "Swift Testing, not
//  XCTest" rule in CLAUDE.md covers unit tests only.
//

import XCTest

class ScenarioTestCase: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        // Same opt-in as ScreenshotTests: the pass setup (appearance, text size, clean
        // install) lives in the script, so a plain `scripts/xcb test` or CI run skips these.
        guard ProcessInfo.processInfo.environment["SCENARIO_VARIANT"] != nil else {
            throw XCTSkip("Run via scripts/xcb scenarios")
        }
        // The simulator keeps whatever orientation it was last left in (runs have come up
        // in landscape), and scenarios are specified in portrait.
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    /// A failed scenario keeps a picture of where it stopped (`<test>-failure-…`), since
    /// `scripts/xcb scenarios` turns off xcodebuild's own diagnostics collection.
    override func tearDown() {
        if (testRun?.failureCount ?? 0) > 0 {
            // XCTest runs tearDown on the main thread; XCUIScreen is main-actor isolated.
            MainActor.assumeIsolated {
                let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                attachment.name = "\(name.split(separator: " ").last?.dropLast() ?? "test")-failure-\(idiom)-\(variant)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
        super.tearDown()
    }

    /// App on Home with sample data. `-skipOnboarding` (DEBUG) resets every setting and
    /// replaces tapping through PIN setup, name entry, the restore prompt and What's New;
    /// `-seedSampleData` replaces transactions and categories. Goals, recurring rules and
    /// trips a test creates survive until the pass's next reinstall: create what you need,
    /// assume nothing about what is already there. `hideTips: false` resets TipKit instead,
    /// for scenarios about what a real first-run user sees.
    @MainActor
    func launchApp(_ extraArguments: [String] = [], hideTips: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = Self.launchArguments(hideTips: hideTips) + extraArguments
        app.launch()
        // The sidebar holds the navigation and "Add transaction" every scenario starts from. It
        // used to open collapsed now and then, with the whole split at 448 pt (#358); tapping
        // "Show Sidebar" did not fix that, so a collapsed sidebar now fails instead.
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertTrue(app.collectionViews["Sidebar"].waitForExistence(timeout: 10), "iPad sidebar collapsed at launch: the narrow layout of #358 is back")
        }
        return app
    }

    /// `launchApp`'s arguments, for a test that launches the app itself.
    static func launchArguments(hideTips: Bool) -> [String] {
        [
            "-skipOnboarding",
            "-seedSampleData",
            hideTips ? "-hideTips" : "-resetTips",
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_IE",
        ]
    }

    /// Attaches a screenshot named `<scenario>-<topic>-<iphone|ipad>-<variant>` (variant:
    /// light, dark, light-axxxl) and keeps it in the result bundle even when the test passes.
    @MainActor
    func shoot(_ app: XCUIApplication, _ scenario: String) {
        // Whole screen, not the app window: the keyboard and the lock overlay are
        // separate windows, and they are often what the scenario is about.
        let attachment = XCTAttachment(screenshot: settledScreenshot())
        attachment.name = "\(scenario)-\(topic)-\(idiom)-\(variant)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Scrolls by the same distance on every run, so screenshots land on the same offset:
    /// `swipeUp()` travels a different distance each time. Holding before the lift leaves no
    /// momentum. It covers less ground than a swipe, so loops around it need more turns.
    @MainActor
    func scrollUp(_ scrollView: XCUIElement) {
        let start = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let end = scrollView.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
    }

    /// Repeats `drag` until `isReady`, at most `turns` times, and gives up as soon as two drags
    /// in a row move nothing: that is the end of the content. Two, because a single drag can be
    /// lost while a sheet or the sidebar is still moving. Returns whether `isReady` came true.
    ///
    /// Keep `isReady` to immediate reads (`exists && isHittable`): it runs after every drag, and
    /// `waitForExistence` costs a second even when the element is there. Wait for a slow screen
    /// once, before calling this.
    @MainActor
    @discardableResult
    func scrollUntil(atMost turns: Int = 30, drag: () -> Void, _ isReady: () -> Bool) -> Bool {
        if isReady() { return true }
        var before = layout()
        var stuck = 0
        for _ in 0..<turns {
            drag()
            if isReady() { return true }
            let after = layout()
            stuck = after != nil && after == before ? stuck + 1 : 0
            if stuck == 2 { break }
            before = after
        }
        // Content that arrives late, without any scrolling.
        let deadline = Date.now.addingTimeInterval(2)
        while Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.2)
            if isReady() { return true }
        }
        return false
    }

    /// Every element's frame, label and value in one round trip. Not a screenshot: the clock, a
    /// blinking cursor or a fading scroll bar would make a still screen look like it moved.
    @MainActor
    private func layout() -> NSDictionary? {
        (try? XCUIApplication().snapshot())?.dictionaryRepresentation as NSDictionary?
    }

    /// For a scenario about behaviour or geometry, where dark mode can't change the outcome: it
    /// runs in the light passes only. Not for one that checks colours or audits a screen no other
    /// scenario shows in dark.
    func skipInDark() throws {
        try XCTSkipIf(variant.hasPrefix("dark"), "Same outcome in dark: runs in the light passes")
    }

    /// For a scenario that forces its own text size: the large-text pass would repeat the light one.
    func skipInLargeText() throws {
        try XCTSkipIf(variant.hasSuffix("axxxl"), "Forces its own text size: runs in the default-size passes")
    }

    /// The screen once two captures in a row match, so scroll momentum or a fading sidebar
    /// doesn't reach the picture or the audit that follows it. A blinking cursor can keep it
    /// from settling; it then returns the latest capture after the time limit.
    @MainActor
    private func settledScreenshot() -> XCUIScreenshot {
        var shot = XCUIScreen.main.screenshot()
        let deadline = Date.now.addingTimeInterval(3)
        while Date.now < deadline {
            Thread.sleep(forTimeInterval: 0.2)
            let next = XCUIScreen.main.screenshot()
            if next.pngRepresentation == shot.pngRepresentation { return next }
            shot = next
        }
        return shot
    }

    /// Pre-existing audit findings, each tracked on GitHub: they don't fail a scenario,
    /// anything else does. Matched on the screens passed to `auditAccessibility` ("*" for
    /// chrome on every screen, like the iPad sidebar), the audit description and one of the
    /// element labels ("?" when the audit names no element; "*" stands for the varying part of
    /// a label holding dates or amounts, like "€* / €*"; "value=…" matches an unlabeled element by
    /// what it holds). Keep labels exact: a broad pattern would hide a new finding on the same
    /// screen. Delete an entry when its issue is fixed.
    static let knownAccessibilityIssues: [(screen: String, description: String, labels: [String], issue: Int)] = [
        ("Home", "Text clipped", ["until *"], 268),
        // Sidebar findings, scoped to `auditAccessibility`'s virtual "IPadSidebar"/"IPadSidebarAX" screens.
        // Title-only rows at AX sizes (#219): findings with no element.
        ("IPadSidebarAX", "Text clipped", ["?"], 400),
        // The selected "Home" row, a system-drawn cell that the screenshots show whole.
        ("IPadSidebar", "Text clipped", ["Home"], 400),
        ("IPadSidebar", "Dynamic Type font sizes are partially unsupported", ["Home"], 400),
        // The "New" badge on the Settings row: reported in some runs only.
        ("IPadSidebar", "Dynamic Type font sizes are partially unsupported", ["New"], 400),
        ("Home", "Text clipped", ["Coffee & Drinks", "Streaming Services", "Financial Pulse", "Today's check-in is complete", "€* / €*"], 357),
        ("Home", "Potentially inaccessible text", ["?"], 269),
        // iPad Recent Transactions rows (SampleData names, their categories and amounts).
        ("Home", "Dynamic Type font sizes are partially unsupported", [
            "Recent Transactions", "-€*", "+€*",
            "Morning coffee", "Lunch at bistro", "Monthly salary", "Weekly groceries", "Gas station", "Netflix subscription",
            "Coffee & Drinks", "Restaurants", "Salary", "Groceries", "Streaming Services", "Gas",
            // `-seedPendingCheckIn`'s transactions.
            "Bus ticket", "Public Transport",
        ], 275),
        // iPad Home's "Next 7 days" card with `-rulesDueSoon` (#379's S4 only): title, total, button
        // and the payment's name and date.
        ("IPadUpcoming", "Dynamic Type font sizes are partially unsupported", [
            "Next 7 days", "Out €*", "See all", "Rule A", "???, * ???",
        ], 275),
        // Home's Catch up card (#494): the header, subtitle and "<weekday>, <date>" row labels (#496).
        ("Home", "Dynamic Type font sizes are partially unsupported", [
            "Catch up", "Days without a check-in",
            "Monday, *", "Tuesday, *", "Wednesday, *", "Thursday, *", "Friday, *", "Saturday, *", "Sunday, *",
        ], 496),
        // Settings' reminder rows once the reminder is on (#494); only #494's S3 turns it on (#496).
        ("Settings", "Dynamic Type font sizes are partially unsupported", [
            "Off in iOS Settings", "Open Settings", "When", "Time",
        ], 496),
        // The same fixed-font category caption, in the Home column the wider AX sidebar narrows (#219).
        ("Home", "Text clipped", ["Public Transport"], 275),
        // iPad near-limit budget bars: category name and "€spent / €budget" (#342's scenarios).
        ("Home", "Dynamic Type font sizes are partially unsupported", ["Clothing", "Streaming Services", "€* / €*"], 345),

        // Settings' Form, from here to #412's: these follow the scroll position, not the row. A
        // stock header or Label button put in the same place is reported too, and the rows are
        // whole at the largest text size.
        ("Settings", "Dynamic Type font sizes are partially unsupported", ["DATA", "DISCOVER"], 354),
        ("Settings", "Dynamic Type font sizes are unsupported", ["DISCOVER"], 354),
        // The backup rows under "Back Up Now"; "?" are unlabeled elements beside them (iPhone).
        ("Settings", "Dynamic Type font sizes are partially unsupported", ["Restore from Backup", "Delete All Data", "?"], 393),
        ("Settings", "Text clipped", ["Restore from Backup", "Delete All Data", "?"], 393),
        ("Settings", "Dynamic Type font sizes are unsupported", ["?"], 393),
        // The Privacy Policy row (#466), a stock Label link like those rows.
        ("Settings", "Dynamic Type font sizes are partially unsupported", ["Privacy Policy"], 393),
        // iPad, on main before #510 too.
        ("Settings", "Dynamic Type font sizes are unsupported", ["Privacy Policy"], 393),
        ("Settings", "Text clipped", ["Privacy Policy"], 393),
        // The backup status row, reported once #510's "Summary for AI" row moved it down.
        ("Settings", "Dynamic Type font sizes are partially unsupported", [
            "Not backed up", "Enable iCloud Drive to protect your data if the app is deleted.", "Back Up Now",
        ], 393),
        ("Settings", "Text clipped", ["Not backed up"], 393),
        // Unattributed, and only on some runs, like Home's.
        ("Settings", "Potentially inaccessible text", ["?"], 269),
        // iOS 26.5 only (the cloud runner's simulator); iOS 27.0 reports neither.
        ("Settings", "Dynamic Type font sizes are partially unsupported", ["Export Transactions", "CSV or Excel"], 412),
        ("Settings", "Text clipped", ["Export Transactions", "CSV or Excel", "DISCOVER"], 412),

        // Unattributed, and only on some runs (iPad dark, #215's S2), like Home's.
        ("SiriGuide", "Potentially inaccessible text", ["?"], 269),
        // Siri & Widgets guide phrase rows and their Copy button.
        ("SiriGuide", "Text clipped", [
            "Exact Siri phrase: Add a transaction in Personal Finance", "Exact Siri phrase: Log an expense in Personal Finance",
        ], 392),
        ("SiriGuide", "Dynamic Type font sizes are partially unsupported", [
            "Exact Siri phrase: Add a transaction in Personal Finance", "Exact Siri phrase: Log an expense in Personal Finance",
            "Copy", "Copied",
        ], 392),

        // Goal chips, with `-seedGoalProjections`' first goals on screen.
        ("AddTransaction", "Dynamic Type font sizes are partially unsupported", ["Japan trip", "New laptop", "Emergency fund"], 363),
        ("AddTransaction", "Text clipped", ["Japan trip", "New laptop", "Emergency fund"], 363),
        // The form's last rows, system-drawn: the Date row, the trip picker and the trip footer.
        // Still reported after the footer got a text style and with the keyboard down, and the
        // finding doesn't move when the form is scrolled; no cause found in the app (#274, #474).
        ("AddTransaction", "Dynamic Type font sizes are partially unsupported", ["Date"], 474),
        ("AddTransaction", "Dynamic Type font sizes are partially unsupported", ["Group a trip's expenses*"], 274),
        // The same rows with a note under the date (#472's S1 and S6 only, and not at AX sizes, where
        // they aren't reported). The AX-XXXL screenshots show every one of these texts scaled and whole.
        ("AddTransactionDateNote", "Dynamic Type font sizes are partially unsupported", [
            "It will be recorded on *", "Choose today or an earlier date, or turn on Repeat.", "Amount",
        ], 474),
        ("AddTransactionDateNote", "Dynamic Type font sizes are unsupported", ["Part of a trip?"], 474),
        ("AddTransactionDateNote", "Text clipped", ["Part of a trip?"], 474),
        ("AddTransactionDateNote", "Text clipped", ["Group a trip's expenses*"], 274),
        // The name field, in S6 on iPad only: its short text is whole.
        ("ipad-light-AddTransactionS6", "Text clipped", ["value=Future salary"], 474),
        ("ipad-dark-AddTransactionS6", "Text clipped", ["value=Future salary"], 474),
        // The form on iPad at AX-XXXL, categories as rows: one finding with no element (S3 of
        // `TransactionFormLargeTextScenarioTests` only).
        ("IPadCategoryRowsAX", "Dynamic Type font sizes are unsupported", ["?"], 474),
        // The same form editing a trip's expense, over the trip (#469's S1 only, so the unnamed
        // element can't hide one on another screen); and on iPad light an element the audit doesn't name.
        ("TripExpenseEditor", "Dynamic Type font sizes are partially unsupported", ["Date", "Choose which one"], 474),
        ("IPadTripExpenseEditor", "Potentially inaccessible element", ["?"], 269),
        // Unattributed, on some iPad runs only (#469's S2).
        ("IPadTripDetail", "Potentially inaccessible element", ["?"], 269),
        // The trip detail's toolbar button.
        ("TravelDetail", "Dynamic Type font sizes are partially unsupported", ["Done"], 273),

        // Activity's Income / Expenses summary cards, found by #257's S2. Their totals are unsigned
        // ("€2,900.00") and move with the month the relative sample dates fall in; row amounts
        // carry a sign ("-€", "+€"), so "€*" doesn't reach them.
        ("Activity", "Text clipped", ["Expenses"], 401),
        // The arrows are the cards' icons, reported by symbol name on iOS 26.5 only.
        ("Activity", "Label not human-readable", ["€*", "arrow.down.left", "arrow.up.right"], 402),
        // iOS 26.5 only (the cloud runner's simulator).
        ("Activity", "Text clipped", ["Search transactions..."], 416),
        // The filter-chip strip, cut by the screen edge; "?" is the audit naming no element.
        ("Activity", "Hit area is too small", ["Amount"], 403),
        ("Activity", "Text clipped", ["?"], 403),
        // Unattributed, like Home's and the Siri guide's.
        ("Activity", "Potentially inaccessible text", ["?"], 269),
        // A day header of the list; its text follows the date. A virtual screen, passed only by the
        // iPhone Activity audit that meets it, so it can't hide a finding anywhere else.
        ("ActivityDayHeader", "Dynamic Type font sizes are partially unsupported", ["* ??? 20??", "Today", "Yesterday"], 418),

        ("Recurring","Dynamic Type font sizes are partially unsupported", ["Close"], 273),
        ("Recurring", "Label not human-readable", ["-€*"], 349),

        // Fixed-expense suggestion cards: Plan on iPhone, Recurring on iPad.
        ("Plan", "Dynamic Type font sizes are partially unsupported", ["Not fixed", "Plan for it"], 378),
        ("Recurring", "Dynamic Type font sizes are partially unsupported", ["Not fixed", "Plan for it"], 378),
        ("Plan", "Text clipped", ["About -€*, varies"], 378),
        ("Recurring", "Text clipped", ["About -€*, varies"], 378),
        // Plan's Coming up header and its no-rules empty state.
        ("Plan", "Dynamic Type font sizes are partially unsupported", [
            "Coming up", "Next 14 days", "See all", "No recurring payments", "Add rent, subscriptions or bills to see them coming.",
        ], 379),

        // iPad: the sections below the fixed-expense cards — stat cards (`-seedFixedExpenseCards`'
        // two rules) and the hidden-suggestions row with one hidden.
        ("Recurring", "Dynamic Type font sizes are partially unsupported", [
            "Active", "2", "Monthly spend", "-€235.00", "Hidden suggestions", "1",
        ], 381),

        ("HiddenSuggestions", "Dynamic Type font sizes are partially unsupported", ["Done"], 273),
        ("GoalDetail", "Dynamic Type font sizes are partially unsupported", ["Done"], 273),

        // The Activity filter sheets' system toolbar buttons (iPad).
        ("CustomRange", "Dynamic Type font sizes are partially unsupported", ["Cancel", "Apply"], 273),
        ("AmountFilter", "Dynamic Type font sizes are partially unsupported", ["Cancel", "Apply"], 273),

        ("CategoryPicker", "Potentially inaccessible text", ["?"], 269),
        ("CategoryPicker", "Potentially inaccessible element", ["?"], 269),

        // The empty Travels sheet; the screenshots show these texts whole (#478's S3).
        ("TravelsEmpty", "Text clipped", ["No travels yet", "Group a trip's expenses to see what the whole trip cost.", "Add Travel"], 480),
        // iPad has its own screen names: only Close is exempt there, the clipping is iPhone's (#480).
        ("TravelsEmpty", "Dynamic Type font sizes are partially unsupported", ["Close"], 273),
        ("TravelsEmptyPad", "Dynamic Type font sizes are partially unsupported", ["Close"], 273),

        // The Travels list: a trip row, cut off by the sheet's height at large text sizes (#478's S3).
        ("Travels", "Text clipped", ["Madrid", "0 expenses", "€0.00"], 480),
        ("Travels", "Dynamic Type font sizes are partially unsupported", ["Close"], 273),
        ("TravelsPad", "Dynamic Type font sizes are partially unsupported", ["Close"], 273),

        // The iPad Activity table's cells: dates and amounts vary, names are SampleData's.
        ("IPadLedger", "Hit area is too small", ["?"], 481),
        ("IPadLedger", "Label not human-readable", ["-€*", "+€*"], 481),
        // Which cells the audit names depends on what is scrolled into view, so both list them all.
        ("IPadLedger", "Dynamic Type font sizes are partially unsupported", ledgerCellNames, 481),
        ("IPadLedger", "Text clipped", ["Date", "-€*", "+€*"] + ledgerCellNames, 481),

        // iPhone's multi-select bar and toolbar (#478's S5). The iPad bar is a different screen name.
        ("SelectionBar", "Dynamic Type font sizes are partially unsupported", ["Cancel", "Select All", "2 selected"], 273),

        // #471's audits. Each screen key below is passed by one audit of
        // `GoalRecurringTransferScenarioTests` only, so these can't hide findings elsewhere.
        // iPhone Plan scrolled to the goal card: the card, the Goals header (" " is an unnamed
        // blank text beside it) and the budget rows still on screen above them.
        ("PlanGoalCard", "Dynamic Type font sizes are partially unsupported", [
            "Goals", "What you're saving toward", "Emergency fund", "0%", "Add a contribution", " ",
            "This cycle, per category", "Clothing", "Coffee & Drinks", "Gas", "Groceries", "Restaurants",
            "Streaming Services", "€* / €*",
        ], 504),
        // The goal detail's saved and target amounts.
        ("GoalDetail", "Label not human-readable", ["€0.00", "€5,000.00"], 504),
        // The recurring transfer form with "Record it for me each time" on: the "Starts" row
        // (iPhone, default text size) and findings that name no element.
        ("AutoRecordForm", "Dynamic Type font sizes are partially unsupported", ["Starts", "?"], 505),
        ("AutoRecordForm", "Dynamic Type font sizes are unsupported", ["?"], 505),
        ("AutoRecordForm", "Text clipped", ["?"], 505),
        ("AutoRecordForm", "Potentially inaccessible text", ["?"], 505),
        ("AutoRecordForm", "Potentially inaccessible element", ["?"], 505),
        // The system "Record past dates too?" alert; the last two are iPad only.
        ("PastDatesAlert", "Dynamic Type font sizes are partially unsupported", [
            "Record past dates too?", "1 past date is not recorded: *", "?",
        ], 505),
        ("PastDatesAlert", "Potentially inaccessible text", ["?"], 505),
        ("PastDatesAlert", "Potentially inaccessible element", ["?"], 505),

        // Summary for AI (#510): the screenshots show these texts scaled and whole. At AX sizes the
        // findings name no element, so they have a screen name of their own.
        ("AISummary", "Dynamic Type font sizes are partially unsupported", [
            "Hide all names", "Names come from your notes, without numbers. They can include people or bank text.",
        ], 515),
        // iPad only; the button grows with the text there too.
        ("AISummary", "Dynamic Type font sizes are unsupported", ["Copy"], 515),
        ("AISummaryAX", "Dynamic Type font sizes are unsupported", ["?"], 515),
        ("AISummaryAX", "Text clipped", ["?"], 515),
    ]

    /// What the iPad ledger's cells read with the sample data: dates, then notes, then categories.
    static let ledgerCellNames = [
        "* ??? 20??",
        "Birthday gift money", "Car insurance", "Coffee shop meeting", "Dinner with friends", "Doctor visit",
        "Electricity bill", "Freelance project", "Gas station", "Gym membership", "Lunch at bistro",
        "Monthly rent", "Monthly salary", "Morning coffee", "Netflix subscription", "New running shoes",
        "Phone bill", "Sold old books", "Weekly groceries", "Movie tickets", "Vet visit for cat",
        "Car Maintenance", "Clothing", "Coffee & Drinks", "Entertainment", "Freelance", "Gas", "Gift", "Groceries",
        "Gym & Fitness", "Healthcare", "Other", "Pets", "Phone Bill", "Rent/Mortgage", "Restaurants", "Salary",
        "Streaming Services", "Utilities",
    ]

    /// Add Transaction's category strip: a scroll view of chips, or at accessibility text sizes
    /// a column of rows (#271). Found by identifier alone, so a scenario needn't know which.
    func categoryStrip(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "categoryStrip").firstMatch
    }

    /// A short drag up the Add form, in the strip's column and the top half of the window, clear
    /// of a keyboard that may be up.
    /// `x` lets a caller that scrolls far pass the column it measured early: the strip leaves
    /// the tree once it is far off screen.
    func dragFormUp(_ app: XCUIApplication, x column: CGFloat? = nil) {
        let height = app.windows.firstMatch.frame.height
        let x = column ?? categoryStrip(app).frame.midX
        let origin = app.coordinate(withNormalizedOffset: .zero)
        // Slow and held at the end, so the scroll view doesn't fling past the row we want
        // (a quick drag flew to the bottom of the form at AX-XXXL).
        origin.withOffset(CGVector(dx: x, dy: height * 0.45))
            .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: height * 0.15)),
                   withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Drags the open "Category" sheet to its large detent. In the medium detent the audit
    /// reports about ten unnamed "Text clipped" findings on the sheet's cells (#271) that don't
    /// appear at the large detent, where the same cells and text are drawn; measured, not
    /// explained.
    func expandCategorySheet(_ app: XCUIApplication) {
        let bar = app.navigationBars["Category"]
        bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)))
        _ = app.scrollViews["categoryPickerGrid"].waitForExistence(timeout: 2)
    }

    /// Brings the More chip on screen: swipes the strip sideways, or at accessibility sizes,
    /// where the strip is a column of rows, drags the form up.
    @MainActor
    func scrollToMoreChip(_ app: XCUIApplication, _ more: XCUIElement) {
        let strip = categoryStrip(app)
        // Read once: the strip drops out of the tree when the form scrolls far past it.
        let isScrollView = strip.elementType == .scrollView
        let column = strip.frame.midX
        // With a keyboard up, More must also sit clear of it and its bar (about 70 pt).
        // And fully below the top bar: a row half under it is "hittable" but a tap misses.
        func isClear() -> Bool {
            let keyboard = app.keyboards.firstMatch
            let bar = app.navigationBars.firstMatch
            let top = bar.exists ? bar.frame.maxY : 0
            return more.exists && more.isHittable && more.frame.minY > top
                && (!keyboard.exists || more.frame.maxY < keyboard.frame.minY - 70)
        }
        scrollUntil(atMost: 12, drag: {
            if isScrollView {
                strip.swipeLeft()
            } else {
                dragFormUp(app, x: column)
            }
        }, isClear)
    }

    /// Hides iPad Home's sidebar, for a scenario that then audits Home.
    ///
    /// The first audit after the sidebar goes reports a few "Text clipped" and "Dynamic Type font
    /// sizes are unsupported" findings with no element; the next audit of the same screen reports
    /// none (#409). They are thrown away here, so that Home's own audits need no exemption.
    @MainActor
    func hideSidebar(_ app: XCUIApplication) throws {
        XCTAssertTrue(app.scrollViews["homeDashboard"].waitForExistence(timeout: 60), "Home never appeared")
        // By bar: Home's bar can show a second "Hide Sidebar" (see `DismissTapTargetScenarioTests`).
        app.navigationBars.containing(.button, identifier: "Scan receipt").buttons["Hide Sidebar"].tap()
        XCTAssertTrue(app.collectionViews["Sidebar"].waitForNonExistence(timeout: 5), "sidebar stayed open")
        try app.performAccessibilityAudit(for: [.dynamicType, .textClipped]) { _ in true }
    }

    /// The chip labels a scenario can meet. Mirrors the keys of `DefaultCategoryRefresh`
    /// (the UI test target can't import the app); exact names, so a new finding on any
    /// other element of those screens still fails.
    static let defaultCategoryNames = [
        "Salary", "Gift", "Investment", "Freelance", "Rental Income", "Bonus", "Prize", "Refund", "Other",
        "Groceries", "Restaurants", "Coffee & Drinks", "Takeout", "Gas", "Car Maintenance", "Public Transport",
        "Taxi & Rideshare", "Rent/Mortgage", "Utilities", "Phone Bill", "Internet", "Streaming Services", "Clothing",
        "Shopping", "Electronics", "Books & Education", "Healthcare", "Pharmacy", "Gym & Fitness", "Personal Care",
        "Entertainment", "Music", "Hobbies", "Travel", "Education", "Pets", "Banking Fees",
    ]

    /// Objective accessibility gate for what is on display (hit regions, clipped and
    /// Dynamic Type text, labels). Call it on every screen a scenario changes. Fails once
    /// with every new finding rather than stopping at the first.
    ///
    /// The audit covers the whole app, not one view: list every screen that can be visible
    /// at that moment. On iPad the Add/Edit form is an inspector beside Home, so pass both.
    ///
    /// Contrast is reported, not enforced: on the glass cards its findings change from
    /// run to run (and SampleData's dates change the rows on screen), so they go to a
    /// `<scenario>-contrast-…txt` report for the screenshot review instead. See #224.
    ///
    /// The `Scenarios` workflow sets `SCENARIO_DYNAMIC_TYPE_REPORT_ONLY`, which does the same
    /// for new Dynamic Type findings (`<scenario>-dynamictype-…txt`): on the hosted runner that
    /// audit now and then reports every element on a screen, on a different test each run.
    /// Locally they still fail the scenario.
    @MainActor
    func auditAccessibility(_ app: XCUIApplication, _ scenario: String, screens: String...) throws {
        let dynamicTypeReportOnly = ProcessInfo.processInfo.environment["SCENARIO_DYNAMIC_TYPE_REPORT_ONLY"] != nil
        // Virtual screens for sidebar-only known issues (#400), so they can't hide a finding on
        // iPhone, with the sidebar hidden, or (for "?") at the default text size.
        var screens = screens
        if UIDevice.current.userInterfaceIdiom == .pad, app.collectionViews["Sidebar"].exists {
            screens.append("IPadSidebar")
            if app.launchArguments.contains(where: { $0.hasPrefix("UICTContentSizeCategoryAccessibility") }) {
                screens.append("IPadSidebarAX")
            }
        }
        var failures: [String] = []
        var reports: [String: [String]] = [:]
        try app.performAccessibilityAudit { issue in
            // Every property read below is a round trip to the app, slow at the largest text
            // sizes. Twenty report-only findings in one audit are already the runner's noise, so
            // the rest are not read: the suspected reason HiddenSuggestions S4 ran past its
            // 10-minute allowance inside this audit on the extra-large-text pass.
            if issue.auditType == .dynamicType, dynamicTypeReportOnly,
               reports["dynamictype", default: []].count >= Self.dynamicTypeReportCap {
                return true
            }
            let label = issue.element?.label ?? "?"
            // Frame and identifier tell apart findings with no label ("?"), or one label on two elements.
            let detail = issue.element.map { "frame=\($0.frame) id='\($0.identifier)'" } ?? "no element: \(issue.detailedDescription)"
            let line = "\(issue.compactDescription) — '\(label)' [\(detail)]"
            if issue.auditType == .contrast {
                reports["contrast", default: []].append(line)
            } else if !Self.isKnown(screens, issue.compactDescription, label),
                      !Self.isKnown(screens, issue.compactDescription, "value=\(issue.element?.value as? String ?? "")") {
                if issue.auditType == .dynamicType, dynamicTypeReportOnly {
                    reports["dynamictype", default: []].append(line)
                } else {
                    failures.append(line)
                }
            }
            return true
        }
        for (kind, lines) in reports {
            let report = XCTAttachment(string: lines.joined(separator: "\n"))
            report.name = "\(scenario)-\(topic)-\(kind)-\(idiom)-\(variant).txt"
            report.lifetime = .keepAlways
            add(report)
        }
        XCTAssert(failures.isEmpty, "New accessibility issues in \(scenario) on \(screens.joined(separator: "+")):\n" + failures.joined(separator: "\n"))
    }

    private static let dynamicTypeReportCap = 20

    private static func isKnown(_ screens: [String], _ description: String, _ label: String) -> Bool {
        knownAccessibilityIssues.contains { known in
            (known.screen == "*" || screens.contains(known.screen))
                && known.description == description
                && known.labels.contains { pattern in
                    pattern.contains("*") ? NSPredicate(format: "SELF LIKE %@", pattern).evaluate(with: label) : label == pattern
                }
        }
    }

    /// The class name minus "ScenarioTests": every task numbers its scenarios from S1, and
    /// the regression run collects all of them in one folder.
    private var topic: String {
        String(describing: type(of: self)).replacingOccurrences(of: "ScenarioTests", with: "")
    }

    private var idiom: String {
        UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
    }

    /// Set by `scripts/xcb scenarios` per pass; labels the attachments.
    var variant: String {
        ProcessInfo.processInfo.environment["SCENARIO_VARIANT"] ?? ""
    }
}
