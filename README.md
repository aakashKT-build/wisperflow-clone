# LocalFlow

LocalFlow is a personal push-to-talk dictation app for Apple Silicon Macs. It uses Blood and Telegram's TinyASR for local speech recognition. The current milestone runs an offline transcription test. The desktop dictation app is in development.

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

## Run locally

From the repository root, run the offline transcription test:

```sh
bash scripts/check-tinyasr.sh
```

The script builds `.localflow/tinyasr-smoke`, generates a local speech fixture, and runs recognition with network access denied. Expect `PASS` results for the production model loader, the speech, silence, and repeat sequence, and the fixture's missing-model error. See the [transcription spec](specs/local-transcription/README.md) for the verified toolchain and model versions.

## Deploy a release

A desktop release and installer are pending. To reproduce the current milestone on another Apple Silicon Mac, clone this repository and follow the development setup and local run steps above.

Before the first desktop release, decide whether to ship a terminal executable or an app bundle, document the final build and install commands, and test the install on a clean Mac. Release verification will cover model provisioning, microphone and text-insertion permissions, and offline press-and-hold dictation. See the [PRD](PRD.md#implementation-plan) for the release criteria.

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
