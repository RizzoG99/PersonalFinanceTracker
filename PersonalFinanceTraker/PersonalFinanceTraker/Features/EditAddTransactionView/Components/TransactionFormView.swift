import SwiftUI
import SwiftData
import TipKit

/// The form's text fields, in tab order. Only the typed ones: pickers, chips and the date wheel are
/// reached by tapping, and putting them in the chain would mean "Next" sometimes dismisses the
/// keyboard for no visible reason.
enum TransactionFormField: CaseIterable, Hashable {
    case amount
    case name
    /// The calculator bubble. Kept as a case of this same enum — not a second `@FocusState`
    /// property — so switching into/out of math mode is a single atomic focus reassignment.
    /// Two separate `FocusState`s each resigning/becoming first responder on their own pass
    /// makes the keyboard fully dismiss and reappear in between (a visible flash, the form
    /// reflowing to show the rows underneath) instead of one continuous swap.
    case mathExpression
}

/// Shows a keyboard-bar button's title beside its icon only where the bar has room for it:
/// iPad's spans the whole window, iPhone's is cramped enough that dropping those labels is
/// what created issue #31 in the first place.
///
/// One style taking a `Bool`, rather than `.labelStyle(cond ? .titleAndIcon : .iconOnly)` at
/// each call site — `TitleAndIconLabelStyle` and `IconOnlyLabelStyle` are distinct types, so
/// that ternary has no common type to resolve to and doesn't compile.
private struct KeyboardBarLabelStyle: LabelStyle {
    let showsTitle: Bool

    func makeBody(configuration: Configuration) -> some View {
        if showsTitle {
            HStack(spacing: 6) {
                configuration.icon
                configuration.title
            }
        } else {
            // Not `configuration.icon` alone: that drops the title VoiceOver reads (#347).
            Label(configuration).labelStyle(.iconOnly)
        }
    }
}

struct TransactionFormView: View {
    @Bindable var viewModel: EditAddTransactionViewModel
    var focusTrigger: Int = 0
    @State var mathMode: Bool = false
    /// The calculator bubble's raw text (e.g. "(500+504)×6÷8") — a separate field from
    /// `viewModel.amount`, not a reformatting of it, so the amount field's own parsing
    /// (currency formatting, hidden-amounts blur) never has to understand operator characters.
    @State private var mathExpression: String = ""
    @FocusState private var focusedField: TransactionFormField?

    @Environment(\.scenePhase) private var scenePhase
    /// Field to hand focus back to when the app returns. See the `scenePhase` handler.
    @State private var focusBeforeLeaving: TransactionFormField?

    /// Drives the tip card, its scrim and the form's blur as one unit — see
    /// `syncTipVisibility()` for why this is stored state rather than a computed property.
    @State private var tipVisible = false

    /// Manual dismissal for `ScannedFieldsBanner`, separate from `viewModel.hasScannedFields` so
    /// closing it doesn't require touching every scanned field. Reset on the `onChange` below
    /// whenever a new scan runs, so the banner comes back for that scan even if a previous one
    /// was dismissed.
    @State private var dismissedScanBanner = false
    @State private var showingNewTravel = false

    /// Latched once at sheet open, not read live: `shouldAutoFocus` below stays true for the
    /// whole sheet lifetime and `CurrencyAmountField` only sets its own one-shot guard inside the
    /// branch that actually focuses (see its `hasAutoFocused`) — so a live
    /// `ScanReceiptTip().shouldDisplay` would flip to false the moment the popover's
    /// `MaxDisplayCount` is hit, and the very next Form remount would auto-focus Amount out of
    /// nowhere. Capturing the value once here keeps the suppression scoped to this one open,
    /// matching the sheet-lifetime contract `CurrencyAmountField` already assumes.
    @State private var scanTipWasPendingAtOpen = ScanReceiptTip().shouldDisplay

    /// Covers the case `scanTipWasPendingAtOpen` can't: on a genuine first install, TipKit's
    /// SwiftData-backed datastore hasn't loaded yet, so the synchronous `shouldDisplay` read above
    /// returns false even though the scan tip is actually pending — the suppression never engages
    /// and the keyboard rises over the tip exactly as before (issue #181, reported again after the
    /// first fix shipped). `UserDefaults` has no such load to race, so it's trustworthy this early.
    @State private var isFirstEverOpen = !UserDefaults.standard.bool(forKey: "add_transaction_opened_once")

    // .popoverTip() doesn't anchor from the keyboard accessory bar — it lives in
    // UIRemoteKeyboardWindow, not the app window (verified on-device, issue #31).
    // Pinned above the accessory bar instead, via the .safeAreaInset below, so it
    // still reads as pointing at the row it explains rather than a card lost in
    // the scrolling form.
    @State private var tips = TipGroup(.ordered) {
        AddAnotherTip()
        RepeatTip()
        MathModeTip()
    }

