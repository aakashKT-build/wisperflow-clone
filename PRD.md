# LocalFlow product requirements

**Status** Draft for review · **Milestone** v0.1 personal MVP

## Problem

Typing short messages and notes interrupts the user's flow. The user wants to speak into their Apple Silicon Mac and have the resulting text appear at the cursor in the app they are already using.

## Confirmed direction

- Build a personal macOS Apple Silicon dictation tool using TinyASR for recognition and Blood as the application language.
- Use a global push-to-talk shortcut. Hold it to capture speech and release it to send the captured audio to TinyASR.
- Plan the first runnable version from the shared conversation. This repository starts with the PRD, feature specs, and system design. [Shared discussion](https://chatgpt.com/share/6b37c471-1fc4-83ee-8bee-a42272346e7c)

## Proposed v0.1 scope

1. Set up the Blood executable and the English TinyASR model and VAD assets locally. After setup, launch and dictate offline.
2. With a cursor in a supported text field, hold the global shortcut to record. Release it to stop capture and transcribe. Show recording, processing, and actionable error states in the terminal during the first milestone release.
3. Paste the final transcript once into the original focused field when the target can still be verified. Provide a local preview and explicit copy action when automatic insertion is unavailable or skipped.
4. Keep audio and transcript data in memory, with no app-managed history, telemetry, or audio files. The system clipboard and destination app may retain text the user chooses to insert or copy. Make that behavior clear in setup instructions.

The first target is English dictation into ordinary editable fields, with TextEdit and one everyday editor or browser field as release checks. Start with a 60-second recording cap. If the cap is reached, stop capture and wait for release to transcribe. Make the shortcut overrideable at launch and treat Option+Space as the suggested default, pending a conflict check. Live partials, rewriting, custom vocabulary, other languages, a menu-bar UI, and launch-at-login are candidates for later versions. v0.1 runs without a server, accounts, or runtime network calls.

## Feature specs

| Feature | Behavior and verification |
| --- | --- |
| Local transcription | [Compatible model setup and recorded-audio recognition](specs/local-transcription/README.md) |
| Dictation session | [Shortcut, microphone, status, and session lifecycle](specs/dictation-session/README.md) |
| Text insertion | [Target checks, clipboard, and recovery](specs/text-insertion/README.md) |

Use the [feature template](specs/feature-template.md) for future specs. The [editable Excalidraw diagram](design/system.excalidraw) shows the proposed runtime and one-time setup boundaries.

## Technical approach

Blood owns the executable, session state, transcript assembly, and user-facing status. TinyASR remains an upstream Rust dependency exposed through its C API. First try Blood's native FFI against the arm64 static library and pinned header. Try a narrow C ABI shim for unsupported signatures or linking constraints. Keep native code limited to platform and ABI integration, with product behavior in Blood. If in-process linking remains blocked, document the failure and evaluate a local native helper behind the same Blood interface. [Blood FFI guide](https://github.com/anomalyco/blood/blob/dev/docs/guide/ffi.md) · [TinyASR integration guide](https://github.com/dkaraush/tinyasr/blob/main/INTEGRATION.md)

Use a thin macOS bridge where required for microphone capture, global shortcut press and release events, focus inspection, and pasteboard access. Evaluate AVAudioEngine for capture. Verify that a registered shortcut can deliver both events while another app is focused. Verify which process or bundle needs permission before settling on a terminal executable or a minimal app bundle. [AVAudioEngine](https://developer.apple.com/documentation/avfaudio/avaudioengine) · [Microphone usage description](https://developer.apple.com/documentation/bundleresources/information-property-list/nsmicrophoneusagedescription)

Proposed layout for implementation:

| Path | Responsibility |
| --- | --- |
| `package.blood`, `src/` | Build manifest, CLI, Blood session controller, transcription and desktop interfaces |
| `native/` | Any C ABI shim and macOS adapters verified by the spikes |
| `scripts/` | Reproducible developer setup for pinned native and model dependencies |
| `tests/` | Blood tests, adapter contract checks, and a consented or synthetic speech fixture |
| `specs/`, `design/` | Feature contracts and editable system diagram |

## Implementation plan

| Step | Deliverable | Exit check |
| --- | --- | --- |
| 1. Prove Blood and TinyASR | Pin a Blood release, record host/toolchain versions, build a pinned TinyASR revision, and provision its English and VAD assets | An arm64 Blood executable transcribes a known PCM fixture offline, including on a second run. Record exact commands, artifact versions, and any required shim. |
| 2. Prove macOS integration | Isolated capture, shortcut, focus, and paste checks on the target Mac | Confirm permission owner and setup, capture real microphone audio, verify shortcut press and release in both target apps, and test shortcut conflicts, focus changes, and clipboard behavior. |
| 3. Wire the dictation loop | Integrate controller, capture, TinyASR, and insertion with status and recovery | Dictate into both apps without changing windows. Silence, permission denial, and target changes produce the expected outcomes in the feature specs. |
| 4. Verify the personal release | Setup and troubleshooting instructions, automated checks, and an offline end-to-end run | Follow setup from a fresh checkout. Run the acceptance checks with networking disabled after setup and record latency and failures. |

The user implements native and inference behavior unless they delegate it. Codex owns frontend status and controls, documentation, diagrams, automated tests, and verification.

## Release evidence

- Run 10 attempts per target app using short English notes. Record successful pastes, missing or duplicate inserts, and focus failures. The proposed gate is at least 9 successful attempts per app with zero duplicate or wrong-target inserts.
- Measure time from shortcut release to paste dispatch for each 5–10 second sample with a loaded model. Report median and p90 per app. Aim for p90 within 2 seconds as an initial target, pending measurements on the user's Mac.
- Verify silence, missing or revoked permission, offline restart, and the clipboard behavior in the specs. Record the macOS version, Mac model, and pinned dependency versions with the results.

## Open questions

- Which Blood release, minimum macOS version, Clang version, and native link setup work on the target Mac? Blood is pre-alpha, so pin the first proven combination. [Blood project](https://blood-lang.org/) · [Blood releases](https://github.com/anomalyco/blood/releases)
- Which everyday app should join TextEdit in the acceptance matrix? Use a browser text area for the initial check if no app is selected.
- Can both target apps expose stable field identity and consume the paste before clipboard restoration? If either check fails, use the recovery behavior in the [insertion spec](specs/text-insertion/README.md).
