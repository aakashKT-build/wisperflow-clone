# Local transcription

[Product requirements](../../PRD.md)

## Status and scope

TinyASR and Blood are confirmed. Step 1 verified the direct FFI boundary and offline English recognition on Apple Silicon. The offline path uses an unpacked speech model supporting `en` and a compatible Silero VAD model. [TinyASR integration guide](https://github.com/dkaraush/tinyasr/blob/main/INTEGRATION.md) · [TinyASR model card](https://huggingface.co/TelegramMessenger/TinyASR)

## Behavior

An explicit setup step provisions pinned assets using the upstream manifest and the built library's supported model version. Startup checks local assets and gives a setup or repair command on failure. Load a model once and reuse it across sessions. Convert captured audio to mono 16 kHz float PCM in the range −1 to 1. Run the recorded-audio API off the event loop, drain recognition output after pushing chunks and again after finishing, and assemble words in order using TinyASR's join flags. Release each native session on success or error and release the model after outstanding work ends at shutdown.

An empty transcript produces a no-speech status. An inference error produces an actionable failure and returns control to the dictation session. Clear audio after processing or cancellation.

## Acceptance criteria

- [x] A pinned arm64 Blood build transcribes a synthetic English fixture with networking disabled. The result contains expected words in order.
- [x] Two speech sessions through the same loaded model produce separate results, with silence between the sessions confirming that text does not carry over.
- [ ] Missing or incompatible assets trigger a setup message at launch. Silence yields no insertion or clipboard change.
- [ ] Unit coverage exercises word joining, punctuation, and empty output. Adapter checks exercise finish/drain and disposal after failure.

## Verification

Run from the repository root on Apple Silicon with Blood 0.0.26, a Rust toolchain for `aarch64-apple-darwin`, Apple Command Line Tools, Python 3, and the macOS Samantha voice.

```sh
bash scripts/setup-tinyasr.sh
bash scripts/check-tinyasr.sh
```

Setup fetches the pinned TinyASR source and two model archives, checks archive digests, and builds the static library in the ignored `.localflow/` directory. The fixture check uses local speech synthesis, builds the Blood program, and runs recognition under a macOS sandbox profile that denies network access. Set `BLOOD_BIN` if the Blood executable lives outside your `PATH` and `~/.blood/bin/`.

| Component | Verified combination |
| --- | --- |
| Host | Mac14,2, arm64, macOS 27.3.1 (26C91), Apple Clang 16.0.0 |
| Blood | 0.0.26, build `26b18274` |
| Rust | 1.97.1, target `aarch64-apple-darwin` |
| TinyASR | Git revision `82df8aaa266baacd80f54f80459028dd24e55b31`, model/API version 10 |
| Models | Hugging Face revision `688bb321efd4609a4ff1378647faba0a6ce4e48e`, English pack `en-ru-uk.tzf` and `silero_vad.onnx` |

The arm64 executable produced “The quick brown fox jumps over the lazy dog...” in two sessions against the same loaded model, with an empty transcript for the silence session between them. The missing-model case produced a diagnostic and exited with status 1. `blood check` and `blood lint` passed. Product startup, microphone capture, and paste behavior still require their own verification.

## Production backend handoff

The [production adapter](../../src/transcription.blood) implements model loading and cleanup. The [loader check](../../tests/transcription-loader/main.blood) verifies loading, closing, separate diagnostics for missing speech and VAD files, and successful reloading after both errors. Blood rejected a second close of the same handle in a separate compiler check. The production recorded-audio adapter runs inside the desktop bundle. Run `bash scripts/check-macos-app.sh /path/to/LocalFlow.app` to verify that bundle against speech, silence, and a repeat session offline. Use the [fixture's C signatures](../../tests/tinyasr/smoke.blood) as the reference.

- In `load_model`, validate the model/API version against the installed assets and call `tinyasr_load_file` once per app process. Surface the native error when loading fails.
- In `transcribe_recording`, take normalized mono 16 kHz float PCM, create a fresh English file session, push chunks, drain available results after each push and after finishing, and release the session on every exit path. This keeps each recording independent and includes the final words.
- In `close_model`, release the model after in-flight sessions finish. Keep the blocking transcription call off the app event loop.