    /// iPad shows this form in a persistent inspector column (`IPadInspector`) beside the
    /// dashboard, not as a sheet that owns the screen. Two things follow: the keyboard bar
    /// has room to label its buttons there, and the tips explaining those buttons — plus the
    /// scrim behind them — are skipped entirely. The controls themselves are identical on
    /// both platforms.
    ///
    /// Matches how `AuthenticationWrapper` picks the root view, so the two can't disagree
    /// about which layout is on screen.
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    /// The first-ever open lets whatever first-run tip is on screen be read before the keyboard
    /// covers it. Two independent conditions because each has a blind spot the other covers:
    /// `isFirstEverOpen` is trustworthy on first launch, where TipKit's datastore hasn't loaded
    /// and `shouldDisplay` reads a stale false; `scanTipWasPendingAtOpen` covers later opens where
    /// the popover is somehow still pending (e.g. `ScanReceiptTip.isEligible` not yet set when this
    /// view was built), which the one-shot flag above no longer suppresses.
    ///
    /// iPad excluded: the form sits in a persistent inspector column there, and
    /// `syncTipVisibility` already skips its tips, so the keyboard has nothing to bury.
    private var autoFocusesAmount: Bool {
        guard viewModel.shouldAutoFocusAmount else { return false }
        guard !isPad else { return true }
        return !isFirstEverOpen && !scanTipWasPendingAtOpen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollViewReader { proxy in
                Form {
                    // One dismissible banner instead of repeating "Scanned — check before saving"
                    // under every affected field (up to 4 identical sentences on screen at once,
                    // on top of the more specific per-scan summary already in the Amount section's
                    // footer below). Reappears on a fresh scan via the onChange below; individual
                    // fields carry no visual marker, but keep an accessibility hint for VoiceOver.
                    if viewModel.hasScannedFields, !dismissedScanBanner {
                        Section {
                            ScannedFieldsBanner { dismissedScanBanner = true }
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        CurrencyAmountField(
                            label: "Amount",
                            placeholder: "0",
                            amount: $viewModel.amount,
                            currencyCode: $viewModel.currencyCode,
                            shouldAutoFocus: autoFocusesAmount,
                            focusTrigger: focusTrigger,
                            focus: $focusedField
                        )
                        .accessibilityHint(viewModel.isAmountFromScan ? String(localized: "Scanned — check before saving") : "")
                        if mathMode {
                            // A real TextField, not a label: digits go wherever the keyboard's focus
                            // is, so this — not viewModel.amount — is focused while calculating.
                            // In the form, not the keyboard toolbar: before iOS 27 a field in the
                            // toolbar can't take focus, and math mode ended the moment it began.
                            TextField("0", text: expressionDisplayBinding)
                                .keyboardType(.decimalPad)
                                .focused($focusedField, equals: .mathExpression)
                                .accessibilityIdentifier("mathExpression")
                                .accessibilityLabel("Math operation")
                                .font(.system(.title3, design: .monospaced))
                                .lineLimit(1)
                        }
                        if !viewModel.receiptTotalCandidates.isEmpty {
                            ReceiptTotalCandidatesRow(
                                candidates: viewModel.receiptTotalCandidates,
                                currencyCode: viewModel.currencyCode,
                                onSelect: viewModel.selectReceiptTotalCandidate
                            )
                        }
                    } footer: {
                        if let status = viewModel.receiptStatusMessage {
                            Text(status)
                        }
                    }
                    .appFormSectionBackground()
                    .id(TransactionFormField.amount)

                    Section {
                        Picker("Type", selection: $viewModel.transactionType) {
                            ForEach(viewModel.availableTypes, id: \.self) { type in
                                Text(String(localized: String.LocalizationValue(type.rawValue))).tag(type)
                            }
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: viewModel.transactionType) { _, newType in
                            viewModel.selectedCategory = nil
                            viewModel.selectedGoal = nil
                        }
                    }
                    .appFormSectionBackground()

                    // Recurrence detail reveals up top (only when the toolbar Repeat toggle is on).
                    // The toggle itself lives in the nav bar; this section is just its sub-options.
                    if viewModel.editingItem == nil && viewModel.isRecurring {
                        Section {
                            if let rule = viewModel.editingRule {
                                // Rule-edit mode (#152): cadence is read-only, shown as plain rows
                                // rather than `.disabled()` Picker/Stepper — a disabled control
                                // greys out and VoiceOver announces it as unavailable, which is
                                // exactly the affordance being removed from the Recurring row this
                                // sheet opened from. `buildRecurrenceRuleInput(preserving:)` never
                                // changes these — changing startDate would shift every future
                                // occurrence date.
                                LabeledContent("Frequency", value: rule.frequency.cadenceLabel(interval: rule.interval))
                                if viewModel.showsAutoRecordSwitch {
                                    Toggle("Record it for me each time", isOn: $viewModel.autoRecord)
                                        .tint(.accentIndigo)
                                        .accessibilityIdentifier("autoRecordToggle")
                                }
                            } else {
                                Picker("Frequency", selection: $viewModel.recurrenceFrequency) {
                                    ForEach(RecurrenceFrequency.allCases, id: \.self) { freq in
                                        Text(freq.label).tag(freq)
                                    }
                                }
                                .onChange(of: viewModel.recurrenceFrequency) { _, newFrequency in
                                    viewModel.recurrenceInterval = min(viewModel.recurrenceInterval, newFrequency.maxInterval)
                                }
                                Stepper(
                                    "Every \(viewModel.recurrenceInterval) \(viewModel.recurrenceFrequency.unitLabel(for: viewModel.recurrenceInterval))",
                                    value: $viewModel.recurrenceInterval,
                                    in: 1...viewModel.recurrenceFrequency.maxInterval
                                )
                            }
                        } header: {
                            Text("Repeat")
                        }
                        .appFormSectionBackground()
                    }

                    // Category/Goal is required, so it sits right after Type (required-before-optional)
                    // and stays visible without scrolling past the optional Name/Date rows below.
                    if viewModel.transactionType == .transfer {
                        Section {
                            GoalChipsGrid(
                                availableGoals: viewModel.availableGoals,
                                selectedGoal: $viewModel.selectedGoal
                            )
                        } header: {
                            Text("Goal")
                        }
                        .appFormSectionBackground()
                    } else {
                        Section {
                            CategoryChipsGrid(
                                categories: viewModel.filteredCategories,
                                transactionType: viewModel.transactionType,
                                selectedCategory: $viewModel.selectedCategory,
                                onCategoryCreated: viewModel.selectCreatedCategory,
                                // Through the form's own FocusState, not a global resign, so
                                // `focusedField` never goes stale (#222, #229).
                                onWillShowAll: { focusedField = nil }
                            )
                            // Category is always filled by a scan (even when guessed) — the banner
                            // above covers the "check this" nudge, so no per-field caption here.
                            .accessibilityHint(viewModel.isCategoryFromScan ? String(localized: "Scanned — check before saving") : "")
                        } header: {
                            Text("Category")
                        }
                        .appFormSectionBackground()
                    }

                    // Name is optional, so it follows the required Category (required-before-optional).
                    Section {
                        TextField("Name", text: $viewModel.transactionName, prompt: Text("Name (optional)"))
                            .focused($focusedField, equals: .name)
                            // .next promised a next field and delivered nothing — this is the last
                            // one in the chain.
                            .submitLabel(.done)
                            .onSubmit { focusedField = nil }
                            .accessibilityHint(viewModel.isNameFromScan ? String(localized: "Scanned — check before saving") : "")
                    }
                    .appFormSectionBackground()
                    .id(TransactionFormField.name)

                    Section {
                        if viewModel.editingRule != nil {
                            // Read-only in rule mode, same reasoning as Frequency above: this is
                            // the rule's startDate, and changing it would shift every future
                            // occurrence date.
                            LabeledContent("Starts", value: viewModel.formattedDate)
                        } else {
                            DatePicker(
                                "Date",
                                selection: $viewModel.date,
                                in: ...viewModel.latestDate,
                                displayedComponents: [.date]
                            )
                            .tint(.accentIndigo)
                            .accessibilityHint(viewModel.isDateFromScan ? String(localized: "Scanned — check before saving") : "")
                        }
                    } footer: {
                        if let note = viewModel.dateNote {
                            // Not the footer's own grey: it can be the only reason Save is off.
                            Text(note)
                                .foregroundStyle(.textMid)
                                .accessibilityIdentifier("dateNote")
                        }
                    }
                    .appFormSectionBackground()

                    // Optional, and last: a travel tags an ordinary expense, it doesn't change
                    // what the transaction is. Hidden for transfers — a transfer between the
                    // user's own goals is never a trip expense.
                    if viewModel.transactionType != .transfer {
                        Section {
                            if viewModel.availableTravels.isEmpty {
                                travelIntroRow
                            } else {
                                // Not "Travel": that key already exists as a category name
                                // ("Viaggi" in Italian), so reusing it echoed the section
                                // header word-for-word.
                                Picker("Choose which one", selection: $viewModel.selectedTravelId) {
                                    Text("None").tag(UUID?.none)
                                    ForEach(viewModel.availableTravels) { travel in
                                        Label(travel.name, systemImage: travel.symbolName)
                                            .tag(UUID?.some(travel.id))
                                    }
                                }
                                .tint(.accentIndigo)
                            }
                        } header: {
                            travelSectionHeader
                        }
                        .appFormSectionBackground()
                    }

                }
                .appFormBackground()
                .sheet(isPresented: $showingNewTravel) {

                    // Selects the new travel on save, so creating one from the picker
                    // leaves the form with it already chosen.
                    TravelFormSheet { name, symbolName in
                        Task { await viewModel.createAndSelectTravel(name: name, symbolName: symbolName) }
                    }
                }
                // Scoped to the Form on purpose: the scrim blocks taps on the rows behind the
                // tip, but the keyboard and its accessory bar render outside the Form, so the
                // controls the tip is explaining stay reachable.
                .focusScrim(tipVisible)
                // Pinned just above the accessory bar — appears exactly while the keyboard
                // (and the bar it explains) is up, and doesn't scroll away with the form.
                // Applied before `.keyboardFieldNavigation` below so its own internal 60pt
                // safe-area reserve (sized to the accessory bar's real, taller-than-system-slot
                // height) lands outside this inset — otherwise the reserve ends up between the
                // form and the card instead of between the card and the bar, leaving only the
                // card's own guessed bottom padding to clear the bar (issue #181).
                .safeAreaInset(edge: .bottom) {
                    if tipVisible, let tip = tips.currentTip {
                        TipView(tip)
                            .tipViewStyle(AppTipViewStyle())
                            .padding(.horizontal)
                            .padding(.top, 8)
                            .padding(.bottom, 52)
                            .transition(.opacity)
                    }
                }
                // Chevron taps go through `navigate` (scroll target into view, wait for the scroll
                // to actually settle, only then request focus) instead of setting focus directly —
                // same fix as AddGoalSheet's chevrons: a field currently scrolled out of the Form
                // doesn't reliably take focus from a bare FocusState assignment.
                .keyboardFieldNavigation($focusedField, order: [.amount, .name], hideDone: mathMode, hideFocusButtons: mathMode, showsAccessory: focusedField == .amount || mathMode, navigate: { field in
                    withAnimation {
                        proxy.scrollTo(field, anchor: .center)
                    } completion: {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            focusedField = field
                        }
                    }
                }) {
                    // Everything below is Amount-specific (Keep adding/Repeat only make sense at
                    // save time while entering the first field; the calculator only ever operates
                    // on the amount), so it's left out while Name is focused (#50). One `HStack`,
                    // so the system draws it as one group between ‹ › and Done.
                    let showsAmountContent = focusedField == .amount || mathMode
                    let isAddMode = viewModel.editingItem == nil && viewModel.editingRule == nil
                    
                    if showsAmountContent {
                        HStack {
                            // Save-time mode, not a form field — lives on the keyboard accessory bar
                            // instead, visible exactly while the keyboard the Add button used to sit
                            // above is open. Add mode only.
                            if !mathMode && isAddMode {
                                Button {
                                    viewModel.addAnother.toggle()
                                    AddAnotherTip().invalidate(reason: .actionPerformed)
                                } label: {
                                    // A Label, not a bare Image: the title is what iPad shows beside
                                    // the icon, and it doubles as the VoiceOver label this button was
                                    // missing (it previously announced the raw SF Symbol name).
                                    Label(
                                        "Keep adding",
                                        systemImage: viewModel.addAnother ? "plus.rectangle.fill.on.rectangle.fill" : "plus.rectangle.on.rectangle"
                                    )
                                }
                                .labelStyle(KeyboardBarLabelStyle(showsTitle: isPad))
                                .tint(viewModel.addAnother ? Color.accentIndigo : Color.primary)
                                .accessibilityValue(viewModel.addAnother ? String(localized: "On") : String(localized: "Off"))
                                
                                // Recurrence is a rare setup action, so it lives as a nav-bar toggle instead of taking
                                // inline form space. Add mode only.
                                Button {
                                    viewModel.isRecurring.toggle()
                                    RepeatTip().invalidate(reason: .actionPerformed)
                                } label: {
                                    Label("Repeat", systemImage: viewModel.isRecurring ? "repeat.circle.fill" : "repeat.circle")
                                }
                                .labelStyle(KeyboardBarLabelStyle(showsTitle: isPad))
                                // Indigo only when on; a neutral glyph when off so the toolbar button doesn't
                                // read as "active" while recurrence is actually off.
                                .tint(viewModel.isRecurring ? Color.accentIndigo : Color.primary)
                                .accessibilityValue(viewModel.isRecurring ? String(localized: "On") : String(localized: "Off"))
                            }

                            if mathMode {
                                operatorButton("+", systemImage: "plus", accessibilityLabel: "Add")
                                operatorButton("-", systemImage: "minus", accessibilityLabel: "Subtract")
                                operatorButton("×", systemImage: "multiply", accessibilityLabel: "Multiply")
                                operatorButton("÷", systemImage: "divide", accessibilityLabel: "Divide")
                            }

                            Button {
                                withAnimation {
                                    if mathMode {
                                        commitMathExpression()
                                    } else {
                                        MathModeTip().invalidate(reason: .actionPerformed)
                                        enterMathMode()
                                    }
                                }
                            } label: {
                                Label(
                                    mathMode ? String(localized: "Equal") : String(localized: "Math operation"),
                                    systemImage: mathMode ? "equal" : "plus.forwardslash.minus"
                                )
                            }
                            .labelStyle(KeyboardBarLabelStyle(showsTitle: isPad))
                            // Same on/off convention as the two toggles above: accent only while the
                            // mode is active. Without an explicit tint this fell through to the app's
                            // global AccentColor and sat permanently purple, reading as "on" next to
                            // two neutral siblings that were actually off.
                            .tint(mathMode ? Color.accentIndigo : Color.primary)
                        }
                    }
                }
                // Both inputs to tipVisible have to be watched: focus and TipKit's currentTip
                // resolve in separate render passes, and syncTipVisibility() folds whichever
                // lands second into one animated transaction.
                .onChange(of: focusedField) { _, field in
                    syncTipVisibility()
                    // Tapping straight onto another field (Name) while the calculator's up
                    // bypasses the chevrons/Done entirely — those are hidden in math mode — so
                    // nothing else ever told math mode to end. Without this, showsAmountContent
                    // (gated on `mathMode`, not on focus) kept the bubble/operator row showing
                    // long after Amount lost focus. Commits whatever's typed, same as "=".
                    if mathMode, field != .mathExpression, field != .amount {
                        commitMathExpression(restoringFocus: false)
                    }
                    // Scrolls whichever field just took focus above the keyboard — without this
                    // the Name row, several sections down, stayed hidden behind it (#54). Skipped
                    // for .mathExpression: it sits right under the Amount field, already in view.
                    guard let field, field != .mathExpression else { return }
                    // .top, not .center: centering only leaves room for the raw keyboard, not the
                    // extra ~40-70pt the keyboard buttons (chevrons/Done, plus the Amount-only
                    // row) adds above it — a field centered in what Form thinks is the visible
                    // area can still end up right behind that bar. Anchoring to the row's top edge
                    // leaves the whole remaining viewport height below it as clearance instead.
                    withAnimation { proxy.scrollTo(field, anchor: .top) }
                }
                .onChange(of: tips.currentTip?.id) { _, _ in syncTipVisibility() }                // The keyboard is a system-owned window that draws over the privacy cover, so it
                // stays on screen — and in the task-switcher snapshot — unless it is dismissed.
                //
                // Done here rather than by the cover itself, for two reasons. Ordering: at
                // `.inactive` the keyboard is still up and this view still knows what had focus,
                // whereas a dismissal from another view races this one's chance to remember it.
                // And timing: `.inactive` comes before `.background`, so the keyboard is already
                // retracting by the time the system takes its snapshot.
                //
                // Focus is restored on the way back, so nothing is lost — including for an
                // `.inactive` that never became a real backgrounding, like a Control Centre pull
                // or a notification banner. The visible cost there is the keyboard bouncing down
                // and back up.
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .inactive:
                        // On the way back in, `.inactive` arrives with focus already cleared, so
                        // this cannot overwrite what it saved on the way out.
                        if focusedField != nil {
                            focusBeforeLeaving = focusedField
                            focusedField = nil
                        }
                    case .active:
                        if let field = focusBeforeLeaving {
                            focusBeforeLeaving = nil
                            focusedField = field
                        }
                    default:
                        break
                    }
                }
                .onChange(of: focusTrigger) { _, _ in
                    // After an "Add another" save the form resets in place; snap back to the top
                    // (blank Amount) so the user isn't left at the bottom of the sheet. Fires on the
                    // same token bump that clears/re-focuses the amount field.
                    withAnimation { proxy.scrollTo(TransactionFormField.amount, anchor: .top) }
                }
                .onAppear {
                    updateTipEligibility()
                    syncTipVisibility()
                    UserDefaults.standard.set(true, forKey: "add_transaction_opened_once")
                }
                .onChange(of: viewModel.receiptStatusMessage) { _, _ in dismissedScanBanner = false }
            }
        }
    }

    /// Folds the two independent inputs — keyboard focus and TipKit's async `currentTip` —
    /// into one animated state change.
    ///
    /// A computed property read directly by the blur/overlay/inset was tried first and
    /// animated badly: focus and `currentTip` land in *separate* render passes, so an
    /// outer `.animation(_:value:)` caught the blur's radius interpolation but missed the
    /// structural insertion of the card and scrim — they snapped in at full opacity a
    /// frame ahead of the blur (confirmed frame-by-frame). Committing one `@State` flip
    /// inside an explicit `withAnimation` puts all three in the same transaction.
    private func syncTipVisibility() {
        // One gate for the card and its scrim both. Nothing to explain on iPad — the keyboard
        // bar spells each button out there (see `KeyboardBarLabelStyle`), so a tip would be
        // captioning a control that already says what it does. The scrim was wrong there
        // independently: it dims this Form, which on iPad is one column of a split layout, so
        // the untouched columns beside it end up brighter than the tip it was spotlighting.
        let shouldShow = !isPad && focusedField != nil && tips.currentTip != nil
        guard shouldShow != tipVisible else { return }
        withAnimation(.easeInOut(duration: 0.25)) { tipVisible = shouldShow }
    }

    /// Keeps the two gated tips' eligibility in step with their buttons' own visibility
    /// conditions, so `TipGroup`'s order can't land on a tip for a control that isn't
    /// rendered (e.g. opening the sheet in edit mode).
    private func updateTipEligibility() {
        AddAnotherTip.isEligible = viewModel.editingItem == nil && viewModel.editingRule == nil
        RepeatTip.isEligible = viewModel.editingItem == nil && viewModel.editingRule == nil
    }

    /// Live-formatted view of `mathExpression` for the bubble — parens are decorative (this
    /// bubble has no paren key), so editing through here just strips them back out; the flat
    /// string in `mathExpression` itself — what `appendOperator`/`commitMathExpression` actually
    /// work with — is unaffected either way.
    ///
    /// Known trade-off: the displayed text can grow/shrink by more than the one character the
    /// user typed (a paren appearing, or shifting position), so the cursor can occasionally snap
    /// to the end after a keystroke instead of staying mid-string. Acceptable here since this is
    /// calculator-style entry — type/backspace at the end — not a field people routinely
    /// reposition a cursor inside.
    private var expressionDisplayBinding: Binding<String> {
        Binding(
            get: { MathExpressionEvaluator.liveFormatted(mathExpression) },
            set: { mathExpression = $0.filter { $0 != "(" && $0 != ")" } }
        )
    }

    private func operatorButton(_ symbol: String, systemImage: String, accessibilityLabel: LocalizedStringKey) -> some View {
        Button {
            appendOperator(symbol)
        } label: {
            Image(systemName: systemImage)
        }
        .tint(Color.primary)
        .accessibilityLabel(accessibilityLabel)
    }

    /// Seeds the bubble from the amount already typed (if any) so tapping into math mode
    /// extends what's there instead of discarding it, then moves keyboard focus to the bubble.
    /// One assignment to the shared `focusedField` — not a second FocusState — so the keyboard
    /// swaps directly onto the bubble instead of dismissing and reappearing.
    private func enterMathMode() {
        mathExpression = viewModel.amount > 0 ? plainString(viewModel.amount) : ""
        mathMode = true
        // Next run loop: the field isn't there yet to take focus in this update.
        Task { focusedField = .mathExpression }
    }

    /// Appends an operator, replacing a trailing one instead of stacking ("5+" tap "×" → "5×")
    /// — the obvious behavior for correcting a mis-tap, and it costs nothing extra to support.
    private func appendOperator(_ op: String) {
        if mathExpression.isEmpty {
            if op == "-" { mathExpression = op }  // leading minus = negative number; the rest need a left side
            return
        }
        if let last = mathExpression.last, "+-×÷".contains(last) {
            mathExpression.removeLast()
        }
        mathExpression.append(op)
    }

    /// The same button doubles as "=" once math mode is on. An empty bubble has nothing to
    /// compute, so treat that tap as "never mind" and just exit rather than no-op silently.
    /// A non-empty but unparseable expression is left alone (stays in math mode) so the user
    /// can fix it — `MathExpressionEvaluator` never throws, so there's nothing to catch here.
    /// - Parameter restoringFocus: true for the "=" button, which needs to hand focus back to
    ///   Amount itself. False when called because focus already moved elsewhere (tapping
    ///   straight onto another field while the calculator's up) — forcing it back to Amount
    ///   there would fight whatever the user just tapped.
    private func commitMathExpression(restoringFocus: Bool = true) {
        guard !mathExpression.isEmpty else {
            exitMathMode(restoringFocus: restoringFocus)
            return
        }
        guard let result = MathExpressionEvaluator.evaluate(mathExpression) else { return }
        // `amount` is a magnitude (CurrencyAmountField itself only ever accepts >= 0); the
        // expense/income sign lives in the Type picker, not here.
        viewModel.amount = abs(result)
        exitMathMode(restoringFocus: restoringFocus)
    }

    private func exitMathMode(restoringFocus: Bool = true) {
        mathMode = false
        mathExpression = ""
        if restoringFocus { focusedField = .amount }
    }

    /// Plain (non-currency) decimal string for seeding the bubble — same convention
    /// `CurrencyAmountField` uses for its own editing text, duplicated rather than exposed
    /// since it's a few lines and that view's formatting is private/internal to it.
    private func plainString(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.decimalSeparator = Locale.current.decimalSeparator ?? ","
        formatter.groupingSeparator = ""
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? ""
    }

    // MARK: - Travel

    /// Title + "＋", mirroring `GoalsSection` — this app's established way to say "add one of
    /// these". Keeping creation in the header (rather than inside the picker) leaves the row
    /// below a plain native Picker, and makes the action visible without opening anything.
    private var travelSectionHeader: some View {
        HStack {
            // Explanatory, not a noun: a "Travel" header above a "Travel" picker row said
            // the same word twice. This states what the row is *for*, the way GoalsSection's
            // subtitle does, and reads the same once localized.
            Text("Part of a trip?")
            Spacer()
            Button("Add Travel", systemImage: "plus.circle.fill") {
                showingNewTravel = true
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .foregroundStyle(.accentIndigo)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
    }

    /// Shown until the first travel exists. A picker whose only option is "None" is a dead
    /// control that explains nothing, so the empty state says what the feature is for and
    /// leaves the action to the header's ＋.
    private var travelIntroRow: some View {
        Text("Group a trip's expenses to see what the whole trip cost.")
            .font(.caption)
            .foregroundStyle(.textDim)
            .padding(.vertical, 2)
    }
}

// MARK: - Receipt scan

/// The "this came from a scan, check it" notice — one dismissible banner at the top of the form
/// instead of repeating the same caption under every affected field (up to 4 identical sentences
/// on screen at once, a UX pass on 2026-08-28 cut). Icon + text (never color alone) so it still
/// reads under Differentiate Without Color. Reappears on a fresh scan since `dismissedScanBanner`
/// resets whenever `receiptStatusMessage` changes; individual fields keep an accessibility hint
/// (see the `.accessibilityHint` calls above) so VoiceOver users still get the per-field signal
/// this banner doesn't carry.
private struct ScannedFieldsBanner: View {
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(Color.accentIndigo)
            Text("Some fields were filled from your receipt — review before saving.")
                .font(.subheadline)
                .foregroundStyle(.textMid)
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.textDim)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// Shown under Amount only when the parser found several disagreeing total-keyword lines (the
/// CONTANTI-style ambiguity) — picking one clears the row and fills Amount, marked as scanned.
private struct ReceiptTotalCandidatesRow: View {
    let candidates: [Decimal]
    let currencyCode: String
    let onSelect: (Decimal) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Which total is right?")
                .font(.subheadline)
                .foregroundStyle(.textMid)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(candidates, id: \.self) { candidate in
                        Button(AmountParser.format(candidate, currencyCode: currencyCode)) {
                            onSelect(candidate)
                        }
                        .secondaryButtonStyle()
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Category Chips Grid

struct CategoryChipsGrid: View {
    let categories: [CategorySnapshot]
    let transactionType: TransactionType
    @Binding var selectedCategory: CategorySnapshot?
    let onCategoryCreated: (CategorySnapshot) -> Void
    /// Runs just before the full list opens. The form clears its focus here: left focused,
    /// Amount's keyboard is restored by the system over the sheet (#259).
    var onWillShowAll: () -> Void = {}
    @Query(sort: \CategoryModel.name) private var existingCategories: [CategoryModel]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showAll = false
    @State private var showAddCategory = false
    @State private var openAddCategoryAfterPickerDismiss = false

    /// How many most-used categories to show inline before the "More…" chip. The rest live behind
    /// the full searchable picker so the strip stays short instead of scrolling the whole list.
    private let maxInline = 5

    // Only the top few (most-used first) show inline; the current selection is always included even
    // if it ranks below the cutoff, so the chosen chip stays visible.
    private var inlineCategories: [CategorySnapshot] {
        let top = Array(categories.prefix(maxInline))
        if let sel = selectedCategory,
           categories.contains(where: { $0.id == sel.id }),
           !top.contains(where: { $0.id == sel.id }) {
            return top + [sel]
        }
        return top
    }

    // Compact single-row horizontal scroller instead of a multi-row grid: a required field that
    // must stay reachable above the keyboard shouldn't cost several rows of vertical space. The
    // most-used categories come first (see filteredCategories), the selection auto-scrolls into
    // view, and the "More…" chip opens the full searchable list plus category creation.
    var body: some View {
        chips
        .sheet(isPresented: $showAll, onDismiss: openPendingAddCategorySheet) {
            CategoryPickerSheet(
                categories: categories,
                selectedCategory: $selectedCategory,
                onAddCategory: {
                    openAddCategoryAfterPickerDismiss = true
                    showAll = false
                }
            )
        }
        .sheet(isPresented: $showAddCategory) {
            AddCategorySheet(existingCategories: existingCategories, initialType: transactionType) { category in
                let snapshot = CategorySnapshot(category)
                onCategoryCreated(snapshot)
                selectedCategory = snapshot
            }
        }
    }

    @ViewBuilder
    private var chips: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // A strip of fixed-width chips can't show a name at these sizes, and one chip per
            // screen means a lot of scrolling to choose (#271): full-width rows, one under the
            // other, like the Home and Plan cards at these sizes.
            VStack(spacing: 8) {
                ForEach(inlineCategories) { category in
                    CategoryChip(
                        category: category,
                        isSelected: selectedCategory?.persistentId == category.persistentId
                    ) {
                        selectedCategory = category
                    }
                }
                MoreChip {
                    onWillShowAll()
                    showAll = true
                }
            }
            .padding(.vertical, 2)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("categoryStrip")  // scopes UI-test queries to the form
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(inlineCategories) { category in
                            CategoryChip(
                                category: category,
                                isSelected: selectedCategory?.persistentId == category.persistentId
                            ) {
                                selectedCategory = category
                            }
                            .id(category.id)
                        }
                        MoreChip {
                            onWillShowAll()
                            showAll = true
                        }
                    }
                    .padding(.vertical, 2)
                }
                .accessibilityIdentifier("categoryStrip")  // scopes UI-test queries to the form
                .onChange(of: selectedCategory?.id) { _, id in
                    // Keep the current selection visible; on reset (nil) return to the start.
                    if let id {
                        withAnimation { proxy.scrollTo(id, anchor: .center) }
                    } else if let first = inlineCategories.first {
                        withAnimation { proxy.scrollTo(first.id, anchor: .leading) }
                    }
                }
            }
        }
    }

    private func openPendingAddCategorySheet() {
        guard openAddCategoryAfterPickerDismiss else { return }
        openAddCategoryAfterPickerDismiss = false
        showAddCategory = true
    }
}

