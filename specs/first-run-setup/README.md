# First-run setup

[Product requirements](../../PRD.md)

## Status and scope

Implemented in `native/Setup.swift` on 2027-01-02. It replaces the setup window that opened on every launch. The guided approach is inspired by [Dhvani](https://github.com/gsuryaias/dhvani-app). Dhvani is licensed under the GPL, so the code and wording here are our own.

## Behavior

Show one step at a time: move to Applications, allow the microphone, say a first sentence, allow automatic paste, done. Leave out steps that are already satisfied. Move on when macOS reports the microphone grant or the single paste switch. With per-app access, wait for Continue because the user may still be adding apps. Every step can be skipped, and the last step says what is still off.

Open setup at launch until the user finishes it. After that, start without a window and reopen setup only when the microphone is off or when paste access that was on at the end of setup has gone. Closing the window early does not count as finishing.

While a Gossip window is active, show the transcript there and skip automatic paste.

## Decisions

- Show Gossip in the Dock as well as the menu bar, because the user looked for it there (2027-01-02).
- Name the settings page for the running macOS version: Accessibility before 27, Device Control and Data Access from 27.0, and System & App Protection Override where per-app access exists.
- Treat missing paste access as a reason to reopen setup only if it was granted before, so that someone who chose copy-only use is not asked at every launch.

## Acceptance criteria

- [ ] On a Mac without permissions, each step appears in order and moves on after the grant.
- [ ] After Done, a relaunch opens no window.
- [ ] After an update that loses paste access, launch shows only the paste step and the last step.

## Verification

`tests/setup/main.swift` checks which steps appear and when they move on. The step screens were rendered and reviewed. Granting permissions, relaunching, and the per-app path still need a manual run.
