# Cherri app: Go wrapper

Turns a Cherri checkout into a library (`cherrilib`) that a Swift app can call through gomobile. The app uses a modified build of Cherri, on the `scriptable-run-script` branch. Building never changes that checkout: `build.sh` copies it into `build/cherrilib/` and rewrites the copy.

## Use

```bash
git clone --depth 1 --branch scriptable-run-script https://github.com/dastefster/cherri cherri-src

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

**The app.** Cherri Shortcuts, Copyright (C) 2026–2027 Stefan Hottel. The app's source code is licensed under the GNU General Public License, version 2 only. See [LICENSE](LICENSE) for the full text. It comes WITHOUT ANY WARRANTY, to the extent permitted by law.

**The compiler.** [Cherri](https://github.com/electrikmilk/cherri) is made by the Cherri developers and is under the same license. This app uses a modified build, on the [`scriptable-run-script`](https://github.com/dastefster/cherri/tree/scriptable-run-script) branch, and those changes are under that license too. The libraries it includes keep their own licenses, listed in `CherriApp/CherriApp/ThirdPartyLicenses.json`.

**Not offered under the GPL:**

- **Cherri Helper** (the `CherriHelper` folder) is a separate Mac app with its own terms, in [CherriHelper/LICENSE](CherriHelper/LICENSE). On January 1, 2027, an earlier version of this README listed it under the GPL by mistake.
- **Cherry on Top** is AI-generated branding. No claim is made here that it has copyright protection.
- **The other app icons and logos.** The cherries logo comes from the Cherri project and keeps its own terms.
- **The photo of Gingerella.** Please don't reuse it.
- **Apple's artwork,** in `GlyphArt.xcassets` and `AppleApps`, belongs to Apple.

Please give your own app its own name and icon.
