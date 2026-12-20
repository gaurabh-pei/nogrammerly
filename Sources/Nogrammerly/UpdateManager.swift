import AppKit
import Sparkle

/// Thin wrapper around Sparkle 2 that stays dormant outside a packaged `.app` bundle
/// (for example during `swift test` or bare `swift run`), and handles gentle reminders
/// so menu-bar / accessory mode (`hideFromDock`) never steals focus unexpectedly.
@MainActor
final class UpdateManager: NSObject, SPUStandardUserDriverDelegate {
    private let bundle: Bundle
    private var controller: SPUStandardUpdaterController?
    private var canCheckObservation: NSKeyValueObservation?
    private(set) var pendingUpdateVersion: String?
    var onStateChange: (() -> Void)?

    init(bundle: Bundle = .main) {
        self.bundle = bundle
        super.init()

        // Only start Sparkle when running inside a real .app bundle with both a feed URL and EdDSA public key configured.
        guard bundle === Bundle.main,
              bundle.bundleURL.pathExtension.lowercased() == "app",
              let feedURL = bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String,
              !feedURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let publicKey = bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String,
              !publicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }

        let controller = SPUStandardUpdaterController(
            startingUpdater: true,
            updaterDelegate: nil,
            userDriverDelegate: self
        )
        self.controller = controller
        canCheckObservation = controller.updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.onStateChange?()
            }
        }
    }

    var isAvailable: Bool { controller != nil }

    var canCheckForUpdates: Bool { controller?.updater.canCheckForUpdates ?? false }

    var automaticallyChecksForUpdates: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set {
            guard let controller else { return }
            controller.updater.automaticallyChecksForUpdates = newValue
            onStateChange?()
        }
    }

    var currentVersion: String {
        (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "dev"
    }

    func checkForUpdates() {
        guard let controller else { return }
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUStandardUserDriverDelegate (Gentle Scheduled Update Reminders)

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        immediateFocus
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        let version = update.displayVersionString
        Task { @MainActor [weak self] in
            self?.pendingUpdateVersion = version
            self?.onStateChange?()
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        Task { @MainActor [weak self] in
            guard let self, self.pendingUpdateVersion != nil else { return }
            self.pendingUpdateVersion = nil
            self.onStateChange?()
        }
    }
}
