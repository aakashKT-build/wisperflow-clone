# Deployment

[Product requirements](../../PRD.md)

## Status and scope

Decided on 2027-01-03. Every push to `main` publishes an installer that people can download from one permanent link.

## Behavior

- The link is `https://github.com/aakashKT-build/wisperflow-clone/releases/latest/download/Gossip.dmg`. Every release must name its file `Gossip.dmg` and be marked as the latest.
- [The release workflow](../../.github/workflows/release.yml) runs the unit tests, builds the app, signs it, and runs the offline speech check before it publishes. A failed step publishes nothing, so the link keeps the previous installer.
- Each release has its own tag and build number, such as `v0.3.2-build.17`. Older installers stay available.
- Pull requests run the same tests and build with an ad hoc signature. They do not use the signing certificate and do not publish.

## Decisions

- **GitHub Releases instead of a file in Git.** An installer is about 36 MB, and committing each one would grow every clone of the repository.
- **One release per build instead of replacing a file.** The previous installer stays available, and the permanent link does not break during an upload.
- **The `Gossip Signing` certificate.** It is self-signed and expires in December 2036. GitHub stores it in the `GOSSIP_SIGNING_P12` and `GOSSIP_SIGNING_PASSWORD` secrets. It replaced an earlier certificate on 2027-01-03, so people who installed 0.3.2 or earlier grant permissions once more. The workflow stops when the app is not signed with it.
- **The `macos-26` build machine.** GitHub could not assign an `xcode-27` machine on 2027-01-03, a [known problem](https://github.com/actions/runner-images/issues/15616). Gossip finds the macOS 27.3 permission option while it runs, so it does not need the newer SDK.
- **Not notarized.** Notarization needs a paid Apple Developer account, so macOS blocks the first launch until the user allows it.

## Limits

The checks cannot cover a real microphone, earphones, or pasting into other apps. Test those on a Mac before merging. Renaming the repository or moving it to another account can break the link.
