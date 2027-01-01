# Cherri app: Go wrapper

Turns a Cherri checkout into a library (`cherrilib`) that a Swift app can call through gomobile. Upstream Cherri is never modified: `build.sh` copies it into `build/cherrilib/` and rewrites the copy.

## Use

```bash
git clone --depth 1 --branch add-messages-actions https://github.com/dastefster/cherri cherri-src

# Library plus tests
./build.sh ./cherri-src
cd build/cherrilib && CHERRI_UPSTREAM=../../cherri-src go test -count=1 ./...

# iOS framework (needs Xcode and gomobile)
./bind.sh ./cherri-src
```

`bind.sh` writes `Cherri.xcframework`. Swift calls `CherriCompile(source, name, &error)` and `CherriCompilerVersion()`.

## What `build.sh` rewrites

1. `package main` becomes `package cherrilib`, since gomobile can only bind a library package.
2. Every `os.Exit(` becomes `cherriExit(`, which unwinds back to `Compile` so a typo can't kill the app.
3. Unused `"os"` imports left behind are removed.
4. `checkMissingStandardInclude` returns early while parsing, because every standard action is already loaded and the lookup would re-register enums and hide the real "Undefined action" error.
5. `resetParser()` is extracted from upstream's `cherri_test.go` so the global-state reset never drifts from upstream.

## Why there is a `bind` package

gomobile wraps every exported name in the package it is given, and the compiler exports internal constants it can't convert (`unsupported const type untyped rune for ObjectReplaceChar`). `src/bind.go` is a thin front door that exports only `Compile` and `CompilerVersion`, and that is the package gomobile binds.

## API

`Compile(source, name string) ([]byte, error)` returns the unsigned Shortcut plist, or the compiler's own error text with line and column. `CompilerVersion() string` returns the Cherri version.

Signing is a separate step. The app sends the unsigned Shortcut to its own signing server (`signer/signer.py`), which runs macOS's `shortcuts sign` and sends the signed file back. If the user pairs a Mac instead, it goes to Cherri Helper (`CherriHelper/`), a menu-bar app that does the same on the user's own Mac over an encrypted local connection.

## License

Cherri Shortcuts, the iOS app, and Cherri Helper: Copyright (C) 2026-2027 Stefan Hottel.

This program is free software. You can redistribute it and modify it under the terms of the GNU General Public License, version 2 only, as published by the Free Software Foundation. The full text is in [LICENSE](LICENSE). It comes with ABSOLUTELY NO WARRANTY, to the extent permitted by law.

In short, and without replacing the license: you may use, change and share this code, also commercially. If you distribute it or an app built on it, you have to pass on the source under the same license and keep the copyright notices.

- **Cherri**, the compiler built into the app, is made by the Cherri developers ([electrikmilk](https://github.com/electrikmilk/cherri) and contributors) and is under the same license. The modified build this app uses is on the [`scriptable-run-script`](https://github.com/dastefster/cherri/tree/scriptable-run-script) branch. Cherri Shortcuts is not made or maintained by the Cherri developers.
- **Libraries** that come with the compiler keep their own licenses, listed in `CherriApp/CherriApp/ThirdPartyLicenses.json` and in the app under Settings > Licenses.
- **Apple's artwork:** the Shortcuts glyph pictures in `GlyphArt.xcassets` belong to Apple and are not covered by this license.
- **Not covered by this license, all rights reserved by Stefan Hottel:** the Cherry on Top artwork (`AppIcon-CherryOnTop.appiconset` and `IconPreviewCherryOnTop.imageset`) and the photo of Gingerella (`Gingerella.imageset`). Leave them out of anything you build from this code.
- **The name:** this license doesn't give permission to use the name Cherri Shortcuts for another app. Give yours its own name and icon.
- **The signing server** is a separate program that the app talks to over the internet. It isn't part of the app, and its code isn't in this repository. The app's source contains no passwords or private keys.
