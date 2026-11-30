# Disegno

A native macOS app for drawing diagrams on an infinite canvas. It reads and writes the `.drawio` file format, works offline, and keeps diagrams in a local library.

Status: early development (see `progress.md`). You can import `.drawio` files into a local library, browse them in a gallery, and view them on a zoomable canvas with pages. Editing, export and installation are not built yet.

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
git clone https://github.com/zakzc/Disegno.git Disegno
cd Disegno
xcodebuild build -project Disegno.xcodeproj -scheme Disegno \
  -destination 'platform=macOS' -configuration Release CODE_SIGN_IDENTITY=-
```

The built app is in `~/Library/Developer/Xcode/DerivedData/Disegno-*/Build/Products/Release/Disegno.app`.

Installing into `/Applications` and packaging a `.dmg` are planned for milestone M9 and are not available yet.

## Running

### Run from Xcode

Open `Disegno.xcodeproj` and press ⌘R with the `Disegno` scheme selected.

The app opens on the Gallery:

1. **New Diagram** (⌘N) creates a blank diagram; **Import…** (⌘O), dragging a `.drawio` or `.xml` file onto the window, or Finder's "Open With" adds a **copy** of a file to the library. Draw.io templates are in `DisegnoTests/Corpus/`.
2. Double-click a card to open it. The sidebar has All Diagrams, Favorites and Recently Deleted (kept 30 days).
3. In the editor: two-finger scroll or Space+drag pans, ⌘-scroll or pinch zooms (⌘+, ⌘−, ⌘0 for 100%, ⌘9 to fit). The floating controls change the canvas palette (Dark, Light, Solarized, Sepia), the grid and the zoom. Page tabs are at the bottom.
4. **File > Save Back to Original** (⌥⌘S) overwrites the imported file after asking. **Save as New Version** (⇧⌘S) writes a new `.drawio` file.

The canvas is read-only; editing comes in later milestones.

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

The UI test target (`DisegnoUITests`) needs macOS automation permission. The first run may stall with "Timed out while enabling automation mode" until you approve the prompt. Run the UI tests with `-only-testing:DisegnoUITests`; they use `-inMemoryStore`, so they never touch your library.

### Command-line options

The app takes one launch argument:

| Argument | Meaning |
| --- | --- |
| `-inMemoryStore` | Keep the library in memory only, so nothing is read from or written to the real library. Used by the UI tests. |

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
