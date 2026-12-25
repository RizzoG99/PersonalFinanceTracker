//
//  AISummaryView.swift
//  PersonalFinanceTraker
//
//  Preview of the summary to paste into an AI chat (#510), with the names the user can hide.
//

import SwiftData
import SwiftUI

struct AISummaryView: View {
    let repo: any ITransactionRepository

    @Environment(AppSettings.self) private var appSettings
    @Environment(DataChangedSignal.self) private var dataChanged

    private enum LoadState {
        case loading, failed
        case loaded(AISummary.Outcome)
    }

    @State private var state = LoadState.loading
    @State private var choices = AISummaryNameChoices()
    @State private var saved: AISummaryNameStore.Saved?
    @State private var hasLoadedChoices = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .appBackground()
            .navigationTitle("Summary for AI")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: dataChanged.revision) { await load() }
    }

    @ViewBuilder
    private var content: some View {
        switch state {
        case .loading:
            ProgressView("Preparing summary…")
        case .failed:
            ContentUnavailableView {
                Label("Couldn't create the summary", systemImage: "exclamationmark.triangle")
            } description: {
                Text("Your data couldn't be read.")
            } actions: {
                Button("Try Again") {
                    state = .loading
                    Task { await load() }
                }
                .buttonStyle(.borderedProminent)
            }
        case .loaded(.notYet(let availableFrom)):
            ContentUnavailableView {
                Label("No complete cycle yet", systemImage: "calendar.badge.clock")
            } description: {
                if let availableFrom {
                    Text("The summary needs one complete pay cycle of data. Yours will be ready on \(availableFrom.formatted(date: .long, time: .omitted)).")
                } else {
                    Text("The summary needs one complete pay cycle of data.")
                }
            }
        case .loaded(.ready(let summary)):
            AISummaryForm(summary: summary, choices: $choices, saved: $saved)
        }
    }

    private func load() async {
        // Once: a reload must not overwrite what the user is editing.
        if !hasLoadedChoices {
            saved = AISummaryNameStore.load()
            choices = saved?.choices ?? .init()
            hasLoadedChoices = true
        }
        do {
            let transactions = try await repo.fetchAll()
            let categories = try await repo.fetchCategories()
            let goals = try await repo.fetchGoals()
            let rules = try await repo.fetchActiveRecurrenceRules()
            state = .loaded(AISummary.make(
                transactions: transactions, categories: categories, goals: goals, rules: rules,
                payCycleStartDay: appSettings.payCycleStartDay, currencyService: CurrencyService()
            ))
        } catch is CancellationError {
            // Superseded by a newer load.
        } catch {
            state = .failed
        }
    }
}

// MARK: - Ready

private struct AISummaryForm: View {
    let summary: AISummary
    @Binding var choices: AISummaryNameChoices
    @Binding var saved: AISummaryNameStore.Saved?

    @Environment(AppSettings.self) private var appSettings
    @State private var shareRequest: TransactionsShareRequest?
    @State private var copiedAt: Date?
    @State private var isAskingToRemember = false
    @State private var answeredChoices: AISummaryNameChoices?

    /// The one string Copy and Share send.
    private var outgoingText: String { summary.text(choices: choices) }

    private var copyTitle: LocalizedStringKey { copiedAt == nil ? "Copy" : "Copied" }

    private var isAnyNameOrNoteShowing: Bool {
        summary.customNames.contains { !choices.hidden.contains($0.id) }
            || summary.recurringNotes.contains { choices.shownNotes.contains($0.id) }
    }

