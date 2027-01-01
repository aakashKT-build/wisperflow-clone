# Murmur product requirements

**Status** Installable preview · **Milestone** v0.1 personal MVP

## Problem

Typing short messages and notes interrupts the user's flow. The user wants to speak into their Apple Silicon Mac and have the resulting text appear at the cursor in the app they are already using.

## Confirmed direction

- Build a personal macOS Apple Silicon dictation tool using TinyASR for recognition and Blood as the application language.
- Use a global push-to-talk shortcut with no fixed recording duration. Hold it to capture speech and release it to send the captured audio to TinyASR. Show a compact on-screen microphone indicator and level meter while recording.
- Deliver an installable Apple Silicon macOS disk image that bundles the executable and the English model assets.
- Plan the first runnable version from the shared conversation. This repository starts with the PRD, feature specs, and system design. [Shared discussion](https://chatgpt.com/share/6b37c471-1fc4-83ee-8bee-a42272346e7c)

## Proposed v0.1 scope

1. Set up the Blood executable and the English TinyASR model and VAD assets locally. After setup, launch and dictate offline.
2. With a cursor in a supported text field, hold the global shortcut to record. Release it to stop capture and transcribe. Show recording and processing in a floating indicator. Guide first-time users one step at a time through installation, microphone access, a practice sentence, and optional automatic paste. After setup, start without a window, with an icon in the Dock and the menu bar, and reopen setup only when a permission is missing. Include a setup guide accessible from the window and menu bar. Let users start and stop a recording and view its transcript from the window if the shortcut is unresponsive. Put shortcut and recovery actions in the menu bar.
3. Paste the final transcript once into the original focused field when the target can still be verified. Provide a local preview and explicit copy action when automatic insertion is unavailable or skipped.
4. Keep audio and transcript data in memory, with no app-managed history, telemetry, or audio files. The system clipboard and destination app may retain text the user chooses to insert or copy. Make that behavior clear in setup instructions.

The first target is English dictation into ordinary editable fields, with TextEdit and one everyday editor or browser field as release checks. Use the Fn key as the default shortcut, with Option+Space and two other combinations as alternatives. Live partials, rewriting, custom vocabulary, other languages, and launch-at-login are candidates for later versions. v0.1 runs without a server, accounts, or runtime network calls.

## Feature specs

| Feature | Behavior and verification |
| --- | --- |
| Local transcription | [Compatible model setup and recorded-audio recognition](specs/local-transcription/README.md) |
| Dictation session | [Shortcut, microphone, status, and session lifecycle](specs/dictation-session/README.md) |
| Text formatting | [Numbered lists and quotation marks](specs/text-formatting/README.md) |
| Text insertion | [Target checks, clipboard, and recovery](specs/text-insertion/README.md) |
| First-run setup | [One step at a time, shown only until finished](specs/first-run-setup/README.md) |

Use the [feature template](specs/feature-template.md) for future specs. The [editable Excalidraw diagram](design/system.excalidraw) shows the proposed runtime and one-time setup boundaries.

## Technical approach

Blood owns the model lifecycle, recording-session inference, and transcript assembly. Swift and AppKit implement the macOS executable, session UI, platform adapters, and list and quote formatting. TinyASR remains an upstream Rust dependency exposed through its C API. Step 1 verified direct FFI from Blood 0.0.26 to the pinned arm64 TinyASR static library. The fixture test is under `tests/tinyasr/` and the reproducible setup and results are in the [transcription spec](specs/local-transcription/README.md). [Blood FFI guide](https://github.com/anomalyco/blood/blob/dev/docs/guide/ffi.md) · [TinyASR integration guide](https://github.com/dkaraush/tinyasr/blob/main/INTEGRATION.md)

The desktop adapter uses AVAudioEngine for microphone input, registered macOS hotkeys for press and release, and AppKit for the menu and recording indicator. Automatic paste checks the destination app’s permission and revalidates the original editable field before inserting. Preview and copy are available from the menu. The [README](README.md) documents installation, permissions, and packaging.

| Path | Responsibility |
| --- | --- |
| `src/` | Blood inference and exports for the desktop executable |
| `native/` | Swift app, microphone adapter, hotkey, indicator, and paste handling |
| `scripts/` | Pinned setup, disk image build, and verification |
| `tests/` | Offline recognition and loader fixtures |
| `specs/`, `design/` | Feature contracts and editable system diagram |

## Implementation plan

| Step | Deliverable | Exit check |
| --- | --- | --- |
| 1. Prove Blood and TinyASR | **Verified**. Pinned the toolchain, source, and model assets. | An arm64 Blood executable transcribed a known PCM fixture twice with network access denied and ignored silence between the recordings. |
| 2. Prove macOS integration | Isolated capture, shortcut, focus, and paste checks on the target Mac | Confirm permission owner and setup, capture real microphone audio, verify shortcut press and release in both target apps, and test shortcut conflicts, focus changes, and clipboard behavior. |
| 3. Wire the dictation loop | Integrate controller, capture, TinyASR, and insertion with status and recovery | Dictate into both apps without changing windows. Silence, permission denial, and target changes produce the expected outcomes in the feature specs. |
| 4. Verify the personal release | Installable arm64 disk image and offline packaged-app check verified. Desktop acceptance run pending. | Install from the disk image. Verify microphone, indicator, and paste with the user's permissions in TextEdit and a second app. |

The user implements the production native and inference backend unless they delegate it. Codex owns frontend status and controls, documentation, diagrams, automated tests, and verification.

## Release evidence

- Run 10 attempts per target app using short English notes. Record successful pastes, missing or duplicate inserts, and focus failures. The proposed gate is at least 9 successful attempts per app with zero duplicate or wrong-target inserts.
- Measure time from shortcut release to paste dispatch for each 5–10 second sample with a loaded model. Report median and p90 per app. Aim for p90 within 2 seconds as an initial target, pending measurements on the user's Mac.
- Verify silence, missing or revoked permission, offline restart, and the clipboard behavior in the specs. Record the macOS version, Mac model, and pinned dependency versions with the results.

## Open questions

- The preview targets macOS 15 or later. Which macOS versions should enter the supported test matrix? Step 1 verified one Apple Silicon host. Keep Blood pinned until another release passes the same fixture checks. [Blood releases](https://github.com/anomalyco/blood/releases)
- Which everyday app should join TextEdit in the acceptance matrix? Use a browser text area for the initial check if no app is selected.
- Can both target apps expose stable field identity and consume the paste before clipboard restoration? If either check fails, use the recovery behavior in the [insertion spec](specs/text-insertion/README.md).
