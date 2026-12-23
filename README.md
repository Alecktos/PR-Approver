# PR Approver

A macOS app for approving and keeping track of GitHub pull requests, with reviews and code walkthroughs by Claude.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/review-dark.png">
  <img alt="The PRs you're involved in, with Claude's review of the selected one" src="docs/images/review-light.png">
</picture>

**Approve Dependabot PRs in bulk.** The Dependabot list gathers the update PRs waiting for your review across your repositories. Approve them one at a time or all at once; PRs with failing CI, or waiting for changes you’ve requested, are left out.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/dependabot-dark.png">
  <img alt="Dependabot PRs grouped by repository, each with its CI status and an Approve button" src="docs/images/dependabot-light.png">
</picture>

**Follow a PR as a story.** A code walkthrough tells you how a PR works by following the flows through its code, step by step in the order the code runs.

![A code walkthrough moving through the flows of a PR](docs/images/walkthrough.gif)

**Ask Claude about the changes.** Explore a PR's changed files, pick lines in a diff, and ask Claude about them, a file, the whole PR or the codebase.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/changes-dark.png">
  <img alt="A PR's changed files and diff, with a conversation with Claude about the picked lines" src="docs/images/changes-light.png">
</picture>

**Fix what the review found.** Press *Fix with Claude* on a finding, look at the diff and the commit message, and push the fix to the PR’s branch. Nothing is committed or pushed until you press *Commit and Push*.

**Watch Claude work.** Reviews, walkthroughs, answers and fixes appear as Claude writes them, along with each file it reads and each command it runs. That output stays with each of them, under *Claude’s Output*.

**Find anything with ⌘F.** Search the PR list, every changed file of a PR, or a whole walkthrough. Matches are marked in yellow, and ⌘G or Return takes you to the next one.

## Requirements

- macOS 27.2 or later
- Xcode 27 or later to build
- [GitHub CLI](https://cli.github.com) (`gh`), installed and logged in:
- For Claude reviews: [Claude Code](https://claude.com/claude-code) (`claude`), installed and logged in. Without it, the app lists and approves PRs but can’t review them.

## Installing

Download `PR-Approver-<version>.dmg` from the [latest release](https://github.com/Alecktos/PR-Approver/releases/latest), open it and drag **PR Approver** to **Applications**. Later versions arrive through *PR Approver → Check for Updates…*.

## Using Your Local Clones

Claude normally reads a PR's code on GitHub through `gh`. If you keep clones on your Mac, add the folders they're in under *PR Approver → Settings… → Repository Folders*. A clone can be up to three folders down, so `~/code` covers `~/code/github.com/owner/name`.

For each review, walkthrough and chat answer, the app looks there first for a clone with the PR's repository as a remote. It asks the remote for the PR's newest commit, fetches it, and checks it out in a temporary worktree in the app's cache folder, which is [removed](#removing-worktrees) when it's no longer needed. Your branches, your working files and git hooks aren't touched. The PR's description and other repositories are still read through `gh`, and so is all the code when there's no clone, or git can't fetch from its remote or gets no answer within 30 seconds.

## Opening a PR in IntelliJ

With IntelliJ IDEA installed, *Open in IntelliJ* on a PR opens its code as a project. This needs a clone of the PR's repository in one of your repository folders. The app checks out the PR's newest commit from it in a worktree of its own, `~/.pr-approver/worktrees/<owner>/<name>-<number>`, so your clone's branches and working files stay as they are. The commit is checked out without a branch, and without git filters, so files in Git LFS are pointers until you run `git lfs pull`.

Opening the PR again moves the worktree to the PR's newest commit, unless you've changed, committed or switched branch in it. Then it opens as you left it.

## Removing Worktrees

When the app starts, and every 10 minutes while it runs, it removes the worktrees it no longer needs:

- Temporary worktrees, once Claude is done with them or the app that made them has quit.
- Worktrees opened in IntelliJ, once their PR is closed. They're moved to the Trash. While IntelliJ is running, only those you haven't opened from the app for 7 days are, since IntelliJ may still have the others open. One stays if it has changes, or if its last commit isn't the PR's.

The app marks each worktree it makes with a file, `pr-approver.json`, that says what it's for, and only removes worktrees with that mark. For IntelliJ's worktrees it's among git's own files, in `.git/worktrees/<name>` of your clone, so it doesn't show up as a change. *PR Approver → Settings… → Worktrees* shows how many worktrees there are now, when they were last cleaned and how many were removed.

## Fixing Findings

*Fix with Claude* works in a temporary worktree of your own clone when there is one, or else in a temporary clone from GitHub. Claude can edit files there but can’t build, run tests, commit or push. *Commit and Push* commits exactly the diff you were shown, with your git name and email, and pushes it to the PR’s branch. It never force-pushes: if the branch has new commits, you’re asked to make the fix again. Git hooks don’t run, and you need permission to push to the branch.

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

The screenshots and the walkthrough GIF in `docs/images` show made-up PRs from the app's demo mode, which only debug builds have. To take them again after changing the UI, run `scripts/screenshots.sh` (needs `ffmpeg` and Screen Recording permission for your terminal) and leave the keyboard and mouse alone for the two minutes it takes, so the app stays in front. To look at the demo yourself, launch a debug build with the arguments `-DemoMode YES -DemoScreen review`, or `dependabot`, `walkthrough`, `changes` or `fix`.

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

The script first checks the code with `swift format lint` and runs the tests, and stops without releasing if either fails. Then it archives, signs with Developer ID, notarizes the app and a DMG for installing it, generates the appcast with release notes, and creates the GitHub release, for example `v1.1.4`. Sparkle updates from the zip; the DMG is for first-time installs.

### Releasing on every push

To release automatically each time you push to `main`, turn on the repo's git hooks once per clone:

```sh
git config core.hooksPath scripts/git-hooks
```

The `pre-commit` hook stops a commit whose Swift files `swift format lint` finds fault with. The `pre-push` hook starts `scripts/release-after-push.sh` in the background. It waits for the push to land on `origin/main`, then runs `scripts/release.sh` in a separate worktree, so you can keep working meanwhile. A failed push means no release. You get a macOS notification when the release is done or has failed, and the log is in `~/Library/Logs/PR Approver/release.log`. To push without releasing, use `git push --no-verify`.
