import AppKit
import NogrammerlyCore
import ApplicationServices

/// Grammarly-style assistance in other apps: reads the focused text field through the Accessibility API,
/// underlines issues in a click-through overlay, and offers fixes when the user right-clicks an underline.
@MainActor
final class SystemWritingAssistant: NSObject, NSMenuDelegate {
    /// An issue currently drawn on screen; `rect` is in Accessibility (top-left origin) screen coordinates.
    private struct Mark { let suggestion: WritingSuggestion; let rect: CGRect }

    private var pollTimer: Timer?
    private var permissionTimer: Timer?
    private var eventTap: CFMachPort?
    /// Apps whose AXEnhancedUserInterface Nogrammerly switched on; cleared again by `releaseEnhancedUserInterface()`.
    /// Keyed by PID but holding the app itself, so a reused PID never gets its flag changed.
    private var enhancedApps: [pid_t: NSRunningApplication] = [:]
    private var swallowNextRightMouseUp = false
    /// Set by "Show <app> menu" so the replayed right-click reaches the app instead of opening our menu again.
    private var passNextRightClick = false
    private var element: AXUIElement?
    private var text = ""
    private var needsReanalysis = false
    private var suggestions: [WritingSuggestion] = []
    private var marks: [Mark] = []
    /// Paragraph children of the focused field and their text, read once per layout pass for the #25 fallback.
    private var paragraphs: (element: AXUIElement, children: [AXUIElement], texts: [String])?
    private var ignored = Set<String>()
    private var proofreadTask: Task<Void, Never>?
    private let overlay = UnderlineOverlay()
    private lazy var fieldButton = FieldButtonPanel { [weak self] in self?.showFieldMenu() }
    private let rewritePanel = RewritePanel()
    /// ⌘⇧1 while everywhere mode runs and the Settings option is on; nil otherwise or when another app holds it.
    private var fixAllHotKey: HotKey?
    /// True while Fix All applies its fixes one by one, so a second press cannot interleave with the first.
    private var isApplyingFixes = false
    /// Bumped by every Fix All and by stop(), so a pending step of an earlier batch knows it no longer applies.
    private var fixBatch = 0
    /// The user's clipboard, saved at a batch's first paste fallback and restored once when the batch ends, so
    /// overlapping pastes never save one of the replacements as "the user's clipboard".
    private var batchClipboard: [[(NSPasteboard.PasteboardType, Data)]]?
    /// Why the Fix All shortcut could not be registered, for the menu.
    private var fixAllShortcutProblem: String?
    /// The selection a right-click landed on; `rect` is in Accessibility screen coordinates.
    private struct Selection { let element: AXUIElement; let range: NSRange; let text: String; let rect: CGRect; let location: CGPoint }
    private var menuSelection: Selection?
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    var onStateChange: ((String) -> Void)?
    var onOpenApp: (() -> Void)?
    var onOpenSetup: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    var isRunning: Bool { pollTimer != nil }
    var isWaitingForAccessibility: Bool { permissionTimer != nil }

