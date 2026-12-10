#!/usr/bin/env bash
# Builds MacCleanup.app into dist/ from the Xcode project: the same build as in Xcode,
# with the icon and Resources/Info.plist. The Swift package is used only for `swift test`.
#
# Signing:
#   - with a "Developer ID Application" certificate the app is signed for distribution;
#     if NOTARY_PROFILE is set (a `xcrun notarytool store-credentials` profile),
#     the app is notarized as well;
#   - otherwise the Apple Development signature from Xcode stays (your own Macs only).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MacCleanup"
DIST_DIR="$ROOT_DIR/dist"
BUNDLE_DIR="$DIST_DIR/${APP_NAME}.app"
DERIVED_DIR="$(mktemp -d -t MacCleanupBuild)"
trap 'rm -rf "$DERIVED_DIR"' EXIT

cd "$ROOT_DIR"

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

mkdir -p "$DIST_DIR"
rm -rf "$BUNDLE_DIR"
ditto "$DERIVED_DIR/Build/Products/Release/$APP_NAME.app" "$BUNDLE_DIR"

DEVELOPER_ID="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
if [[ -n "$DEVELOPER_ID" ]]; then
    echo "→ Signing for distribution: $DEVELOPER_ID"
    codesign --force --timestamp --options runtime \
        --entitlements "$ROOT_DIR/Resources/MacCleanup.entitlements" \
        --sign "$DEVELOPER_ID" "$BUNDLE_DIR"

    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        echo "→ Notarizing (this may take a few minutes)…"
        NOTARY_ZIP="$DERIVED_DIR/$APP_NAME.zip"
        ditto -c -k --keepParent "$BUNDLE_DIR" "$NOTARY_ZIP"
        xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$BUNDLE_DIR"
    else
        echo "  NOTARY_PROFILE is not set: skipping notarization"
    fi
else
    echo "→ No Developer ID certificate: using Apple Development signing. On other Macs the app opens only via \"Open Anyway\" (see README)"
fi

codesign --verify --strict "$BUNDLE_DIR"

# Archive for GitHub Releases: ditto keeps the signature and attributes, plain zip may lose them
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUNDLE_DIR/Contents/Info.plist")"
ZIP_PATH="$DIST_DIR/$APP_NAME-$VERSION.zip"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$BUNDLE_DIR" "$ZIP_PATH"

echo "✓ Done: $BUNDLE_DIR"
echo "  Release archive: $ZIP_PATH"
