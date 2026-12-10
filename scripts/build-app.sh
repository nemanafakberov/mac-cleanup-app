#!/usr/bin/env bash
# Builds MacCleanup.app into dist/ from the Xcode project: the same build as in Xcode,
# with the icon and Resources/Info.plist. The Swift package is used only for `swift test`.
#
# Signing:
#   - with a "Developer ID Application" certificate the app and the disk image are signed
#     for distribution; if NOTARY_PROFILE is set (a `xcrun notarytool store-credentials`
#     profile), the disk image is notarized as well;
#   - otherwise the Apple Development signature from Xcode stays (your own Macs only).
#
# Result: dist/MacCleanup.app and dist/MacCleanup-<version>.dmg for GitHub Releases.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MacCleanup"
DIST_DIR="$ROOT_DIR/dist"
# Spotlight skips folders ending in .noindex, so this copy doesn't show up among installed apps
BUNDLE_DIR="$DIST_DIR/app.noindex/${APP_NAME}.app"
LSREGISTER=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
DERIVED_DIR="$(mktemp -d -t MacCleanupBuild)"
# Xcode registers every build with Launch Services; a deleted build would stay in the app list
trap '"$LSREGISTER" -u "$DERIVED_DIR/Build/Products/Release/$APP_NAME.app" 2> /dev/null || true; rm -rf "$DERIVED_DIR"' EXIT

cd "$ROOT_DIR"

# make-dmg.sh mounts its image as /Volumes/MacCleanup, so that name has to be free
if [[ -e "/Volumes/$APP_NAME" ]]; then
    echo "Error: a disk named $APP_NAME is mounted. Eject it and run the script again." >&2
    exit 1
fi

echo "→ Building $APP_NAME (Release)…"
# Another development team: DEVELOPMENT_TEAM=<your Team ID> ./scripts/build-app.sh
TEAM_ARGS=()
if [[ -n "${DEVELOPMENT_TEAM:-}" ]]; then
    TEAM_ARGS=("DEVELOPMENT_TEAM=$DEVELOPMENT_TEAM")
fi

if ! xcodebuild -project "$APP_NAME.xcodeproj" \
    -scheme "$APP_NAME" \
    -configuration Release \
    -derivedDataPath "$DERIVED_DIR" \
    ${TEAM_ARGS[@]+"${TEAM_ARGS[@]}"} \
    build > "$DERIVED_DIR/build.log" 2>&1; then
    grep -E "error:" "$DERIVED_DIR/build.log" || tail -n 30 "$DERIVED_DIR/build.log"
    echo "Error: build failed" >&2
    exit 1
fi

mkdir -p "$(dirname "$BUNDLE_DIR")"
rm -rf "$BUNDLE_DIR" "$DIST_DIR/$APP_NAME.app"
ditto "$DERIVED_DIR/Build/Products/Release/$APP_NAME.app" "$BUNDLE_DIR"

DEVELOPER_ID="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
if [[ -n "$DEVELOPER_ID" ]]; then
    echo "→ Signing for distribution: $DEVELOPER_ID"
    codesign --force --timestamp --options runtime \
        --entitlements "$ROOT_DIR/Resources/MacCleanup.entitlements" \
        --sign "$DEVELOPER_ID" "$BUNDLE_DIR"
else
    echo "→ No Developer ID certificate: using Apple Development signing. On other Macs the app opens only via \"Open Anyway\" (see README)"
fi

codesign --verify --strict "$BUNDLE_DIR"

# Disk image for GitHub Releases: the app next to an Applications link, so it installs by dragging
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUNDLE_DIR/Contents/Info.plist")"
DMG_PATH="$DIST_DIR/$APP_NAME-$VERSION.dmg"
rm -f "$DMG_PATH" "$DIST_DIR/$APP_NAME-$VERSION.zip"
echo "→ Creating the disk image…"
"$ROOT_DIR/scripts/make-dmg.sh" "$BUNDLE_DIR" "$DMG_PATH"

if [[ -n "$DEVELOPER_ID" ]]; then
    codesign --force --timestamp --sign "$DEVELOPER_ID" "$DMG_PATH"
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        echo "→ Notarizing (this may take a few minutes)…"
        xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$DMG_PATH"
    else
        echo "  NOTARY_PROFILE is not set: skipping notarization"
    fi
fi

"$LSREGISTER" -u "$BUNDLE_DIR" 2> /dev/null || true
echo "✓ Done: $BUNDLE_DIR"
echo "  Disk image for the release: $DMG_PATH"
