# Contributing

Report bugs and suggest ideas in [Issues](https://github.com/nemanafakberov/mac-cleanup-app/issues). Можно писать по-русски.

## Building

Requires macOS 14+ and Xcode with Swift 6.

```bash
./scripts/build-app.sh
```

The disk image for the release appears in `dist/`, and the app itself in `dist/app.noindex/`. To install straight into Applications, run `./scripts/install-app.sh`.

The disk image window is laid out by `scripts/make-dmg.sh` through Finder, so the first build asks to let your terminal control Finder. Its background comes from `scripts/make-dmg-background.swift`.

The project uses the author's development team. Pick your own in Xcode (MacCleanup target → Signing & Capabilities) or pass it to the script:

```bash
DEVELOPMENT_TEAM=<your Team ID> ./scripts/build-app.sh
```

## Tests

Tests run both in Xcode and through Swift Package:

```bash
swift test
```

The app is built from `MacCleanup.xcodeproj`, while tests also run through `Package.swift`. A new `.swift` file must be added to the Xcode project too, otherwise `XcodeProjectSyncTests` fails.

## Pull requests

- Anything that deletes files goes through [`SafetyGuard.swift`](Sources/MacCleanup/Engine/SafetyGuard.swift). Changes there need tests.
- Interface strings come in two languages: `L("русский", "English")`.

## Releasing

See [docs/RELEASING.md](docs/RELEASING.md).
