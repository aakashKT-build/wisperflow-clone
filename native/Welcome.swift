import AppKit

/// A visible launch and setup window for the menu-bar app.
final class WelcomeWindow {
    private let window: NSWindow
    private let status = NSTextField(wrappingLabelWithString: "Starting LocalFlow…")
    private let microphone = NSButton(title: "Set Up Microphone…", target: nil, action: nil)

    init(target: AnyObject, microphoneAction: Selector, pasteAction: Selector) {
        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 446, height: 278),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "LocalFlow"
        window.isReleasedWhenClosed = false
        window.contentView = content

        let symbol = NSImageView()
        symbol.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: nil)
        symbol.symbolConfiguration = .init(pointSize: 25, weight: .semibold)
        symbol.contentTintColor = .controlAccentColor
        let title = NSTextField(labelWithString: "LocalFlow")
        title.font = .systemFont(ofSize: 29, weight: .semibold)
        let heading = NSStackView(views: [symbol, title])
        heading.spacing = 11
        heading.alignment = .centerY

        let guide = NSTextField(wrappingLabelWithString:
            "Place the cursor in a text field, hold the shortcut while speaking, then release to transcribe. The menu-bar microphone gives you access to shortcuts and your last transcript.")
        guide.font = .systemFont(ofSize: 14)
        guide.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 14, weight: .semibold)

        microphone.target = target
        microphone.action = microphoneAction
        let paste = NSButton(title: "Enable Automatic Paste…", target: target, action: pasteAction)
        let actions = NSStackView(views: [microphone, paste])
        actions.spacing = 10

        let layout = NSStackView(views: [heading, status, guide, actions])
        layout.orientation = .vertical
        layout.alignment = .leading
        layout.spacing = 15
        layout.setCustomSpacing(22, after: guide)
        layout.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(layout)
        NSLayoutConstraint.activate([
            layout.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 27),
            layout.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -27),
            layout.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            guide.widthAnchor.constraint(equalTo: layout.widthAnchor),
            status.widthAnchor.constraint(equalTo: layout.widthAnchor)
        ])
        window.center()
    }

    func update(_ message: String, microphoneAllowed: Bool) {
        status.stringValue = message
        microphone.title = microphoneAllowed ? "Microphone Settings…" : "Set Up Microphone…"
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
