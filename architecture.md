# Disegno — Architecture

How the code fits together. Product behaviour is in `spec.md`; what is done is in `progress.md`. This file describes the code as built (1 Dec 2026, M0–M10).

## 1. Shape of the app

Disegno is a native macOS 26 app (SwiftUI + AppKit, Swift 6, App Sandbox, no network). It reads and writes the draw.io format and keeps diagrams in a local SwiftData library.

```
 ┌────────────────────────── Disegno.app (sandboxed) ───────────────────────────┐
 │  SwiftUI views ── CanvasController ── DiagramSession ── GraphModel (values)    │
 │   Gallery/Editor     (input logic)     (undo, autosave)   ModelOperation       │
 │        │                   │                 │                                 │
 │   CanvasNSView ──► DiagramRenderer     DiagramStore ──► SwiftData (Diagram)    │
 │   (draws, mouse)    (Core Graphics)                                            │
 │                                                                                │
 │  ClaudeBridge: ClaudeTools ◄── UnixSocketServer (c.sock + token, container)    │
 └────────────────────────────────────▲──────────────────────────────────────────┘
                                      │ Unix socket (JSON lines)
                         disegno-mcp (unsandboxed helper, MCP over stdio)
                                      ▲
                               Claude Code / Desktop
```

Layers, from the bottom: **IO** (files) → **Models** (pure values and commands) → **Rendering** (geometry and drawing) → **Services** (library, import/export) → **Views** (SwiftUI/AppKit). Lower layers never import upper ones, so most logic is testable without a window.

## 2. Folder map

| Folder | What lives there |
| --- | --- |
| `Disegno/IO` | `DrawioReader` (safe XML reader: external entities off, bad input reported not fatal), `DrawioWriter` (own serializer, stable attribute order, optional compression), `DrawioCompression` (Base64 + raw deflate, capped inflate), `SVGImport` (draw.io SVG `content` or image cell), `PNGImport` (`.drawio.png` text chunk) |
| `Disegno/Models` | `GraphModel`, `Cell`, `Geometry`, `Style`, `DiagramFile`/`DiagramPage`; `ModelOperation` (every change, with its exact inverse); command builders that turn intent into operations (`EditCommands`, `FormatCommands`, `ArrangeCommands`, `LayerCommands`, `ConnectionCommands`, `DataCommands`); `DiagramSession` (open diagram: current page, undo, autosave); `Diagram` (SwiftData library item); `CanvasTransform`, `MinimapGeometry`, `CanvasBackground` |
| `Disegno/Rendering` | `DiagramRenderer` (draws a page, holds the per-cell index), `ShapeRegistry`, `StencilShape`, `EdgeRouter`/`EdgePath`, `Markers`, `Perimeter`, `LabelRenderer`/`HTMLLabel`, `ColorResolver`, `HitTesting`, `GraphModel+Bounds`/`+Find`, `InteractionGeometry`, `AccessibilityDescriber`, image export (`DiagramRenderer+Image`) |
| `Disegno/Services` | `DiagramStore` (library CRUD, Recently Deleted), `ImportService`, `ExportService`, `SourceFileService` (save back / new version), `Clipboard` (copy/paste as draw.io XML), `Insertion`, `PresetLibrary`/`UserPresetStore`/`ShapeCatalog` (sidebar content), `TemplateLibrary`, `ThumbnailService`, `AppSettings` |
| `Disegno/ClaudeBridge` | `ClaudeTools` (the eight tools), `ClaudeBridge` (token, rules, rate limit), `UnixSocketServer`, `ClaudeIntegration` (Settings switch, app wiring), `OpenSessions`; shared with the helper: `MCPServer`, `BridgeClient` |
| `Disegno/Views` | `RootView` (gallery or editor), `Gallery/`, `Editor/` (`EditorView`, export sheet), `Canvas/` (`CanvasController`, `CanvasNSView`, view model, floating controls, minimap, find bar), `Inspector/`, `Sidebar/`, `Pages/`, `Templates/`, `SettingsView`, `FocusedValues` |
| `Disegno/Resources` | `presets/` and `templates/` (`.drawio` snippets), `NOTICE` (draw.io Apache 2.0) |
| `DisegnoMCP` | `main.swift` of the `disegno-mcp` helper |
| `scripts` | `release.sh`: build, check, embed the helper, sign, install, `.dmg` |
| `DisegnoTests`, `DisegnoUITests` | Swift Testing unit tests (about 650) and XCUITest UI tests (7) |

