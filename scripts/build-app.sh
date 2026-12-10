#!/usr/bin/env bash
# Собирает MacCleanup.app в dist/ через Xcode-проект: та же сборка, что в Xcode,
# с иконкой и Resources/Info.plist. Swift Package используется только для `swift test`.
#
# Подпись:
#   - есть сертификат «Developer ID Application» → подпись для раздачи другим людям;
#     если задан NOTARY_PROFILE (профиль `xcrun notarytool store-credentials`),
#     приложение ещё и нотаризуется;
#   - иначе остаётся подпись Apple Development из Xcode (только для своих Mac).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="MacCleanup"
DIST_DIR="$ROOT_DIR/dist"
BUNDLE_DIR="$DIST_DIR/${APP_NAME}.app"
DERIVED_DIR="$(mktemp -d -t MacCleanupBuild)"
trap 'rm -rf "$DERIVED_DIR"' EXIT

cd "$ROOT_DIR"

echo "→ Сборка Release-версии $APP_NAME…"
# Чужая команда разработчика: DEVELOPMENT_TEAM=<ваш Team ID> ./scripts/build-app.sh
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
    echo "Ошибка: сборка не удалась" >&2
    exit 1
fi

mkdir -p "$DIST_DIR"
rm -rf "$BUNDLE_DIR"
ditto "$DERIVED_DIR/Build/Products/Release/$APP_NAME.app" "$BUNDLE_DIR"

DEVELOPER_ID="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ { print $2; exit }')"
if [[ -n "$DEVELOPER_ID" ]]; then
    echo "→ Подпись для раздачи: $DEVELOPER_ID"
    codesign --force --timestamp --options runtime \
        --entitlements "$ROOT_DIR/Resources/MacCleanup.entitlements" \
        --sign "$DEVELOPER_ID" "$BUNDLE_DIR"

    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
        echo "→ Нотаризация (может занять несколько минут)…"
        NOTARY_ZIP="$DERIVED_DIR/$APP_NAME.zip"
        ditto -c -k --keepParent "$BUNDLE_DIR" "$NOTARY_ZIP"
        xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
        xcrun stapler staple "$BUNDLE_DIR"
    else
        echo "  NOTARY_PROFILE не задан: нотаризация пропущена"
    fi
else
    echo "→ Сертификата Developer ID нет: подпись Apple Development. На чужом Mac приложение откроется только через «Всё равно открыть» (см. README)"
fi

codesign --verify --strict "$BUNDLE_DIR"

# Архив для GitHub Releases: ditto сохраняет подпись и атрибуты, обычный zip может их потерять
VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$BUNDLE_DIR/Contents/Info.plist")"
ZIP_PATH="$DIST_DIR/$APP_NAME-$VERSION.zip"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$BUNDLE_DIR" "$ZIP_PATH"

echo "✓ Готово: $BUNDLE_DIR"
echo "  Архив для релиза: $ZIP_PATH"
