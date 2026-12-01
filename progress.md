# Disegno — Progress

Legend: `[ ]` not started, `[~]` partially done, `[x]` done. Source: `spec.md` (v2). Work follows TDD (test first, then code). Each milestone ends with the milestone review (tests + security) before it is closed.

Status (1 Dec 2026): M0–M10 are built and committed up to M9; M10 is built and installed but not yet committed. 646 unit tests pass; the 7 UI tests passed before M10 and could not be re-run at the end (the Mac's display was unavailable). `/Applications/Disegno.app` and `dist/Disegno.dmg` contain the Claude helper. Open, all needing you: hands-on checks of M4–M8 (drag feel, panel layout, VoiceOver), opening exports in draw.io (M7), the `.dmg` on a clean Mac (M9) and a real Claude client (M10). Open by design: stencil libraries (M2, blocked), vector SVG export, enter/exit group, `add_page` for Claude. See `architecture.md` for how the code fits together.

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
* [x] Set the App Icon name in Build Settings (`AppIcon` set; icon drawn: blue squircle with a connected-boxes diagram)
* [x] Add Swift Testing and UI test targets with Host Application set and both in the scheme's test plan (unit and UI tests run and pass; the UI tests call `app.activate()`)
* [x] Copy draw.io's Apache 2.0 `LICENSE` into `Resources/NOTICE`
* [x] `git init` and make the first commit
* [x] Create the public GitHub repository `Disegno` and push (https://github.com/zakzc/Disegno, 30 Nov)
* [x] Milestone review: tests and security (30 Nov: sandbox on, no network entitlement, nothing sensitive tracked; UI tests run since, and the repository is pushed)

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
* [x] Check visually against draw.io on the bundled templates (flowchart, org chart, UML and ER renders checked by eye; no side-by-side with draw.io yet; UML/ER JS shapes and cloud/network icon sets show as unknown)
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
* [x] Try the running app with several real `.drawio` files (manual, done by you: "working good")
* [x] Test store CRUD, purge/restore, import success/failure, save back to original (success, moved file, missing file, bad bookmark), save as new version, zoom clamping/around point/fit, view-state restore, palette contrast
* [x] Add a UI test: create a diagram from the gallery and reopen it (`-inMemoryStore` keeps it out of the real library; both UI tests pass)
* [~] Milestone review: tests and security (30 Nov: 244 unit and 2 UI tests pass; import limited to file URLs, 100 MB, and the sandbox; save back confirmed and non-destructive; open: the manual check above, and thumbnails are drawn on the main thread, which may be slow for very large diagrams)

M4 — Selection and basic editing

* [x] Implement model operations (`ModelOperation`: add, remove, setGeometry, setStyle, setValue, setParent, setTerminals, reorder, batch) with exact inverses (`GraphModel.apply`, atomic batches)
* [x] Register every edit with `UndoManager` (`DiagramSession.perform`, gestures, `cancelGesture`; undo reaches the right page)
* [x] Implement hit-testing for shapes (by path, rotation and flip), edges, containers and swimlanes (labels and handles: handles done, label hit areas use the shape bounds)
* [x] Implement selection (click, Shift/⌘-click, rubber band, ⌘A, select none, select vertices/edges; first click in a group selects the group)
* [~] Draw the selection look (system accent handles, dashed multi-selection outline, rotation handle, guides, rubber band) (built, needs your eyes)
* [~] Move by drag with grid snapping, ⌥ to ignore; arrow keys (1 pt / grid) (logic tested; drag feel needs your check)
* [x] Show alignment guides while moving (edges and centers, within 5 screen points)
* [~] Resize with 8 handles; Shift keeps aspect; ⌥ from center; ⌥⇧ and ⌘⇧ arrows (logic tested; needs your check)
* [~] Rotate with handle; Shift snaps to 15° (logic tested; needs your check)
* [x] Connected edges follow moved/resized shapes (the router runs on every change)
* [x] Delete as in draw.io (⌫ leaves connected edges loose where they were, ⌘⌫ deletes them too)
* [~] In-place label editing (double-click, ↩, F2; Esc/⌘↩ to finish; rich text for HTML labels via `HTMLLabel.html`) (built; ⌘B/⌘I/⌘U use the text view's own shortcuts; needs your check)
* [x] Group undo/redo per gesture
* [~] Copy/cut/paste/duplicate (draw.io XML on the pasteboard, ids remapped, edges reconnected inside the pasted set; paste offset steps by the grid) (logic tested; pasteboard hookup needs your check)
* [~] Paste images and SVG from other apps as image cells (logic tested; pasteboard hookup needs your check)
* [~] Canvas context menu (cut, copy, paste, duplicate, delete, edit label, to front/back, select all) (built; right-click opens it, right-drag pans)
* [ ] Check: import a draw.io file, edit it, export `.drawio`, open it in draw.io (manual; export arrives in M7, Save as New Version works now)
* [x] Test model operations + undo/redo, hit-testing, snapping and guides, resize rules, delete with edges, copy/paste id remapping, the input controller
* [ ] Add a UI test: import a file, move a shape, undo, return to gallery, reopen (needs a file picker in UI tests; the automation session must be active)
* [~] Milestone review: tests and security (30 Nov–1 Dec: 379 unit tests pass; pasted XML goes through the same safe reader as imports; pasted images are decoded by `NSImage`, no network; open: the manual checks above)

M5 — Creating diagrams

* [x] Build the shape library sidebar (collapsible sections, search, live thumbnails per canvas palette; ⌥⌘S shows or hides it)
* [x] Fill sections: General, Flowchart, Basic, Arrows, UML, Entity Relation, Misc (all drawn with the native shapes; UML class/interface/lifeline and the ER entity are small composed groups; icon-style stencil shapes wait on the stencil decision)
* [x] Add the "Notes & Cards" preset section: post-it (yellow, pink, blue, green), card with title and body, kanban card, label/tag, callout box, banner, quote box, frame (spec 3.4a)
* [x] Keep built-in presets as `.drawio` snippets in `Resources/presets` and load them through `PresetLibrary`
* [x] Insert a preset by drag or click as a paste at that point: selected, first text in edit mode, one undo step (click and undo checked in a UI test; the drag path needs your hands)
* [x] Make frames: titled container with dashed outline and no fill, inserted behind, children move with it
* [~] Drag a shape onto the canvas; click to insert at view center (click verified; drag-and-drop needs your hands; successive clicks step down and right)
* [x] Dropping onto a container/swimlane makes the shape its child (innermost container wins; coordinates made relative)
* [~] Add hover connection arrows: click to clone-and-connect (verified in a UI test), drag to connect (logic tested; needs your hands)
* [~] Connect by dragging from a shape's connection arrow to another shape, a connection point or free space (loose edges done); dragging from the outline itself is not done
* [~] Drop a library shape on a hover arrow to insert and connect (logic tested: lands 60 pt beside the shape, one undo step; drop feel needs your hands)
* [~] Edge editing: reconnect end points, drag/add/remove/clear waypoints, move edge label (logic tested; dragging a connected edge bends it, double-click a bend removes it, Clear Waypoints in the context menu; needs your hands)
* [x] Show connection points on shapes with highlight (shown on the target while connecting)
* [x] Support default style for new shapes and edges (Edit > Set as Default Style / Clear Default Style; kept per diagram)
* [x] Add the new-diagram sheet and empty state with Blank + templates (flowchart, org chart, ER, class, mind map, kanban; templates open as infinite canvases)
* [x] Test connect/reconnect, waypoints, drop into container, insert-and-connect, default styles, presets (parse, render, insert = paste, drop onto frame, frame moves children)
* [x] Add a UI test: create a shape from the library and connect a copy of it (also covers the New Diagram sheet); all three UI tests pass
* [~] Milestone review: tests and security (1 Dec: 461 unit and 3 UI tests pass; library items and templates are bundled files, pasted or dropped text still goes through the safe reader; open: the hands-on checks above and the two undone items)

M6 — Format inspector, arrange, layers

* [~] Add `.inspector` with tabs that follow the selection (spec 3.5) (⌥⌘I or the toolbar button; shapes: Style/Text/Arrange, edges: Edge/Text/Arrange, nothing: Diagram, plus Layers; needs your eyes)
* [~] Style tab: fill, gradient, stroke, width, dashed/dotted, opacity, rounded, shadow, quick-style swatches (logic tested; layout needs your check)
* [~] Text tab: font, size, bold/italic/underline, color, alignment, position, wrap, spacing, label background (logic tested)
* [~] Edge tab: routing, width, color, dashed, rounded, start/end arrows and sizes (logic tested)
* [~] Arrange tab: position, size, rotation, flip, z-order, align/distribute, group buttons (logic tested)
* [~] Diagram tab: background, grid on/off and size, page view, default styles (grid size and page view are stored on the page; "default edge style" shows and clears, set it with Set as Default Style)
* [x] Support multi-selection editing with mixed values shown as "—" (`StyleValue.mixed`; bold/italic/underline toggle turns on for all)
* [~] Add the Edit Style… sheet (raw style string) (⌥⌘E, Arrange tab, context menu; one cell at a time)
* [~] Add the Arrange menu (z-order ×4, align ×6, distribute ×2, flip) (menu built; needs your check)
* [~] Add group/ungroup/remove from group, collapse/expand (⌘G, ⇧⌘U; collapse only sets the flag and hides children; "enter/exit group" is not done)
* [~] Add the layers panel (add, rename, delete, reorder, show/hide, lock, move selection, active layer) (⇧⌘L; locked layers can't be hit, selected or dropped into)
* [~] Add "Save Selection as Preset…" (Edit menu and context menu) and a "My Presets" sidebar section (spec 3.4a)
* [x] Rename and delete My Presets; store them as `.drawio` snippets in Application Support (`Disegno/Presets/`) (right-click a preset in the sidebar)
* [x] Wire menu commands and shortcuts from spec 6.5 (⌘⇧F = to front)
* [x] Test inspector → style keys, mixed values, group/ungroup positions, align/distribute, z-order, layers, saving and inserting My Presets, rename/delete, restart persistence (68 new unit tests and 1 UI test)
* [~] Milestone review: tests and security (1 Dec: 529 unit and 4 UI tests pass; presets are read through the safe reader, ids are limited to `my-*.drawio` inside the folder, names are cleaned to a slug, raw styles are plain text; open: your hands-on check of the panel and menus, and enter/exit group)

M7 — SVG and export

* [x] Import `.svg`: draw.io SVG (`content` attribute) opens editable; plain SVG becomes an image cell (`SVGImport`; the gallery's Import and drop accept `.svg`)
* [x] Check whether `NSImage` draws SVG on macOS 26, else rasterize via off-screen `WKWebView` and keep the SVG source (it does: tested by rendering an SVG image cell, so no web view is needed)
* [x] Export `.drawio` (uncompressed default, Compressed checkbox; the default from Settings arrives with the Settings window in M8)
* [~] Export SVG (embeds the `<mxfile>` in `content`, so it reopens editable; the picture inside is an embedded PNG, not vector paths: a native SVG writer would duplicate the renderer, so it is left as a later step)
* [x] Export PNG (1×/2×/3×, transparent or on the canvas background, border 0–200 pt)
* [x] Export PDF (vector, Core Graphics, one page the size of the content plus border)
* [x] Export selection only or whole page
* [~] Add Copy as image (⌘⇧C) (done: PNG on the pasteboard; dragging the selection out as PNG is not done)
* [ ] Check exported SVG and compressed `.drawio` reopen in Disegno and draw.io (manual)
* [x] Test `content` extraction, plain SVG → image cell, SVG reparse, compressed export round-trip (25 new unit tests, 1 UI test)
* [~] Milestone review: tests and security (1 Dec: 554 unit and 5 UI tests pass; SVG is parsed with external entities off and a test shows a `file://` entity is never read; `content` goes through the safe `.drawio` reader; exported size is capped by scale 1–8×, border 0–200 and a pixel limit; open: your manual reopen check in draw.io)

M8 — Refinement

* [x] Add the minimap (floating glass panel, drag to navigate) (`MinimapView`, `MinimapGeometry`; ⇧⌘O toggles it)
* [x] Add Find (⌘F) over labels (`GraphModel.find`, `FindBar`; matches labels and custom property values, Return/arrows step, view scrolls to the match)
* [x] Add the Settings window (spec 6.4) (`AppSettings`, `SettingsView`: palette, grid, page view, default font, snapping, hover arrows, export defaults; applies to new diagrams and open editors)
* [x] Add Edit Data… for `<object>` cells (`DataCommands`, `EditDataSheet`, ⇧⌘M; names are validated before they reach the XML)
* [x] Scratchpad / custom library from selection (moved to M6 as My Presets)
* [~] Add accessibility: VoiceOver element per cell, Tab/⇧Tab cycling, control labels (`AccessibilityDescriber`, `CanvasNSView.accessibilityChildren`, Tab cycling tested; not yet checked by hand with VoiceOver)
* [~] Meet performance targets (1,000 cells at 60 fps, opens in under 1 s; profile with Instruments) (open 0.08 s, hit test 0.2 ms, a 100% view 10 ms; everything zoomed out at once is about 28 ms, 35 fps; not profiled in Instruments)
* [x] Read `.drawio.png` (embedded XML in `tEXt` chunk) (`PNGImport`; also reads uncompressed `iTXt`; Import accepts `.png`)
* [~] Final rendering fidelity pass over the template corpus (every bundled template and preset loads cleanly and uses known shapes; `shape=table` added; no side-by-side check against draw.io)
* [~] Milestone review: tests and security (tests done; security review below, hands-on checks by the user still open)

M9 — Release packaging

* [x] Build a Release `Disegno.app` (macOS 26+, Apple silicon, ad-hoc signing, sandbox on, no network, hardened runtime on, no `get-task-allow`) (the script turns off Xcode's injected `get-task-allow` and turns on the hardened runtime; it stops if the checks fail)
* [x] Install the built app into `/Applications/Disegno.app` and check it launches from there (launched from `/Applications`)
* [x] Script the build and install steps (`scripts/release.sh`) so they can be repeated
* [x] Create `Disegno.dmg` with the app and an `/Applications` shortcut for drag-install (`dist/Disegno.dmg`, 3.3 MB, checksum verified, mounted and the app inside verifies)
* [ ] Test the `.dmg` on a clean machine or account (mount, drag, first launch; Gatekeeper warning on unsigned builds is expected: right-click → Open) (needs you: mounted and verified on this Mac only)
* [x] Document install steps for other Macs, including the quarantine workaround after downloading from iCloud (`README.md`)
* [~] Milestone review: tests and security (security done: sandbox on, no network, no `get-task-allow`, hardened runtime; open until the clean-machine test)

M10 — Claude integration

* [x] Run a spike: an unsandboxed helper connects to a Unix socket created by the sandboxed app (socket and token in the container, token file mode 0600); if it fails, switch to the watched-folder fallback and note it in the spec (worked on 1 Dec 2026 with no extra entitlement; `c.sock` sits in the container's `Data` folder to stay under the 103-byte path limit; noted in spec 3.9)
* [x] Add `createdByClaude` to `Diagram`, a badge on gallery cards, and a rule that Claude tools only see and touch these diagrams
* [x] Add the Settings switch "Allow Claude to connect" (off by default), a "Claude connected" indicator in the editor with a disconnect button, and a copy button for the `claude mcp add` command
* [x] Build the app side `ClaudeBridge`: socket listener, per-session token, message framing, size (10 MB), cell (2,000 per call) and rate limits (120 calls per 10 s)
* [x] Build the `disegno-mcp` helper (Swift command-line target, MCP over stdio: `initialize`, `tools/list`, `tools/call`) and embed it at `Contents/Helpers/disegno-mcp` (built by `scripts/release.sh` with `swiftc` from `DisegnoMCP/main.swift` plus the shared `MCPServer.swift` and `BridgeClient.swift`; not part of the Xcode project)
* [x] Implement the tools: `create_diagram`, `list_diagrams`, `open_diagram`, `get_diagram`, `update_diagram`, `list_presets`, `insert_preset`, `export_png`; no tool deletes a diagram (`update_diagram` has no `add_page` operation yet; pages come in through `create_diagram` XML)
* [x] Apply every tool call as one undoable step "Claude: …", live in an open editor and headless (saved) when the diagram is closed
* [x] Validate all input with the safe reader; invalid or oversized requests return a clear error and change nothing
* [x] Test the protocol and tools against an in-memory library: provenance rule, no delete, token required, limits, undo step per call, headless edit, `export_png` output (`ClaudeToolsTests`, `ClaudeBridgeTests`, `MCPServerTests`)
* [x] Test the socket end to end with a helper process in a temporary folder (the protocol and socket client run in the tests against a real socket; the built helper was also run by hand against the installed app: create, update, insert preset and export PNG all worked)
* [ ] Try it with a real Claude client (manual: add the server, ask for a diagram, let Claude look at the PNG and fix it) (needs you)
* [x] Document setup and safety in the README
* [x] Rebuild and reinstall the app and `.dmg` (rerun the M9 script) so they contain the helper, and check the helper path in the installed app (`scripts/release.sh` now builds, signs and embeds the helper)
* [~] Milestone review: tests and security (see the report; open until the real Claude client check)

Later (out of v1, spec 10): automatic layouts, line jumps, math labels, more shape libraries, printing, tooltips/links, placeholders, sketch style, `.vsdx` import, iPad.
