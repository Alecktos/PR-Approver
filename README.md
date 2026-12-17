# PR Approver

## Requirements

- macOS 27.2 or later
- Xcode 27 or later to build
- [GitHub CLI](https://cli.github.com) (`gh`), installed and logged in:
- For Claude reviews: [Claude Code](https://claude.com/claude-code) (`claude`), installed and logged in. Without it, the app lists and approves PRs but can’t review them.

## Installing

Download `PR-Approver-<version>.dmg` from the [latest release](https://github.com/Alecktos/PR-Approver/releases/latest), open it and drag **PR Approver** to **Applications**. Later versions arrive through *PR Approver → Check for Updates…*.

## Building

Open `PR Approver.xcodeproj` in Xcode and run the `PR Approver` scheme. Or from the terminal:

```sh
xcodebuild -project "PR Approver.xcodeproj" -scheme "PR Approver" -configuration Release build
```

The app's logic, without its UI, lives in the local Swift package `PRApproverCore`: the models, the GitHub and Claude Code clients, diff parsing and syntax highlighting. Its tests use Swift Testing:

```sh
swift test --package-path PRApproverCore
```

The code is formatted with `swift format`, which comes with Xcode, using the settings in `.swift-format`. To format everything and check it:

```sh
swift format format --in-place --recursive "PR Approver" PRApproverCore
swift format lint --strict --recursive "PR Approver" PRApproverCore
```

The app icon is drawn in `Design/AppIcon.svg`. After changing it, run `scripts/render-app-icon.sh` (needs `rsvg-convert`, from `brew install librsvg`) to regenerate the PNGs in the asset catalog.

## Releasing

Releases are published on GitHub, and the app updates itself through [Sparkle](https://sparkle-project.org) using the `appcast.xml` attached to the latest release.

One-time setup on the release machine:

- A *Developer ID Application* certificate for team `LJZ9924UQR` in the keychain.
- Notarization credentials: `xcrun notarytool store-credentials PR-Approver-notary --apple-id <apple-id> --team-id LJZ9924UQR`
- The Sparkle EdDSA private key in the keychain. Its public key is `SUPublicEDKey` in `Config/Info.plist`. Back it up with `generate_keys -x <file>`: without it, installed copies can never be updated again.

Then, with a clean working tree pushed to `main`:

```sh
scripts/release.sh
```

The version is `1.1.<number of commits on main>`, so each release needs at least one new commit. Change `MAJOR_MINOR` in the script to move to a new minor or major version.

The script archives, signs with Developer ID, notarizes the app and a DMG for installing it, generates the appcast with release notes, and creates the GitHub release, for example `v1.1.4`. Sparkle updates from the zip; the DMG is for first-time installs.

### Releasing on every push

To release automatically each time you push to `main`, turn on the repo's git hooks once per clone:

```sh
git config core.hooksPath scripts/git-hooks
```

The `pre-commit` hook stops a commit whose Swift files `swift format lint` finds fault with. The `pre-push` hook starts `scripts/release-after-push.sh` in the background. It waits for the push to land on `origin/main`, then runs `scripts/release.sh` in a separate worktree, so you can keep working meanwhile. A failed push means no release. You get a macOS notification when the release is done or has failed, and the log is in `~/Library/Logs/PR Approver/release.log`. To push without releasing, use `git push --no-verify`.
