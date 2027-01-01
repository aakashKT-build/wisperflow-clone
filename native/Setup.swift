import AppKit

struct SetupState {
    var installed: Bool
    var microphoneAllowed: Bool
    var microphoneDenied: Bool
    var pasteAllowed: Bool
    /// Recent macOS versions ask for each destination app instead of using one switch.
    var pastePerApp: Bool
    var pastePage: String
    var status: String
    var transcript: String?
    var shortcut: Int?
    var canChangeShortcut: Bool
    var fnConflict: Bool
}

enum SetupStep: CaseIterable {
    case move, microphone, tryIt, paste, done

    /// The steps still needed. Someone who finished setup before sees only what is missing.
    static func plan(_ state: SetupState, finishedBefore: Bool) -> [SetupStep] {
        allCases.filter { step in
            switch step {
            case .move: return !state.installed
            case .microphone: return !state.microphoneAllowed
            case .tryIt: return !finishedBefore
            case .paste: return !state.pasteAllowed
            case .done: return true
            }
        }
    }

    /// Whether macOS has answered this step, so the window can move on without a click.
    func isAnswered(_ state: SetupState) -> Bool {
        switch self {
        case .microphone: return state.microphoneAllowed
        // With per-app access the user may still be adding apps, so wait for Continue.
        case .paste: return state.pasteAllowed && !state.pastePerApp
        default: return false
        }
    }
}

struct SetupActions {
    var state: () -> SetupState
    var allowMicrophone: () -> Void
    var chooseShortcut: (Int) -> Void
    var openPasteSettings: () -> Void
    var finish: () -> Void
}

/// First-run setup, one step at a time. Each permission step moves on when macOS reports the grant.
final class SetupWindow: NSObject, NSWindowDelegate {
    private let window: NSWindow
    private let actions: SetupActions
    private let shortcuts: [String]
    private let page = NSStackView()
    private let note = NSTextField(wrappingLabelWithString: "")
    private let transcript = NSTextField(wrappingLabelWithString: "")
    private let picker = NSPopUpButton()
    private let action = NSButton(title: "", target: nil, action: nil)
    private let next = NSButton(title: "", target: nil, action: nil)
    private var plan: [SetupStep] = []
    private var index = 0
    private var timer: Timer?

