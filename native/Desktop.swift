import AppKit
import ApplicationServices
import Carbon

enum PasteFailure: LocalizedError {
    case permission(String)
    case unsupportedField
    case secureInput
    case focusChanged
    case clipboardUnavailable
    case modifiersHeld
    case insertionFailed

    var errorDescription: String? {
        switch self {
        case .permission(let app): return "Allow automatic paste in \(app), then try again."
        case .unsupportedField: return "This field does not support automatic paste."
        case .secureInput: return "Automatic paste is paused while secure input is active."
        case .focusChanged: return "The original text field lost focus."
        case .clipboardUnavailable: return "Murmur could not use the clipboard safely."
        case .modifiersHeld: return "Release the shortcut keys before pasting."
        case .insertionFailed: return "The target app could not confirm insertion."
        }
    }

    /// Fits the floating indicator. The menu and setup window show the full description.
    var shortReason: String {
        switch self {
        case .permission: return "Paste not allowed"
        case .unsupportedField: return "No text box found"
        case .secureInput: return "Secure input is on"
        case .focusChanged: return "Text box changed"
        case .clipboardUnavailable: return "Clipboard busy"
        case .modifiersHeld: return "Shortcut still held"
        case .insertionFailed: return "Paste failed"
        }
    }
}

enum PasteDelivery {
    case inserted, sent
}

/// The paste destination captured when the shortcut goes down. Web-based editors often hide their text field,
/// so those targets keep the front window instead and receive Command-V.
struct PasteTarget {
    private let pid: pid_t
    private let field: AXUIElement?
    private let keyboardWindow: CGWindowID?

