# Dictation session

[Product requirements](../../PRD.md)

## Status and scope

Global push-to-talk is confirmed. The preview supports one recording at a time, with status in the menu bar and a floating status indicator.

## Behavior

On shortcut press, check capture readiness and ask the desktop adapter for the frontmost app and focused field. Show Recording and capture audio in memory while the shortcut is held, with no fixed recording duration. During capture, show a compact, non-activating indicator with a microphone icon and a waveform driven by input level, in the colors of the app logo. If the destination cannot be identified, continue in copy-only mode.

On shortcut release, stop capture and send the buffered audio to TinyASR once. Show Transcribing while it runs. If the user releases before capture starts, cancel the pending start and close any stream it opened. Holding Fn is the default shortcut. Discard the recording when Fn is tapped for less than 0.3 seconds, another modifier joins it, or the system key count shows typing during the hold. That count is refreshed about twice a second, so a quick combination such as Fn–Arrow may still be transcribed. Ignore key repeats, duplicate releases, and new presses during transcription.

When the audio input changes during capture, reopen the current microphone and keep the audio captured so far. Bluetooth earphones cause such a change each time their microphone opens, because they switch from music to call mode. Open the new input before closing the old one so the earphones stay in call mode. After ten restarts in one recording, stop and say that the microphone changed. Decided 2027-01-03; the earlier behavior cancelled the recording, which made Bluetooth earphones fail almost every time.

Report readiness, shortcut conflicts, permission denial, microphone failure, and no speech in plain language. On cancellation or exit, stop capture, discard in-flight audio or text, and suppress pending paste. Shut down native resources after active work completes.

## Acceptance criteria

- [ ] The floating indicator shows Recording and live input level until shortcut release, then switches to Transcribing without taking focus from the target app.
- [ ] Pressing the shortcut starts capture and releasing it submits the audio to TinyASR once while a supported external app stays focused.
- [ ] Releasing during startup leaves the microphone stopped. Key repeats, duplicate releases, and presses during transcription cannot start another session or trigger a second paste.
- [ ] Holding the shortcut for two minutes keeps capture active. Releasing it submits the full recording once.
- [ ] Permission denial or microphone failure allows a clean retry after the problem is resolved.
- [ ] Dictation works with Bluetooth earphones, and connecting or disconnecting them during a recording keeps the words spoken before and after the change.
- [ ] Quitting during capture or transcription produces no late paste.

## Verification

The packaged indicator preview rendered the Recording label, microphone icon, and waveform. Manually verify shortcut press and release while another app is focused, the microphone permission prompt, a live input waveform, and the transition to Transcribing on the target Mac.
