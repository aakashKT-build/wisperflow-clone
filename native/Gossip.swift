import AppKit
import AVFoundation
import ApplicationServices
import Carbon

struct GossipError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Owns the TinyASR model. The app calls it only on its serial inference queue.
final class Recognition {
    private var handle: UInt64 = 0

    func load() throws {
        guard handle == 0 else { return }
        guard let speech = Bundle.main.url(forResource: "en-ru-uk", withExtension: "tzf"),
              let vad = Bundle.main.url(forResource: "silero_vad", withExtension: "onnx")
        else { throw GossipError("The Gossip app is missing its speech model.") }

        var output = [UInt8](repeating: 0, count: 2048)
        _ = blood_thread_enter()
        defer { blood_thread_leave() }
        handle = output.withUnsafeMutableBufferPointer { buffer in
            speech.path.withCString { speechPath in
                vad.path.withCString { vadPath in
                    lf_model_open(speechPath, vadPath, buffer.baseAddress, buffer.count)
                }
            }
        }
        try checkTrap()
        guard handle != 0 else { throw GossipError(message(output)) }
    }

    func transcribe(_ samples: [Float]) throws -> String {
        guard !samples.isEmpty else { return "" }
        guard handle != 0 else { throw GossipError("The speech model has not loaded.") }
        _ = blood_thread_enter()
        defer { blood_thread_leave() }
        let initialCapacity = 8192 + samples.count / 16
        var output = [UInt8](repeating: 0, count: initialCapacity)

        func run(_ output: inout [UInt8]) throws -> Int {
            let size = output.withUnsafeMutableBufferPointer { buffer in
                samples.withUnsafeBufferPointer { pcm in
                    lf_transcribe(handle, pcm.baseAddress, pcm.count, buffer.baseAddress, buffer.count)
                }
            }
            try checkTrap()
            if size < 0 { throw GossipError(message(output)) }
            return Int(size)
        }
        var size = try run(&output)
        if size >= output.count {
            output = [UInt8](repeating: 0, count: size + 1)
            size = try run(&output)
            guard size < output.count else { throw GossipError("The transcript changed during decoding.") }
        }
        return String(decoding: output.prefix(size), as: UTF8.self)
    }

    deinit {
        if handle != 0 {
            _ = blood_thread_enter()
            lf_model_close(handle)
            blood_thread_leave()
        }
    }

    private func checkTrap() throws {
        if blood_last_trap_code() != 0 {
            let detail = blood_last_trap_msg().map { String(cString: $0) } ?? "The inference runtime stopped."
            throw GossipError(detail)
        }
    }

    private func message(_ output: [UInt8]) -> String {
        let text = String(decoding: output.prefix(while: { $0 != 0 }), as: UTF8.self)
        return text.isEmpty ? "TinyASR could not process the recording." : text
    }
}

private struct Shortcut {
    let title: String
    let modifiers: UInt32
    static let all = [
        Shortcut(title: "⌥ Space", modifiers: UInt32(optionKey)),
        Shortcut(title: "⌃⌥ Space", modifiers: UInt32(controlKey | optionKey)),
        Shortcut(title: "⌃⇧ Space", modifiers: UInt32(controlKey | shiftKey)),
        Shortcut(title: "Fn (🌐)", modifiers: 0)
    ]
    /// The index is saved in preferences, so Fn stays after the older choices.
    static let fn = 3
}

