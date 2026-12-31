//
//  AppToolbarModifier.swift
//  PersonalFinanceTraker
//

import SwiftUI
import UIKit

struct AppToolbarModifier: ViewModifier {
    @Environment(ProfileViewModel.self) private var profileViewModel: ProfileViewModel
    @Environment(TransactionListViewModel.self) private var transactionViewModel: TransactionListViewModel
    @Environment(DataChangedSignal.self) private var dataChanged: DataChangedSignal
    /// Optional, not required: this modifier's host-view previews (Dashboard, Activity,
    /// Insights, Credit) don't inject the coordinator, and a missing non-optional
    /// `@Environment` traps at render time — nil-means-no-dot is the right failure mode
    /// for a purely decorative indicator.
    @Environment(FeatureDiscoveryCoordinator.self) private var featureDiscovery: FeatureDiscoveryCoordinator?
    @Binding var showingAddItemView: Bool
    /// When false, the gear/＋ items are hidden (e.g. while the Activity list is in
    /// multi-select mode and shows its own Cancel / count / Select All toolbar instead).
    var enabled: Bool = true
    /// When set, a second "Scan receipt" button appears next to "+ Add" that jumps straight to
    /// the scan-source dialog and runs capture right from here — see ReceiptScanShortcut's header
    /// comment for why the whole flow lives on this button rather than inside Add Transaction.
    /// Fires with the parsed result once scanning succeeds. Nil hides the button (e.g. previews).
    var onScanned: ((ReceiptScan) -> Void)? = nil
    @State private var showingProfile = false
    @State private var selectedDetent: PresentationDetent = .large
    @State private var showingScanDialog = false
    /// The gear glyph scales with Dynamic Type via `.font(.headline)`; scaling the dot the same
    /// way keeps it proportionally readable at large accessibility sizes instead of shrinking
    /// relative to the glyph it's supposed to be flagging.
    @ScaledMetric(relativeTo: .headline) private var unseenDotDiameter: CGFloat = 9

    /// The iPad shell owns these actions itself — Settings is a sidebar destination and Add
    /// lives in the shell's toolbar — so showing them again per screen would duplicate both.
    /// The sheets below still apply: ProfileView can trigger the import flow from anywhere.
    private var showsItems: Bool {
        enabled && UIDevice.current.userInterfaceIdiom != .pad
    }

    func body(content: Content) -> some View {
        @Bindable var transactionViewModel = transactionViewModel
        return content
            .toolbar {
                if showsItems {
                    ToolbarItem(placement: .topBarLeading) {
                        let hasUnseenRelease = featureDiscovery?.hasUnseenRelease == true
                        Button {
                            selectedDetent = .large
                            showingProfile = true
                        } label: {
                            // Titled, so it has a name when a narrow bar moves it to the "…" menu (#522).
                            Label {
                                Text("Settings")
                            } icon: {
                                Image(systemName: "gear")
                                    .overlay(alignment: .topTrailing) {
                                        if hasUnseenRelease {
                                            Circle()
                                                .fill(Color.accentIndigo)
                                                .frame(width: unseenDotDiameter, height: unseenDotDiameter)
                                        }
                                    }
                            }
                        }
                        .buttonStyle(DrawnIconButtonStyle())
                        .font(.headline)
                        .foregroundStyle(.textPrimary)
                        .tint(Color.textPrimary)
                        .accessibilityLabel("Open profile")
                        .accessibilityValue(hasUnseenRelease ? Text("New") : Text(verbatim: ""))
                    }
                    if onScanned != nil {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Scan receipt", systemImage: "doc.text.viewfinder") {
                                showingScanDialog = true
                            }
                            .font(.headline)
                            // Tint, not foregroundStyle: iOS 26 draws a title+symbol toolbar button
                            // as a bar item in the inherited tint and ignores its foreground (#257).
                            .tint(Color.textPrimary)
                            .accessibilityHint("Fill a new transaction from a photo of a receipt")
                            // Attached directly to this button (not up at the shell/TabView level)
                            // so the confirmationDialog anchors to it — anchoring it further up
                            // the tree floated the dialog to a wrong, off-center position on iOS 26.
                            .receiptScanShortcut(isPresented: $showingScanDialog) { scan in
                                onScanned?(scan)
                            }
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Add transaction", systemImage: "plus") {
                            showingAddItemView = true
                        }
                        .font(.headline)
                        // The one prominent action: filled with the inherited indigo tint, white glyph.
                        .buttonStyle(.glassProminent)
                    }
                    .staysInBar()
                }
            }
            .sheet(isPresented: $showingProfile) {
                ProfileView(viewModel: profileViewModel, selectedDetent: $selectedDetent)
                    .environment(dataChanged)
                    .presentationDetents([.medium, .large], selection: $selectedDetent)
                    .presentationBackground { AppBackground() }
            }
            // ImportFlowView is at the same level as ProfileView so there's
            // never more than one sheet on screen at a time
            .sheet(isPresented: $transactionViewModel.showingImportFlow) {
                ImportFlowView(viewModel: transactionViewModel)
            }
            .onChange(of: transactionViewModel.showingImportFlow) { _, isShowing in
                if isShowing { showingProfile = false }
            }
            .alert(
                "Import",
                isPresented: Binding(
                    get: { transactionViewModel.importError != nil },
                    set: { if !$0 { transactionViewModel.importError = nil } }
                )
            ) {
                Button("OK") { transactionViewModel.importError = nil }
            } message: {
                Text(transactionViewModel.importError ?? "")
            }
    }
}

/// Makes the bar draw the label's icon as it is. With a system style, a titled button becomes a
/// standard bar item, which keeps the symbol but loses its dot and its VoiceOver value.
private struct DrawnIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.labelStyle(.iconOnly)
    }
}

private extension ToolbarContent {
    /// Last to move to the "…" menu when the bar runs out of room, as on a folded iPhone Duo in
    /// landscape (#522). Before iOS 27 the system alone decides.
    @ToolbarContentBuilder
    func staysInBar() -> some ToolbarContent {
        // Compiler check too: CI builds with Xcode 26, whose SDK doesn't have the API.
        #if compiler(>=6.4)
        if #available(iOS 27, *) {
            visibilityPriority(.high)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

extension View {
    func appToolbar(showingAddItemView: Binding<Bool>, enabled: Bool = true, onScanned: ((ReceiptScan) -> Void)? = nil) -> some View {
        modifier(AppToolbarModifier(showingAddItemView: showingAddItemView, enabled: enabled, onScanned: onScanned))
    }
}
