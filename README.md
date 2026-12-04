# PR Approver

## Requirements

- macOS 27.2 or later
- Xcode 27 or later to build
- [GitHub CLI](https://cli.github.com) (`gh`), installed and logged in:

## Building

Open `PR Approver.xcodeproj` in Xcode and run the `PR Approver` scheme. Or from the terminal:

```sh
xcodebuild -project "PR Approver.xcodeproj" -scheme "PR Approver" -configuration Release build
```

The app is signed to run locally, so no Apple developer team is needed.
