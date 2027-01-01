import AppKit

/// A visible launch and setup window for the menu-bar app.
final class WelcomeWindow {
    private let window: NSWindow
    private let status = NSTextField(wrappingLabelWithString: "Starting LocalFlow…")
    private let record = NSButton(title: "Start Recording", target: nil, action: nil)
    private let transcript = NSButton(title: "View Transcript…", target: nil, action: nil)
    private let microphoneStatus = NSTextField(labelWithString: "Checking microphone access…")
    private let microphone = NSButton(title: "Set Up Microphone…", target: nil, action: nil)

    init(target: AnyObject, microphoneAction: Selector, pasteAction: Selector,
         recordAction: Selector, transcriptAction: Selector, guideAction: Selector) {
        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 490, height: 485),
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

        let pasteHelp = NSTextField(wrappingLabelWithString:
            "Then try the shortcut in a blank TextEdit document.")
        pasteHelp.font = .systemFont(ofSize: 14)
        pasteHelp.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 14, weight: .semibold)

        microphone.target = target
        microphone.action = microphoneAction
        let paste = NSButton(title: "Enable Automatic Paste…", target: target, action: pasteAction)
        record.target = target
        record.action = recordAction
        transcript.target = target
        transcript.action = transcriptAction
        let recordingActions = NSStackView(views: [record, transcript])
        recordingActions.spacing = 10
        let guide = NSButton(title: "Setup Guide", target: target, action: guideAction)
        let pasteActions = NSStackView(views: [paste, guide])
        pasteActions.spacing = 10

        let microphoneStep = step("1. Allow the microphone", views: [microphoneStatus, microphone])
        let recordingStep = step("2. Try a recording", views: [recordingActions])
        let pasteStep = step("3. Paste in another app", views: [pasteHelp, pasteActions])
        let layout = NSStackView(views: [heading, status, microphoneStep, recordingStep, pasteStep])
        layout.orientation = .vertical
        layout.alignment = .leading
        layout.spacing = 20
        layout.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(layout)
        NSLayoutConstraint.activate([
            layout.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 27),
            layout.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -27),
            layout.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            pasteStep.widthAnchor.constraint(equalTo: layout.widthAnchor),
            pasteHelp.widthAnchor.constraint(equalTo: pasteStep.widthAnchor),
            status.widthAnchor.constraint(equalTo: layout.widthAnchor)
        ])
        window.center()
    }

    func update(_ message: String, microphoneAllowed: Bool, canRecord: Bool,
                recording: Bool, hasTranscript: Bool) {
        status.stringValue = message
        record.title = recording ? "Stop Recording" : "Start Recording"
        record.isEnabled = canRecord
        transcript.isEnabled = hasTranscript
        microphoneStatus.stringValue = microphoneAllowed ? "Microphone access is on." : "Allow microphone access to record."
        microphone.title = microphoneAllowed ? "Microphone Settings…" : "Set Up Microphone…"
    }

    private func step(_ title: String, views: [NSView]) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 15, weight: .semibold)
        let section = NSStackView(views: [label] + views)
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 8
        return section
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}