/// What sits inside a category chip, sized with the text (#271). Up to the largest regular text
/// size it is the compact column of icon over name, its width and icon growing with the font so
/// a name wraps the same way at every size. From the accessibility sizes it is a full-width row
/// (icon, then the whole name), because no fixed-width chip can show a name there.
private struct ChipLabel: View {
    let systemImage: String
    let title: Text
    let tint: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var chipWidth: CGFloat = 84
    @ScaledMetric(relativeTo: .caption2) private var iconSize: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var iconRow: CGFloat = 24
    @ScaledMetric(relativeTo: .caption2) private var nameMinHeight: CGFloat = 27  // two caption2 lines
    // The icon column grows with the icon: a fixed width let wide symbols (cup, hammer, gamepad)
    // spill over the row's left edge at the largest sizes.
    @ScaledMetric(relativeTo: .title3) private var iconColumn: CGFloat = 40

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            HStack(spacing: 12) {
                icon
                    .font(.title3)
                    .frame(width: iconColumn)
                title
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(.textPrimary)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, 4)
        } else {
            VStack(spacing: 6) {
                icon
                    .font(.system(size: iconSize))
                    .frame(height: iconRow)  // fixed icon row so every chip is the same height
                title
                    .font(.caption2)
                    // Room for 2 lines even for 1-line labels so chips are usually the same
                    // height, but no line limit: a name that needs a third line grows the chip
                    // instead of being cut off (#271).
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: nameMinHeight, alignment: .top)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.textPrimary)
            }
            // Fixed width so chips line up in the horizontal scroller (was maxWidth:.infinity for the grid).
            .frame(width: chipWidth)
        }
    }

    private var icon: some View {
        Image(systemName: systemImage)
            .foregroundStyle(tint)
            .accessibilityHidden(true)  // the button reads as the name alone
    }
}

