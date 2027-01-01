import AppKit

/// Turns modifier-key changes into a push-to-talk hold of the Fn key.
/// macOS says which key was typed only with extra permission, so combinations such as Fn-Arrow are
/// recognized from the system's count of typed keys.
struct FnKeyHold {
    enum Change { case down, up, cancelled }

    /// The count refreshes about every half second. A baseline taken sooner could blame this hold for
    /// keys typed just before it and throw away a real dictation.
    static let countDelay: TimeInterval = 0.55
    /// Shorter holds are taps, or quick combinations.
    static let shortestHold: TimeInterval = 0.3

    private var pressedAt: TimeInterval?
    private var typedBefore: UInt32?

    mutating func flagsChanged(keyCode: UInt16, flags: NSEvent.ModifierFlags,
                               at time: TimeInterval, typed: UInt32) -> Change? {
        let fnDown = flags.contains(.function)
        let otherModifier = !flags.isDisjoint(with: [.command, .option, .control, .shift])
        guard let start = pressedAt else {
            guard keyCode == 63, fnDown, !otherModifier else { return nil }
            pressedAt = time
            typedBefore = nil
            return .down
        }
        guard otherModifier || !fnDown else { return nil }
        pressedAt = nil
        let typedDuringHold = typedBefore.map { $0 != typed } ?? false
        return otherModifier || typedDuringHold || time - start < Self.shortestHold ? .cancelled : .up
    }

    /// Call `countDelay` after a press.
    mutating func setBaseline(typed: UInt32, forPressAt time: TimeInterval) {
        if pressedAt == time { typedBefore = typed }
    }
}
