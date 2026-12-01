# Disegno

A native macOS app for drawing diagrams on an infinite canvas. It reads and writes the `.drawio` file format, works offline, and keeps diagrams in a local library.

Status: early development (see `progress.md`). You can import `.drawio` files into a local library, browse them in a gallery, and view and edit them on a zoomable canvas with pages (select, move, resize, rotate, delete, label, copy/paste, undo), add shapes and presets from a sidebar, connect them, and start from templates. The Format panel, export and installation are not built yet.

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

Clone the repository and run the release script. It builds the Release app, checks its signature and entitlements (sandbox on, no network, no `get-task-allow`, hardened runtime), installs it into `/Applications` and writes `dist/Disegno.dmg`:

```sh
git clone https://github.com/zakzc/Disegno.git Disegno
cd Disegno
scripts/release.sh               # build, install into /Applications, write dist/Disegno.dmg
scripts/release.sh --no-install  # build and write the .dmg only
```

#### Installing on another Mac

1. Copy `Disegno.dmg` to the Mac (macOS 26 or later, Apple silicon), open it and drag **Disegno** onto the **Applications** shortcut.
2. The app is signed ad hoc, not with a developer ID, so Gatekeeper warns on first launch: right-click the app, choose **Open**, then **Open** again.
3. If the `.dmg` came through iCloud, AirDrop or a download and macOS says the app is damaged, remove the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Disegno.app
```

## Running

### Run from Xcode

Open `Disegno.xcodeproj` and press ⌘R with the `Disegno` scheme selected.

The app opens on the Gallery:

1. **New Diagram** (⌘N) creates a blank diagram; **Import…** (⌘O), dragging a `.drawio` or `.xml` file onto the window, or Finder's "Open With" adds a **copy** of a file to the library. Draw.io templates are in `DisegnoTests/Corpus/`.
2. Double-click a card to open it. The sidebar has All Diagrams, Favorites and Recently Deleted (kept 30 days).
3. In the editor: two-finger scroll or Space+drag pans, ⌘-scroll or pinch zooms (⌘+, ⌘−, ⌘0 for 100%, ⌘9 to fit). The floating controls change the canvas palette (Dark, Light, Solarized, Sepia), the grid and the zoom. Page tabs are at the bottom.
4. **File > Save Back to Original** (⌥⌘S) overwrites the imported file after asking. **Save as New Version** (⇧⌘S) writes a new `.drawio` file.

5. Editing (M4): click or drag a box to select (Shift/⌘-click toggles), drag to move (snaps to the grid and to other shapes; hold ⌥ to ignore snapping), drag the handles to resize or the round handle to rotate (Shift keeps the ratio or snaps to 15°). Double-click, ↩ or F2 edits a label; Esc or ⌘↩ finishes. ⌫ deletes (connected edges stay loose), ⌘⌫ deletes them too. ⌘D duplicates, ⌘Z / ⇧⌘Z undo and redo, ⌘C / ⌘X / ⌘V copy, cut and paste (as draw.io XML, so it pastes into draw.io too). Right-click opens a menu; right-drag pans.

6. Creating (M5): the **Shapes** sidebar on the left (⌥⌘S hides it) has General, Notes & Cards (post-its, cards, frames…), Flowchart, Basic, Arrows, UML, Entity Relation and Misc, with search. Click an item to add it in the middle of the view, or drag it onto the canvas (onto a frame, swimlane or container to put it inside). Hover a shape to see its four arrows: click one to add a connected copy, or drag it to another shape (drop on a side's dot to pin that side), or into empty space for a free end. Select an edge to drag its ends (reconnect), bends and label; drag a connected edge to bend it, double-click a bend to remove it. **New Diagram** (⌘N) offers Blank or a template. Edit > Set as Default Style makes the selected shape or edge the look of new ones.

7. Formatting and arranging (M6): the **Format** panel (toolbar button or ⌥⌘I) follows the selection: Style (fill, gradient, line, opacity, rounded, shadow, quick styles), Text, Edge (routing, arrows), Arrange (position, size, rotation, flip, order, align, distribute, group), Diagram (background, grid, page view) and Layers (⇧⌘L: show/hide, lock, rename, reorder, move selection; the highlighted layer receives new shapes). With several shapes selected, values that differ show "—". The **Arrange** menu has order, group (⌘G), ungroup (⇧⌘U), align, distribute and flip; Edit Style… (⌥⌘E) edits the raw style. Edit > Save Selection as Preset… adds the selection to **My Presets** at the top of the sidebar (right-click a preset to rename or delete it); presets are kept in `~/Library/Containers/<app>/Data/Library/Application Support/Disegno/Presets/`.
8. Export and SVG (M7): **File > Export…** (⌘E) writes `.drawio` (optionally compressed), PNG (1×–3×, transparent or on the canvas background, border), PDF (vector) or SVG, for the whole page or just the selection. The SVG carries the diagram in its `content` attribute, so it reopens editable in Disegno and draw.io (its picture is a bitmap). **Edit > Copy as Image** (⇧⌘C) puts a PNG on the pasteboard. Import also opens `.svg`: a draw.io SVG becomes an editable diagram, any other SVG becomes one image shape.
9. Refinement (M8): **Find** (⌘F) selects the shapes whose label or custom data contains the text (Return for the next one, Esc closes). **Edit > Edit Data…** (⇧⌘M, or right-click) edits a shape's custom properties. **View > Show or Hide Minimap** (⇧⌘O) shows a small map of the diagram: drag in it to move the view. Tab and ⇧Tab move the selection through the shapes; VoiceOver reads each shape ("Rectangle, Start, connected to Step"). **Settings** (⌘,) holds the defaults for new diagrams (palette, grid, page view, font), editing (snap to grid and guides, hover arrows) and export. Import also opens `.drawio.png` files (a PNG with the diagram embedded).
10. Claude integration (M10): **Settings > Claude > Allow Claude to connect** (off by default) lets Claude make and edit diagrams in Disegno. Copy the command shown there (`claude mcp add disegno -- /Applications/Disegno.app/Contents/Helpers/disegno-mcp`) and run it once in a terminal. Claude then has the tools `create_diagram`, `list_diagrams`, `open_diagram`, `get_diagram`, `update_diagram`, `list_presets`, `insert_preset` and `export_png` (it renders a PNG so it can look at its own work). Safety: the app and the helper talk through a Unix socket inside the app's container (no network, nothing leaves the Mac), protected by a new random token every time the switch is turned on (kept in a file only you can read); Claude only sees and edits diagrams it created (marked with a ✦ badge in the gallery), cannot delete any diagram, and each of its edits is one undo step named "Claude: Update". While Claude is connected a **Claude connected** button in the editor toolbar disconnects it. Limits: 10 MB per message, 2,000 cells per call, 120 calls per 10 seconds. The helper is only inside builds made by `scripts/release.sh`, not Xcode debug builds. Note: macOS may ask once whether your terminal or Claude may access data from other apps; allow it, because the socket lives in Disegno's container.

The Format panel comes in M6.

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
