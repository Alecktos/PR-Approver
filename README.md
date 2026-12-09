# PR Approver

## Requirements

- macOS 27.2 or later
- Xcode 27 or later to build
- [GitHub CLI](https://cli.github.com) (`gh`), installed and logged in:
- For Claude reviews: [Claude Code](https://claude.com/claude-code) (`claude`), installed and logged in, and the `pr-approver-review` skill installed (see below). Without the skill, the app lists and approves PRs but can’t review them.

## Claude reviews

PR Approver asks Claude to review each new PR under *My PRs → Not Approved by Me*, one PR at a time. Each row shows how its review stands, and the panel on the right shows the review of the selected PR: a summary and the findings, each with a level, a category, a link to the line and a suggested fix. Reviews are saved in `~/Library/Application Support/se.berlind.PRApprover/reviews.json` and stay until the PR is merged or closed. A PR that gets new commits keeps its review, marked as reviewing an earlier commit; choose *Review Again* to update it.

The reviews need the `pr-approver-review` Claude Code skill, which is in [`skills/pr-approver-review`](skills/pr-approver-review/SKILL.md). Install it by copying that folder into your Claude Code skills folder:

```sh
mkdir -p ~/.claude/skills
cp -R skills/pr-approver-review ~/.claude/skills/
```

You can also run it yourself in Claude Code with `/pr-approver-review <pr-url>`. It answers in the chat and writes no files.

Claude reads each PR with `gh pr view` and `gh pr diff`, and when it needs more context, reads the repository at the PR's head commit, or other repositories it can access on GitHub, through the GitHub API (`gh api`, `gh search code`); it never looks at code on your Mac. Because the PR's code and description come from other people, the app lets Claude run only those commands, with GitHub API calls limited to reading, plus any commands that your own Claude Code settings already allow.

## Installing

Download `PR-Approver-<version>.dmg` from the [latest release](https://github.com/Alecktos/PR-Approver/releases/latest), open it and drag **PR Approver** to **Applications**. Later versions arrive through *PR Approver → Check for Updates…*.

## Building

Open `PR Approver.xcodeproj` in Xcode and run the `PR Approver` scheme. Or from the terminal:

```sh
xcodebuild -project "PR Approver.xcodeproj" -scheme "PR Approver" -configuration Release build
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

The `pre-push` hook starts `scripts/release-after-push.sh` in the background. It waits for the push to land on `origin/main`, then runs `scripts/release.sh` in a separate worktree, so you can keep working meanwhile. A failed push means no release. You get a macOS notification when the release is done or has failed, and the log is in `~/Library/Logs/PR Approver/release.log`. To push without releasing, use `git push --no-verify`.
