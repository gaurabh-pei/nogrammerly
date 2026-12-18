import Carbon.HIToolbox
import Foundation

/// A system-wide keyboard shortcut. Uses Carbon's RegisterEventHotKey, which needs no Accessibility or Input
/// Monitoring permission. It takes the combination from every app's own menus while registered, which is why
/// Fix All's shortcut is off until the user turns it on in Settings.
@MainActor
final class HotKey {
    // Released in deinit too, so a HotKey dropped without unregister() never leaves Carbon a dangling pointer.
    nonisolated(unsafe) private var ref: EventHotKeyRef?
    nonisolated(unsafe) private var handler: EventHandlerRef?
    private let id: UInt32
    private let action: () -> Void
    private static var nextID: UInt32 = 1

    /// ⌘⇧1: fix every suggestion in the focused field.
    static let fixAllKey = (keyCode: UInt32(kVK_ANSI_1), modifiers: UInt32(cmdKey | shiftKey), display: "⌘⇧1")

    /// Why a shortcut could not be registered.
    struct Failure: Error {
        let status: OSStatus
        /// Another app already registered the combination as a global shortcut.
        var takenByAnotherApp: Bool { status == OSStatus(eventHotKeyExistsErr) }
    }

    /// Throws when another app already registered the combination as a global shortcut, or registration fails.
    init(keyCode: UInt32, modifiers: UInt32, action: @escaping () -> Void) throws(Failure) {
        self.action = action
        id = Self.nextID
        Self.nextID += 1
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var pressed = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &pressed) == noErr else { return OSStatus(eventNotHandledErr) }
            let hotKey = Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue()
            // Carbon delivers hot-key events on the main thread.
            return MainActor.assumeIsolated {
                guard pressed.signature == HotKey.signature, pressed.id == hotKey.id else { return OSStatus(eventNotHandledErr) }
                hotKey.action()
                return noErr
            }
        }, 1, &type, context, &handler)
        guard installed == noErr else { throw Failure(status: installed) }
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let registered = RegisterEventHotKey(keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &ref)
        guard registered == noErr else {
            unregister()
            throw Failure(status: registered)
        }
    }

    private static let signature = OSType(0x4E474D59) // NGMY

    func unregister() { release() }

    nonisolated private func release() {
        if let ref { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
        ref = nil; handler = nil
    }

    deinit { release() }
}
