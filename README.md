# LocalFlow

LocalFlow is a personal push-to-talk dictation app for Apple Silicon Macs. It uses Blood and Telegram's TinyASR for local speech recognition. The desktop preview bundles its English model and runs offline.

## Set up a development environment

1. Use an Apple Silicon Mac. Run `uname -m` and confirm it prints `arm64`.
2. Install the Xcode Command Line Tools with `xcode-select --install` if needed. Install Python 3 and a Rust toolchain with Cargo. With rustup, run `rustup target add aarch64-apple-darwin`.
3. Install [Blood 0.0.26](https://github.com/anomalyco/blood/releases/tag/v0.0.26). The project pins this release in `package.blood`. If you used the standard installer, add it to the current shell with `export PATH="$HOME/.blood/bin:$PATH"`. The test also accepts an explicit `BLOOD_BIN` path.
4. Make sure the macOS Samantha voice is available. Run `say -v '?' | grep -i samantha` to check. The fixture uses this voice to generate synthetic speech.
5. From the root of your checkout, run the one-time dependency setup.

```sh
bash scripts/setup-tinyasr.sh
```

Setup needs internet access to fetch the pinned TinyASR source and model archives. It verifies the archive digests and builds the arm64 static library. Downloads and build output stay in the Git-ignored `.localflow/` directory.

## Install and run the desktop preview

1. Open `LocalFlow-0.1.2-arm64.dmg` and drag **LocalFlow** into **Applications**. This build targets Apple Silicon and macOS 15 or later.
2. Open **LocalFlow** from Applications. The setup window shows the active shortcut and microphone controls. Use the menu-bar microphone to reopen setup after closing it. This preview is ad hoc signed. If macOS blocks the first launch, see [Apple's instructions for opening an app from an unknown developer](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac).
3. Put the cursor in a TextEdit document. Hold **Option+Space**. If macOS asks for microphone access, allow it, then hold the shortcut again. The menu shows the active shortcut if Option+Space was already taken.
4. Speak while the **Recording** indicator is visible. Release to transcribe. For automatic insertion, use **Enable Automatic Paste…** from the menu bar and grant the permissions macOS presents. If automatic insertion is unavailable, choose **Preview Last Transcript…** or **Copy Last Transcript**.

If macOS offers **Choose Apps** under **Privacy & Security → System & App Protection Override**, select **TextEdit** and set its access to **At Any Time** to test paste there. On versions with an **Accessibility** list, turn on the installed LocalFlow app. [Apple's permission guide](https://support.apple.com/en-us/149699)

If the shortcut is unresponsive, click **Start Recording**, speak, then click **Stop Recording** and **View Transcript** in the setup window. The menu-bar microphone can reopen the window.

## Build and deploy a preview

After development setup, run:

```sh
bash scripts/build-macos.sh
```

The script builds the Blood recognition library and Swift desktop app, includes the pinned model files, signs the app with an ad hoc signature, and writes `dist/LocalFlow-0.1.2-arm64.dmg`. To verify the release, open the disk image and run the packaged-app check against the mounted app:

```sh
bash scripts/check-macos-app.sh "/Volumes/LocalFlow/LocalFlow.app"
```

The packaged-app check verifies the app's signature and runs speech, silence, and repeat recognition with networking denied. For a desktop test, follow the install steps and check the recording waveform, release-to-transcribe behavior, and preview and paste in TextEdit.

## Run the developer fixture

```sh
bash scripts/check-tinyasr.sh
```

This builds the transcription and model-loader fixtures and runs them with networking denied. See the [transcription spec](specs/local-transcription/README.md) for the verified toolchain and model versions.

## Contribute

1. Create a branch for a focused change, for example `git switch -c feature/short-description`.
2. Use [the PRD](PRD.md), [feature template](specs/feature-template.md), and [system diagram](design/system.excalidraw) when adding a feature. Update the relevant spec with behavior and acceptance criteria. Update this README when setup, runtime, deployment, or contribution steps change.
3. Run the checks below from the repository root after setup.

   ```sh
   blood --db "$PWD/.localflow/blood-db" check
   blood --db "$PWD/.localflow/blood-db" lint
   bash scripts/check-tinyasr.sh
   ```

4. Review the diff, commit the focused change using your configured Git author, and describe the change and verification in the pull request. Keep generated artifacts and model files out of Git. Use individual attribution in commits and pull requests, with no co-author credits or trailers.