/// Chip-styled button that opens the full category list. Matches CategoryChip's footprint so it
/// sits flush at the end of the horizontal strip.
struct MoreChip: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ChipLabel(systemImage: "ellipsis", title: Text("More"), tint: .textPrimary)
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.textDim.opacity(0.3), lineWidth: 1)
            )
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
    }
}

/// Full, searchable category grid — the "More…" escape hatch behind the compact strip.
struct CategoryPickerSheet: View {
    let categories: [CategorySnapshot]
    @Binding var selectedCategory: CategorySnapshot?
    let onAddCategory: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption2) private var cellMinimum: CGFloat = 100
    @State private var search = ""

    init(
        categories: [CategorySnapshot],
        selectedCategory: Binding<CategorySnapshot?>,
        onAddCategory: @escaping () -> Void = {}
    ) {
        self.categories = categories
        _selectedCategory = selectedCategory
        self.onAddCategory = onAddCategory
    }

    private var filtered: [CategorySnapshot] {
        Self.matching(categories, search: search)
    }

    /// One column of rows at accessibility sizes; otherwise as many chips as fit, with cells
    /// that grow with the chip (#271).
    private var columns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: cellMinimum), spacing: 12)]
    }

    /// The chip renders `name.localizedCategoryDisplay`, so that is what people type ("Spesa",
    /// not "Groceries"). Matching the raw stored name alone made every built-in category
    /// unsearchable in any non-English locale (#150).
    static func matching(_ categories: [CategorySnapshot], search: String) -> [CategorySnapshot] {
        guard !search.isEmpty else { return categories }
        return categories.filter { $0.name.matchesCategorySearch(search) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(filtered) { category in
                        CategoryChip(
                            category: category,
                            isSelected: selectedCategory?.persistentId == category.persistentId
                        ) {
                            selectedCategory = category
                            dismiss()
                        }
                    }
                }
                .padding()
            }
            .accessibilityIdentifier("categoryPickerGrid")  // scopes UI-test queries to the sheet
            .navigationTitle("Category")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: Text("Search categories"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Icon only: a word here can't scale or fit beside the title (#273). The
                    // title stays the button's VoiceOver label.
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New Category", systemImage: "plus") {
                        dismiss()
                        onAddCategory()
                    }
                    .font(.headline)
                    .foregroundStyle(.accentIndigo)
                    .glassEffect(.regular.interactive())
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground { AppBackground() }
    }
}

