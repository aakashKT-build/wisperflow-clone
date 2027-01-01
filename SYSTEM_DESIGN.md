# Gossip system design

How speech becomes text in version 0.3.0. Everything runs on your Mac, without network calls.

![The Swift app records speech and sends it to the Blood core, which runs TinyASR and returns text. The Swift app formats the text and pastes it into the destination app, or keeps it for viewing and copying.](design/system.svg)

## What happens when you dictate

1. You hold **Fn**. The Swift app notes the front app and its focused field, starts the microphone, and shows the recording indicator.
2. You let go. Swift passes the recording, as mono 16 kHz samples in memory, to the Blood core.
3. Blood runs TinyASR through its C interface with the bundled English model and voice detection model. It returns the words with punctuation.
4. Swift turns counted items into a numbered list and puts quotation marks around direct speech.
5. Swift checks that you are still in the same place and that macOS allows paste there. It puts the text on the clipboard, sends ⌘V, and then restores what was on the clipboard.
6. If paste is not possible, the indicator says why. The last text stays in memory so that you can view or copy it from the menu bar.

## Parts

| Part | Language | Responsibility | Code |
| --- | --- | --- | --- |
| Mac app | Swift | Shortcut, microphone, windows, indicator, formatting, paste | [`native/`](native) |
| Speech core | Blood | Loads the model, runs recognition, assembles the text | [`src/`](src) |
| TinyASR | Rust | Speech recognition library by Telegram, used through its C interface | Fetched by `scripts/setup-tinyasr.sh` |

Swift handles the Mac side because global shortcuts, permissions and paste rely on Apple’s own frameworks.

## More detail

- [Product requirements](PRD.md)
- Specs: [transcription](specs/local-transcription/README.md), [dictation session](specs/dictation-session/README.md), [text formatting](specs/text-formatting/README.md), [text insertion](specs/text-insertion/README.md), [first-run setup](specs/first-run-setup/README.md)

To change the picture, edit [`design/system.excalidraw`](design/system.excalidraw) in Excalidraw and export it as `design/system.svg`.
