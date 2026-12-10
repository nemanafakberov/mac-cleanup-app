# Releasing

1. Bump the version in `Resources/Info.plist`: `CFBundleShortVersionString` (for example, `1.1.0`) and `CFBundleVersion` (one higher).
2. Add a section for the new version to [CHANGELOG.md](../CHANGELOG.md).
3. Build the app and the archive:

   ```bash
   ./scripts/build-app.sh
   ```

   The archive appears at `dist/MacCleanup-<version>.zip`. `ditto` keeps the signature, so don't re-zip it.
4. Commit and push, then create the release with the archive:

   ```bash
   gh release create v<version> dist/MacCleanup-<version>.zip --title "MacCleanup <version>" --notes-file <notes file>
   ```

   The release notes should include the CHANGELOG entry and the Installation section from the README.

## Developer ID and notarization

The app is currently signed with an Apple Development certificate, so on another Mac it has to be opened with “Open Anyway” the first time.

With a “Developer ID Application” certificate, `build-app.sh` signs the app with it automatically. For notarization, store the credentials once and pass the profile name:

```bash
xcrun notarytool store-credentials MacCleanupNotary
```

```bash
NOTARY_PROFILE=MacCleanupNotary ./scripts/build-app.sh
```

After notarization, steps 2–3 of the Installation section in the README are no longer needed.
