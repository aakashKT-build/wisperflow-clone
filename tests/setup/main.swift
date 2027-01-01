import Foundation

func check(_ condition: Bool, _ name: String) {
    guard condition else { print("FAIL: \(name)"); exit(1) }
}
var state = SetupState(installed: false, microphoneAllowed: false, microphoneDenied: false, pasteAllowed: false,
                       pastePerApp: false, pastePage: "Accessibility", status: "", transcript: nil, shortcut: 3,
                       canChangeShortcut: true, fnConflict: false)
check(SetupStep.plan(state, finishedBefore: false) == [.move, .microphone, .tryIt, .paste, .done], "first run shows every step")
check(!SetupStep.microphone.isAnswered(state) && !SetupStep.paste.isAnswered(state), "missing permissions wait")
state.installed = true
state.microphoneAllowed = true
check(SetupStep.microphone.isAnswered(state), "microphone grant moves on")
check(SetupStep.plan(state, finishedBefore: true) == [.paste, .done], "an update asks only for the lost permission")
state.pasteAllowed = true
check(SetupStep.paste.isAnswered(state), "a single paste switch moves on")
state.pastePerApp = true
check(!SetupStep.paste.isAnswered(state), "per-app access waits while apps are added")
check(SetupStep.plan(state, finishedBefore: true) == [.done], "nothing is missing")
print("PASS: setup shows only the steps that are needed")
