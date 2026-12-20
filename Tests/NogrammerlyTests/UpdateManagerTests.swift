import Foundation
import Testing
@testable import Nogrammerly

@MainActor
@Suite struct UpdateManagerTests {
    @Test func safelyNoOpsOutsideAppBundle() {
        let manager = UpdateManager()

        #expect(!manager.isAvailable)
        #expect(!manager.canCheckForUpdates)
        #expect(!manager.automaticallyChecksForUpdates)
        #expect(manager.pendingUpdateVersion == nil)
        #expect(!manager.currentVersion.isEmpty)

        // Mutations and update checks must remain safe no-ops when Sparkle isn't active.
        manager.automaticallyChecksForUpdates = true
        #expect(!manager.automaticallyChecksForUpdates)
        manager.checkForUpdates()
        #expect(manager.pendingUpdateVersion == nil)
    }
}
