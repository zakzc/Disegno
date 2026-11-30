# Disegno

A native macOS app for drawing diagrams on an infinite canvas. It reads and writes the `.drawio` file format, works offline, and keeps diagrams in a local library.

Status: early development (milestones M0–M2 done; see `progress.md`). The app opens and draws `.drawio` files read-only in a temporary debug viewer. Editing, the library and installation are not built yet.

## Installation

### Prerequisites

| Requirement | Version | Notes |
| --- | --- | --- |
| macOS | 26.0 or later (deployment target) | Built and tested on macOS 27.2.1. |
| Xcode | 27.2 (build 27B52) | Provides the compiler and SDK. Other versions are not verified. |
| Swift | 6.0 language mode | Bundled with Xcode 27.2 (compiler 6.4.2). Set in the project as `SWIFT_VERSION = 6.0`. |
| Command Line Tools | Included with Xcode | Only needed for the `xcodebuild` commands below. |

Version dependency: the deployment target (macOS 26.0) must be no newer than the SDK in Xcode. Xcode 27.2 ships the macOS 27.2 SDK, which can build a macOS 26.0 app.

No package managers or third-party libraries are needed. The project has no Swift Package, CocoaPods or Carthage dependencies.

If `xcodebuild` reports that it "requires Xcode", point the tools at Xcode once:

```sh
sudo xcode-select -s /Applications/Xcode.app
```

Or prefix each command with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

### Application

Clone the repository and build the app from the command line:

```sh
git clone <repository-url> Disegno
cd Disegno
xcodebuild build -project Disegno.xcodeproj -scheme Disegno \
  -destination 'platform=macOS' -configuration Release CODE_SIGN_IDENTITY=-
```

The built app is in `~/Library/Developer/Xcode/DerivedData/Disegno-*/Build/Products/Release/Disegno.app`.

Installing into `/Applications` and packaging a `.dmg` are planned for milestone M9 and are not available yet.

## Running

### Run from Xcode

Open `Disegno.xcodeproj` and press ⌘R with the `Disegno` scheme selected.

The window currently shows a temporary debug viewer:

1. Click **Open .drawio File…** and choose a `.drawio`, `.xml` or `.svg` file. Draw.io templates are in `DisegnoTests/Corpus/`.
2. Use the **Page** picker to switch pages and the **Canvas** picker to switch between Dark, Light, Solarized and Sepia.
3. Warnings about skipped or repaired content appear below the canvas.

The canvas is read-only. Zoom, pan and editing come in later milestones.

### Render the template corpus to PNG (optional)

This writes a PNG per template for comparing with draw.io. It does nothing unless the variables are set:

```sh
TEST_RUNNER_DISEGNO_RENDER=1 TEST_RUNNER_DISEGNO_PALETTE=dark xcodebuild test \
  -project Disegno.xcodeproj -scheme Disegno -destination 'platform=macOS' \
  -only-testing:DisegnoTests/VisualCheckTests CODE_SIGN_IDENTITY=-
```

`DISEGNO_PALETTE` takes `dark`, `light`, `solarized` or `sepia` (default `light`). The PNGs go to the `disegno-render-<palette>` folder in the test host's temporary directory, printed as `RENDER_DIR` in the test output.

### Run the tests

```sh
xcodebuild test -project Disegno.xcodeproj -scheme Disegno \
  -destination 'platform=macOS' -only-testing:DisegnoTests CODE_SIGN_IDENTITY=-
```

The UI test target (`DisegnoUITests`) needs macOS automation permission. The first run may stall with "Timed out while enabling automation mode" until you approve the prompt. Running it once from Xcode (⌘U) usually resolves this.

### Command-line options

The app takes no command-line flags or options yet. Its only settings are the in-window pickers described above.

The `xcodebuild` options used above:

| Option | Meaning |
| --- | --- |
| `-project Disegno.xcodeproj` | The Xcode project to build. |
| `-scheme Disegno` | The shared scheme: the app and both test targets. |
| `-destination 'platform=macOS'` | Build and run on this Mac. |
| `-configuration Release` | Build with optimisations (`build` only; defaults to Debug otherwise). |
| `-only-testing:DisegnoTests` | Run only the unit tests. |
| `CODE_SIGN_IDENTITY=-` | Ad-hoc signing, so no developer account is needed. |

## Licence

No licence for Disegno itself has been chosen yet. Bundled draw.io templates (in `DisegnoTests/Corpus`) and the notice in `Disegno/Resources/NOTICE` are Apache License 2.0, from the draw.io project.
