# Dictation session

[Product requirements](../../PRD.md)

## Status and scope

Global push-to-talk is confirmed. The proposed first version supports one recording at a time and shows status in the terminal.

## Behavior

On shortcut press, check capture readiness and ask the desktop adapter for the frontmost app and focused field. Start capture while the shortcut is held and show Recording. If the destination cannot be identified, continue in copy-only mode.

On shortcut release, stop capture and send the buffered audio to TinyASR once. Show Transcribing while it runs. If the user releases before capture starts, cancel the pending start and close any stream it opened. Ignore key repeats, duplicate releases, and new presses during transcription. At the proposed 60-second cap, stop capture and show a prompt to release the shortcut. Keep the capped audio in memory until release or cancellation.

Report readiness, shortcut conflicts, permission denial, microphone failure, and no speech in plain language. On cancellation or exit, stop capture, discard in-flight audio or text, and suppress pending paste. Shut down native resources after active work completes.

## Acceptance criteria

- [ ] Pressing the shortcut starts capture and releasing it submits the audio to TinyASR once while a supported external app stays focused.
- [ ] Releasing during startup leaves the microphone stopped. Key repeats, duplicate releases, and presses during transcription cannot start another session or trigger a second paste.
- [ ] The recording cap ends capture and recognition waits for release. Permission denial or microphone failure allows a clean retry after the problem is resolved.
- [ ] Quitting during capture or transcription produces no late paste.

## Verification

Pending implementation. Run Blood controller tests with fake capture, recognition, insertion, and time. Manually verify shortcut press and release while another app is focused, permissions, status, and capture on the target Mac.
