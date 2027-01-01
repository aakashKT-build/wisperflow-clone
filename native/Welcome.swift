import AppKit

/// The main window for the menu-bar app. First-run steps live in SetupWindow.
final class WelcomeWindow {
    private let window: NSWindow
    private let status = NSTextField(wrappingLabelWithString: "Starting Murmur…")
    private let record = NSButton(title: "Start Recording", target: nil, action: nil)
    private let transcript = NSButton(title: "View Transcript…", target: nil, action: nil)
    private let microphoneStatus = NSTextField(labelWithString: "Checking microphone access…")
    private let microphone = NSButton(title: "Set Up Microphone…", target: nil, action: nil)

    private let pasteHelp = NSTextField(wrappingLabelWithString: "")
    private let paste = NSButton(title: "", target: nil, action: nil)
    private let shortcut = NSPopUpButton()
    private let shortcutHelp = NSTextField(wrappingLabelWithString: "")

    init(target: AnyObject, microphoneAction: Selector, pasteAction: Selector,
         recordAction: Selector, transcriptAction: Selector, guideAction: Selector,
         shortcutAction: Selector, shortcuts: [String]) {
        let content = NSView()
        content.translatesAutoresizingMaskIntoConstraints = false
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 490, height: 505),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "Murmur"
        window.isReleasedWhenClosed = false
        window.contentView = content

        let symbol = NSImageView()
        symbol.image = NSApp.applicationIconImage
        symbol.widthAnchor.constraint(equalToConstant: 52).isActive = true
        symbol.heightAnchor.constraint(equalToConstant: 52).isActive = true
        let title = NSTextField(labelWithString: "Murmur")
        title.font = .systemFont(ofSize: 29, weight: .semibold)
        let heading = NSStackView(views: [symbol, title])
        heading.spacing = 11
        heading.alignment = .centerY

        pasteHelp.font = .systemFont(ofSize: 14)
        pasteHelp.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 14, weight: .semibold)

        microphone.target = target
        microphone.action = microphoneAction
        paste.target = target
        paste.action = pasteAction
        record.target = target
        record.action = recordAction
        transcript.target = target
        transcript.action = transcriptAction
        let recordingActions = NSStackView(views: [record, transcript])
        recordingActions.spacing = 10
        let guide = NSButton(title: "Setup Guide", target: target, action: guideAction)
        let pasteActions = NSStackView(views: [paste, guide])
        pasteActions.spacing = 10

        shortcut.addItems(withTitles: shortcuts)
        shortcut.target = target
        shortcut.action = shortcutAction
        shortcut.setAccessibilityLabel("Push-to-talk shortcut")
        shortcutHelp.font = .systemFont(ofSize: 13)
        shortcutHelp.textColor = .secondaryLabelColor

        let shortcutStep = step("Hold to talk", views: [shortcut, shortcutHelp])
        let microphoneStep = step("Microphone", views: [microphoneStatus, microphone])
        let recordingStep = step("Try a recording", views: [recordingActions])
        let pasteStep = step("Paste in other apps", views: [pasteHelp, pasteActions])
        let layout = NSStackView(views: [heading, status, shortcutStep, microphoneStep, recordingStep, pasteStep])
        layout.orientation = .vertical
        layout.alignment = .leading
        layout.spacing = 20
        layout.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(layout)
        NSLayoutConstraint.activate([
            layout.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 27),
            layout.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -27),
            layout.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            shortcutStep.widthAnchor.constraint(equalTo: layout.widthAnchor),
            shortcutHelp.widthAnchor.constraint(equalTo: shortcutStep.widthAnchor),
            pasteStep.widthAnchor.constraint(equalTo: layout.widthAnchor),
            pasteHelp.widthAnchor.constraint(equalTo: pasteStep.widthAnchor),
            status.widthAnchor.constraint(equalTo: layout.widthAnchor)
        ])
        window.center()
    }

    func update(_ message: String, microphoneAllowed: Bool, canRecord: Bool,
                recording: Bool, hasTranscript: Bool,
                shortcut index: Int?, canChangeShortcut: Bool, fnConflict: Bool, pasteAllowed: Bool) {
        pasteHelp.stringValue = pasteAllowed ? "Automatic paste is on." : "Automatic paste is off. Use Copy Last Transcript, then ⌘V."
        paste.title = pasteAllowed ? "Paste Settings…" : "Set Up Automatic Paste…"
        status.stringValue = message
        record.title = recording ? "Stop Recording" : "Start Recording"
        record.isEnabled = canRecord
        transcript.isEnabled = hasTranscript
        shortcut.selectItem(at: index ?? -1)
        shortcut.isEnabled = canChangeShortcut
        shortcutHelp.stringValue = fnConflict
            ? "macOS may also react to Fn. In System Settings → Keyboard, set “Press 🌐 key to” to Do Nothing."
            : "Hold, speak, then let go."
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