    // Older SDKs omit the public per-app option. Resolve it only when the runtime provides it.
    private static let targetOption: String? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2),
                                 "kAXTrustedCheckOptionTargetBundleIdentifier"),
              let name = symbol.assumingMemoryBound(to: CFString?.self).pointee else { return nil }
        return name as String
    }()

    private static func isTrusted(in bundleIdentifier: String?, prompt: Bool = false) -> Bool {
        var options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: prompt] as [String: Any]
        if let targetOption, let bundleIdentifier { options[targetOption] = bundleIdentifier }
        return AXIsProcessTrustedWithOptions(options as CFDictionary)
    }

    static var isPerApp: Bool { targetOption != nil }
    /// With per-app access, this is true once any app is allowed.
    static var isAllowed: Bool { AXIsProcessTrusted() }

    static var settingsPage: String {
        if isPerApp { return "System & App Protection Override" }
        return ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 27
            ? "Device Control and Data Access" : "Accessibility"
    }

    /// Asking also adds Murmur to the settings list. TextEdit is the sample app where macOS needs one.
    static func requestPermission() {
        _ = isTrusted(in: "com.apple.TextEdit", prompt: true)
    }

    static func capture() -> Result<PasteTarget, PasteFailure> {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != getpid() else { return .failure(.unsupportedField) }
        guard isTrusted(in: app.bundleIdentifier) else {
            return .failure(.permission(app.localizedName ?? "the target app"))
        }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.35)
        let focused = relatedElement(element, kAXFocusedUIElementAttribute)
        var candidate = focused
        // Rich editors can expose a text leaf as focused and the editor as its parent.
        for _ in 0..<5 {
            guard let field = candidate else { break }
            var role: CFTypeRef?
            var subrole: CFTypeRef?
            let subroleResult = AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &subrole)
            if subrole as? String == "AXSecureTextField" { return .failure(.secureInput) }
            guard [.success, .noValue, .attributeUnsupported].contains(subroleResult),
                  AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role) == .success,
                  let name = role as? String else { break }
            let enabled = boolAttribute(field, kAXEnabledAttribute)
            let editable = boolAttribute(field, "AXEditable")
            if enabled == false { return .failure(.unsupportedField) }
            let textRole = [kAXTextFieldRole, kAXTextAreaRole].contains(name)
            if textRole && editable == false { return .failure(.unsupportedField) }
            if editable != false && (editable == true || isWritable(field, kAXSelectedTextAttribute) ||
                (textRole && (isWritable(field, kAXValueAttribute) || hasTextSelection(field)))) {
                return .success(PasteTarget(pid: app.processIdentifier, field: field, keyboardWindow: nil))
            }
            if textRole { break }
            candidate = relatedElement(field, kAXParentAttribute)
        }
        guard !IsSecureEventInputEnabled() else { return .failure(.secureInput) }
        guard let window = frontWindow(for: app.processIdentifier) else { return .failure(.unsupportedField) }
        return .success(PasteTarget(pid: app.processIdentifier, field: focused, keyboardWindow: window))
    }

    private static func relatedElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func boolAttribute(_ field: AXUIElement, _ attribute: String) -> Bool? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(field, attribute as CFString, &value) == .success else { return nil }
        return value as? Bool
    }

    private static func hasTextSelection(_ field: AXUIElement) -> Bool {
        var range: CFTypeRef?
        return AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &range) == .success &&
            range != nil
    }

    private static func isWritable(_ field: AXUIElement, _ attribute: String) -> Bool {
        var writable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(field, attribute as CFString, &writable) == .success &&
            writable.boolValue
    }

    private static func frontWindow(for pid: pid_t) -> CGWindowID? {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]] else { return nil }
        let window = windows.first {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid &&
            $0[kCGWindowLayer as String] as? Int == 0
        }
        return window?[kCGWindowNumber as String] as? CGWindowID
    }

    private func stillFocused() -> Result<Void, PasteFailure> {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            return .failure(.focusChanged)
        }
        switch Self.capture() {
        case .success(let current):
            guard current.pid == pid else { return .failure(.focusChanged) }
            guard let keyboardWindow else {
                guard current.keyboardWindow == nil, let field, let now = current.field, CFEqual(now, field)
                else { return .failure(.focusChanged) }
                return .success(())
            }
            guard !IsSecureEventInputEnabled() else { return .failure(.secureInput) }
            return Self.frontWindow(for: pid) == keyboardWindow && focusIsCompatible(with: current.field)
                ? .success(()) : .failure(.focusChanged)
        case .failure(let error): return .failure(error)
        }
    }

    /// Browser engines can start exposing their fields only after the first query, so focus may move from
    /// nothing, or from a container, to a field inside it while the user stays in the same place.
    private func focusIsCompatible(with current: AXUIElement?) -> Bool {
        guard let field, let current else { return true }
        var candidate: AXUIElement? = current
        for _ in 0..<40 {
            guard let element = candidate else { return false }
            if CFEqual(element, field) { return true }
            candidate = Self.relatedElement(element, kAXParentAttribute)
        }
        return false
    }

    /// Prefer replacing the current selection through Accessibility, with no clipboard traffic.
    func paste(_ text: String, completion: @escaping () -> Void) -> Result<PasteDelivery, PasteFailure> {
        stillFocused().flatMap {
            if keyboardWindow == nil, let field, Self.isWritable(field, kAXSelectedTextAttribute) {
                let result = AXUIElementSetAttributeValue(field, kAXSelectedTextAttribute as CFString, text as CFString)
                if result == .success { return .success(.inserted) }
                // A timeout can leave the edit's outcome unknown. Avoid a second insertion.
                guard [.attributeUnsupported, .notImplemented].contains(result) else {
                    return .failure(.insertionFailed)
                }
            }
            return sendPaste(text, completion: completion)
        }
    }

    var waitingForKeyboardModifiers: Bool {
        let modifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]
        let pressed = CGEventSource.flagsState(.combinedSessionState)
            .union(CGEventSource.flagsState(.hidSystemState))
        return !pressed.intersection(modifiers).isEmpty
    }

    private func sendPaste(_ text: String, completion: @escaping () -> Void) -> Result<PasteDelivery, PasteFailure> {
        guard !waitingForKeyboardModifiers else { return .failure(.modifiersHeld) }
        // On granular-access macOS releases, capture() checks the actual destination.
        // The global keyboard preflight can be false with a valid per-app grant.
        if Self.targetOption == nil && !CGPreflightPostEventAccess() {
            return .failure(.permission("the target app"))
        }
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false),
              let commandDown = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: true),
              let commandUp = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_Command), keyDown: false)
        else { return .failure(.insertionFailed) }

        let board = NSPasteboard.general
        let before = board.changeCount
        var saved: [NSPasteboardItem] = []
        for item in board.pasteboardItems ?? [] {
            let snapshot = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type),
                      snapshot.setData(data, forType: type) else { return .failure(.clipboardUnavailable) }
            }
            saved.append(snapshot)
        }
        guard board.changeCount == before else { return .failure(.clipboardUnavailable) }
        if case .failure(let error) = stillFocused() { return .failure(error) }
        board.prepareForNewContents(with: .currentHostOnly)
        guard board.setString(text, forType: .string) else {
            if !saved.isEmpty { board.writeObjects(saved) }
            return .failure(.clipboardUnavailable)
        }
        let owned = board.changeCount
        let restore = {
            if board.changeCount == owned {
                board.clearContents()
                if !saved.isEmpty { board.writeObjects(saved) }
            }
        }
        if case .failure(let error) = stillFocused() {
            restore()
            return .failure(error)
        }
        guard !waitingForKeyboardModifiers else {
            restore()
            return .failure(.modifiersHeld)
        }
        commandDown.flags = .maskCommand
        down.flags = .maskCommand
        up.flags = .maskCommand
        commandUp.flags = []
        for event in [commandDown, down, up, commandUp] {
            event.post(tap: .cgSessionEventTap)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            restore()
            completion()
        }
        return .success(.sent)
    }
}

