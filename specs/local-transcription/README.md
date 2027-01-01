# Local transcription

[Product requirements](../../PRD.md)

## Status and scope

TinyASR and Blood are confirmed. English-only recognition after recording stops, the toolchain, and the FFI boundary are proposed. The offline path uses an unpacked speech model supporting `en` and a compatible Silero VAD model. [TinyASR integration guide](https://github.com/dkaraush/tinyasr/blob/main/INTEGRATION.md) · [TinyASR model card](https://huggingface.co/TelegramMessenger/TinyASR)

## Behavior

An explicit setup step provisions pinned assets using the upstream manifest and the built library's supported model version. Startup checks local assets and gives a setup or repair command on failure. Load a model once and reuse it across sessions. Convert captured audio to mono 16 kHz float PCM in the range −1 to 1. Run the recorded-audio API off the event loop, drain recognition output after pushing chunks and again after finishing, and assemble words in order using TinyASR's join flags. Release each native session on success or error and release the model after outstanding work ends at shutdown.

An empty transcript produces a no-speech status. An inference error produces an actionable failure and returns control to the dictation session. Clear audio after processing or cancellation.

## Acceptance criteria

- [ ] A pinned arm64 Blood build transcribes a consented or synthetic English fixture with networking disabled. The result contains expected words in order.
- [ ] Two consecutive runs through the same loaded model produce separate results with no text carried over.
- [ ] Missing or incompatible assets trigger a setup message at launch. Silence yields no insertion or clipboard change.
- [ ] Unit coverage exercises word joining, punctuation, and empty output. Adapter checks exercise finish/drain and disposal after failure.

## Verification

Pending implementation. Run Blood unit tests and native fixture checks. Record compiler, library revision, model versions, and fixture output.
