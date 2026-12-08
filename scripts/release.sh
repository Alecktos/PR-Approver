#!/usr/bin/env bash
# Builds, notarizes and publishes a GitHub release that Sparkle picks up.
# Usage: scripts/release.sh 1.1.0
set -euo pipefail

readonly VERSION="${1:?Usage: scripts/release.sh <version>, e.g. 1.1.0}"
readonly TAG="v$VERSION"
readonly REPO="Alecktos/PR-Approver"
readonly NOTARY_PROFILE="PR-Approver-notary"
readonly SIGNING_IDENTITY="Developer ID Application: Alexander Berlind (LJZ9924UQR)"
readonly APP_NAME="PR Approver"

cd "$(dirname "$0")/.."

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
  [[ $VERSION =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "version must look like 1.2.3"
  [[ -z $(git status --porcelain) ]] || fail "the working tree has uncommitted changes"
  git fetch --quiet origin main
  [[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || fail "HEAD must be pushed and equal origin/main"
  if git ls-remote --exit-code --tags origin "$TAG" >/dev/null; then
    fail "$TAG already exists"
  fi
}

# Sparkle decides what is newer by CFBundleVersion, and the commit count on main
# only ever grows, so it serves as the build number without a commit per release.
build_number() {
  git rev-list --count HEAD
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
    CURRENT_PROJECT_VERSION="$(build_number)"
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
build_and_sign
notarize_app
build_disk_image
package_update
publish
