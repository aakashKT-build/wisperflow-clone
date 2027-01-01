# Text insertion

[Product requirements](../../PRD.md)

## Status and scope

Automatic insertion into verified editable fields on macOS. Murmur checks permission for the destination app when macOS supports per-app access. Validate field identity, synthetic paste, and restoration timing during the host spike. [Apple pasteboard change count](https://developer.apple.com/documentation/appkit/nspasteboard/changecount)

## Behavior

Remember the frontmost process and focused field at recording start. For rich-text editors, the focused accessibility element may be a child of the editable control. Resolve the enclosing editor when it explicitly supports editing, and use that editor’s identity for revalidation. After transcription, check that the same editable, non-secure field is still focused before preparing the paste. Recheck immediately before dispatch. If the app, window, or field changed, or required permission is missing, skip the paste and offer local preview and explicit copy. Name the reason in the floating indicator and in the menu. Keep one recovery result in memory until the next session or exit. Many web-based editors, such as ChatGPT, Claude, and browser pages, expose no editable field. For these, any app the user has permitted receives a keyboard paste instead. This requires the same frontmost process and window, compatible focus when macOS reports it, and inactive secure input. Murmur cannot confirm that a text box has focus in this case, so Command–V may reach an app with no text box selected. It waits briefly for shortcut modifiers to release, then posts Command–V through the macOS session.

Use the field’s accessibility selection when writable to insert directly at the cursor or replace selected text. If the target explicitly lacks that operation, use clipboard-assisted paste. If the direct operation has an uncertain outcome, offer copy without retrying.

Snapshot the clipboard's readable items and types before replacing them. If a snapshot cannot be safely captured, use explicit copy recovery. For targets whose paste timing has been validated, restore the snapshot only after the destination has had time to read the pasteboard and only while the app still owns the pasteboard change count. Preserve any newer clipboard writes. Report when paste was dispatched and leave confirmation of insertion to the target app. If dispatch fails, restore the clipboard when it is safe and offer recovery. Avoid automatic retries because delivery after dispatch can be ambiguous.

## Acceptance criteria

- [ ] With focus unchanged, one non-empty transcript is pasted at the cursor in TextEdit and the second supported app.
- [ ] Switching to another app or field, using a secure field, or losing permission skips automatic paste and offers preview and copy.
- [ ] Automatic paste preserves supported clipboard items and never overwrites newer clipboard content during restoration.
- [ ] Empty output leaves the field and clipboard untouched. Explicit copy writes only the chosen recovery transcript.

## Verification

The preview implements per-app permission checks, focused-field checks, direct insertion where supported, clipboard restoration on the keyboard-paste path, and explicit preview and copy. The user confirmed one successful hold-to-record and release-to-insert test in a blank TextEdit document on macOS 27.3.1 with version 0.1.4, then named LocalFlow, and per-app permission. The full acceptance run still includes a second app, a field switch within one app, a secure field, clipboard restoration with plain text and a non-text item, and a concurrent clipboard write.