/// A compact non-activating status panel anchored to the screen with the pointer.
final class RecordingPanel {
    private let panel: NSPanel
    private let title = NSTextField(labelWithString: "Recording")
    private let symbol = NSImageView()
    private let wave = Waveform()

    init() {
        let frame = NSRect(x: 0, y: 0, width: 228, height: 52)
        panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none

        let surface = NSView(frame: frame)
        surface.wantsLayer = true
        surface.layer?.backgroundColor = NSColor(srgbRed: 0.075, green: 0.09, blue: 0.13, alpha: 0.98).cgColor
        surface.layer?.cornerRadius = 26
        surface.layer?.borderWidth = 1
        surface.layer?.borderColor = NSColor(white: 1, alpha: 0.16).cgColor
        symbol.frame = NSRect(x: 17, y: 16, width: 20, height: 20)
        symbol.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        title.frame = NSRect(x: 48, y: 16, width: 135, height: 20)
        title.font = .systemFont(ofSize: 14, weight: .semibold)
        title.textColor = .white
        wave.frame = NSRect(x: 181, y: 13, width: 29, height: 26)
        [symbol, title, wave].forEach(surface.addSubview)
        panel.contentView = surface
    }

    func show(_ text: String, icon: String, recording: Bool = false) {
        title.stringValue = text
        symbol.image = NSImage(systemSymbolName: icon, accessibilityDescription: text)
        symbol.contentTintColor = recording ? NSColor(srgbRed: 0.98, green: 0.37, blue: 0.43, alpha: 1) : .white
        title.frame.size.width = recording ? 130 : 167
        wave.isHidden = !recording
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            panel.setFrameOrigin(NSPoint(x: frame.midX - panel.frame.width / 2, y: frame.minY + 30))
        }
        panel.orderFrontRegardless()
    }

    func level(_ value: Float) { wave.level = CGFloat(value) }
    func hide() { panel.orderOut(nil) }
}

private final class Waveform: NSView {
    var level: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(srgbRed: 0.98, green: 0.37, blue: 0.43, alpha: 1).setFill()
        for (index, weight) in [0.37, 0.75, 1, 0.67, 0.43].enumerated() {
            let height = 4 + min(1, level * 3) * weight * 22
            let bar = NSRect(x: CGFloat(index) * 6, y: (bounds.height - height) / 2,
                             width: 3, height: height)
            NSBezierPath(roundedRect: bar, xRadius: 1.5, yRadius: 1.5).fill()
        }
    }
}
