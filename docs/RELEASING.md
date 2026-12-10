# Releasing

1. Bump the version in `Resources/Info.plist`: `CFBundleShortVersionString` (for example, `1.1.0`) and `CFBundleVersion` (one higher).
2. Add a section for the new version to [CHANGELOG.md](../CHANGELOG.md).
3. Build the app and the disk image:

   ```bash
   ./scripts/build-app.sh
   ```

   The disk image appears at `dist/MacCleanup-<version>.dmg`. It holds the app and a link to Applications, so users install it by dragging.
4. Commit and push, then create the release with the disk image:

   ```bash
   gh release create v<version> dist/MacCleanup-<version>.dmg --title "MacCleanup <version>" --notes-file <notes file>
   ```

   The release notes should include the CHANGELOG entry and the Installation section from the README.

## Developer ID and notarization

Right now the app is signed with an Apple Development certificate, so on another Mac people have to click "Open Anyway" the first time.

With a "Developer ID Application" certificate, `build-app.sh` signs the app and the disk image with it automatically. For notarization, store the credentials once and pass the profile name:

```bash
xcrun notarytool store-credentials MacCleanupNotary
```

```bash
NOTARY_PROFILE=MacCleanupNotary ./scripts/build-app.sh
```

Once the app is notarized, users can skip steps 2 and 3 of the Installation section in the README.