    override init() {
        super.init()
        statusItem.button?.title = "✦"
        statusItem.button?.toolTip = "Nogrammerly"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func start() {
        guard !isRunning else { return }
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        permissionTimer?.invalidate(); permissionTimer = nil
        guard AXIsProcessTrustedWithOptions(options) else {
            permissionTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, AXIsProcessTrusted() else { return }
                    self.start()
                }
            }
            report("Waiting for Accessibility access: System Settings › Privacy & Security › Accessibility. If Nogrammerly is already listed, remove it with − and add it again.")
            return
        }
        installRightClickTap()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(appActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        if let app = NSWorkspace.shared.frontmostApplication { exposeAccessibility(of: app) }
        pollTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.poll() } }
        report("Everywhere mode is on. Right-click an underlined word in any app for suggestions."
            + (updateFixAllShortcut().map { " " + $0 } ?? ""))
    }

    /// Re-checks the focused field on the next poll even if its text has not changed (e.g. once Harper is ready).
    /// `text` stays paired with `suggestions` until then, so a fix applied meanwhile still sees matching ranges.
    func refreshAnalysis() { needsReanalysis = true }

    /// Re-checks the focused field only if it still holds `caughtUp` (a background Harper pass for that text finished).
    func refreshAnalysis(ifShowing caughtUp: String) {
        if HarperEngine.same(text, caughtUp) { needsReanalysis = true }
    }

    /// Registers ⌘⇧1 when everywhere mode runs and the Settings option is on, and releases it otherwise.
    /// Returns a note for the user when the shortcut could not be registered.
    @discardableResult
    func updateFixAllShortcut() -> String? {
        guard isRunning, AppPreferences().fixAllShortcut else { fixAllHotKey?.unregister(); fixAllHotKey = nil; return nil }
        guard fixAllHotKey == nil else { return nil }
        let key = HotKey.fixAllKey
        do {
            fixAllHotKey = try HotKey(keyCode: key.keyCode, modifiers: key.modifiers) { [weak self] in self?.fixFocusedField() }
            fixAllShortcutProblem = nil
        } catch {
            fixAllShortcutProblem = error.takenByAnotherApp
                ? "another app uses \(key.display)"
                : "\(key.display) could not be registered (error \(error.status))"
        }
        return fixAllShortcutProblem.map { "Fix All has no shortcut: \($0)." }
    }

    func stop() {
        pollTimer?.invalidate(); pollTimer = nil
        permissionTimer?.invalidate(); permissionTimer = nil
        fixAllHotKey?.unregister(); fixAllHotKey = nil
        // A Fix All still running stops here; its pending step sees the new batch number and does nothing.
        fixBatch += 1
        if isApplyingFixes { finishFixes(restoreAfter: Self.pasteSettle) }
        if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: false) }
        rewritePanel.close()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        releaseEnhancedUserInterface()
        reset()
        report("Everywhere mode is paused.")
    }

    // MARK: Watching the focused field

    /// Electron apps (Slack, Discord, VS Code…) only build their accessibility tree when asked; Grammarly does the same.
    @objc private func appActivated(_ note: Notification) {
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { exposeAccessibility(of: app) }
    }

    private func exposeAccessibility(of app: NSRunningApplication) {
        guard app.processIdentifier != getpid() else { return }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetAttributeValue(element, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        // Chromium browsers ignore AXManualAccessibility and only build their tree for assistive tech, which they
        // detect through AXEnhancedUserInterface. The call reports kAXErrorNotImplemented but still takes effect,
        // so its result is ignored. The flag has side effects (slower window animations), so it is limited to
        // Chromium browsers and switched off again when everywhere mode stops.
        if Self.needsEnhancedUserInterface(bundleID: app.bundleIdentifier), enhancedApps[app.processIdentifier] == nil {
            // If assistive tech (VoiceOver, another checker) already turned it on, it isn't ours to turn off later.
            var current: AnyObject?
            let alreadyOn = AXUIElementCopyAttributeValue(element, "AXEnhancedUserInterface" as CFString, &current) == .success
                && (current as? Bool) == true
            AXUIElementSetAttributeValue(element, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue)
            if !alreadyOn { enhancedApps[app.processIdentifier] = app }
        }
    }

    /// Clears AXEnhancedUserInterface on every browser Nogrammerly set it on, so they don't keep paying for it.
    /// Leaves it on while VoiceOver runs, because VoiceOver depends on it.
    func releaseEnhancedUserInterface() {
        defer { enhancedApps.removeAll() }
        guard !NSWorkspace.shared.isVoiceOverEnabled else { return }
        for (pid, app) in enhancedApps where !app.isTerminated {
            AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXEnhancedUserInterface" as CFString, kCFBooleanFalse)
        }
    }

    /// Chromium-based browsers, matched by bundle ID prefix so beta, dev and canary channels are included.
    static func needsEnhancedUserInterface(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        let prefixes = ["com.google.Chrome", "org.chromium.Chromium", "com.brave.Browser", "com.microsoft.edgemac",
                        "company.thebrowser.Browser", "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.operasoftware.OperaGX"]
        return prefixes.contains { bundleID == $0 || bundleID.hasPrefix($0 + ".") }
    }

    private func poll() {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier != getpid(),
              let focused = focusedTextElement(), let value = fieldText(of: focused),
              !value.isEmpty, (value as NSString).length <= WritingEngine.maxLength else { reset(); return }

        // UTF-16 comparison: canonically equivalent text ("é" vs "e\u{301}") still has different offsets.
        if element == nil || !CFEqual(element, focused) || !value.utf16.elementsEqual(text.utf16) || needsReanalysis {
            element = focused
            text = value
            needsReanalysis = false
            suggestions = MacWritingEngine.analyze(value).suggestions.filter { !ignored.contains($0.ignoreKey) }
            scheduleProofread(of: value)
        }
        layoutMarks()
    }

    private func focusedTextElement() -> AXUIElement? {
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        // Never read password fields.
        let subrole = attribute(kAXSubroleAttribute, of: element) as? String
        if subrole == kAXSecureTextFieldSubrole as String { return nil }
        // Address bars and search fields hold URLs and queries, not prose (#27).
        if Self.isAddressOrSearchField(role: attribute(kAXRoleAttribute, of: element) as? String, subrole: subrole,
                                       ancestorRoles: ancestorRoles(of: element)) { return nil }
        // Editable web views (Mail's compose body, #35) report their text only through text markers.
        if usesTextMarkers(element) { return element }
        // Only editable text: it must report a selection range (static labels and web page text do not)…
        var selection: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &selection) == .success else { return nil }
        // …and accept new text. Read-only text views such as Terminal's scrollback report a selection too.
        guard isSettable(kAXSelectedTextAttribute, of: element) || isSettable(kAXValueAttribute, of: element) else { return nil }
        return element
    }

    /// A search field anywhere, or a single-line field inside a window toolbar (Safari's "Address and search bar" is an
    /// AXTextField six levels under the window's AXToolbar). Text areas and web page content are never skipped.
    /// `ancestorRoles` is only evaluated for single-line fields, since walking parents costs an AX call per level.
    static func isAddressOrSearchField(role: String?, subrole: String?, ancestorRoles: @autoclosure () -> [String]) -> Bool {
        if subrole == kAXSearchFieldSubrole as String { return true }
        guard role == kAXTextFieldRole as String || role == kAXComboBoxRole as String else { return false }
        return ancestorRoles().contains(kAXToolbarRole as String)
    }

    /// Roles of the element's ancestors, nearest first, up to and including its window. Stops at a web area, so a
    /// text field on a web page is judged by the page, not by the browser chrome around it.
    private func ancestorRoles(of element: AXUIElement) -> [String] {
        Self.ancestorRoles(from: element, parent: { [self] current in
            guard let parent = attribute(kAXParentAttribute, of: current), CFGetTypeID(parent) == AXUIElementGetTypeID() else { return nil }
            return (parent as! AXUIElement)
        }, role: { [self] in attribute(kAXRoleAttribute, of: $0) as? String })
    }

    /// The walk behind `ancestorRoles(of:)`, separated from Accessibility so it can be tested. It runs to the window
    /// and stops early at a web area (page content is not browser chrome) or at an ancestor whose role can't be read,
    /// so an unknown boundary never exposes the toolbar above it. The cap only guards against a cyclic tree.
    static func ancestorRoles<Element>(from element: Element, parent: (Element) -> Element?, role: (Element) -> String?) -> [String] {
        var roles: [String] = []
        var current = element
        for _ in 0..<64 {
            guard let next = parent(current) else { break }
            current = next
            guard let role = role(current), role != "AXWebArea" else { break }
            roles.append(role)
            if role == kAXWindowRole as String { break }
        }
        return roles
    }

    private func isSettable(_ name: String, of element: AXUIElement) -> Bool {
        var settable: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, name as CFString, &settable) == .success && settable.boolValue
    }

    /// Debounced on-device model pass; merges its findings behind the instant spelling/style results.
    private func scheduleProofread(of value: String) {
        proofreadTask?.cancel()
        proofreadTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            let found = await AIWriter.proofread(value)
            guard let self, !Task.isCancelled, self.text == value else { return }
            self.suggestions = WritingEngine.merge(self.suggestions, found.filter { !self.ignored.contains($0.ignoreKey) })
            self.layoutMarks()
        }
    }

    private func layoutMarks() {
        guard let element else { return }
        paragraphs = nil
        let frame = visibleFrame(of: element)
        marks = suggestions.compactMap { suggestion in
            guard let rect = bounds(of: suggestion.range, in: element), rect.width > 0, rect.height > 0, rect.height < 120,
                  frame?.insetBy(dx: -2, dy: -2).contains(rect) == true else { return nil }
            return Mark(suggestion: suggestion, rect: rect)
        }
        overlay.show(marks.map { (rect: toCocoa($0.rect), color: $0.suggestion.kind.color) })
        statusItem.button?.title = suggestions.isEmpty ? "✦" : "✦ \(suggestions.count)"
        if let frame { fieldButton.show(at: toCocoa(frame), issues: suggestions.count) } else { fieldButton.orderOut(nil) }
    }

    private func reset() {
        proofreadTask?.cancel()
        element = nil; text = ""; suggestions = []; marks = []; paragraphs = nil; markerFieldCache = nil
        overlay.orderOut(nil)
        fieldButton.orderOut(nil)
        statusItem.button?.title = "✦"
    }

    // MARK: Right-click

    private func installRightClickTap() {
        if let eventTap { CGEvent.tapEnable(tap: eventTap, enable: true); return }
        let mask = CGEventMask(1 << CGEventType.rightMouseDown.rawValue) | CGEventMask(1 << CGEventType.rightMouseUp.rawValue)
        let context = Unmanaged.passUnretained(self).toOpaque()
        eventTap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, userInfo in
            guard let userInfo else { return Unmanaged.passUnretained(event) }
            let assistant = Unmanaged<SystemWritingAssistant>.fromOpaque(userInfo).takeUnretainedValue()
            // The tap's run-loop source is on the main run loop, so this callback runs on the main thread.
            let consumed = MainActor.assumeIsolated { assistant.handleTapEvent(type: type, location: event.location) }
            return consumed ? nil : Unmanaged.passUnretained(event)
        }, userInfo: context)
        guard let eventTap else {
            report("Underlines are on, but the right-click menu could not start. Use the ✦ menu-bar icon to apply suggestions.")
            return
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0), .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    /// Returns true when the event should be swallowed (only right-clicks that land on an underline).
    private func handleTapEvent(type: CGEventType, location: CGPoint) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if let eventTap, isRunning { CGEvent.tapEnable(tap: eventTap, enable: true) }
            return false
        case .rightMouseDown:
            if passNextRightClick { passNextRightClick = false; return false }
            guard isRunning else { return false }
            if let selection = selection(under: location) {
                swallowNextRightMouseUp = true
                DispatchQueue.main.async { [weak self] in self?.showSelectionMenu(for: selection) }
                return true
            }
            guard let hit = marks.first(where: { $0.rect.insetBy(dx: -2, dy: -4).contains(location) }) else { return false }
            swallowNextRightMouseUp = true
            DispatchQueue.main.async { [weak self] in self?.showMenu(for: hit.suggestion) }
            return true
        case .rightMouseUp:
            defer { swallowNextRightMouseUp = false }
            return swallowNextRightMouseUp
        default:
            return false
        }
    }

    /// The focused field's selection, if a right-click at `location` lands on it.
    private func selection(under location: CGPoint) -> Selection? {
        guard let element, let range = selectedRange(of: element), range.length > 0,
              let rect = bounds(of: range, in: element), rect.insetBy(dx: -2, dy: -4).contains(location),
              let value = fieldText(of: element), NSMaxRange(range) <= (value as NSString).length else { return nil }
        return Selection(element: element, range: range, text: (value as NSString).substring(with: range), rect: rect, location: location)
    }

    /// Right-click on selected text: rewrite it, act on issues inside it, or fall through to the app's own menu.
    private func showSelectionMenu(for selection: Selection) {
        menuSelection = selection
        let menu = NSMenu()
        menu.autoenablesItems = false
        let rewrite = menu.addItem(withTitle: "✦ Rewrite…", action: #selector(rewriteSelectionWithStyle), keyEquivalent: "")
        rewrite.target = self
        let inside = suggestions.filter { NSIntersectionRange($0.range, selection.range).length > 0 }
        if !inside.isEmpty {
            menu.addItem(.separator())
            addSuggestionSubmenus(inside, to: menu)
        }
        menu.addItem(.separator())
        let copy = menu.addItem(withTitle: "Copy", action: #selector(copySelection), keyEquivalent: "")
        copy.target = self
        let appName = NSWorkspace.shared.frontmostApplication?.localizedName ?? "App"
        let native = menu.addItem(withTitle: "Show \(appName) Menu", action: #selector(showNativeMenu), keyEquivalent: "")
        native.target = self
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc private func rewriteSelectionWithStyle() {
        guard let selection = menuSelection else { return }
        presentRewrite(of: selection.text, range: selection.range, in: selection.element, near: selection.rect, tone: nil)
    }

    @objc private func copySelection() {
        guard let selection = menuSelection else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(selection.text, forType: .string)
    }

    /// Replays the right-click so the app shows its usual menu (Look Up, Services and so on).
    @objc private func showNativeMenu() {
        guard let location = menuSelection?.location else { return }
        passNextRightClick = true
        for type in [CGEventType.rightMouseDown, .rightMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: location, mouseButton: .right)?.post(tap: .cghidEventTap)
        }
    }

    private func showMenu(for suggestion: WritingSuggestion) {
        let menu = NSMenu()
        menu.autoenablesItems = false
        addItems(for: suggestion, to: menu)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func addItems(for suggestion: WritingSuggestion, to menu: NSMenu) {
        let header = menu.addItem(withTitle: "\(suggestion.kind.rawValue) · \(suggestion.title)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        let detail = menu.addItem(withTitle: suggestion.explanation, action: nil, keyEquivalent: "")
        detail.isEnabled = false
        menu.addItem(.separator())
        if let replacement = suggestion.replacement {
            addItem("Replace with “\(replacement.isEmpty ? "(remove)" : replacement)”", #selector(replace(_:)), suggestion, to: menu)
            addItem("Copy suggestion", #selector(copySuggestion(_:)), suggestion, to: menu)
        }
        menu.addItem(toneMenu("Rewrite sentence", #selector(rewriteSentence(_:)), suggestion))
        menu.addItem(.separator())
        addItem("Ignore", #selector(ignore(_:)), suggestion, to: menu)
        if suggestion.isSpelling { addItem("Add “\(suggestion.original)” to dictionary", #selector(learnWord(_:)), suggestion, to: menu) }
    }

    private func addItem(_ title: String, _ action: Selector, _ suggestion: WritingSuggestion, to menu: NSMenu) {
        let item = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = suggestion.id
    }

    private func toneMenu(_ title: String, _ action: Selector, _ suggestion: WritingSuggestion?) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let submenu = NSMenu()
        for (index, tone) in WritingTone.allCases.enumerated() {
            let toneItem = submenu.addItem(withTitle: tone.rawValue, action: action, keyEquivalent: "")
            toneItem.target = self; toneItem.tag = index; toneItem.representedObject = suggestion?.id
        }
        item.submenu = submenu
        return item
    }

    /// Menu items carry the suggestion id; look it up in the live list so stale menus cannot act on old text.
    private func suggestion(for sender: NSMenuItem) -> WritingSuggestion? {
        guard let id = sender.representedObject as? UUID else { return nil }
        return suggestions.first { $0.id == id }
    }

    // MARK: Status-bar menu (fallback when underlines cannot be drawn, e.g. apps without text bounds)

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.autoenablesItems = false
        let status: String
        if isWaitingForAccessibility { status = "Waiting for Accessibility permission…" }
        else if !isRunning { status = "Everywhere mode is off" }
        else if element == nil { status = "Watching for a text field…" }
        else { status = "\(suggestions.count) suggestion\(suggestions.count == 1 ? "" : "s") in this field" }
        let state = menu.addItem(withTitle: status, action: nil, keyEquivalent: "")
        state.isEnabled = false
        if !AIWriter.isAvailable {
            let note = menu.addItem(withTitle: "Turn on Apple Intelligence for AI grammar and rewrites", action: nil, keyEquivalent: "")
            note.isEnabled = false
        }
        if isRunning, element != nil {
            menu.addItem(.separator())
            addFieldItems(to: menu)
        }
        menu.addItem(.separator())
        let toggleTitle = isWaitingForAccessibility ? "Cancel enabling everywhere mode" : (isRunning ? "Pause everywhere mode" : "Enable everywhere")
        let toggle = menu.addItem(withTitle: toggleTitle, action: #selector(toggleEverywhereMode), keyEquivalent: "")
        toggle.target = self
        let login = menu.addItem(withTitle: "Launch at Login", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        login.target = self; login.state = LaunchAtLogin.isEnabled ? .on : .off
        if isRunning, AppPreferences().fixAllShortcut, fixAllHotKey == nil, let problem = fixAllShortcutProblem {
            let shortcut = menu.addItem(withTitle: "Fix All shortcut unavailable: \(problem)", action: nil, keyEquivalent: "")
            shortcut.isEnabled = false
        }
        let open = menu.addItem(withTitle: "Open Nogrammerly", action: #selector(openApp), keyEquivalent: "")
        open.target = self
        let settings = menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        let setup = menu.addItem(withTitle: "Setup Guide…", action: #selector(openSetup), keyEquivalent: "")
        setup.target = self
        let quit = menu.addItem(withTitle: "Quit Nogrammerly", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApp
    }

    /// Suggestions for the focused field plus rewrite actions; shared by the floating field button and the menu-bar icon.
    private func addFieldItems(to menu: NSMenu) {
        let count = WritingEngine.fixable(suggestions, in: text).count
        if count >= 2, !isApplyingFixes {
            let fix = menu.addItem(withTitle: "Fix All \(count)", action: #selector(fixAll), keyEquivalent: fixAllHotKey == nil ? "" : "1")
            if fixAllHotKey != nil { fix.keyEquivalentModifierMask = [.command, .shift] }
            fix.target = self
            fix.toolTip = "Applies every suggested fix, one at a time, so formatting between them is kept."
            menu.addItem(.separator())
        }
        addSuggestionSubmenus(suggestions, to: menu)
        if !suggestions.isEmpty { menu.addItem(.separator()) }
        if let element, let selection = selectedRange(of: element), selection.length > 0 {
            menu.addItem(toneMenu("Rewrite selection", #selector(rewriteSelection(_:)), nil))
        }
        menu.addItem(toneMenu("Rewrite entire text", #selector(rewriteAll(_:)), nil))
    }

    private func addSuggestionSubmenus(_ suggestions: [WritingSuggestion], to menu: NSMenu) {
        for suggestion in suggestions.prefix(15) {
            let item = NSMenuItem(title: "\(suggestion.original.prefix(40)) — \(suggestion.title)", action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            addItems(for: suggestion, to: submenu)
            item.submenu = submenu
            menu.addItem(item)
        }
    }

    private func showFieldMenu() {
        guard element != nil else { return }
        let menu = NSMenu()
        menu.autoenablesItems = false
        let header = menu.addItem(withTitle: suggestions.isEmpty ? "No issues found" : "\(suggestions.count) suggestion\(suggestions.count == 1 ? "" : "s")", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(.separator())
        addFieldItems(to: menu)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    @objc func toggleEverywhereMode() {
        if isRunning || isWaitingForAccessibility { stop() }
        else { start() }
    }
    @objc private func openApp() { onOpenApp?() }
    @objc private func openSettings() { onOpenSettings?() }
    @objc private func toggleLaunchAtLogin() { if let message = LaunchAtLogin.toggle() { report(message) } }
    @objc private func openSetup() { onOpenSetup?() }

    // MARK: Actions

    /// The menu's Fix All: uses the field that has focus now (it may have changed since the last poll) and
    /// re-reads it first, since the user may have typed since then. No focused field: nothing to fix.
    @objc private func fixAll() {
        guard let field = focusedTextElement() else { return }
        fixEverything(in: field)
    }

    /// ⌘⇧1 from any app. No text field, or nothing to fix: a beep, so the key never seems to do nothing.
    /// Pressed in Nogrammerly itself, or while a Fix All is still running, it does nothing.
    private func fixFocusedField() {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier != getpid(), !isApplyingFixes else { return }
        guard isRunning, let focused = focusedTextElement() else { NSSound.beep(); return }
        if !fixEverything(in: focused) { NSSound.beep() }
    }

    /// Checks `field` afresh and applies its fixes. False when the field is empty, too long or has nothing to fix.
    @discardableResult
    private func fixEverything(in field: AXUIElement) -> Bool {
        guard !isApplyingFixes, let value = fieldText(of: field), !value.isEmpty,
              (value as NSString).length <= WritingEngine.maxLength else { return false }
        // Always a full pass: the poll's pass stops waiting for Harper after mainThreadBudget and finishes in the
        // background, so its suggestions can lack findings Harper had not returned yet. Fix All was asked for, so
        // it waits for Harper (at most 1 s).
        element = field
        text = value
        suggestions = MacWritingEngine.analyze(value, harper: HarperEngine.shared).suggestions.filter { !ignored.contains($0.ignoreKey) }
        // The overlay and field button are redrawn by the next poll, whatever happens below.
        needsReanalysis = true
        let fixes = WritingEngine.fixable(suggestions, in: text)
        guard !fixes.isEmpty else { return false }
        fixBatch += 1
        isApplyingFixes = true
        applyFixes(fixes.reversed(), in: field, original: value, batch: fixBatch)
        return true
    }

    /// Applies fixes one at a time, last in the text first so earlier ranges stay valid. Each is a separate edit, so
    /// links, mentions and formatting between fixes survive; each still checks that its text has not changed. The
    /// pause between edits lets replaceText's paste fallback (for Electron apps) finish before the next one starts.
    /// The batch stops when focus leaves `field` (a paste fallback would land in the other app) or when the text
    /// before the next fix no longer matches `original` (the user typed above it, so its range points elsewhere).
    /// Fixes run from the end of the text, so the batch's own edits never move the text before the next one.
    private func applyFixes(_ fixes: [WritingSuggestion], in field: AXUIElement, original: String, batch: Int) {
        guard batch == fixBatch else { return }
        guard let fix = fixes.first, isRunning, let replacement = fix.replacement else { finishFixes(); return }
        guard isFocused(field) else {
            report("Fix All stopped because another field or app took the focus.")
            finishFixes(); return
        }
        let before = NSMaxRange(fix.range)
        guard let current = fieldText(of: field) as NSString?, current.length >= before,
              current.substring(to: before) == (original as NSString).substring(to: before) else {
            report("The text changed, so Fix All stopped.")
            finishFixes(); return
        }
        replaceText(in: field, range: fix.range, expected: fix.original, with: replacement, inBatch: true,
                    stillWanted: { [weak self] in self?.fixBatch == batch && self?.isRunning == true }) { [weak self] in
            // A short gap after each settled edit, so the app has applied it before the next selection.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                self?.applyFixes(Array(fixes.dropFirst()), in: field, original: original, batch: batch)
            }
        }
    }

    /// Every step waits for its paste to settle, so a batch that ends normally restores the clipboard at once;
    /// stop() can end it mid-paste and passes `pasteSettle`.
    private func finishFixes(restoreAfter delay: TimeInterval = 0) {
        isApplyingFixes = false
        needsReanalysis = true
        guard let saved = batchClipboard else { return }
        batchClipboard = nil
        if delay == 0 { Self.restoreClipboard(saved) }
        else { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { Self.restoreClipboard(saved) } }
    }

    /// Whether `field` still has keyboard focus, so a ⌘V sent now reaches it.
    private func isFocused(_ field: AXUIElement) -> Bool {
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        return CFEqual(focused as! AXUIElement, field)
    }

    @objc private func replace(_ sender: NSMenuItem) {
        guard !isApplyingFixes, let element, let suggestion = suggestion(for: sender), let replacement = suggestion.replacement else { return }
        replaceText(in: element, range: suggestion.range, expected: suggestion.original, with: replacement)
    }

    @objc private func copySuggestion(_ sender: NSMenuItem) {
        guard let replacement = suggestion(for: sender)?.replacement else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(replacement, forType: .string)
    }

    @objc private func ignore(_ sender: NSMenuItem) {
        guard let suggestion = suggestion(for: sender) else { return }
        ignored.insert(suggestion.ignoreKey)
        suggestions.removeAll { $0.ignoreKey == suggestion.ignoreKey }
        layoutMarks()
    }

    @objc private func learnWord(_ sender: NSMenuItem) {
        guard let suggestion = suggestion(for: sender) else { return }
        NSSpellChecker.shared.learnWord(suggestion.original)
        if let harper = HarperEngine.shared { DispatchQueue.global(qos: .utility).async { harper.addToDictionary(suggestion.original) } }
        suggestions.removeAll { $0.isSpelling && $0.original == suggestion.original }
        layoutMarks()
    }

    @objc private func rewriteSentence(_ sender: NSMenuItem) {
        guard let element, let suggestion = suggestion(for: sender) else { return }
        let range = WritingEngine.sentenceRange(containing: suggestion.range, in: text)
        rewrite(range: range, in: element, tone: WritingTone.allCases[sender.tag])
    }

    @objc private func rewriteSelection(_ sender: NSMenuItem) {
        guard let element, let selection = selectedRange(of: element), selection.length > 0, NSMaxRange(selection) <= (text as NSString).length else { return }
        rewrite(range: selection, in: element, tone: WritingTone.allCases[sender.tag])
    }

    @objc private func rewriteAll(_ sender: NSMenuItem) {
        guard let element else { return }
        rewrite(range: NSRange(location: 0, length: (text as NSString).length), in: element, tone: WritingTone.allCases[sender.tag])
    }

    private func rewrite(range: NSRange, in element: AXUIElement, tone: WritingTone) {
        let anchor = bounds(of: range, in: element).flatMap { rect in visibleFrame(of: element)?.intersection(rect) }.flatMap { $0.isEmpty ? nil : $0 }
            ?? visibleFrame(of: element) ?? CGRect(origin: NSEvent.mouseLocation, size: .zero)
        presentRewrite(of: (text as NSString).substring(with: range), range: range, in: element, near: anchor, tone: tone)
    }

    /// Every rewrite is previewed first; nothing is replaced until the user accepts it.
    private func presentRewrite(of original: String, range: NSRange, in element: AXUIElement, near rect: CGRect, tone: WritingTone?) {
        rewritePanel.present(original: original, near: toCocoa(rect), tone: tone) { [weak self] rewritten in
            self?.replaceText(in: element, range: range, expected: original, with: rewritten)
            self?.layoutMarks()
        }
    }

    /// Replaces `range` only if it still contains `expected`, so a stale suggestion can never overwrite newer typing.
    /// Prefers setting the selected text (keeps the app's undo and formatting); falls back to pasting over the selection.
    /// `done` runs once the edit has settled: at once for a direct edit or a skip, and only after a paste
    /// fallback's ⌘V has had time to land, so a Fix All never selects the next fix under a pending paste.
    /// `stillWanted` is checked before the delayed paste fallback; a Fix All passes its batch check.
    private func replaceText(in element: AXUIElement, range: NSRange, expected: String, with replacement: String,
                             inBatch: Bool = false, stillWanted: @escaping () -> Bool = { true }, done: @escaping () -> Void = {}) {
        guard let current = fieldText(of: element), NSMaxRange(range) <= (current as NSString).length,
              (current as NSString).substring(with: range) == expected else {
            report("The text changed, so that suggestion was skipped.")
            done(); return
        }
        guard select(range, expected: expected, in: element) else {
            report("This app does not allow Nogrammerly to edit its text. Use Copy suggestion instead.")
            done(); return
        }
        if AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, replacement as CFTypeRef) != .success {
            guard isFocused(element) else { done(); return }
            paste(replacement, inBatch: inBatch)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.pasteSettle, execute: done)
            return
        }
        // Some apps (notably Electron) report success without changing anything; check, then paste if needed.
        // ⌘V goes to whatever has focus, so only while this field still has it.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, stillWanted(), self.fieldText(of: element) == current, self.selectedRange(of: element) == range,
                  self.isFocused(element) else { done(); return }
            self.paste(replacement, inBatch: inBatch)
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.pasteSettle, execute: done)
        }
    }

    /// How long a pasted ⌘V gets to be read by the target app before the clipboard is changed again.
    private static let pasteSettle: TimeInterval = 0.5

    /// Pastes over the current selection, restoring the user's clipboard afterwards.
    /// In a Fix All the clipboard is saved once, at the batch's first paste, and restored when the batch ends.
    private func paste(_ string: String, inBatch: Bool = false) {
        let pasteboard = NSPasteboard.general
        let saved = inBatch && batchClipboard != nil ? [] : Self.clipboardContents()
        if inBatch, batchClipboard == nil { batchClipboard = saved }
        pasteboard.clearContents()
        pasteboard.setString(string, forType: .string)
        let source = CGEventSource(stateID: .combinedSessionState)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: 9 /* V */, keyDown: keyDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
        guard !inBatch else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.pasteSettle) { Self.restoreClipboard(saved) }
    }

    private static func clipboardContents() -> [[(NSPasteboard.PasteboardType, Data)]] {
        NSPasteboard.general.pasteboardItems?.map { item in item.types.compactMap { type in item.data(forType: type).map { (type, $0) } } } ?? []
    }

    private static func restoreClipboard(_ saved: [[(NSPasteboard.PasteboardType, Data)]]) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let items = saved.map { pairs -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for (type, data) in pairs { item.setData(data, forType: type) }
            return item
        }
        if !items.isEmpty { pasteboard.writeObjects(items) }
    }

    // MARK: Accessibility helpers

    private func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private func stringValue(of element: AXUIElement) -> String? { attribute(kAXValueAttribute, of: element) as? String }

    private func parameterized(_ name: String, _ parameter: CFTypeRef, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyParameterizedAttributeValue(element, name as CFString, parameter, &value) == .success ? value : nil
    }

    private func rect(_ value: CFTypeRef?) -> CGRect? {
        guard let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &rect) ? rect : nil
    }

    // MARK: Text-marker fields (#35)
    //
    // WebKit's editable web views (Mail's compose body) have no AXValue text and no AXSelectedTextRange. Their text,
    // selection and positions are reachable only through text markers. Offsets are converted with
    // AXTextMarkerForIndex, and every converted range is read back and compared with the text it should hold, so a
    // mapping that disagrees draws or replaces nothing rather than the wrong words.

    private var markerFieldCache: (element: AXUIElement, usesMarkers: Bool)?

    private func usesTextMarkers(_ element: AXUIElement) -> Bool {
        if let cached = markerFieldCache, CFEqual(cached.element, element) { return cached.usesMarkers }
        func supportsMarkerQueries() -> Bool {
            var names: CFArray?
            AXUIElementCopyParameterizedAttributeNames(element, &names)
            let available = (names as? [String]) ?? []
            return ["AXTextMarkerForIndex", "AXIndexForTextMarker", "AXStringForTextMarkerRange", "AXBoundsForTextMarkerRange",
                    "AXTextMarkerRangeForUnorderedTextMarkers"]
                .allSatisfy(available.contains)
        }
        // Ordinary text fields fail the first check, so they cost one extra AX call, once per focused element.
        let usesMarkers = attribute(kAXSelectedTextRangeAttribute, of: element) == nil
            && attribute("AXSelectedTextMarkerRange", of: element) != nil
            && isSettable(kAXValueAttribute, of: element)   // editable; a read-only page can't take a value
            && supportsMarkerQueries()
        markerFieldCache = (element, usesMarkers)
        return usesMarkers
    }

    /// The field's text: AXValue, or for a text-marker field the string between its start and end markers.
    private func fieldText(of element: AXUIElement) -> String? {
        guard usesTextMarkers(element) else { return stringValue(of: element) }
        guard let start = attribute("AXStartTextMarker", of: element), let end = attribute("AXEndTextMarker", of: element),
              let all = parameterized("AXTextMarkerRangeForUnorderedTextMarkers", [start, end] as CFArray, of: element) else { return nil }
        return parameterized("AXStringForTextMarkerRange", all, of: element) as? String
    }

    /// The marker range for `range`, only if its start maps back to the same offset (so repeated text elsewhere
    /// can't stand in for it) and it reads back as exactly `expected`, compared as UTF-16.
    private func markerRange(_ range: NSRange, expected: String, in element: AXUIElement) -> CFTypeRef? {
        guard let from = parameterized("AXTextMarkerForIndex", range.location as CFNumber, of: element),
              let to = parameterized("AXTextMarkerForIndex", NSMaxRange(range) as CFNumber, of: element),
              (parameterized("AXIndexForTextMarker", from, of: element) as? NSNumber)?.intValue == range.location,
              let markers = parameterized("AXTextMarkerRangeForUnorderedTextMarkers", [from, to] as CFArray, of: element),
              let actual = parameterized("AXStringForTextMarkerRange", markers, of: element) as? String,
              actual.utf16.elementsEqual(expected.utf16) else { return nil }
        return markers
    }

    /// Selects `range`, which must currently hold `expected`.
    private func select(_ range: NSRange, expected: String, in element: AXUIElement) -> Bool {
        if usesTextMarkers(element) {
            guard let markers = markerRange(range, expected: expected, in: element),
                  AXUIElementSetAttributeValue(element, "AXSelectedTextMarkerRange" as CFString, markers) == .success else { return false }
            // A setter can report success without moving the selection; never paste over whatever was selected before.
            return selectedRange(of: element) == range
        }
        var cfRange = CFRange(location: range.location, length: range.length)
        guard let rangeValue = AXValueCreate(.cfRange, &cfRange) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, rangeValue) == .success
    }

    private func selectedRange(of element: AXUIElement) -> NSRange? {
        if usesTextMarkers(element) {
            // Mail's web area has no AXStartTextMarkerForTextMarkerRange; the HIServices accessors split the range locally.
            guard let selection = attribute("AXSelectedTextMarkerRange", of: element),
                  CFGetTypeID(selection) == AXTextMarkerRangeGetTypeID() else { return nil }
            let start = AXTextMarkerRangeCopyStartMarker(selection as! AXTextMarkerRange)
            let end = AXTextMarkerRangeCopyEndMarker(selection as! AXTextMarkerRange)
            guard let from = (parameterized("AXIndexForTextMarker", start, of: element) as? NSNumber)?.intValue,
                  let to = (parameterized("AXIndexForTextMarker", end, of: element) as? NSNumber)?.intValue, to >= from else { return nil }
            // Trust the offsets only if the selected text sits at them in the snapshot the suggestions came from.
            let range = NSRange(location: from, length: to - from), snapshot = text as NSString
            guard NSMaxRange(range) <= snapshot.length,
                  let selected = parameterized("AXStringForTextMarkerRange", selection, of: element) as? String,
                  selected.utf16.elementsEqual(snapshot.substring(with: range).utf16) else { return nil }
            return range
        }
        guard let value = attribute(kAXSelectedTextRangeAttribute, of: element), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
        return NSRange(location: range.location, length: range.length)
    }

    private func bounds(of range: NSRange, in element: AXUIElement) -> CGRect? {
        if usesTextMarkers(element) {
            guard NSMaxRange(range) <= (text as NSString).length,
                  let markers = markerRange(range, expected: (text as NSString).substring(with: range), in: element),
                  let rect = rect(parameterized("AXBoundsForTextMarkerRange", markers, of: element)), !rect.isEmpty else { return nil }
            return rect
        }
        if let rect = rangeBounds(range, in: element), !rect.isEmpty { return rect }
        // Some Electron fields (Slack 4.53, #25) answer AXBoundsForRange on the field with an empty rect, while each
        // paragraph's AXStaticText child answers correctly for its own text. Map the range onto that child.
        // Read the children once per layout pass, not once per suggestion. Map against `text`, the snapshot the
        // suggestions were computed from: if the field has changed since, its paragraphs won't match and nothing is drawn.
        if paragraphs.map({ !CFEqual($0.element, element) }) ?? true {
            let children = staticTextDescendants(of: element)
            paragraphs = (element, children, children.map { stringValue(of: $0) ?? "" })
        }
        guard let paragraphs, !paragraphs.children.isEmpty,
              let (index, childRange) = Self.childRange(of: range, in: text, childTexts: paragraphs.texts),
              let rect = rangeBounds(childRange, in: paragraphs.children[index]), !rect.isEmpty else { return nil }
        return rect
    }

    private func rangeBounds(_ range: NSRange, in element: AXUIElement) -> CGRect? {
        var cfRange = CFRange(location: range.location, length: range.length)
        guard let rangeValue = AXValueCreate(.cfRange, &cfRange) else { return nil }
        var value: CFTypeRef?
        guard AXUIElementCopyParameterizedAttributeValue(element, kAXBoundsForRangeParameterizedAttribute as CFString, rangeValue, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var rect = CGRect.zero
        return AXValueGetValue(value as! AXValue, .cgRect, &rect) ? rect : nil
    }

    /// AXStaticText descendants in document order, bounded so a huge field can't stall the overlay.
    private func staticTextDescendants(of element: AXUIElement) -> [AXUIElement] {
        var found: [AXUIElement] = []
        var visited = 0
        func walk(_ node: AXUIElement, depth: Int) {
            guard depth < 6, found.count < 200, visited < 600,
                  let children = attribute(kAXChildrenAttribute, of: node) as? [AXUIElement] else { return }
            for child in children where found.count < 200 && visited < 600 {
                visited += 1
                if attribute(kAXRoleAttribute, of: child) as? String == kAXStaticTextRole as String { found.append(child) }
                else { walk(child, depth: depth + 1) }
            }
        }
        walk(element, depth: 0)
        return found
    }

    /// Finds the child whose text contains `range` of the field's `value`, and the range relative to that child.
    /// Children are located in order (each search starts where the previous child ended), so repeated text maps to
    /// the right paragraph. Returns nil when the range spans children or a child's text isn't found in the value.
    nonisolated static func childRange(of range: NSRange, in value: String, childTexts: [String]) -> (index: Int, range: NSRange)? {
        let ns = value as NSString
        var cursor = 0
        for (index, text) in childTexts.enumerated() where !text.isEmpty {
            let found = ns.range(of: text, range: NSRange(location: cursor, length: ns.length - cursor))
            guard found.location != NSNotFound else { return nil }
            if range.location >= found.location, NSMaxRange(range) <= NSMaxRange(found) {
                return (index, NSRange(location: range.location - found.location, length: range.length))
            }
            cursor = NSMaxRange(found)
        }
        return nil
    }

    private func elementFrame(_ element: AXUIElement) -> CGRect? {
        guard let positionValue = attribute(kAXPositionAttribute, of: element), let sizeValue = attribute(kAXSizeAttribute, of: element),
              CFGetTypeID(positionValue) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(positionValue as! AXValue, .cgPoint, &origin), AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// The on-screen part of a field. A scrolling text view reports its whole document as its frame, so clip it to the
    /// enclosing scroll areas and window; otherwise text scrolled out of view gets underlined over other windows.
    private func visibleFrame(of element: AXUIElement) -> CGRect? {
        guard var visible = elementFrame(element) else { return nil }
        var current = element
        for _ in 0..<8 {
            guard let parent = attribute(kAXParentAttribute, of: current), CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            current = parent as! AXUIElement
            let role = attribute(kAXRoleAttribute, of: current) as? String
            guard role == kAXScrollAreaRole as String || role == kAXWindowRole as String, let clip = elementFrame(current) else { continue }
            visible = visible.intersection(clip)
            if role == kAXWindowRole as String { break }
        }
        return visible.isNull || visible.isEmpty ? nil : visible
    }

    /// Accessibility uses a top-left origin on the primary display; AppKit windows use bottom-left.
    private func toCocoa(_ rect: CGRect) -> NSRect {
        let primaryHeight = NSScreen.screens.first?.frame.maxY ?? 0
        return NSRect(x: rect.minX, y: primaryHeight - rect.maxY, width: rect.width, height: rect.height)
    }

    private func report(_ message: String) { onStateChange?(message) }
}

/// Grammarly-style button pinned to the bottom-right corner of the field being edited. It never takes focus,
/// so the other app keeps its cursor and selection while the menu is open.
private final class FieldButtonPanel: NSPanel {
    private let button = NSButton()
    private let onClick: () -> Void
    private static let size: CGFloat = 26

    init(onClick: @escaping () -> Void) {
        self.onClick = onClick
        super.init(contentRect: NSRect(x: 0, y: 0, width: Self.size, height: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        level = .floating; collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        becomesKeyOnlyIfNeeded = true
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = Self.size / 2
        button.target = self; button.action = #selector(clicked)
        button.toolTip = "Nogrammerly: suggestions and rewrites"
        button.frame = NSRect(x: 0, y: 0, width: Self.size, height: Self.size)
        contentView = button
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// `field` is in AppKit screen coordinates.
    func show(at field: NSRect, issues: Int) {
        let visible = NSScreen.screens.first(where: { $0.frame.intersects(field) })?.visibleFrame ?? field
        var origin = NSPoint(x: field.maxX - Self.size - 6, y: field.minY + 6)
        origin.x = min(max(origin.x, visible.minX), visible.maxX - Self.size)
        origin.y = min(max(origin.y, visible.minY), visible.maxY - Self.size)
        setFrameOrigin(origin)
        button.layer?.backgroundColor = (issues == 0 ? NSColor.systemGreen : NSColor.systemRed).cgColor
        button.attributedTitle = NSAttributedString(string: issues == 0 ? "✦" : "\(min(issues, 99))", attributes: [
            .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: issues == 0 ? 13 : 12, weight: .bold)
        ])
        orderFrontRegardless()
    }

    @objc private func clicked() { onClick() }
}

/// Transparent, click-through window that draws coloured underlines over another app's text.
private final class UnderlineOverlay: NSPanel {
    private let canvas = UnderlineView()

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false; backgroundColor = .clear; hasShadow = false; ignoresMouseEvents = true
        level = .floating; collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = canvas
    }

    func show(_ marks: [(rect: NSRect, color: NSColor)]) {
        guard let first = marks.first else { orderOut(nil); return }
        let area = marks.dropFirst().reduce(first.rect) { $0.union($1.rect) }.insetBy(dx: -4, dy: -4)
        setFrame(area, display: false)
        canvas.marks = marks.map { (NSRect(x: $0.rect.minX - area.minX, y: $0.rect.minY - area.minY, width: $0.rect.width, height: $0.rect.height), $0.color) }
        canvas.needsDisplay = true
        orderFrontRegardless()
    }
}

private final class UnderlineView: NSView {
    var marks: [(rect: NSRect, color: NSColor)] = []

    override func draw(_ dirtyRect: NSRect) {
        for mark in marks {
            mark.color.withAlphaComponent(0.12).setFill()
            mark.rect.fill()
            let underline = NSBezierPath()
            underline.move(to: NSPoint(x: mark.rect.minX, y: mark.rect.minY + 1))
            underline.line(to: NSPoint(x: mark.rect.maxX, y: mark.rect.minY + 1))
            underline.lineWidth = 2
            mark.color.setStroke()
            underline.stroke()
        }
    }
}
