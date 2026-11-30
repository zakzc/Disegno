# Disegno — Progress

Legend: `[ ]` not started, `[~]` partially done, `[x]` done. Source: `spec.md` (v2). Work follows TDD (test first, then code). Each milestone ends with the milestone review (tests + security) before it is closed.

Status (30 Nov 2026): M0 set up (open: icon images; UI tests now run). M1 done (file model and `.drawio` I/O, 51 tests passing, not committed yet). M2 done except the stencil libraries (blocked, see M2). M3 built: library, gallery, import, canvas shell, pages, save back; needs your manual check. All open questions are answered (spec section 13): no diagram cap, import as a copy with "Save Back to Original" / "Save as New Version", public GitHub repo `Disegno`.

M0 — Project setup

* [x] Analyse the draw.io repo (structure, file format, actions, shortcuts, stencils, templates, licenses)
* [x] Write `spec.md` v2 and resolve open questions 1–14
* [x] Write `progress.md`
* [x] Resolve the three new open questions in spec section 13 (no cap; copy + save back to original; public repo)
* [x] Create the Xcode project: macOS App, SwiftUI, Swift 6, macOS 26.0, SwiftData storage (not the Document App template) (hand-written `project.xcproj` in Xcode 27's text format, adapted from Sereia's; SwiftData container comes in M3; build with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` until `xcode-select` points to Xcode)
* [x] Set bundle id `com.zakzangrando.Disegno` and product/display name "Disegno"
* [x] Configure App Sandbox: user-selected files read/write, no network, no iCloud (verified in the built app's entitlements)
* [x] Declare imported UTTypes `.drawio` and `public.svg-image` with `LSHandlerRank` Alternate (Open With, not default app) (uses draw.io Desktop's own id `com.jgraph.drawio`; in root `Info.plist`)
* [x] Create the folder structure from spec 7.1 (`Models`, `Services`, `IO`, `Rendering`, `Views`, `Resources`) (empty folders; no `.gitkeep`, it gets bundled)
* [x] Keep `spec.md` and `progress.md` at the project root, outside target membership
* [~] Set the App Icon name in Build Settings (`AppIcon` set, icon images still to draw)
* [x] Add Swift Testing and UI test targets with Host Application set and both in the scheme's test plan (unit and UI tests run and pass; the UI tests call `app.activate()`)
* [x] Copy draw.io's Apache 2.0 `LICENSE` into `Resources/NOTICE`
* [x] `git init` and make the first commit
* [x] Create the public GitHub repository `Disegno` and push (https://github.com/zakzc/Disegno, 30 Nov)
* [~] Milestone review: tests and security (done 30 Nov: sandbox on, no network entitlement, nothing sensitive tracked, unit test passes; M0 stays open for the UI test permission, app icon images and the GitHub push)

M1 — File model and I/O

* [x] Implement `Style` parse/serialize that keeps order, unknown keys and bare base name (`Models/Style.swift`)
* [x] Implement `Cell`, `Geometry`, `GraphModel` (cells by id, ordered children, root and layers)
* [x] Implement `DiagramFile` and `DiagramPage`, keeping `mxfile` and `mxGraphModel` attributes as-is
* [x] Implement `DrawioCompression` (Base64 → raw inflate → URL-decode, and the reverse) (streaming inflate capped at 256 MB against decompression bombs)
* [x] Implement `DrawioReader` for plain and compressed pages, bare `<mxGraphModel>`, `<object>`/`<UserObject>`, waypoints, `sourcePoint`/`targetPoint`/`offset`, `alternateBounds` (external entities disabled)
* [x] Report and skip bad input (missing ids, dangling parents/terminals, bad numbers) without crashing
* [x] Implement `DrawioWriter` (uncompressed default, compressed option, stable attribute order) (own serializer: `XMLDocument` writes raw newlines/tabs in attributes; attributes sorted)
* [x] Add a debug view: pick a file, show page list and cell count
* [x] Test `Style`, compression, reader edge cases, writer reparse, compressed write → read
* [x] Test the round-trip corpus (all draw.io `templates/**/*.xml`: same cells, ids, styles, values, geometry, pages) (156 templates bundled in `DisegnoTests/Corpus`, plain and compressed, no warnings)
* [x] Milestone review: tests and security (30 Nov: 51 tests pass; XXE and decompression-bomb limits tested; parent cycles/dangling ids skipped without crashing. Known gap: unrecognised child elements or attributes of `mxGeometry`/`mxCell` are dropped on save; none occur in the 156 templates, revisit if a real file shows them)

M2 — Read-only renderer

* [x] Add `CanvasNSView` in an `NSViewRepresentable` with Core Graphics drawing and visible-rect culling (shown through the temporary `DebugDumpView`; checked in the running app by you, 30 Nov)
* [x] Compute absolute bounds (relative geometry, nested groups/containers/swimlanes, offsets) (iterative, safe for very deep nesting)
* [x] Draw built-in shapes from spec 5.2 as `Path` builders (also `partialRectangle`)
* [x] Draw unknown shapes as a rectangle with a corner marker, keeping the style
* [x] Apply style effects: fill, stroke, dashes, opacity, `arcSize`, gradient, shadow, rotation, flip
* [x] Port `mxStencil` (`StencilShape.swift`: paths, arcs, rect/ellipse, colors, save/restore, aspect)
* [ ] Bundle the stencil libraries (blocked: draw.io v32.7.4 no longer ships `stencils/*.xml`; only `basic`, `flowchart`, `arrows` exist, packed in `js/stencils.min.js` in a custom binary encoding; UML and ER are JS shapes, not stencils. Needs a decision on how to extract them)
* [x] Draw markers (classic, block, open, oval, diamond, thin variants, filled/hollow, sizes)
* [x] Route edges: straight, elbow, entity-relation, curved, loop; compute perimeter points
* [~] Route orthogonal edges (simplified `OrthConnector`: sides chosen from the box layout, waypoint pins the middle segment; not a full port)
* [x] Respect connection constraints (`exitX/exitY/entryX/entryY`, with `Dx/Dy`)
* [x] Render labels: font, size, style, color, alignment, wrapping, spacing, label position, `horizontal=0`, background/border, edge label positions
* [x] Convert the HTML label subset to `NSAttributedString` (spec 5.3)
* [x] Honor layer visibility and z-order from child order
* [x] Resolve `default` and `light-dark(light, dark)` colors per canvas palette
* [~] Check visually against draw.io on the bundled templates (flowchart, org chart, UML and ER renders checked by eye; no side-by-side with draw.io yet; UML/ER JS shapes and cloud/network icon sets show as unknown)
* [x] Test absolute bounds, perimeter points, edge routers, markers, stencils, HTML labels, unknown-shape fallback, color resolution, pixel checks, corpus smoke render
* [~] Milestone review: tests and security (30 Nov: 162 tests pass; found and fixed a stack overflow on deeply nested files; entity loading off in the stencil parser; image data URIs decode via `NSImage` and web images are never fetched; open: see the two items above)

M3 — Library, gallery and canvas shell

* [x] Add the `Diagram` SwiftData model (spec 4.1), local store only
* [x] Implement `DiagramStore` (create, duplicate, rename, delete, favorite, restore)
* [x] Implement Recently Deleted (30 days, purge at launch, Restore, Delete Permanently, Delete All)
* [x] Keep the gallery fast with many diagrams (no cap; `xmlData` and `thumbnail` are external storage, search text kept in `labels`; 120-diagram test, no profiling yet)
* [x] Build the gallery (card grid/list, `ThumbnailService` thumbnails on the diagram's palette)
* [x] Add sidebar sections (All, Favorites, Recently Deleted), search by title and labels, and sorting
* [x] Add card context menu, delete confirmation and empty state (permanent deletes ask first; moving to Recently Deleted does not, it is reversible)
* [x] Implement `ImportService` (⌘O, drag onto gallery, Open With) as a copy; a failed import adds nothing and shows why (`.drawio` and `.xml`; `.svg` comes in M7)
* [x] Remember the source file of an import (security-scoped bookmark `sourceBookmark` + file name on `Diagram`)
* [x] Add the `com.apple.security.files.bookmarks.app-scope` entitlement for the source bookmark (`Disegno.entitlements`, checked in the built app)
* [x] Add File > Save Back to Original (⌥⌘S; asks first; follows a moved file; never recreates a deleted one; atomic write not yet tried on a real sandboxed source file)
* [x] Add File > Save as New Version (⇧⌘S; save panel, suggests `name v2.drawio`; the source is never touched)
* [x] Autosave: debounced write of XML to the `Diagram`, plus on quit (`DiagramSession`)
* [x] Build the editor shell: back to gallery, editable title, hidden toolbar background
* [x] Make the infinite canvas grow with content in every direction (zoom/pan transform, no scroll limits)
* [x] Add zoom 5%–800% (⌘+ ⌘− ⌘0 ⌘9, pinch, ⌘-scroll) around the cursor
* [x] Add pan (two-finger scroll, Space+drag, right/middle-drag, hand cursor)
* [x] Add the floating Liquid Glass zoom capsule
* [x] Add the palette + grid group with Sereia's four palettes and dotted grid; new diagrams follow the Mac appearance
* [x] Add page tabs (switch, add, rename, duplicate, delete, reorder)
* [x] Save view state (zoom, pan, page, palette, grid) per diagram
* [x] Add the optional page view (`page="1"` draws the page outline; the toggle comes with the Diagram inspector tab in M6)
* [x] Add Reduce Transparency / Reduce Motion fallbacks (glass falls back to a solid bar; the app has no animations)
* [ ] Try the running app with several real `.drawio` files (manual: needs you)
* [x] Test store CRUD, purge/restore, import success/failure, save back to original (success, moved file, missing file, bad bookmark), save as new version, zoom clamping/around point/fit, view-state restore, palette contrast
* [x] Add a UI test: create a diagram from the gallery and reopen it (`-inMemoryStore` keeps it out of the real library; both UI tests pass)
* [~] Milestone review: tests and security (30 Nov: 244 unit and 2 UI tests pass; import limited to file URLs, 100 MB, and the sandbox; save back confirmed and non-destructive; open: the manual check above, and thumbnails are drawn on the main thread, which may be slow for very large diagrams)

M4 — Selection and basic editing

* [ ] Implement model operations (add, remove, setGeometry, setStyle, setValue, setParent, setTerminal, reorder) with `UndoManager` inverses
* [ ] Implement hit-testing for shapes, edges, labels and handles
* [ ] Implement selection (click, Shift/⌘-click, rubber band, ⌘A, none, vertices/edges)
* [ ] Draw the selection look (handles, multi-selection outline)
* [ ] Move by drag with grid snapping, ⌥ to ignore, arrow keys (1 pt / grid)
* [ ] Show alignment guides while moving
* [ ] Resize with 8 handles (Shift aspect, ⌥ from center, ⌥⇧ arrows)
* [ ] Rotate with handle (Shift snaps to 15°)
* [ ] Keep connected edges following moved/resized shapes
* [ ] Delete as in draw.io (⌫ leaves loose edges, ⌘⌫ deletes them too)
* [ ] Edit labels in place (double-click, ↩, F2, Esc/⌘↩, ⌘B/⌘I/⌘U)
* [ ] Group undo/redo per gesture
* [ ] Implement copy/cut/paste/duplicate as draw.io XML on the pasteboard, with id remapping
* [ ] Paste images and SVG from other apps as image cells
* [ ] Add the canvas context menu
* [ ] Check: import a file, edit, export `.drawio`, open in draw.io (manual)
* [ ] Test operations + undo/redo, hit-testing, snapping/guides, resize rules, delete with edges, paste remapping
* [ ] Add a UI test: import, move a shape, undo, return to gallery, reopen
* [ ] Milestone review: tests and security

M5 — Creating diagrams

* [ ] Build the shape library sidebar (collapsible sections, search, live thumbnails)
* [ ] Fill sections: General, Flowchart, Basic, Arrows, UML, Entity Relation, Misc
* [ ] Drag a shape onto the canvas; click to insert at view center
* [ ] Dropping onto a container/swimlane makes the shape its child
* [ ] Add hover connection arrows (click to clone-and-connect, drag to connect)
* [ ] Connect by dragging from a shape's outline; support loose edges with free ends
* [ ] Drop a library shape on a hover arrow to insert and connect
* [ ] Edge editing: reconnect end points, drag/add/remove/clear waypoints, move edge label
* [ ] Show connection points on shapes with highlight
* [ ] Support default style for new shapes and edges (set/clear)
* [ ] Add the new-diagram sheet and empty state with Blank + templates (flowchart, org chart, ER, class, mind map, kanban)
* [ ] Test connect/reconnect, waypoints, drop into container, insert-and-connect, default styles
* [ ] Add a UI test: create two shapes from the library and connect them
* [ ] Milestone review: tests and security

M6 — Format inspector, arrange, layers

* [ ] Add `.inspector` with tabs that follow the selection (spec 3.5)
* [ ] Style tab: fill, stroke, opacity, rounded, shadow, quick-style swatches
* [ ] Text tab: font, size, bold/italic/underline, color, alignment, position, wrap, spacing, label background
* [ ] Edge tab: line style, width, color, routing, arrows and sizes
* [ ] Arrange tab: position, size, rotation, flip, z-order
* [ ] Diagram tab: background, grid size, page view, default edge style
* [ ] Support multi-selection editing with mixed values shown as "—"
* [ ] Add the Edit Style… sheet (raw style string)
* [ ] Add the Arrange menu (z-order, align ×6, distribute ×2)
* [ ] Add group/ungroup/remove from group, enter/exit group, collapse/expand
* [ ] Add the layers panel (add, rename, delete, reorder, show/hide, lock, move selection)
* [ ] Wire menu commands and shortcuts from spec 6.5 (⌘⇧F = to front)
* [ ] Test inspector → style keys, mixed values, group/ungroup positions, align/distribute, z-order, layers
* [ ] Milestone review: tests and security

M7 — SVG and export

* [ ] Import `.svg`: draw.io SVG (`content` attribute) opens editable; plain SVG becomes an image cell
* [ ] Check whether `NSImage` draws SVG on macOS 26, else rasterize via off-screen `WKWebView` and keep the SVG source
* [ ] Export `.drawio` (uncompressed default, Compressed checkbox, default from Settings)
* [ ] Export SVG (vector, embedded `<mxfile>` in `content`)
* [ ] Export PNG (1×/2×/3×, transparent or background, border)
* [ ] Export PDF (vector, Core Graphics)
* [ ] Export selection only or whole page
* [ ] Add Copy as image (⌘⇧C) and drag selection out as PNG
* [ ] Check exported SVG and compressed `.drawio` reopen in Disegno and draw.io (manual)
* [ ] Test `content` extraction, plain SVG → image cell, SVG reparse, compressed export round-trip
* [ ] Milestone review: tests and security

M8 — Refinement

* [ ] Add the minimap (floating glass panel, drag to navigate)
* [ ] Add Find (⌘F) over labels
* [ ] Add the Settings window (spec 6.4)
* [ ] Add Edit Data… for `<object>` cells
* [ ] Add scratchpad / custom library from selection
* [ ] Add accessibility: VoiceOver element per cell, Tab/⇧Tab cycling, control labels
* [ ] Meet performance targets (1,000 cells at 60 fps, opens in under 1 s; profile with Instruments)
* [ ] Read `.drawio.png` (embedded XML in `tEXt` chunk)
* [ ] Final rendering fidelity pass over the template corpus
* [ ] Milestone review: tests and security

M9 — Release packaging

* [ ] Build a Release `Disegno.app` (macOS 26+, Apple silicon, ad-hoc or local signing, sandbox on, no network, hardened runtime on, no `get-task-allow`)
* [ ] Install the built app into `/Applications/Disegno.app` and check it launches from there
* [ ] Script the build and install steps (`scripts/release.sh`) so they can be repeated
* [ ] Create `Disegno.dmg` with the app and an `/Applications` shortcut for drag-install
* [ ] Test the `.dmg` on a clean machine or account (mount, drag, first launch; Gatekeeper warning on unsigned builds is expected: right-click → Open)
* [ ] Document install steps for other Macs, including the quarantine workaround after downloading from iCloud (`xattr -dr com.apple.quarantine /Applications/Disegno.app`)
* [ ] Milestone review: tests and security

Later (out of v1, spec 10): automatic layouts, line jumps, math labels, more shape libraries, printing, tooltips/links, placeholders, sketch style, `.vsdx` import, iPad.
