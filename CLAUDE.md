# PR Approver

PR Approver is an open-source macOS app for approving and keeping track of GitHub pull requests. Anyone with a GitHub account and the `gh` CLI should be able to use it as it is, so write every change for that general user rather than for the maintainer.

## Nothing personal in the app

- Don't put people's names, usernames, email addresses, organisations, employers, repositories or teams into code, UI text, docs examples or tests.
- Find out who the user is at runtime from GitHub, as `GitHubClient` does with `viewer { login }` and `@me` in search queries, rather than writing in an account.
- Don't build features around one organisation's workflow, such as a company's ticket prefixes, internal hosts or repository names. A feature has to make sense for any GitHub user.
- Don't commit secrets, tokens or paths from one particular machine. The app reads the user's token from `gh auth token` at runtime and never stores it.

## Release tooling

The release scripts and Xcode signing settings necessarily name whoever publishes the builds: the Developer ID signing identity, the Apple team ID and the GitHub repository that hosts releases and the appcast. That's publishing setup, not part of the app's behaviour; keep it out of the app's code.

Don't change `PRODUCT_BUNDLE_IDENTIFIER` or `SUFeedURL` in `Config/Info.plist` without a migration plan: installed copies find and accept updates through them.

## Conventions

- The UI is in English and Swedish, following the system language. Every user-visible string goes through `Localizable.xcstrings` with a Swedish translation: SwiftUI text literals are picked up on their own, other strings need `String(localized:)`. Text posted to GitHub, such as review comments, stays in English for the other people reading the PR.
- Building and releasing are described in `README.md`. Every push to `main` publishes a release when the repo's git hooks are turned on; push with `--no-verify` to avoid one.
