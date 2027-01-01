import AppKit

func check(_ condition: Bool, _ name: String) {
    guard condition else { print("FAIL: \(name)"); exit(1) }
}
let fn: NSEvent.ModifierFlags = .function

var hold = FnKeyHold()
check(hold.flagsChanged(keyCode: 63, flags: fn, at: 1, typed: 5) == .down, "press starts")
check(hold.flagsChanged(keyCode: 63, flags: fn, at: 1.1, typed: 5) == nil, "repeat is ignored")
// A key typed just before the press reaches the count late and must not cancel the dictation.
hold.setBaseline(typed: 6, forPressAt: 1)
check(hold.flagsChanged(keyCode: 63, flags: [], at: 3, typed: 6) == .up, "release finishes")
check(hold.flagsChanged(keyCode: 63, flags: [], at: 3.1, typed: 6) == nil, "second release is ignored")

check(hold.flagsChanged(keyCode: 63, flags: fn, at: 4, typed: 6) == .down, "press again")
check(hold.flagsChanged(keyCode: 63, flags: [], at: 4.2, typed: 6) == .cancelled, "a tap cancels")

check(hold.flagsChanged(keyCode: 63, flags: fn, at: 5, typed: 6) == .down, "press before typing")
hold.setBaseline(typed: 6, forPressAt: 5)
check(hold.flagsChanged(keyCode: 63, flags: [], at: 7, typed: 9) == .cancelled, "Fn-Arrow cancels")

check(hold.flagsChanged(keyCode: 63, flags: fn, at: 8, typed: 9) == .down, "press before Shift")
hold.setBaseline(typed: 1, forPressAt: 5)
check(hold.flagsChanged(keyCode: 56, flags: [fn, .shift], at: 9, typed: 9) == .cancelled, "Shift cancels")
check(hold.flagsChanged(keyCode: 56, flags: fn, at: 9.1, typed: 9) == nil, "releasing Shift does not restart")
check(hold.flagsChanged(keyCode: 63, flags: [], at: 9.2, typed: 9) == nil, "release after cancel is ignored")

check(hold.flagsChanged(keyCode: 63, flags: [fn, .command], at: 10, typed: 9) == nil, "Command-Fn does not start")
check(hold.flagsChanged(keyCode: 123, flags: fn, at: 11, typed: 9) == nil, "another key does not start")
check(hold.flagsChanged(keyCode: 63, flags: fn, at: 12, typed: 9) == .down, "press with a late baseline")
hold.setBaseline(typed: 1, forPressAt: 8)
check(hold.flagsChanged(keyCode: 63, flags: [], at: 13, typed: 9) == .up, "an old baseline is ignored")
print("PASS: Fn hold, tap, combinations, and late key counts")