    init(shortcuts: [String], actions: SetupActions) {
        self.shortcuts = shortcuts
        self.actions = actions
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 430),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = "Set Up Gossip"
        window.isReleasedWhenClosed = false
        window.delegate = self
        let content = NSView()
        window.contentView = content
        page.orientation = .vertical
        page.alignment = .leading
        page.spacing = 14
        page.translatesAutoresizingMaskIntoConstraints = false
        next.translatesAutoresizingMaskIntoConstraints = false
        next.target = self
        next.action = #selector(advance)
        next.keyEquivalent = "\r"
        action.target = self
        picker.addItems(withTitles: shortcuts)
        picker.target = self
        picker.action = #selector(pickShortcut)
        picker.setAccessibilityLabel("Push-to-talk shortcut")
        note.textColor = .secondaryLabelColor
        transcript.font = .systemFont(ofSize: 15)
        content.addSubview(page)
        content.addSubview(next)
        NSLayoutConstraint.activate([
            page.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 28),
            page.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -28),
            page.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            next.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -28),
            next.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -22)
        ])
        window.center()
    }

    func show(finishedBefore: Bool) {
        if !window.isVisible {
            plan = SetupStep.plan(actions.state(), finishedBefore: finishedBefore)
            index = 0
            render()
            timer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in self?.refresh() }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        timer?.invalidate()
        timer = nil
    }

    @objc private func advance() {
        if plan[index] == .done {
            actions.finish()
            window.close()
            return
        }
        index += 1
        // There is nothing to try while the microphone is off.
        if plan[index] == .tryIt && !actions.state().microphoneAllowed { index += 1 }
        render()
    }

    @objc private func pickShortcut() {
        actions.chooseShortcut(picker.indexOfSelectedItem)
        refresh()
    }

    @objc private func allowMicrophone() { actions.allowMicrophone() }
    @objc private func openPasteSettings() { actions.openPasteSettings() }

    private func refresh() {
        let state = actions.state()
        if plan[index].isAnswered(state) {
            advance()
            NSApp.activate(ignoringOtherApps: true)
        } else {
            update(state)
        }
    }

    private func render() {
        let state = actions.state()
        page.arrangedSubviews.forEach { $0.removeFromSuperview() }
        // Keep the steps readable beside System Settings.
        window.level = plan[index] == .paste ? .floating : .normal

        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.widthAnchor.constraint(equalToConstant: 56).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 56).isActive = true
        let title = NSTextField(labelWithString: heading)
        title.font = .systemFont(ofSize: 22, weight: .semibold)
        let count = NSTextField(labelWithString: "Step \(index + 1) of \(plan.count)")
        count.textColor = .secondaryLabelColor
        let titles = NSStackView(views: [count, title])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 2
        let header = NSStackView(views: [icon, titles])
        header.spacing = 12
        add(header)

        for line in body(state) {
            let label = NSTextField(wrappingLabelWithString: line)
            label.font = .systemFont(ofSize: 14)
            add(label, fill: true)
        }
        switch plan[index] {
        case .microphone:
            action.action = #selector(allowMicrophone)
            add(action)
        case .tryIt:
            add(picker)
            add(note, fill: true)
            add(transcript, fill: true)
        case .paste:
            action.action = #selector(openPasteSettings)
            add(action)
            add(note, fill: true)
        case .move, .done: break
        }
        update(state)
    }

    private func add(_ view: NSView, fill: Bool = false) {
        page.addArrangedSubview(view)
        if fill { view.widthAnchor.constraint(equalTo: page.widthAnchor).isActive = true }
    }

    private var heading: String {
        switch plan[index] {
        case .move: return "Move Gossip to Applications"
        case .microphone: return "Let Gossip hear you"
        case .tryIt: return "Say your first words"
        case .paste: return "Let Gossip type for you"
        case .done: return "You’re ready"
        }
    }

    private func body(_ state: SetupState) -> [String] {
        switch plan[index] {
        case .move:
            return ["Gossip is running from outside your Applications folder. Permissions you give this copy may stop working when it moves.",
                    "1. Quit Gossip from the microphone in the menu bar.",
                    "2. Drag Gossip into Applications.",
                    "3. Open it from there."]
        case .microphone:
            return [state.microphoneDenied
                        ? "Microphone access is off. Open the settings page and turn on Gossip."
                        : "Click the button, then choose Allow when macOS asks.",
                    "Your voice is turned into text on this Mac. Nothing is sent anywhere."]
        case .tryIt:
            return ["Keep this window in front. Hold the key below, say a sentence, then let go."]
        case .paste:
            let grant = state.pastePerApp
                ? ["2. Click +, choose Gossip, then click Choose Apps.",
                   "3. Add each app you write in, such as your browser, and set it to At Any Time. Ask First is not enough."]
                : ["2. Turn on Gossip. If it is not listed, click + and choose it from Applications.",
                   "3. Come back here. This window moves on by itself."]
            return ["1. Click the button to open \(state.pastePage)."] + grant
        case .done:
            let key = state.shortcut.map { shortcuts[$0] } ?? "your shortcut"
            return [state.microphoneAllowed
                        ? "Click where you want to write, hold \(key), speak, then let go."
                        : "The microphone is still off, so Gossip cannot hear you yet. Open Gossip again to turn it on.",
                    state.pasteAllowed
                        ? "Your words appear where the cursor is."
                        : "Automatic paste is off. After you speak, choose Copy Last Transcript from the menu bar and press ⌘V.",
                    "Gossip keeps running in the Dock and the menu bar. Click its Dock icon to open it."]
        }
    }

    private func update(_ state: SetupState) {
        switch plan[index] {
        case .move: next.title = "Continue Anyway"
        case .microphone:
            action.title = state.microphoneDenied ? "Open Microphone Settings…" : "Allow Microphone…"
            next.title = "Skip for Now"
        case .tryIt:
            picker.selectItem(at: state.shortcut ?? -1)
            picker.isEnabled = state.canChangeShortcut
            note.stringValue = state.fnConflict
                ? "macOS may also react to Fn. In System Settings → Keyboard, set “Press 🌐 key to” to Do Nothing."
                : state.status
            transcript.stringValue = state.transcript.map { "“\($0)”" } ?? "Your words will appear here."
            transcript.textColor = state.transcript == nil ? .tertiaryLabelColor : .labelColor
            next.title = state.transcript == nil ? "Skip for Now" : "Continue"
        case .paste:
            action.title = "Open System Settings…"
            note.stringValue = "Already on, but still waiting here? Remove Gossip with − and add it again. macOS can treat an updated Gossip as a new app."
            next.title = state.pasteAllowed ? "Continue" : "Skip for Now"
        case .done: next.title = "Done"
        }
    }
}
