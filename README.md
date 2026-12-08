# PR Approver

## Requirements

- macOS 27.2 or later
- Xcode 27 or later to build
- [GitHub CLI](https://cli.github.com) (`gh`), installed and logged in:

## Installing

Download `PR-Approver-<version>.dmg` from the [latest release](https://github.com/Alecktos/PR-Approver/releases/latest), open it and drag **PR Approver** to **Applications**. Later versions arrive through *PR Approver → Sök efter uppdateringar…*.

## Building

Open `PR Approver.xcodeproj` in Xcode and run the `PR Approver` scheme. Or from the terminal:

```sh
xcodebuild -project "PR Approver.xcodeproj" -scheme "PR Approver" -configuration Release build
```

## Releasing

Releases are published on GitHub, and the app updates itself through [Sparkle](https://sparkle-project.org) using the `appcast.xml` attached to the latest release.

One-time setup on the release machine:

- A *Developer ID Application* certificate for team `LJZ9924UQR` in the keychain.
- Notarization credentials: `xcrun notarytool store-credentials PR-Approver-notary --apple-id <apple-id> --team-id LJZ9924UQR`
- The Sparkle EdDSA private key in the keychain. Its public key is `SUPublicEDKey` in `Config/Info.plist`. Back it up with `generate_keys -x <file>`: without it, installed copies can never be updated again.

Then, with a clean working tree pushed to `main`:

```sh
scripts/release.sh 1.1.0
```

The script archives, signs with Developer ID, notarizes the app and a DMG for installing it, generates the appcast with release notes, and creates the `v1.1.0` GitHub release. Sparkle updates from the zip; the DMG is for first-time installs.
