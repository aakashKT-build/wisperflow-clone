# Dictation session

[Product requirements](../../PRD.md)

## Status and scope

Proposed global toggle for a single recording at a time, with terminal status for the first version.

## Behavior

On the first shortcut press, check capture readiness and ask the desktop adapter for the frontmost app and focused field. Start capture and show Recording. If the destination cannot be identified, continue in copy-only mode. On the next deliberate press, stop capture and show Transcribing. Ignore key repeats and shortcut presses while the session is starting or processing. At the proposed 60-second cap, stop and process with a status message. Capture stays in memory.

Report readiness, shortcut conflicts, permission denial, microphone failure, and no speech in plain language. On cancellation or exit, stop capture, discard in-flight audio or text, and suppress pending paste. Shut down native resources after active work completes.

## Acceptance criteria

- [ ] The shortcut starts and stops capture while a supported external app stays focused.
- [ ] A held key or extra press during processing cannot start another session or trigger a second paste.
- [ ] The recording cap ends capture. Permission denial or microphone failure allows a clean retry after the problem is resolved.
- [ ] Quitting during capture or transcription produces no late paste.

## Verification

Pending implementation. Run Blood controller tests with fake capture, recognition, insertion, and time. Manually verify shortcut delivery, permissions, status, and capture on the target Mac.