The Xcode project (`Disegno.xcodeproj/project.xcproj`, Xcode's text format) lists whole folders, so new files are picked up automatically. The helper is **not** an Xcode target: `release.sh` compiles it with `swiftc`.

## 3. The document model

- A diagram is a `DiagramFile` (the `<mxfile>`): pages, each with a `GraphModel`.
- `GraphModel` is a value type: `cells` by id, `childOrder` (parent → ordered children = z-order), a root and layers (children of the root). A `Cell` is a vertex, edge, layer or other, with `Style` (ordered `key=value;` list that keeps unknown keys), `Geometry`, terminals, and `CellValue` (plain text or an `<object>` wrapper with custom data).
- **Round-trip rule:** anything the app does not understand is kept and written back (unknown style keys, mxfile attributes, unknown cell attributes). Known gap: unknown child elements of `mxGeometry`/`mxCell` are dropped.
- **Library:** `Diagram` (SwiftData) stores the whole `.drawio` text (external storage), a search text of labels, thumbnail, view state, palette, source bookmark, default styles, and `createdByClaude`. The library holds copies; saving back to a source file is an explicit command.

## 4. Editing and undo (the central idea)

Every change to a page is a `ModelOperation` (`add`, `remove`, `setGeometry`, `setStyle`, `setValue`, `setParent`, `setTerminals`, `setVisible`, `setCollapsed`, `reorder`, `batch`). `GraphModel.apply` performs it and **returns the inverse**; a failing operation leaves the model unchanged (batches are atomic). Undo and redo are the same machinery: the inverse is registered with the window's `UndoManager`, and replaying it produces the redo.

`DiagramSession` owns an open diagram: the parsed file, current page, selection, `revision` (a counter the views watch), debounced autosave (and flush on close/quit), and gestures: `beginGesture` … `endGesture(actionName:)` group everything applied in between into one undo step (a drag is one step). `perform(_:actionName:)` is the one-call form.

Command builders (`EditCommands.move/delete/setLabel`, `FormatCommands.set`, `ArrangeCommands.align/group/...`, `LayerCommands`, `DataCommands`, `Clipboard.paste`, `Insertion.insert`) are pure functions from (intent, model) to a `ModelOperation`. UI, keyboard, menus and Claude's tools all go through them, so they share undo and are unit-tested without a UI.

## 5. Canvas: input, drawing, views

- **`CanvasController`** (`@Observable`, no NSView): all mouse/keyboard logic as state machines (select, move with snapping and guides, resize, rotate, rubber band, connect, edge editing, label editing, hover arrows, Tab cycling, Find). It talks to the model only through `DiagramSession`. Extensions: `+Format` (inspector actions, layers, presets, data, settings), `+Find`.
- **`CanvasNSView`**: thin AppKit view that forwards events to the controller, draws the page and overlays (selection, handles, guides, connection arrows) with Core Graphics, hosts the context menu and in-place label text view, and exposes VoiceOver elements.
- **`CanvasView`** (`NSViewRepresentable`) re-reads `session.revision`, selection and controller state so SwiftUI invalidates the NSView. **`CanvasViewModel`** holds zoom/pan (`CanvasTransform`: 5%–800%, fit, centre, reveal).
- **`EditorView`** assembles shape sidebar, canvas, floating glass controls (palette/grid, zoom, minimap, find bar), format inspector, page tabs, export sheet and toolbar. Menu commands reach the focused window through `FocusedValues` (`AppCommands`).

## 6. Rendering

`DiagramRenderer` is a value built for one page and palette. At init it routes every edge (`EdgeRouter`) and builds an **entry index** (visible cells in draw order with bounds, locked and rotated flags). Drawing, content bounds and hit testing walk that index, so culling and pointer moves cost nothing for off-screen cells. The controller keeps one renderer per (revision, page, palette).

Shapes are `CGPath` builders (`ShapeRegistry`) plus a stencil interpreter (`StencilShape`, a port of `mxStencil`); unknown shapes draw as a rectangle with a marker and keep their style. Labels: plain text or the supported HTML subset → `NSAttributedString` (`HTMLLabel`); labels smaller than 3 screen points are skipped when zoomed far out. Colors: `ColorResolver` maps `default`/`light-dark()` to the canvas palette and caches results. Export (`ExportService`) reuses the same renderer for PNG, PDF and SVG (SVG carries the `<mxfile>` in `content`; its picture is a bitmap).

## 7. Settings and defaults

`AppSettings` is a validated value read from and written to `UserDefaults` (palette, grid, page view, default font, snapping, hover arrows, export defaults). It applies to new diagrams (`DiagramStore.createBlank`), to open editors (`CanvasController.apply`) and to the export sheet.

## 8. Claude integration (spec 3.9)

```
Claude ──stdio/MCP──► disegno-mcp ──Unix socket (JSON lines)──► ClaudeBridge ─► ClaudeTools ─► DiagramStore / DiagramSession
```

- **Helper (`disegno-mcp`)** is unsandboxed and tiny: `MCPServer` answers `initialize`, `tools/list`, `tools/call`; `BridgeClient` opens the socket once per call with the token.
- **App side:** `ClaudeBridge` runs only while "Allow Claude to connect" is on. It creates `c.sock` (mode 0600) and `claude.token` (random 32 bytes, mode 0600, new on every start, deleted on stop/quit/next launch) directly in the container's `Data` folder (short path: socket paths are limited to 103 bytes). Each message must carry the token (constant-time compare), pass a rate limit (120 per 10 s) and a 10 MB size cap enforced while reading. The accept and read threads never touch app data: they hop to the main actor for each call.
- **`ClaudeTools`** works on a *working copy* first, then applies one `ModelOperation` batch as one undo step "Claude: Update": through the open `DiagramSession` (found via `OpenSessions`, so the editor updates live and undo works) or a temporary session that saves (diagram closed). Claude may only see and touch diagrams with `createdByClaude` and not in the trash; everything else answers "No such diagram". No tool deletes a diagram.
- **Input** is read with the same safe reader as imports, capped at 2,000 cells per call; cell ids are checked before use.
- The helper source is shared with the app (`MCPServer.swift`, `BridgeClient.swift` compile into both) so the protocol is covered by the app's tests.

## 9. Build, release, tests

- **Build/test:** `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcodebuild test -scheme Disegno -destination 'platform=macOS'`. UI tests launch with `-inMemoryStore` (throwaway library, Claude socket never started) and need an active display; stop any running `Disegno` first.
- **Release:** `scripts/release.sh` builds Release with `CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO ENABLE_HARDENED_RUNTIME=YES`, compiles and signs the helper into `Contents/Helpers/`, re-signs the app (ad hoc, same entitlements), checks sandbox on / no network / no `get-task-allow`, installs into `/Applications`, and writes `dist/Disegno.dmg`.
- **Tests:** Swift Testing for logic (model operations and undo, reader/writer round-trip over the draw.io template corpus, renderer geometry, controller input, store, import/export, Claude tools, socket, MCP, performance budgets, bundled-content fidelity); XCUITest for the main flows. TDD is the working rule: test first, then code.

## 10. Design rules

1. **One way to change a diagram:** a `ModelOperation` through `DiagramSession`. No view mutates the model directly.
2. **Logic outside views:** controllers and command builders are plain Swift and tested; views stay thin.
3. **Unknown content survives:** read, keep, write back.
4. **Untrusted input goes through the safe reader** (imports, paste, SVG, PNG, Claude): no external entities, capped decompression and sizes, errors reported, nothing half-applied.
5. **No network, least privilege:** sandbox with user-selected files and a bookmark entitlement only; Claude access is off by default, local, tokened and scoped to its own diagrams.
6. **Honest limits are written down** in `progress.md` (stencil libraries, vector SVG, enter/exit group, simplified orthogonal router).
