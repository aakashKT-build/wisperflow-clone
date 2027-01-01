<p align="center"><img src="design/logo.svg" width="160" alt="Murmur logo: a microphone with sound waves on both sides"></p>

<h1 align="center">Murmur</h1>

Murmur is a personal push-to-talk dictation app for Apple Silicon Macs. It uses Blood and Telegram's TinyASR for local speech recognition. The desktop preview bundles its English model and runs offline.

## Set up a development environment

1. Use an Apple Silicon Mac. Run `uname -m` and confirm it prints `arm64`.
2. Install the Xcode Command Line Tools with `xcode-select --install` if needed. Install Python 3 and Rust 1.97.1, the verified version. With rustup, run `rustup toolchain install 1.97.1 --target aarch64-apple-darwin`.
3. Install [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26). The project pins this release in `package.blood`. If you used the standard installer, add it to the current shell with `export PATH="$HOME/.blood/bin:$PATH"`. The test also accepts an explicit `BLOOD_BIN` path.
4. Make sure the macOS Samantha voice is available. Run `say -v '?' | grep -i samantha` to check. The fixture uses this voice to generate synthetic speech.
5. From the root of your checkout, run the one-time dependency setup.

```sh
RUSTUP_TOOLCHAIN=1.97.1 bash scripts/setup-tinyasr.sh
```

Setup needs internet access to fetch the pinned TinyASR source and model archives. It verifies the archive digests and builds the arm64 static library. Downloads and build output stay in the Git-ignored `.localflow/` directory. The app was first called LocalFlow, and that directory and the internal Blood packages keep the old name.

## Install and run the desktop preview

You need an Apple Silicon Mac with macOS 15 or later. There is no public download yet, so [build the disk image](#build-and-deploy-a-preview) first.

### 1. Move Murmur to Applications

Open `Murmur-0.2.3-arm64.dmg` and drag **Murmur** into **Applications**. Then open it from there. If macOS blocks the first launch, follow [Apple’s instructions for apps from unknown developers](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac).

<img src="docs/images/install.png" width="520" alt="Drag the Murmur icon onto the Applications folder">

### 2. Follow the setup window

Setup shows one step at a time and moves on when macOS reports a permission. The settings page named in the last step depends on your macOS version.

| Allow the microphone | Say your first words | Turn on automatic paste |
| --- | --- | --- |
| <img src="docs/images/setup-microphone.png" width="270" alt="Setup step with an Allow Microphone button"> | <img src="docs/images/setup-first-words.png" width="270" alt="Setup step showing the Fn shortcut and a practice sentence"> | <img src="docs/images/setup-paste.png" width="270" alt="Setup step with instructions for the paste permission and an Open System Settings button"> |

### 3. Dictate

Click where you want to write, hold **Fn**, speak, then let go. This indicator shows while Murmur listens, and your words appear at the cursor.

<img src="docs/images/recording.png" width="228" alt="Recording indicator with a microphone and a moving wave">

After setup, Murmur starts without a window and stays in the Dock and the menu bar. Setup returns only when a permission is missing. For lists, quotes and troubleshooting, choose **Setup Guide** from the menu-bar microphone or read the [setup walkthrough](docs/setup.html).

macOS can treat an update as a new app if it was signed ad hoc or with a different certificate. If paste stops after an update, remove Murmur from the permission list with − and add it again.

## How it works

<img src="design/system.svg" width="820" alt="System design: the Swift app records speech, the Blood core runs TinyASR, and the app formats the text and pastes it into the destination app">

Swift runs the Mac app: the shortcut, microphone, indicator, formatting and paste. Blood loads the speech model and turns the recording into text through TinyASR. Recognition runs offline on your Mac. Edit the [diagram source](design/system.excalidraw) in Excalidraw, and update `design/system.svg` with it.

## Build and deploy a preview

After development setup, run:

```sh
bash scripts/build-macos.sh
```

The script builds the Blood recognition library and Swift desktop app, includes the pinned model files, signs the app, and writes `dist/Murmur-0.2.3-arm64.dmg`. It signs with a certificate named **Murmur Signing** when your login keychain has one, and falls back to an ad hoc signature. To create it, open Keychain Access and choose **Certificate Assistant → Create a Certificate…**, then **Self-Signed Root** and **Code Signing**. Only the person who builds Murmur needs it. Keep the private key out of Git. The default certificate lasts one year, and a new one means granting permissions again.

To verify the release, open the disk image and run the packaged-app check against the mounted app:

```sh
bash scripts/check-macos-app.sh "/Volumes/Murmur/Murmur.app"
```

The packaged-app check verifies the app's signature and runs speech, silence, and repeat recognition with networking denied. For a desktop test, follow the install steps and check the recording waveform, release-to-transcribe behavior, and preview and paste in TextEdit.

## Run the developer fixture

```sh
bash scripts/check-tinyasr.sh
```

This builds the transcription and model-loader fixtures and runs them with networking denied. See the [transcription spec](specs/local-transcription/README.md) for the verified toolchain and model versions.

## Contribute

1. Create a branch for a focused change, for example `git switch -c feature/short-description`.
2. Use [the PRD](PRD.md), [feature template](specs/feature-template.md), and [system diagram](design/system.excalidraw) when adding a feature. Update the relevant spec with behavior and acceptance criteria. After changing `design/logo.svg`, run `bash scripts/make-icon.sh` to rebuild the app icon. Update this README when setup, runtime, deployment, or contribution steps change.
3. Run the checks below from the repository root after setup.

   ```sh
   blood --db "$PWD/.localflow/blood-db" check
   blood --db "$PWD/.localflow/blood-db" lint
   bash scripts/check-tinyasr.sh
   xcrun swiftc native/FnKey.swift tests/fn-key/main.swift -o .localflow/fn-key-check && .localflow/fn-key-check
   xcrun swiftc native/Setup.swift tests/setup/main.swift -o .localflow/setup-check && .localflow/setup-check
   xcrun swiftc native/TextFormat.swift tests/text-format/main.swift -o .localflow/text-format-check && .localflow/text-format-check
   ```

4. Review the diff, commit the focused change using your configured Git author, and describe the change and verification in the pull request. Keep generated artifacts and model files out of Git. Use individual attribution in commits and pull requests, with no co-author credits or trailers.
