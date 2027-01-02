<p align="center"><img src="design/logo.svg" width="160" alt="Gossip logo: a microphone with sound waves on both sides"></p>

<h1 align="center">Gossip</h1>

Gossip is a personal push-to-talk dictation app for Apple Silicon Macs. It uses Blood and Telegram's TinyASR for local speech recognition. The desktop preview bundles its English model and runs offline. See [how it works](SYSTEM_DESIGN.md).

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

You need an Apple Silicon Mac with macOS 15 or later. **[Download the latest Gossip.dmg](https://github.com/aakashKT-build/wisperflow-clone/releases/latest/download/Gossip.dmg)**, or [build it yourself](#build-and-deploy-a-preview). This link always points to the newest version. See [what changed](https://github.com/aakashKT-build/wisperflow-clone/releases/latest).

### 1. Move Gossip to Applications

Open `Gossip.dmg` and drag **Gossip** into **Applications**. Then open it from there.

macOS blocks the first launch because Gossip is not notarized by Apple. Close the warning, open **System Settings → Privacy & Security**, scroll down to **Security**, and click **Open Anyway** next to the message about Gossip. See [Apple’s instructions for apps from unknown developers](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unidentified-developer-mh40616/mac).

<img src="docs/images/install.png" width="520" alt="Drag the Gossip icon onto the Applications folder">

### 2. Follow the setup window

Setup shows one step at a time and moves on when macOS reports a permission. The settings page named in the last step depends on your macOS version.

| Allow the microphone | Say your first words | Turn on automatic paste |
| --- | --- | --- |
| <img src="docs/images/setup-microphone.png" width="270" alt="Setup step with an Allow Microphone button"> | <img src="docs/images/setup-first-words.png" width="270" alt="Setup step showing the Fn shortcut and a practice sentence"> | <img src="docs/images/setup-paste.png" width="270" alt="Setup step with instructions for the paste permission and an Open System Settings button"> |

### 3. Let Gossip paste into your apps

Gossip needs a macOS permission to type into other apps. Open **System Settings → Privacy & Security**. The page to look for depends on your macOS version, which you can check in **Apple menu → About This Mac**.

| macOS version | Page |
| --- | --- |
| 15 and 26 | **Accessibility** |
| 27.0 to 27.2 | **Device Control and Data Access** |
| 27.3 and later | **System & App Protection Override** |

**Accessibility or Device Control and Data Access:** turn on **Gossip**. If it is not listed, click **+** and choose it from Applications. This covers every app.

**System & App Protection Override:** choose the apps Gossip may paste into.

1. Click **+** and choose **Gossip** from Applications.
2. When macOS asks, click **Choose Apps**. You do not need **Bypass System Protections**, which would give Gossip full control of your Mac.
3. Add each app you write in, such as Slack, Notes, or your browser. For a website such as ChatGPT, add the browser you open it in.
4. Set the menu next to each app to **At Any Time**. With **Ask First**, macOS asks before Gossip controls that app.
5. Return to the setup window and click **Continue**.

To add an app later, open the same page, click the **ⓘ** next to Gossip, add the app, and click **Done**. If Gossip works in one app but not in another, the second app is usually missing from this list. See [Apple’s guide to these permissions](https://support.apple.com/en-us/149699).

### 4. Dictate

Click where you want to write, hold **Fn**, speak, then let go. This indicator shows while Gossip listens, and your words appear at the cursor.

<img src="docs/images/recording.png" width="228" alt="Recording indicator with a microphone and a moving wave">

After setup, Gossip starts without a window and stays in the Dock and the menu bar. Setup returns only when a permission is missing. For lists, quotes and troubleshooting, choose **Setup Guide** from the menu-bar microphone or read the [setup walkthrough](docs/setup.html).

macOS can treat an update as a new app if it was signed ad hoc or with a different certificate. If paste stops after an update, remove Gossip from the permission list with − and add it again.

## Build and deploy a preview

After development setup, run:

```sh
bash scripts/build-macos.sh
```

The script builds the Blood recognition library and Swift desktop app, includes the pinned model files, signs the app, and writes `dist/Gossip-0.3.2-arm64.dmg`. It signs with a certificate named **Gossip Signing** when your login keychain has one, and falls back to an ad hoc signature. To create it, open Keychain Access and choose **Certificate Assistant → Create a Certificate…**, then **Self-Signed Root** and **Code Signing**. Only the person who builds Gossip needs it. Keep the private key out of Git. The default certificate lasts one year, and a new one means granting permissions again.

To verify the release, open the disk image and run the packaged-app check against the mounted app:

```sh
bash scripts/check-macos-app.sh "/Volumes/Gossip/Gossip.app"
```

The packaged-app check verifies the app's signature and runs speech, silence, and repeat recognition with networking denied. For a desktop test, follow the install steps and check the recording waveform, release-to-transcribe behavior, and preview and paste in TextEdit.

### Automatic releases

Every push to `main` runs [the release workflow](.github/workflows/release.yml). It tests, builds and signs Gossip, then publishes `Gossip.dmg` at the permanent download link. If a step fails, the link keeps the previous installer. Pull requests run the same tests and build without using the signing certificate or publishing. Raise the version in `native/Info.plist` when a change deserves a new version number. See the [deployment spec](specs/deployment/README.md).

## Run the developer fixture

```sh
bash scripts/check-tinyasr.sh
```

This builds the transcription and model-loader fixtures and runs them with networking denied. See the [transcription spec](specs/local-transcription/README.md) for the verified toolchain and model versions.

## Contribute

1. Create a branch for a focused change, for example `git switch -c feature/short-description`.
2. Use [the PRD](PRD.md), [feature template](specs/feature-template.md), and [system design](SYSTEM_DESIGN.md) when adding a feature. Update the relevant spec with behavior and acceptance criteria. After changing `design/logo.svg`, run `bash scripts/make-icon.sh` to rebuild the app icon. Update this README when setup, runtime, deployment, or contribution steps change.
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
