import Foundation
import Observation

@MainActor
@Observable
final class FeatureDiscoveryCoordinator {
    private enum Key {
        static let hasCompletedTour = "feature_discovery_has_completed_tour"
        static let lastSeenReleaseVersion = "feature_discovery_last_seen_release_version"
        static let lastSeenReleaseID = "feature_discovery_last_seen_release_id"
    }

    private static let legacyVersionReleaseIDs = ["1.0": "1.0-financial-pulse"]

    var isShowingTour = false
    var releaseToPresent: FeatureDiscoveryManifest.Release?
    var pendingDestination: FeatureDiscoveryDestination?
    private(set) var manifest = FeatureDiscoveryManifest.fallback
    private(set) var mediaBaseURL: URL?
    /// Drives the "New" badge on Settings > Discover. Kept as a stored, explicitly
    /// refreshed property rather than computed from `manifest`/`UserDefaults`, since
    /// `@Observable` can't track a `UserDefaults` read and the badge must update the
    /// moment a release is dismissed, not just on the next `prepare()`.
    private(set) var hasUnseenRelease = false
    private var appVersion = "0"
    private var presentedReleaseID: String?
    private var destinationAfterReleaseDismissal: FeatureDiscoveryDestination?

    private let defaults: UserDefaults
    private let service: FeatureDiscoveryService

    init(defaults: UserDefaults = .standard, service: FeatureDiscoveryService = FeatureDiscoveryService()) {
        self.defaults = defaults
        self.service = service
    }

    func loadAndPrepare(appVersion: String) async {
        #if DEBUG
        // The fixture's release is built in, so skip the network instead of waiting on it.
        if Self.usesUnseenReleaseFixture {
            prepare(content: FeatureDiscoveryLoadedContent(manifest: .fallback, mediaBaseURL: nil), appVersion: appVersion)
            return
        }
        #endif
        let content = await service.load()
        prepare(content: content, appVersion: appVersion)
    }

    func prepare(content: FeatureDiscoveryLoadedContent, appVersion: String) {
        manifest = content.manifest
        mediaBaseURL = content.mediaBaseURL
        self.appVersion = appVersion
        refreshUnseenBadge()

        guard !isShowingTour, releaseToPresent == nil else { return }
        guard defaults.bool(forKey: Key.hasCompletedTour) else {
            isShowingTour = true
            return
        }
        // UI tests: What's New would cover whatever the scenario opens first.
        if PersonalFinanceTrakerApp.skipsOnboarding { return }
        presentUnseenRelease(for: appVersion)
    }

    func showTour() {
        isShowingTour = true
    }

    func finishTour(destination: FeatureDiscoveryDestination) {
        defaults.set(true, forKey: Key.hasCompletedTour)
        isShowingTour = false
        pendingDestination = destination
    }

    func dismissTour() {
        defaults.set(true, forKey: Key.hasCompletedTour)
        isShowingTour = false
    }

    func showWhatsNew(appVersion: String) {
        #if DEBUG
        // `-whatsNewFixture` (#215): a built-in release with action buttons, whatever the remote
        // manifest and the app version say, so a scenario test sees the same content every run.
        if ProcessInfo.processInfo.arguments.contains("-whatsNewFixture") {
            present(FeatureDiscoveryManifest.fallback.releases.first { $0.id == "1.0-financial-pulse" })
            return
        }
        // `-whatsNewTravelsFixture` (#469): the release with "Open Travels", iPad's only route there.
        if ProcessInfo.processInfo.arguments.contains("-whatsNewTravelsFixture") {
            present(FeatureDiscoveryManifest.fallback.releases.first { $0.id == "1.0-highlights-2026-09" })
            return
        }
        #endif
        present(manifest.releases.last { $0.version == appVersion })
    }

    func dismissWhatsNew() {
        if let presentedReleaseID {
            defaults.set(presentedReleaseID, forKey: Key.lastSeenReleaseID)
        }
        releaseToPresent = nil
        refreshUnseenBadge()
    }

    func performReleaseAction(destination: FeatureDiscoveryDestination?) {
        destinationAfterReleaseDismissal = destination
        dismissWhatsNew()
    }

    /// Completes routing only after the What's New sheet is fully gone. Presenting another
    /// sheet while its dismissal animation is still running is unreliable, especially for the
    /// receipt source chooser and the Activity list sheets.
    func completeWhatsNewDismissal() {
        dismissWhatsNew()
        presentedReleaseID = nil
        pendingDestination = destinationAfterReleaseDismissal
        destinationAfterReleaseDismissal = nil
    }

    func consumeDestination() -> FeatureDiscoveryDestination? {
        defer { pendingDestination = nil }
        return pendingDestination
    }

    private func presentUnseenRelease(for appVersion: String) {
        guard let release = unseenRelease(for: appVersion) else { return }
        present(release)
    }

    private func unseenRelease(for appVersion: String) -> FeatureDiscoveryManifest.Release? {
        #if DEBUG
        if Self.usesUnseenReleaseFixture {
            let release = FeatureDiscoveryManifest.fallback.releases.first { $0.id == "1.0-financial-pulse" }
            return migratedSeenReleaseID() == release?.id ? nil : release
        }
        #endif
        guard let release = manifest.releases.last(where: { $0.version == appVersion }),
              migratedSeenReleaseID() != release.id else {
            return nil
        }
        return release
    }

    #if DEBUG
    /// `-unseenReleaseFixture` (#257): a built-in release counts as unseen whatever the remote
    /// manifest and the app version say, so a scenario test always sees the gear's dot.
    private static var usesUnseenReleaseFixture: Bool {
        ProcessInfo.processInfo.arguments.contains("-unseenReleaseFixture")
    }
    #endif

    private func refreshUnseenBadge() {
        hasUnseenRelease = unseenRelease(for: appVersion) != nil
    }

    private func present(_ release: FeatureDiscoveryManifest.Release?) {
        releaseToPresent = release
        presentedReleaseID = release?.id
    }

    private func migratedSeenReleaseID() -> String? {
        if let releaseID = defaults.string(forKey: Key.lastSeenReleaseID) {
            return releaseID
        }
        guard let legacyVersion = defaults.string(forKey: Key.lastSeenReleaseVersion),
              let releaseID = Self.legacyVersionReleaseIDs[legacyVersion] else {
            return nil
        }
        defaults.set(releaseID, forKey: Key.lastSeenReleaseID)
        return releaseID
    }
}
