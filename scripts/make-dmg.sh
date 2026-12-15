#!/usr/bin/env bash
# Makes the installer disk image: the app, a link to Applications, a background with an arrow
# and the app icon on the volume. Called by build-app.sh: make-dmg.sh <app> <output.dmg>
#
# The window layout is set through Finder, so the first run asks to let the terminal control
# Finder. If that is not allowed, a plain disk image is made instead.
set -euo pipefail

APP_PATH="$1"
DMG_PATH="$2"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
VOLUME_NAME="MacCleanup"
APP_NAME="$(basename "$APP_PATH")"
MOUNT_DIR="/Volumes/$VOLUME_NAME"
WORK_DIR="$(mktemp -d -t MacCleanupDMG)"
trap 'rm -rf "$WORK_DIR"' EXIT

if [[ -e "$MOUNT_DIR" ]]; then
    echo "Error: a disk named $VOLUME_NAME is already mounted. Eject it and run the script again." >&2
    exit 1
fi

STAGING_DIR="$WORK_DIR/staging"
mkdir -p "$STAGING_DIR/.background"
ditto "$APP_PATH" "$STAGING_DIR/$APP_NAME"
ln -s /Applications "$STAGING_DIR/Applications"
cp "$ROOT_DIR/Resources/dmg/background.tiff" "$STAGING_DIR/.background/background.tiff"

# Newer macOS has `diskutil image`; there hdiutil still works but is deprecated
if diskutil image create from --help > /dev/null 2>&1; then
    RW_IMAGE="$WORK_DIR/rw.sparsebundle"
    diskutil image create from --format UDSB --volumeName "$VOLUME_NAME" "$STAGING_DIR" "$RW_IMAGE" > /dev/null 2>&1
    diskutil image attach "$RW_IMAGE" > /dev/null 2>&1
else
    RW_IMAGE="$WORK_DIR/rw.dmg"
    hdiutil create -volname "$VOLUME_NAME" -srcfolder "$STAGING_DIR" -format UDRW "$RW_IMAGE" > /dev/null
    hdiutil attach -readwrite -noverify -noautoopen "$RW_IMAGE" > /dev/null
fi

for _ in 1 2 3 4 5 6 7 8 9 10; do
    [[ -d "$MOUNT_DIR" ]] && break
    sleep 0.5
done
if [[ ! -d "$MOUNT_DIR" ]]; then
    echo "Error: couldn't mount the disk image" >&2
    exit 1
fi

# Window 660×400 points, icons at the spots the arrow on the background points between
if ! osascript > /dev/null <<APPLESCRIPT
tell application "Finder"
    tell disk "$VOLUME_NAME"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        try
            set pathbar visible of container window to false
        end try
        set the bounds of container window to {200, 120, 860, 548}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to 128
        set text size of viewOptions to 13
        set background picture of viewOptions to file ".background:background.tiff"
        set position of item "$APP_NAME" of container window to {165, 175}
        set position of item "Applications" of container window to {495, 175}
        update without registering applications
        delay 2
        close
        -- Reopen once, so Finder saves the window size together with the layout
        open
        set the bounds of container window to {200, 120, 860, 548}
        delay 2
        close
    end tell
end tell
APPLESCRIPT
then
    echo "  Warning: Finder didn't lay out the window (no permission to control Finder?). The disk image will look plain." >&2
fi

# The volume shows the app icon instead of a generic disk. The icon is copied last:
# `diskutil image create from` leaves .VolumeIcon.icns out of a folder, and Finder drops it
# while it lays out the window
cp "$APP_PATH/Contents/Resources/AppIcon.icns" "$MOUNT_DIR/.VolumeIcon.icns"
# The app itself gets no Finder flags (such as a hidden extension): they are stored on the
# bundle folder and break `codesign --verify --strict`. Finder hides ".app" by default anyway
if SETFILE="$(xcrun -f SetFile 2> /dev/null)"; then
    "$SETFILE" -a C "$MOUNT_DIR"
fi

if ! codesign --verify --strict "$MOUNT_DIR/$APP_NAME"; then
    echo "Error: the app on the disk image fails strict signature verification" >&2
    diskutil eject "$MOUNT_DIR" > /dev/null || true
    exit 1
fi

sync
rm -rf "$MOUNT_DIR/.fseventsd"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$MOUNT_DIR/$APP_NAME" 2> /dev/null || true
diskutil eject "$MOUNT_DIR" > /dev/null
# Compress into the final image. On newer macOS hdiutil prints a deprecation notice, hidden here
hdiutil convert "$RW_IMAGE" -format UDZO -ov -o "$DMG_PATH" > /dev/null 2>&1 \
    || { echo "Error: couldn't compress the disk image" >&2; exit 1; }
