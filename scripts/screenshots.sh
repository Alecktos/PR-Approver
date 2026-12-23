#!/bin/bash
# Takes the screenshots and the walkthrough GIF in docs/images, of a debug build
# showing made-up PRs in demo mode (see PR Approver/App/Demo.swift).
#
# Needs Screen Recording permission for the terminal, and ffmpeg for the GIF.
# The app has to stay in front while it's captured, so leave the keyboard and
# mouse alone until the script is done, about two minutes.
set -euo pipefail
cd "$(dirname "$0")/.."

OUTPUT=docs/images
BUILD=build/screenshots
APP="$PWD/$BUILD/Build/Products/Debug/PR Approver.app"
SECONDS_PER_PAGE=2.5
WALKTHROUGH_PAGES=10

mkdir -p "$OUTPUT"
echo "Building…"
xcodebuild -project "PR Approver.xcodeproj" -scheme "PR Approver" -configuration Debug \
    -derivedDataPath "$BUILD" build -quiet

pid=""
trap '[ -n "$pid" ] && kill "$pid" 2>/dev/null || true' EXIT

# Launches the demo showing the screen in the appearance, with any further arguments.
launch() {
    local screen=$1 appearance=$2
    shift 2
    open -n "$APP" --args -DemoMode YES -DemoScreen "$screen" -DemoAppearance "$appearance" \
        -ApplePersistenceIgnoreState YES -AppleLanguages "(en)" -demoContentLanguage english \
        -showsReview YES -approvalFilter notApproved -SUEnableAutomaticChecks NO "$@"
    sleep 1
    pid=$(pgrep -nf "$APP/Contents/MacOS/PR Approver")
    sleep 4
}

quit() {
    kill "$pid"
    pid=""
    sleep 1
}

# The demo's window for the screen, the main window or the one it opened, as
# `<window id> <x>,<y>,<width>,<height> <title>`.
window() {
    local windows
    windows=$(swift scripts/window-ids.swift "$pid")
    case $1 in
    walkthrough | changes) grep -v " Version " <<<"$windows" | head -1 ;;
    *) grep " Version " <<<"$windows" | head -1 ;;
    esac
}

# Waits for the demo to be the frontmost app, since other windows look inactive.
wait_until_in_front() {
    for _ in {1..20}; do
        if lsappinfo info "$(lsappinfo front)" | grep -Eq "pid = $pid( |\$)"; then return; fi
        sleep 0.5
    done
    echo "PR Approver isn't in front, so its window will look inactive. Leave the keyboard and mouse alone while the script runs." >&2
}

for appearance in light dark; do
    for screen in dependabot review walkthrough changes; do
        echo "Taking $screen-$appearance.png…"
        launch "$screen" "$appearance"
        wait_until_in_front
        screencapture -x -l "$(window "$screen" | cut -d' ' -f1)" "$OUTPUT/$screen-$appearance.png"
        quit
    done
done

echo "Recording the walkthrough…"
recording=$(mktemp -d)/walkthrough.mov
launch walkthrough light -DemoTourInterval "$SECONDS_PER_PAGE"
wait_until_in_front
# One full round of the tour, so the GIF loops without a jump. The window's
# area of the screen is recorded rather than the window, since a window's own
# video leaves out its close, minimise and zoom buttons.
duration=$(awk "BEGIN { print int($SECONDS_PER_PAGE * $WALKTHROUGH_PAGES) }")
screencapture -x -v -V "$duration" -R "$(window walkthrough | cut -d' ' -f2)" "$recording"
quit

# Cropped just inside the window's rounded corners, so none of the desktop shows.
ffmpeg -v error -y -i "$recording" -filter_complex \
    "crop=iw-ih*0.02:ih-ih*0.02,fps=12,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=sierra2_4a:diff_mode=rectangle" \
    "$OUTPUT/walkthrough.gif"
rm -r "$(dirname "$recording")"

echo "Done:"
ls -lh "$OUTPUT"