    var body: some View {
        Form {
            introSection
            if !summary.customNames.isEmpty {
                namesSection
            }
            if !summary.recurringNotes.isEmpty {
                notesSection
            }
            // With notes only and none showing, there is nothing to hide or show.
            if isAnyNameOrNoteShowing || !summary.customNames.isEmpty {
                allNamesSection
            }
            previewSection
            actionsSection
        }
        .appFormBackground()
        .readableWidth()
        .task(id: copiedAt) {
            guard copiedAt != nil else { return }
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedAt = nil }
        }
        .alert("Remember these names for next time?", isPresented: $isAskingToRemember) {
            Button("Remember", action: remember)
            Button("Just This Time", role: .cancel) { answeredChoices = choices }
        }
    }

    private var introSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Text("A short text summary of your finances, ready to paste into an AI chat.")
                    .foregroundStyle(.textPrimary)
                Text("Check the names before sharing. Amounts are rounded, but still show roughly how much you earn.")
                    .font(.subheadline)
                    .foregroundStyle(.textMid)
                Text("Your balance isn't included: add it in the chat for better advice.")
                    .font(.subheadline)
                    .foregroundStyle(.textMid)
            }
            .padding(.vertical, 4)
        }
        .appFormSectionBackground()
    }

    private var namesSection: some View {
        Section {
            ForEach(Array(summary.customNames.enumerated()), id: \.element.id) { index, name in
                Toggle(isOn: $choices[isVisible: name.id]) {
                    HStack {
                        Text(verbatim: name.name)
                        if isNew(name) {
                            NewContentBadge()
                        }
                    }
                }
                .accessibilityIdentifier("aiSummaryName-\(index)")
            }
        } header: {
            header("NAMES")
        }
        .appFormSectionBackground()
    }

    private var notesSection: some View {
        Section {
            ForEach(Array(summary.recurringNotes.enumerated()), id: \.element.id) { index, item in
                Toggle(isOn: $choices[showsNote: item.id]) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: item.itemLabel)
                        Text(verbatim: item.note)
                            .font(.caption)
                            .foregroundStyle(.textDim)
                    }
                }
                .accessibilityIdentifier("aiSummaryNote-\(index)")
            }
        } header: {
            header("RECURRING PAYMENTS")
        } footer: {
            Text("Names come from your notes, without numbers. They can include people or bank text.")
                .font(.caption)
                .foregroundStyle(.textDim)
        }
        .appFormSectionBackground()
    }

    private var allNamesSection: some View {
        Section {
            if isAnyNameOrNoteShowing {
                Button("Hide all names", systemImage: "eye.slash") {
                    choices.hidden.formUnion(summary.customNames.map(\.id))
                    choices.shownNotes = []
                }
            } else {
                Button("Show all names", systemImage: "eye") {
                    choices.hidden.subtract(summary.customNames.map(\.id))
                }
            }
        }
        .appFormSectionBackground()
    }

    private var previewSection: some View {
        Section {
            // Masked sections are different strings, so no real amount is in the view tree.
            ForEach(summary.sections(choices: choices, masked: appSettings.hideAmounts), id: \.id) { section in
                previewText(section.text)
                    .accessibilityIdentifier("aiSummary-\(section.id.rawValue)")
            }
        } header: {
            header("PREVIEW")
        }
        .appFormSectionBackground()
    }

    @ViewBuilder
    private func previewText(_ text: String) -> some View {
        let content = Text(verbatim: text)
            .font(.subheadline)
            .foregroundStyle(.textPrimary)
        if appSettings.hideAmounts {
            content
        } else {
            content.textSelection(.enabled)
        }
    }

    private var actionsSection: some View {
        Section {
            Button {
                shareRequest = TransactionsShareRequest(text: outgoingText)
            } label: {
                actionLabel("Share", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(appSettings.hideAmounts)
            .background {
                TransactionsSharePresenter(request: $shareRequest, onCompletion: offerToRemember)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }

            Button(action: copy) {
                actionLabel(copyTitle, systemImage: copiedAt == nil ? "doc.on.doc" : "checkmark")
            }
            .secondaryButtonStyle()
            .controlSize(.large)
            .disabled(appSettings.hideAmounts)
            .accessibilityLabel("Copy")

            if appSettings.hideAmounts {
                Button {
                    appSettings.toggleHideAmounts()
                } label: {
                    actionLabel("Show amounts", systemImage: "eye")
                }
                .secondaryButtonStyle()
                .controlSize(.large)
            }
        }
        .listRowSeparator(.hidden)
        .appFormSectionBackground()
    }

    /// Not a `Label`: a Form tints its icon with the accent color, invisible on the indigo button.
    private func actionLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
            Text(title)
        }
        .frame(maxWidth: .infinity)
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.textDim)
    }

    /// A name that appeared after the choices were saved: it is showing, though never approved.
    private func isNew(_ name: AISummary.CustomName) -> Bool {
        guard let saved else { return false }
        return !saved.knownNames.contains(name.id)
    }

    private func copy() {
        UIPasteboard.general.string = outgoingText
        copiedAt = .now
        AccessibilityNotification.Announcement(String(localized: "Copied")).post()
        offerToRemember()
    }

    private func offerToRemember() {
        guard choices != saved?.choices ?? .init(), choices != answeredChoices else { return }
        isAskingToRemember = true
    }

    private func remember() {
        let new = AISummaryNameStore.Saved(choices: choices, knownNames: Set(summary.customNames.map(\.id)))
        AISummaryNameStore.save(new)
        saved = new
        answeredChoices = choices
    }
}

/// The choices as toggle values.
private extension AISummaryNameChoices {
    subscript(isVisible id: String) -> Bool {
        get { !hidden.contains(id) }
        set {
            if newValue { hidden.remove(id) } else { hidden.insert(id) }
        }
    }

    subscript(showsNote id: String) -> Bool {
        get { shownNotes.contains(id) }
        set {
            if newValue { shownNotes.insert(id) } else { shownNotes.remove(id) }
        }
    }
}

@MainActor private func summaryPreview() -> some View {
    let schema = Schema([TransactionModel.self, CategoryModel.self, CreditCardModel.self, GoalModel.self, TravelModel.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try! ModelContainer(for: schema, configurations: [config])
    SampleData.populateModelContext(container.mainContext)
    let repo: any ITransactionRepository = TransactionActor(modelContainer: container)
    return NavigationStack {
        AISummaryView(repo: repo)
    }
    .environment(AppSettings())
    .environment(DataChangedSignal())
}

#Preview { summaryPreview() }