struct CategoryChip: View {
    let category: CategorySnapshot
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ChipLabel(
                systemImage: category.systemImage,
                title: Text(category.name.localizedCategoryDisplay),
                tint: category.categoryColor
            )
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .background(
                isSelected
                    ? category.categoryColor.opacity(0.2)
                    : Color.clear
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isSelected ? category.categoryColor : Color.textDim.opacity(0.3),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Goal Chips Grid

struct GoalChipsGrid: View {
    let availableGoals: [GoalSnapshot]
    @Binding var selectedGoal: GoalSnapshot?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(availableGoals) { goal in
                        GoalChip(
                            goal: goal,
                            isSelected: selectedGoal?.id == goal.id
                        ) {
                            selectedGoal = goal
                        }
                        .id(goal.id)
                    }
                }
                .padding(.vertical, 2)
            }
            .accessibilityIdentifier("goalStrip")  // scopes UI-test queries to the form
            .onChange(of: selectedGoal?.id) { _, id in
                if let id {
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                } else if let first = availableGoals.first {
                    withAnimation { proxy.scrollTo(first.id, anchor: .leading) }
                }
            }
        }
    }
}

struct GoalChip: View {
    let goal: GoalSnapshot
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: goal.iconName)
                    .font(.system(size: 20))
                    .foregroundStyle(goal.goalColor)
                    .frame(height: 24)  // fixed icon row so every chip is the same height
                    .accessibilityHidden(true)  // the button reads as the goal name alone

                Text(goal.name)
                    .font(.caption2)
                    // Reserve 2 lines even for 1-line labels so every chip is the same height.
                    .lineLimit(2, reservesSpace: true)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.textPrimary)
            }
            // Fixed width so chips line up in the horizontal scroller (was maxWidth:.infinity for the grid).
            .frame(width: 84)
            .padding(.vertical, 12)
            .padding(.horizontal, 8)
            .background(
                isSelected
                    ? goal.goalColor.opacity(0.2)
                    : Color.clear
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isSelected ? goal.goalColor : Color.textDim.opacity(0.3),
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .cornerRadius(12)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
