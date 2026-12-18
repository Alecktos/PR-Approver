#!/usr/bin/env bash
# Builds, notarizes and publishes a GitHub release that Sparkle picks up.
# Usage: scripts/release.sh
set -euo pipefail

cd "$(dirname "$0")/.."

# Sparkle decides what is newer by CFBundleVersion, and the commit count on main
# only ever grows, so it serves as both the build number and the patch version.
readonly BUILD_NUMBER="$(git rev-list --count HEAD)"
readonly MAJOR_MINOR="1.1"
readonly VERSION="$MAJOR_MINOR.$BUILD_NUMBER"
readonly TAG="v$VERSION"
readonly REPO="Alecktos/PR-Approver"
readonly NOTARY_PROFILE="PR-Approver-notary"
readonly SIGNING_IDENTITY="Developer ID Application: Alexander Berlind (LJZ9924UQR)"
readonly APP_NAME="PR Approver"

readonly BUILD_DIR="build/release"
readonly ARCHIVE="$BUILD_DIR/$APP_NAME.xcarchive"
readonly EXPORTED_APP="$BUILD_DIR/export/$APP_NAME.app"
readonly UPDATES_DIR="$BUILD_DIR/updates"
readonly UPDATE_ZIP="$UPDATES_DIR/PR-Approver-$VERSION.zip"
readonly RELEASE_NOTES="${UPDATE_ZIP%.zip}.md"
# Kept outside UPDATES_DIR so generate_appcast sees one archive per version.
readonly DISK_IMAGE="$BUILD_DIR/PR-Approver-$VERSION.dmg"
readonly PACKAGES_DIR="build/SourcePackages"
readonly SPARKLE_BIN="$PACKAGES_DIR/artifacts/sparkle/Sparkle/bin"

fail() {
  echo "error: $*" >&2
  exit 1
}

ensure_releasable() {
  [[ -z $(git status --porcelain) ]] || fail "the working tree has uncommitted changes"
  git fetch --quiet origin main
  [[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || fail "HEAD must be pushed and equal origin/main"
  if git ls-remote --exit-code --tags origin "$TAG" >/dev/null; then
    fail "$TAG already exists"
  fi
  ensure_notary_credentials
}

# Checked before the build so that a release run without access to the login
# keychain, such as one started from a sandboxed tool, fails in seconds.
ensure_notary_credentials() {
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 ||
    fail "can't use the notarization credentials \"$NOTARY_PROFILE\" from the keychain." \
      "Push or release from a terminal that can read the login keychain, or store them again with" \
      "xcrun notarytool store-credentials $NOTARY_PROFILE"
}

# A release ships only code that follows .swift-format and passes the tests.
ensure_checks_pass() {
  swift format lint --strict --recursive "$APP_NAME" PRApproverCore scripts ||
    fail "swift format found fault with the code; swift format format --in-place --recursive \"$APP_NAME\" PRApproverCore scripts fixes most of it"
  swift test --package-path PRApproverCore || fail "the tests failed"
}

build_and_sign() {
  rm -rf "$BUILD_DIR"
  xcodebuild archive \
    -project "$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -archivePath "$ARCHIVE" \
    -clonedSourcePackagesDirPath "$PACKAGES_DIR" \
    MARKETING_VERSION="$VERSION" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER"
  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportOptionsPlist scripts/ExportOptions.plist \
    -exportPath "$(dirname "$EXPORTED_APP")"
}

notarize() {
  local submission="$1"
  xcrun notarytool submit "$submission" --keychain-profile "$NOTARY_PROFILE" --wait
}

notarize_app() {
  local submission="$BUILD_DIR/notarization.zip"
  ditto -c -k --keepParent "$EXPORTED_APP" "$submission"
  notarize "$submission"
  xcrun stapler staple "$EXPORTED_APP"
}

build_disk_image() {
  local contents="$BUILD_DIR/dmg"
  rm -rf "$contents"
  mkdir -p "$contents"
  ditto "$EXPORTED_APP" "$contents/$APP_NAME.app"
  ln -s /Applications "$contents/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$contents" -format UDZO -ov "$DISK_IMAGE"
  codesign --sign "$SIGNING_IDENTITY" --timestamp "$DISK_IMAGE"
  notarize "$DISK_IMAGE"
  xcrun stapler staple "$DISK_IMAGE"
}

write_release_notes() {
  gh api "repos/$REPO/releases/generate-notes" \
    -f tag_name="$TAG" \
    -f target_commitish="$(git rev-parse HEAD)" \
    --jq .body >"$RELEASE_NOTES"
}

package_update() {
  mkdir -p "$UPDATES_DIR"
  ditto -c -k --keepParent "$EXPORTED_APP" "$UPDATE_ZIP"
  write_release_notes
  "$SPARKLE_BIN/generate_appcast" \
    --download-url-prefix "https://github.com/$REPO/releases/download/$TAG/" \
    --embed-release-notes \
    "$UPDATES_DIR"
}

publish() {
  gh release create "$TAG" "$DISK_IMAGE" "$UPDATE_ZIP" "$UPDATES_DIR/appcast.xml" \
    --repo "$REPO" \
    --target "$(git rev-parse HEAD)" \
    --title "$VERSION" \
    --notes-file "$RELEASE_NOTES"
}

ensure_releasable
ensure_checks_pass
build_and_sign
notarize_app
build_disk_image
package_update
publish
