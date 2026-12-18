import Foundation
import AppKit

@MainActor
struct AppPreferences {
    private static let hideFromDockKey = "hideFromDock"
    private static let fixAllShortcutKey = "fixAllShortcut"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var hideFromDock: Bool {
        get { defaults.bool(forKey: Self.hideFromDockKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.hideFromDockKey) }
    }

    /// ⌘⇧1 runs Fix All from any app. Off by default: a global shortcut takes the combination from every app.
    var fixAllShortcut: Bool {
        get { defaults.bool(forKey: Self.fixAllShortcutKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.fixAllShortcutKey) }
    }

    var activationPolicy: NSApplication.ActivationPolicy {
        hideFromDock ? .accessory : .regular
    }
}
