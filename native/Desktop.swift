import AppKit
import ApplicationServices
import Carbon

/// A focused editable field captured when the shortcut goes down.
struct PasteTarget {
    let pid: pid_t
    let field: AXUIElement

    static func current() -> PasteTarget? {
        guard AXIsProcessTrusted(),
              let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.35)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let field = focused as! AXUIElement
        var role: CFTypeRef?
        var subrole: CFTypeRef?
        let subroleResult = AXUIElementCopyAttributeValue(field, kAXSubroleAttribute as CFString, &subrole)
        guard [.success, .noValue, .attributeUnsupported].contains(subroleResult),
              subrole as? String != "AXSecureTextField",
              AXUIElementCopyAttributeValue(field, kAXRoleAttribute as CFString, &role) == .success,
              let name = role as? String,
              [kAXTextFieldRole, kAXTextAreaRole].contains(name) else { return nil }
        var writable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(field, kAXValueAttribute as CFString, &writable) == .success,
              writable.boolValue else { return nil }
        return PasteTarget(pid: app.processIdentifier, field: field)
    }

    func isStillFocused() -> Bool {
        guard let current = Self.current() else { return false }
        return current.pid == pid && CFEqual(current.field, field)
    }

    /// Dispatch paste once and restore clipboard items only if their ownership is unchanged.
    func paste(_ text: String, completion: @escaping () -> Void) -> Bool {
        let board = NSPasteboard.general
        guard isStillFocused(), CGPreflightPostEventAccess(),
              let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
              let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false)
        else { return false }

        let before = board.changeCount
        var saved: [NSPasteboardItem] = []
        for item in board.pasteboardItems ?? [] {
            let snapshot = NSPasteboardItem()
            for type in item.types {
                guard let data = item.data(forType: type),
                      snapshot.setData(data, forType: type) else { return false }
            }
            saved.append(snapshot)
        }
        guard board.changeCount == before, isStillFocused() else { return false }
        board.clearContents()
        guard board.setString(text, forType: .string) else {
            if !saved.isEmpty { board.writeObjects(saved) }
            return false
        }
        let owned = board.changeCount
        guard isStillFocused() else {
            if board.changeCount == owned {
                board.clearContents()
                if !saved.isEmpty { board.writeObjects(saved) }
            }
            return false
        }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.postToPid(pid)
        up.postToPid(pid)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            if board.changeCount == owned {
                board.clearContents()
                if !saved.isEmpty { board.writeObjects(saved) }
            }
            completion()
        }
        return true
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