final class GossipApp: NSObject, NSApplicationDelegate {
    private enum State { case loading, idle, recording, processing, finishing, unavailable }
    private var state = State.loading
    private let recognition = Recognition()
    private let worker = DispatchQueue(label: "localflow.transcription", qos: .userInitiated)
    private let indicator = RecordingPanel()
    private lazy var welcome = WelcomeWindow(target: self, microphoneAction: #selector(configureMicrophone),
                                              pasteAction: #selector(enablePaste), recordAction: #selector(toggleRecording),
                                              transcriptAction: #selector(previewTranscript),
                                              guideAction: #selector(openSetupGuide),
                                              shortcutAction: #selector(pickShortcut(_:)),
                                              shortcuts: Shortcut.all.map(\.title))
    private lazy var setup = SetupWindow(shortcuts: Shortcut.all.map(\.title), actions: SetupActions(
        state: { [unowned self] in setupState },
        allowMicrophone: { [unowned self] in configureMicrophone() },
        chooseShortcut: { [unowned self] in chooseShortcut($0) },
        openPasteSettings: { [unowned self] in openPasteSettings() },
        finish: { [unowned self] in
            UserDefaults.standard.set(true, forKey: "setupDone")
            UserDefaults.standard.set(PasteTarget.isAllowed, forKey: "pasteGranted")
            updateWelcome()
        }))
    private var recorder: Recorder?
    private var target: Result<PasteTarget, PasteFailure>?
    private var recovery: String?
    private var copyItem: NSMenuItem!
    private var previewItem: NSMenuItem!
    private var statusLabel: NSMenuItem!
    private var shortcuts: [NSMenuItem] = []
    private var statusItem: NSStatusItem!
    private var shortcutIndex: Int?
    private var hotkey: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private var registrationID: UInt32 = 0
    private var keyHeld = false
    private var fnHold = FnKeyHold()
    private var fnMonitors: [Any] = []
    private var recordingFromShortcut = false
    private var meterTimer: Timer?
    private var hideTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenu()
        setupMainMenu()
        if CommandLine.arguments.contains("--preview-indicator") {
            indicator.show("Recording", icon: "mic.fill", recording: true)
            indicator.level(0.32)
            return
        }
        installShortcuts()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(interrupted),
                                                          name: NSWorkspace.willSleepNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(interrupted),
                                                          name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(audioChanged(_:)),
                                               name: .AVAudioEngineConfigurationChange, object: nil)
        setStatus("Loading speech model")
        if needsSetup { showSetup() }
        worker.async {
            let result = Result { try self.recognition.load() }
            DispatchQueue.main.async {
                switch result {
                case .success:
                    self.state = .idle
                    self.setStatus(self.readyStatus)
                case .failure(let error):
                    self.state = .unavailable
                    self.setStatus(error.localizedDescription)
                    self.flash("Model unavailable", icon: "exclamationmark.triangle")
                }
            }
        }
    }

    /// A Dock app needs a main menu for the standard keyboard shortcuts.
    private func setupMainMenu() {
        let main = NSMenu()
        for (title, items) in [
            ("Gossip", [("Quit Gossip", #selector(NSApplication.terminate(_:)), "q")]),
            ("Edit", [("Copy", #selector(NSText.copy(_:)), "c"), ("Select All", #selector(NSText.selectAll(_:)), "a")]),
            ("Window", [("Close", #selector(NSWindow.performClose(_:)), "w")])
        ] {
            let submenu = NSMenu(title: title)
            for (name, action, key) in items { submenu.addItem(withTitle: name, action: action, keyEquivalent: key) }
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = submenu
        }
        NSApp.mainMenu = main
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if needsSetup { showSetup() } else { showWelcome() }
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        // Give an in-flight clipboard restoration time to complete before exiting.
        if state == .finishing {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
                sender.reply(toApplicationShouldTerminate: true)
            }
            return .terminateLater
        }
        return .terminateNow
    }

    func applicationWillTerminate(_ notification: Notification) {
        recorder?.cancel()
        if let hotkey { UnregisterEventHotKey(hotkey) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }

    private func setupMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Gossip")
        statusItem.button?.toolTip = "Gossip"
        let menu = NSMenu()
        menu.autoenablesItems = false
        statusLabel = NSMenuItem(title: "Gossip", action: nil, keyEquivalent: "")
        menu.addItem(statusLabel)

        let open = NSMenuItem(title: "Open Gossip…", action: #selector(showWelcome), keyEquivalent: "")
        open.target = self
        menu.addItem(open)

        let guide = NSMenuItem(title: "Setup Guide", action: #selector(openSetupGuide), keyEquivalent: "")
        guide.target = self
        menu.addItem(guide)

        let shortcutMenu = NSMenu()
        for (index, shortcut) in Shortcut.all.enumerated() {
            let item = NSMenuItem(title: shortcut.title, action: #selector(selectShortcut(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            shortcutMenu.addItem(item)
            shortcuts.append(item)
        }
        let shortcutItem = NSMenuItem(title: "Push-to-Talk Shortcut", action: nil, keyEquivalent: "")
        menu.addItem(shortcutItem)
        menu.setSubmenu(shortcutMenu, for: shortcutItem)

        previewItem = NSMenuItem(title: "Preview Last Transcript…", action: #selector(previewTranscript), keyEquivalent: "")
        previewItem.target = self
        previewItem.isEnabled = false
        menu.addItem(previewItem)
        copyItem = NSMenuItem(title: "Copy Last Transcript", action: #selector(copyTranscript), keyEquivalent: "")
        copyItem.target = self
        copyItem.isEnabled = false
        menu.addItem(copyItem)
        let access = NSMenuItem(title: "Automatic Paste…", action: #selector(enablePaste), keyEquivalent: "")
        access.target = self
        menu.addItem(access)
        let microphone = NSMenuItem(title: "Microphone Privacy Settings…", action: #selector(openMicrophoneSettings), keyEquivalent: "")
        microphone.target = self
        menu.addItem(microphone)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Gossip", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quit.target = NSApplication.shared
        menu.addItem(quit)
        statusItem.menu = menu
    }

    private func installShortcuts() {
        var types = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))
        ]
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            let app = Unmanaged<GossipApp>.fromOpaque(userData).takeUnretainedValue()
            var identifier = EventHotKeyID()
            let status = GetEventParameter(event, OSType(kEventParamDirectObject), OSType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
            guard status == noErr, identifier.signature == 0x4C464C57, identifier.id == app.registrationID
            else { return OSStatus(eventNotHandledErr) }
            app.shortcutEvent(down: GetEventKind(event) == UInt32(kEventHotKeyPressed))
            return noErr
        }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard result == noErr else { return }
        // Modifier changes need no permission. The global monitor covers other apps, the local one our windows.
        fnMonitors = [
            NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] in self?.fnChanged($0) },
            NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] in self?.fnChanged($0); return $0 }
        ].compactMap { $0 }
        let saved = UserDefaults.standard.object(forKey: "shortcut") as? Int ?? Shortcut.fn
        for index in [saved] + Shortcut.all.indices.filter({ $0 != saved }) where Shortcut.all.indices.contains(index) {
            if registerShortcut(index) { return }
        }
    }

    private func registerShortcut(_ index: Int) -> Bool {
        guard eventHandler != nil else { return false }
        if index == shortcutIndex { return true }
        var candidate: EventHotKeyRef?
        let identifier = EventHotKeyID(signature: 0x4C464C57, id: UInt32(index + 1))
        if index == Shortcut.fn {
            guard fnMonitors.count == 2 else { return false }
        } else {
            let status = RegisterEventHotKey(UInt32(kVK_Space), Shortcut.all[index].modifiers,
                                             identifier, GetApplicationEventTarget(), 0, &candidate)
            guard status == noErr, candidate != nil else { return false }
        }
        if let hotkey { UnregisterEventHotKey(hotkey) }
        hotkey = candidate
        registrationID = identifier.id
        shortcutIndex = index
        keyHeld = false
        fnHold = FnKeyHold()
        for item in shortcuts { item.state = item.tag == index ? .on : .off }
        return true
    }

    @objc private func selectShortcut(_ sender: NSMenuItem) { chooseShortcut(sender.tag) }
    @objc private func pickShortcut(_ sender: NSPopUpButton) { chooseShortcut(sender.indexOfSelectedItem) }

    private func chooseShortcut(_ index: Int) {
        // Put the picker back on the active shortcut when the choice is refused.
        defer { updateWelcome() }
        guard state == .idle || state == .loading else { return }
        if registerShortcut(index) {
            UserDefaults.standard.set(index, forKey: "shortcut")
            if state == .idle { setStatus(readyStatus) }
        } else {
            flash("Shortcut in use", icon: "exclamationmark.triangle")
        }
    }

    /// macOS has its own action for Fn. 0 means Do Nothing; a missing value means the system default.
    private var fnHasSystemAction: Bool {
        CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString) as? Int != 0
    }

    private var readyStatus: String {
        shortcutIndex.map { "Hold \(Shortcut.all[$0].title) to dictate" } ?? "Choose a shortcut"
    }

    private func fnChanged(_ event: NSEvent) {
        guard shortcutIndex == Shortcut.fn else { return }
        func typed() -> UInt32 { CGEventSource.counterForEventType(.combinedSessionState, eventType: .keyDown) }
        let time = event.timestamp
        switch fnHold.flagsChanged(keyCode: event.keyCode, flags: event.modifierFlags, at: time, typed: typed()) {
        case .down:
            DispatchQueue.main.asyncAfter(deadline: .now() + FnKeyHold.countDelay) { [weak self] in
                self?.fnHold.setBaseline(typed: typed(), forPressAt: time)
            }
            shortcutEvent(down: true)
        case .up: shortcutEvent(down: false)
        case .cancelled:
            keyHeld = false
            if recordingFromShortcut { cancelRecording(readyStatus) }
        case nil: break
        }
    }

    private func shortcutEvent(down: Bool) {
        guard down != keyHeld else { return }
        keyHeld = down
        if down {
            begin(fromShortcut: true)
        } else if recordingFromShortcut {
            finish()
        }
    }

    @objc private func toggleRecording() {
        if state == .recording {
            finish()
        } else {
            begin(fromShortcut: false)
        }
    }

    private func begin(fromShortcut: Bool) {
        guard state == .idle else { return }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: break
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                DispatchQueue.main.async {
                    self.setStatus(granted ? "Microphone ready. Start recording again." : "Microphone permission is off")
                }
            }
            flash("Allow microphone", icon: "mic")
            return
        default:
            setStatus("Microphone permission is off. Open Microphone Settings.")
            flash("Microphone is off", icon: "mic.slash")
            return
        }
        let recorder = Recorder()
        // In Gossip's own windows the transcript is shown there instead of pasted.
        let target = fromShortcut && !NSApp.isActive ? PasteTarget.capture() : nil
        do {
            try recorder.start()
            self.recorder = recorder
            recordingFromShortcut = fromShortcut
            self.target = target
            recovery = nil
            copyItem.isEnabled = false
            previewItem.isEnabled = false
            state = .recording
            hideTimer?.invalidate()
            indicator.show("Recording", icon: "mic.fill", recording: true)
            statusItem.button?.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "Recording")
            setStatus("Recording")
            meterTimer = Timer.scheduledTimer(withTimeInterval: 0.075, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.indicator.level(self.recorder?.level() ?? 0)
            }
        } catch {
            setStatus(error.localizedDescription)
            flash("Microphone unavailable", icon: "mic.slash")
        }
    }

    private func finish() {
        guard state == .recording, let recorder else { return }
        self.recorder = nil
        meterTimer?.invalidate()
        let destination = target
        target = nil
        statusItem.button?.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Gossip")
        do {
            let samples = try recorder.finish()
            state = .processing
            indicator.show("Transcribing", icon: "waveform")
            setStatus("Transcribing")
            worker.async {
                let result = Result { TextFormat.apply(try self.recognition.transcribe(samples)) }
                DispatchQueue.main.async { self.receive(result, destination: destination) }
            }
        } catch {
            state = .idle
            setStatus(error.localizedDescription)
            flash("Audio capture failed", icon: "exclamationmark.triangle")
        }
    }

    private func receive(_ result: Result<String, Error>, destination: Result<PasteTarget, PasteFailure>?,
                         modifierRetries: Int = 6) {
        if modifierRetries > 0, case .success(let text) = result, !text.isEmpty,
           case .success(let target)? = destination, target.waitingForKeyboardModifiers {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
                self?.receive(result, destination: destination, modifierRetries: modifierRetries - 1)
            }
            return
        }
        state = .idle
        switch result {
        case .success(let text) where !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
            recovery = text
            copyItem.isEnabled = true
            previewItem.isEnabled = true
            let delivery = destination?.flatMap { target in
                target.paste(text) { [weak self] in
                    guard let self else { return }
                    self.state = .idle
                    self.updateWelcome()
                }
            }
            switch delivery {
            case .success:
                state = .finishing
                setStatus("Paste sent. Copy Last Transcript is available.")
                flash("Paste sent", icon: "checkmark")
            case .failure(let error):
                setStatus("\(error.localizedDescription) Use Copy Last Transcript.")
                flash(error.shortReason, icon: "exclamationmark.triangle", duration: 3)
            case nil:
                setStatus("Transcript ready. Choose View Transcript or Copy Last Transcript.")
                flash("Ready to copy", icon: "doc.on.doc")
            }
        case .success:
            setStatus("No speech heard")
            flash("No speech heard", icon: "waveform.slash")
        case .failure(let error):
            setStatus(error.localizedDescription)
            flash("Transcription failed", icon: "exclamationmark.triangle")
        }
    }

    @objc private func interrupted() {
        keyHeld = false
        fnHold = FnKeyHold()
        cancelRecording("Recording ended because the Mac locked or went to sleep.")
    }

    private func cancelRecording(_ message: String) {
        guard state == .recording else { return }
        recorder?.cancel()
        recorder = nil
        target = nil
        meterTimer?.invalidate()
        state = .idle
        statusItem.button?.image = NSImage(systemSymbolName: "mic", accessibilityDescription: "Gossip")
        setStatus(message)
        indicator.hide()
    }

    @objc private func audioChanged(_ notification: Notification) {
        guard let engine = notification.object as? AVAudioEngine else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, let recorder = self.recorder, engine === recorder.engine else { return }
            self.restart(recorder)
        }
    }

    /// Bluetooth earphones change the input when their microphone opens, and can take a moment to settle.
    private func restart(_ recorder: Recorder) {
        guard recorder === self.recorder else { return }
        guard recorder.restarts < 10 else {
            interrupted()
            setStatus("The microphone kept changing. Start recording again.")
            flash("Microphone changed", icon: "mic.slash")
            return
        }
        do {
            try recorder.restart()
        } catch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.restart(recorder) }
        }
    }

    @objc private func previewTranscript() {
        guard let recovery else { return }
        let alert = NSAlert()
        alert.messageText = "Last Transcript"
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 430, height: 148))
        let textView = NSTextView(frame: scroll.bounds)
        textView.isEditable = false
        textView.isSelectable = true
        textView.font = .systemFont(ofSize: 14)
        textView.string = recovery
        textView.textContainerInset = NSSize(width: 8, height: 8)
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true
        scroll.hasVerticalScroller = true
        scroll.documentView = textView
        alert.accessoryView = scroll
        alert.addButton(withTitle: "Copy")
        alert.addButton(withTitle: "Close")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn { copyTranscript() }
    }

    @objc private func copyTranscript() {
        guard let recovery else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(recovery, forType: .string)
        setStatus("Transcript copied")
        if state == .idle || state == .finishing {
            flash("Copied", icon: "checkmark")
        }
    }

    @objc private func enablePaste() {
        if PasteTarget.isAllowed { openPasteSettings() } else { showSetup() }
    }

    private func openPasteSettings() {
        if !PasteTarget.isAllowed { PasteTarget.requestPermission() }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    /// True until setup is finished, and again when a permission that was given has gone.
    private var needsSetup: Bool {
        let defaults = UserDefaults.standard
        return !defaults.bool(forKey: "setupDone") ||
            AVCaptureDevice.authorizationStatus(for: .audio) != .authorized ||
            (defaults.bool(forKey: "pasteGranted") && !PasteTarget.isAllowed)
    }

    private var setupState: SetupState {
        let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        let folder = Bundle.main.bundleURL.deletingLastPathComponent().path
        return SetupState(installed: ["/Applications", NSHomeDirectory() + "/Applications"].contains(folder),
                          microphoneAllowed: microphone == .authorized,
                          microphoneDenied: microphone == .denied || microphone == .restricted,
                          pasteAllowed: PasteTarget.isAllowed, pastePerApp: PasteTarget.isPerApp,
                          pastePage: PasteTarget.settingsPage, status: statusLabel.title, transcript: recovery,
                          shortcut: shortcutIndex, canChangeShortcut: state == .idle || state == .loading,
                          fnConflict: shortcutIndex == Shortcut.fn && fnHasSystemAction)
    }

    private func showSetup() {
        setup.show(finishedBefore: UserDefaults.standard.bool(forKey: "setupDone"))
    }

    @objc private func openSetupGuide() {
        guard let guide = Bundle.main.url(forResource: "setup", withExtension: "html"),
              NSWorkspace.shared.open(guide) else {
            setStatus("The setup guide could not be opened.")
            return
        }
    }

    @objc private func showWelcome() {
        updateWelcome()
        welcome.show()
    }

    @objc private func configureMicrophone() {
        guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else {
            openMicrophoneSettings()
            return
        }
        AVCaptureDevice.requestAccess(for: .audio) { granted in
            DispatchQueue.main.async {
                self.setStatus(granted ? self.readyStatus : "Microphone permission is off")
            }
        }
    }

    @objc private func openMicrophoneSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") {
            NSWorkspace.shared.open(url)
        }
    }

    private func setStatus(_ text: String) {
        statusLabel.title = text
        statusItem.button?.toolTip = text
        updateWelcome()
    }

    private func updateWelcome() {
        welcome.update(statusLabel.title,
                       microphoneAllowed: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized,
                       canRecord: state == .idle || state == .recording,
                       recording: state == .recording, hasTranscript: recovery != nil,
                       shortcut: shortcutIndex, canChangeShortcut: state == .idle || state == .loading,
                       fnConflict: shortcutIndex == Shortcut.fn && fnHasSystemAction,
                       pasteAllowed: PasteTarget.isAllowed)
    }

    private func flash(_ text: String, icon: String, duration: TimeInterval = 1.45) {
        hideTimer?.invalidate()
        indicator.show(text, icon: icon)
        hideTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.indicator.hide()
        }
    }
}

private func transcribeFixtures(_ paths: [String]) throws {
    let recognition = Recognition()
    try recognition.load()
    for path in paths {
        let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
        guard bytes.count % 2 == 0 else { throw GossipError("Expected raw signed little-endian 16-bit audio.") }
        let samples = bytes.withUnsafeBytes { buffer -> [Float] in
            stride(from: 0, to: buffer.count, by: 2).map { index in
                let value = UInt16(buffer[index]) | UInt16(buffer[index + 1]) << 8
                return Float(Int16(bitPattern: value)) / 32_768
            }
        }
        print(try recognition.transcribe(samples))
    }
}

@main
enum GossipMain {
    static func main() {
        if CommandLine.arguments.dropFirst().first == "--transcribe-pcm" {
            do { try transcribeFixtures(Array(CommandLine.arguments.dropFirst(2))) }
            catch {
                FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
                exit(1)
            }
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = GossipApp()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
