import AppKit
import ApplicationServices
import Carbon

enum PasteFailure: LocalizedError {
    case permission(String)
    case unsupportedField
    case focusChanged
    case clipboardUnavailable
    case insertionFailed

    var errorDescription: String? {
        switch self {
        case .permission(let app): return "Allow automatic paste in \(app), then try again."
        case .unsupportedField: return "This field does not support automatic paste."
        case .focusChanged: return "The original text field lost focus."
        case .clipboardUnavailable: return "LocalFlow could not use the clipboard safely."
        case .insertionFailed: return "The target app could not confirm insertion."
        }
    }
}

enum PasteDelivery {
    case inserted, sent
}

/// A focused editable field captured when the shortcut goes down.
struct PasteTarget {
    private let pid: pid_t
    private let field: AXUIElement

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

    static func requestTextEditPermission() -> Bool {
        isTrusted(in: "com.apple.TextEdit", prompt: true)
    }

    static func capture() -> Result<PasteTarget, PasteFailure> {
        guard let app = NSWorkspace.shared.frontmostApplication else { return .failure(.unsupportedField) }
        guard isTrusted(in: app.bundleIdentifier) else {
            return .failure(.permission(app.localizedName ?? "the target app"))
        }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.35)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return .failure(.unsupportedField)
        }
        var field = focused as! AXUIElement
        // Rich editors can expose a text leaf as focused and the editor as its parent.
        for _ in 0..<5 {
            var role: CFTypeRef?
            var subrole: CFTypeRef?
            let subroleResult = AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &subrole)
            guard [.success, .noValue, .attributeUnsupported].contains(subroleResult),
                  subrole as? String != "AXSecureTextField",
                  AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role) == .success,
                  let name = role as? String else { return .failure(.unsupportedField) }
            let target = PasteTarget(pid: app.processIdentifier, field: field)
            if target.isEditor(role: name) { return .success(target) }
            // An explicit text control that is disabled or read-only cannot borrow editability
            // from a container.
            if [kAXTextFieldRole, kAXTextAreaRole].contains(name) { break }

            var parent: CFTypeRef?
            guard AXUIElementCopyAttributeValue(field, kAXParentAttribute as CFString, &parent) == .success,
                  let parent, CFGetTypeID(parent) == AXUIElementGetTypeID() else { break }
            field = parent as! AXUIElement
        }
        return .failure(.unsupportedField)
    }

    private func isEditor(role: String) -> Bool {
        var enabled: CFTypeRef?
        if AXUIElementCopyAttributeValue(field, kAXEnabledAttribute as CFString, &enabled) == .success,
           enabled as? Bool == false { return false }

        var editable: CFTypeRef?
        let editableResult = AXUIElementCopyAttributeValue(field, "AXEditable" as CFString, &editable)
        if editableResult == .success, let editable = editable as? Bool { return editable }

        if isWritable(kAXSelectedTextAttribute) { return true }
        guard [kAXTextFieldRole, kAXTextAreaRole].contains(role) else { return false }
        if isWritable(kAXValueAttribute) { return true }

        // Some WebKit and Chromium editors accept keyboard paste at the caret but
        // expose neither AXValue nor AXSelectedText as writable.
        var selectedRange: CFTypeRef?
        return AXUIElementCopyAttributeValue(field, kAXSelectedTextRangeAttribute as CFString, &selectedRange) == .success &&
            selectedRange != nil
    }

    private func isWritable(_ attribute: String) -> Bool {
        var writable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(field, attribute as CFString, &writable) == .success &&
            writable.boolValue
    }

    private func stillFocused() -> Result<Void, PasteFailure> {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else {
            return .failure(.focusChanged)
        }
        switch Self.capture() {
        case .success(let current) where current.pid == pid && CFEqual(current.field, field):
            return .success(())
        case .failure(.permission(let app)): return .failure(.permission(app))
        default: return .failure(.focusChanged)
        }
    }

    /// Prefer replacing the current selection through Accessibility, with no clipboard traffic.
    func paste(_ text: String, completion: @escaping () -> Void) -> Result<PasteDelivery, PasteFailure> {
        stillFocused().flatMap {
            if isWritable(kAXSelectedTextAttribute) {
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

    private func sendPaste(_ text: String, completion: @escaping () -> Void) -> Result<PasteDelivery, PasteFailure> {
        guard CGPreflightPostEventAccess() else { return .failure(.permission("the target app")) }
        guard let source = CGEventSource(stateID: .combinedSessionState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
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
        board.clearContents()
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
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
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
