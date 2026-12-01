# **Spec: Disegno — Native Diagram Editor for macOS**

Version 2 of the spec (25 Nov 2026). The app is called **Disegno** (Italian for "drawing / design"). New in v2: all open questions from v1 answered (section 13). Diagrams now live in a Sereia-style library instead of Finder documents (section 3.1); `.drawio` export can be compressed (3.8); `default` and `light-dark()` colors follow the canvas palette (3.2). Update 1 Dec 2026: shape presets such as post-its, cards and frames (3.4a, Decisions 21–22). Update 1 Dec 2026: Claude integration over MCP, as the last milestone (3.9, Decisions 23–25).

## **1. Overview**

**Disegno** is a native macOS app (SwiftUI + AppKit where needed) for drawing diagrams on an **infinite canvas**. It keeps diagrams in a **Sereia-style library** (gallery, favorites, Recently Deleted), imports **`.drawio`** and **`.svg`** files, exports `.drawio`, SVG, PNG and PDF, and creates new diagrams from scratch or from templates. It works fully offline, with no account and no server.

**Target:** macOS 26+, Swift 6, SwiftUI, App Sandbox enabled. Same baseline as Sereia, so Liquid Glass is available for floating controls.

**Distribution:** local use only. No App Store, notarization, or paid developer account. No iCloud capability; the library is a local SwiftData store, and Import/Export move files in and out (as in Sereia).

**Project:** `~/Local/LocalCode/Disegno`, next to Sereia, with its own GitHub repository (like Sereia's).

**Reference project:** draw.io / diagrams.net (`github.com/jgraph/drawio`, v32.7.4, Apache 2.0). Disegno is a separate app that reads and writes the same file format. It does **not** reuse draw.io's JavaScript editor, name, or logo (draw.io is a registered trademark, and its README forbids implying affiliation).

**Look and feel:** the same Mac look as Sereia — content first, Freeform-like, system components, SF Symbols, Liquid Glass only on floating canvas controls (section 6).

## **2. Analysis of the draw.io repository**

What was learned from the repo and how it maps to Disegno.

### **2.1 Structure (`src/main/webapp/`)**

| **Folder / file** | **What it is** | **Use for Disegno** |
| --- | --- | --- |
| `mxgraph/src/model/` (`mxCell`, `mxGeometry`, `mxGraphModel`) | The data model: a tree of cells | Port the model to Swift structs (section 4.1) |
| `mxgraph/src/view/` (`mxGraph`, `mxGraphView`, `mxCellRenderer`, `mxEdgeStyle`, `mxStyleRegistry`) | Rendering, routing of edges | Reference for the native renderer and the edge routers |
| `mxgraph/src/shape/` (`mxRectangleShape`, `mxEllipse`, `mxRhombus`, `mxCylinder`, `mxSwimlane`, `mxStencil`, `mxMarker`, …) | Built-in shapes and arrowheads | Re-implement as Swift `Path` builders |
| `mxgraph/src/handler/` (`mxVertexHandler`, `mxEdgeHandler`, `mxConnectionHandler`, `mxRubberband`, `mxGuide`, `mxKeyHandler`, …) | Mouse/keyboard interaction: resize, connect, rubber band, snapping guides | Reference for the interaction layer (section 3.3) |
| `mxgraph/src/io/` (`mxCodec`, `mxModelCodec`) | XML read/write | Reference for the parser/serializer |
| mxgraph/src/util/mxUndoManager.js, `mxClipboard.js` | Undo and clipboard | Use the platform `UndoManager` and `NSPasteboard` instead |
| `js/grapheditor/` (`Graph.js`, `EditorUi.js`, `Actions.js`, `Menus.js`, `Format.js`, `Sidebar.js`, `Toolbar.js`) | The editor app: actions, menus, Format panel, shape sidebar | Feature list, menus, shortcuts (sections 3, 6.5) |
| `js/diagramly/` (`App.js`, `Pages.js`, `sidebar/Sidebar-*.js`, `vsdx/`, `graphml/`, cloud clients) | The full diagrams.net app: pages, 70+ shape libraries, importers, cloud storage | Pages yes; cloud and importers out of scope |
| `stencils/` (`basic`, `flowcharts`, `uml`, `network`, …) and `shapes/mx*.js` | Shape libraries: stencil XML and JS shapes | Bundle a curated set of stencil XML (section 3.4, license note in 9) |
| `templates/` (`basic`, `flowcharts`, `uml`, `software`, `network`, `tables`, …) | Starter diagrams as `.xml` + `.png` thumbnail | Bundle a few as templates (section 3.7) |
| `shortcuts.svg` | The keyboard shortcut sheet | Basis of section 6.5 |

### **2.2 The `.drawio` file format**

```
<mxfile host="..." version="..." compressed="false">
  <diagram id="..." name="Page-1">            <!-- one per page -->
    <mxGraphModel dx dygrid="1" gridSize="10" guides="1" tooltips="1" connect="1"
                  arrows="1" fold="1" page="1" pageScale="1" pageWidth="827"
                  pageHeight="1169" background="none" math="0" shadow="0">
      <root>
        <mxCell id="0"/>                       <!-- root -->
        <mxCell id="1" parent="0"/>            <!-- default layer -->
        <mxCell id="2" value="Start" style="rounded=1;whiteSpace=wrap;html=1;fillColor=#dae8fc;"
                vertex="1" parent="1">
          <mxGeometry x="40" y="40" width="120" height="60" as="geometry"/>
        </mxCell>
        <mxCell id="3" style="edgeStyle=orthogonalEdgeStyle;endArrow=classic;" edge="1"
                parent="1" source="2" target="4">
          <mxGeometry relative="1" as="geometry">
            <Array as="points"><mxPoint x="200" y="70"/></Array>
          </mxGeometry>
        </mxCell>
        <object id="5" label="Server" owner="ops">   <!-- custom data: wraps an mxCell -->
          <mxCell style="..." vertex="1" parent="1"><mxGeometry .../></mxCell>
        </object>
      </root>
    </mxGraphModel>
  </diagram>
</mxfile>
```

- **Compressed pages:** older files and templates store the `<diagram>` content as text: Base64 → raw Deflate (no zlib header) → URL-decode → `<mxGraphModel>` XML (`Graph.decompress` in `Graph.js`). Disegno reads both forms. It writes **uncompressed** by default (readable, diff-friendly) and **compressed** as an export option (section 3.8).
- **Layers** are the children of cell `0`. Cell `1` is the default layer.
- **Style** is a `key=value;` string. A bare first token (`ellipse;`, `rhombus;`) is a named style/shape. Unknown keys must be **kept on save** (round-trip, section 4.3).
- **Edges** have `source`/`target` cell ids, or `sourcePoint`/`targetPoint` when loose, plus waypoints in `Array as="points"`.
- **Labels** are plain text, or HTML when the style has `html=1`.
- **Page or infinite:** `page="0"` means no page boundary (infinite canvas). Disegno defaults to `page="0"`.
- Other root forms seen in the wild: a bare `<mxGraphModel>` (no `<mxfile>`), and `.drawio.svg` / `.drawio.png` files with the diagram embedded.

### **2.3 SVG files**

- **SVG exported by draw.io** has the whole `<mxfile>` in the `content` attribute of the root `<svg>` (see `EditorUi.js`, `svgRoot.setAttribute('content', …)`). Disegno reads it and opens the diagram **fully editable**.
- **Any other SVG** is opened as a single **image cell** on a new diagram (shape `image`, the SVG data inline as a `data:image/svg+xml` URI). It can be moved, resized, and annotated, but its inner paths are not editable. This is what draw.io does too: it inserts plain SVGs as embedded images (`EditorUi.createEmbedSvgData`).
- Disegno's own SVG export embeds the `<mxfile>` the same way, so its SVGs reopen as editable diagrams in Disegno and in draw.io.

### **2.4 Editor commands found (`Actions.js`, `Menus.js`)**

Grouped as in draw.io's menus. **Bold = v1**, the rest is later or out of scope (section 10).

- **File:** **new, open, save, saveAs, import, export**, pageSetup, print
- **Edit:** **undo, redo, cut, copy, paste, pasteHere, duplicate, delete, selectAll, selectNone, selectVertices, selectEdges, editStyle**, editData, editLink, editTooltip, lockUnlock, copySize/pasteSize, findReplace
- **View:** **zoomIn, zoomOut, resetView (100%), fitWindow, grid, guides, format panel, shape sidebar, outline (minimap), layers**, pageView, connectionArrows, connectionPoints, rulers
- **Arrange:** **toFront, toBack, bringForward, sendBackward, align (left/center/right/top/middle/bottom), distribute (horizontal/vertical), group, ungroup, removeFromGroup**, rotation, flip, layout (tree, circle, organic)
- **Format (style):** **fillColor, strokeColor, fontColor, gradient, opacity, shadow, rounded, dashed/dotted, stroke width, font family/size/bold/italic/underline, text alignment, edge style (straight, orthogonal, elbow, curved), arrowheads (classic, block, open, oval, diamond, none), removeFormat, setAsDefaultStyle**
- **Edge editing:** **addWaypoint, removeWaypoint, clearWaypoints**, bundle/unbundle
- **Containers:** **enterGroup, exitGroup, collapse, expand** (swimlanes and containers)
- **Extras:** editDiagram (raw XML), autosave, math, plugins

### **2.5 Interaction model (from `shortcuts.svg` and the handlers)**

- Hover a shape → four blue **connection arrows**. Click one to clone-and-connect; drag one to connect to another shape.
- Drag from the shape sidebar onto the canvas; drop onto a shape's arrow to insert-and-connect.
- **Rubber-band** selection on empty canvas; Shift/⌘-click toggles selection.
- **Snapping guides** while moving (align to other shapes), grid snapping, Alt to ignore the grid.
- Double-click / Enter / F2 edits the label; Esc stops editing.
- Arrow keys move by 1 pt, Shift+arrow by the grid size; ⌥⇧+arrow resizes.
- Space+drag or right-drag pans; wheel scrolls; ⌘/pinch zooms.

## **3. Core Features (v1)**

### **3.1 Library and files (Sereia-style)**

- **Library:** diagrams live in the app, in a local SwiftData store, as in Sereia. Each diagram holds the full `.drawio` XML (all pages), so a library item is exactly a `.drawio` file plus app metadata (title, dates, favorite, thumbnail, view state).
- **Gallery (home):** a grid or list of cards with thumbnail, title, and modified date; sidebar with All, Favorites, Recently Deleted; search (title and labels) and sort (modified, created, name); card context menu (Open, Rename, Duplicate, Favorite, Export, Delete); empty state with "Create your first diagram" and the template picker (section 3.7). Same look and code patterns as Sereia's gallery.
- **Recently Deleted:** kept 30 days, purged at launch; Restore, Delete Permanently, Delete All.
- **Import:** File > Import (⌘O), drag files onto the gallery, or "Open With > Disegno" in Finder. Reads `.drawio`, `.xml` (draw.io XML), `.drawio.svg`, and `.svg`. Each import adds a **copy** to the library and opens it. The source file is only written when you choose **File > Save Back to Original** (after a confirmation), or **Save as New Version** (writes a new `.drawio` file and leaves the source alone). Disegno remembers the source with a security-scoped bookmark; if the bookmark is stale or the file is gone, it asks you to pick the file again.
- **Export:** `.drawio` (uncompressed, or compressed as an option), SVG, PNG, PDF (section 3.8).
- **Multiple pages** (draw.io `<diagram>` elements): tabs at the bottom of the editor as in draw.io; add, rename, duplicate, reorder, delete.
- **New diagram:** a blank infinite canvas, or a template (section 3.7).
- **Autosave** on every change, as in Sereia; `modifiedAt` updates on edit.
- **Never lose data:** a file that fails to parse adds nothing to the library, and the error says what failed. Unknown XML (attributes, style keys, cell types) is preserved through edits and export.

### **3.2 Infinite canvas**

- No page boundary by default (`page="0"`). The scroll area grows with the content in every direction.
- **Zoom** 5%–800%: ⌘+ / ⌘− / ⌘0 (100%) / ⌘9 (fit), pinch, ⌘-scroll. Percentage readout in the floating zoom capsule.
- **Pan:** two-finger scroll, Space+drag, middle- or right-drag. Hand cursor while panning.
- **Dotted grid** (Sereia style), toggle with a grid button; grid size from the file (`gridSize`, default 10).
- **Canvas palettes:** Sereia's four, with the same colors and buttons: Dark, Light, Solarized, Sepia (top-center glass group, with the grid button after a divider). Remembered per diagram; a new diagram follows the Mac's appearance; Settings can set a fixed default. The file's own `background` attribute is kept and used for exports with a background.
- **Light and dark colors (now, in v1):** diagram colors written as `default` or `light-dark(light, dark)` (newer draw.io files) resolve to their dark variant on Dark and Solarized, and to their light variant on Light and Sepia. Explicit colors (`#000000`) are drawn as written. Selection handles, guides, and connection arrows use system colors that work on all four palettes.
- **Interface:** windows, sidebar, inspector, menus, and floating controls follow the system Light/Dark appearance, as in Sereia.
- **Minimap** (draw.io "Outline"): a small floating glass panel showing the whole diagram and the visible rectangle; drag to navigate.
- View state (zoom, scroll, current page, palette, grid) saved per diagram in the library, not in the `.drawio` XML (as in Sereia).

### **3.3 Editing**

- **Create shapes:** drag from the shape library; click a library shape to add it at the center of the view. No single-letter quick-add keys (Decision 13).
- **Select:** click, Shift/⌘-click, rubber band, ⌘A, select vertices/edges.
- **Move:** drag; arrow keys (1 pt), Shift+arrow (grid step). Snap to grid and to **alignment guides** (edges and centers of nearby shapes). ⌥ while dragging ignores snapping.
- **Resize:** 8 handles; Shift keeps aspect ratio; ⌥ resizes from the center.
- **Rotate:** rotation handle; Shift snaps to 15°.
- **Connect:** hover arrows / drag from a shape's edge to another shape; connection points (`constraint` / `exitX`/`entryX`) are kept and respected.
- **Edges:** straight, orthogonal (auto-routed), elbow, curved; drag waypoints; add/remove waypoints; arrowheads at each end; label on the edge.
- **Labels:** double-click or Enter to edit in place; plain text and basic rich text (bold, italic, underline, color, size, line breaks). HTML labels from files are rendered (section 5.3).
- **Groups and containers:** group/ungroup; swimlanes and containers move their children; collapse/expand.
- **Z-order:** to front/back, forward/backward.
- **Align and distribute** for a multi-selection.
- **Copy/paste** within and between diagrams (as draw.io XML on the pasteboard, so paste works into draw.io too) and paste images/SVG from other apps as image cells.
- **Undo/redo** for every change, grouped per gesture.
- **Duplicate** (⌘D) offsets the copy by the grid size.
- **Delete (draw.io behavior):** ⌫ deletes the selection; edges connected to a deleted shape stay as loose edges with free ends. ⌘⌫ ("Delete All") also deletes the connected edges.

### **3.4 Shape library (sidebar)**

- Left sidebar with collapsible sections and a search field, like draw.io's Sidebar but in a Mac `List`.
- **v1 sections:** General (rectangle, rounded rectangle, ellipse, rhombus, triangle, hexagon, parallelogram, cylinder, cloud, actor, document, process, text, note, image, swimlane, container, line/arrow), Flowchart, Arrows, Basic, UML (class, interface, package, actor, lifeline), Entity Relation (tables), Misc. Each item shows a live thumbnail drawn by the same renderer.
- Shapes from draw.io **stencil XML** (`stencils/*.xml`) are drawn by a native stencil interpreter (`mxStencil` port), so more libraries can be added by dropping in XML files.
- **My Presets:** the user can save a selection as a custom library item (see 3.4a, M6).

### **3.4a Shape presets (notes, cards, frames)**

Ready-made, styled items next to the plain shapes, for things people draw all the time. A preset is a shape (or a small group of shapes) with its style, size and starting text already set.

- **Sidebar section "Notes & Cards"**, with live thumbnails like every other section:
  - **Post-it** in yellow, pink, blue and green: a square note with a soft shadow, wrapped text, top-left aligned.
  - **Card** with a title bar and a body.
  - **Kanban card**: a card with a colored stripe, a title and a small tag.
  - **Label / tag**: a small rounded pill.
  - **Callout box**.
  - **Banner**: a wide colored bar with centered bold text.
  - **Quote box**: a bar on the left with italic text.
  - **Frame**: a container with a title, a dashed outline and no fill, put behind other shapes. Shapes dropped into it become its children and move with it (like a swimlane, without the header fill).
- **Inserting:** drag a preset onto the canvas, or click it to insert it at the center of the view. This works exactly like a paste at that point (same id remapping, one undo step). The new item is selected and its first text opens for editing. Dropping onto a container or frame makes the item its child.
- **Format:** a preset is a small draw.io XML snippet (`<mxGraphModel>`) kept as a `.drawio` file in `Resources/presets/`, so it uses the same clipboard code, renderer and thumbnails as everything else. Colors are written explicitly, so a yellow post-it stays yellow on every canvas palette. Notes sit straight; there is no tilt.
- **My Presets (M6):** "Save Selection as Preset…" (Edit menu and canvas context menu) saves the selected shapes under a name in a **My Presets** section at the top of the sidebar. They can be renamed and deleted. They are stored as `.drawio` snippets in the app's Application Support folder (`Disegno/Presets/`), local only, never in iCloud.

### **3.5 Format inspector**

The draw.io "Format" panel, as a right-side SwiftUI `inspector`, toggled with ⌘⌥I (same as Sereia's code panel). Tabs follow the selection:

- **Style** (shapes): fill (color, gradient, none), stroke (color, width, dashed/dotted), opacity, rounded, shadow, quick style swatches (draw.io's preset palette).
- **Text:** font family, size, bold/italic/underline, color, alignment (horizontal/vertical), position, wrap, spacing, label background.
- **Arrange:** position, size, rotation, z-order, align/distribute, group, flip.
- **Edge** (edges): line style, width, color, routing (straight/orthogonal/elbow/curved), start/end arrow and size, line jumps (later).
- **Diagram** (nothing selected): background, grid on/off and size, page view on/off, default edge style.
- **Edit Style…:** a raw style-string editor (draw.io `editStyle`) for anything the inspector doesn't cover.
- **Edit Data…** (custom properties of `<object>` cells): later (M8).

### **3.6 Layers**

- A floating or inspector panel listing layers (children of cell 0): add, rename, delete, reorder, show/hide, lock. Move selection to a layer.

### **3.7 Templates**

- New-diagram sheet (and the gallery's empty state) with a small set of templates taken from draw.io's `templates/` (flowchart, org chart, ER diagram, class diagram, mind map, kanban) plus "Blank". Bundled with the Apache 2.0 notice.

### **3.8 Export**

- **`.drawio`:** uncompressed XML by default, with a **Compressed** checkbox in the export panel (pages stored as Base64 + Deflate, as older draw.io versions write). The default is set in Settings.
- **SVG** (with the `<mxfile>` embedded in `content`, so it reopens editable), **PNG** (scale 1×/2×/3×, transparent or with background, optional embedded XML later), **PDF** (vector, via Core Graphics).
- Export the selection or the whole page; border padding.
- **Copy as image** (⌘⇧C) and drag-out of the selection as PNG.

### **3.9 Claude integration (MCP)**

Claude (Claude Code or Claude Desktop) can make diagrams in Disegno, the way the Figma and draw.io integrations work. It is the last feature of the app (M10).

- **How it connects:** Disegno ships a small command-line helper, `disegno-mcp`, inside the app bundle. Claude starts it as an **MCP server** over stdio (`claude mcp add disegno -- /Applications/Disegno.app/Contents/Helpers/disegno-mcp`; Settings shows the exact command to copy). The helper talks to the running app through a **Unix domain socket** in the app's container folder, so the app needs **no network entitlement** and nothing leaves the Mac. A first spike (M10) must prove that an unsandboxed helper can reach a socket created by the sandboxed app. If it cannot, the fallback is a **watched folder** (the helper writes command files, the app answers with result files), still without network.
- **Switch and indicator:** Settings has "Allow Claude to connect", **off by default**. While a client is connected the editor toolbar shows a "Claude connected" indicator with a button to disconnect. A fresh random token is created each time the switch is turned on, stored in a file readable only by the user next to the socket, and required in every message.
- **What Claude can do (tools):**
  - `create_diagram(title, xml)` makes a new diagram from draw.io XML (the format Claude writes best) and shows it in the gallery. Pages are supported.
  - `list_diagrams` lists only the diagrams Claude created.
  - `open_diagram(id)` opens one of them in the app.
  - `get_diagram(id)` returns its draw.io XML and a short summary (pages, shape and edge counts, labels).
  - `update_diagram(id, operations | xml)` adds shapes and edges, sets labels, styles and geometry, moves cells, removes cells, adds pages, and inserts presets (3.4a) or whole XML fragments.
  - `list_presets` and `insert_preset` use the Notes & Cards presets.
  - `export_png(id, page, scale)` returns an image, so Claude can look at its own result and fix it, like a Figma screenshot.
- **What Claude cannot do:** it **cannot delete diagrams** (there is no such tool), and it **cannot read or change diagrams it did not create**. Diagrams you made or imported are invisible to it. It can remove shapes and edges inside its own diagrams, because that is editing. (Editing your own diagrams is out of scope for now; copy the content into a new diagram if you want Claude to work on it.)
- **Provenance:** a diagram created by Claude is marked `createdByClaude` and gets a small badge in the gallery. You can edit these diagrams yourself like any other; the mark only decides what Claude may touch.
- **Edits are normal edits:** every tool call goes through the same model operations as your own edits (spec 4.1), so it is **one undo step**, named "Claude: …", and it appears live if the diagram is open. If the diagram is not open, the edit is applied and saved in the library without opening it. Your own edits and Claude's can interleave; undo works on whichever came last.
- **Limits and validation:** messages up to 10 MB, at most 2,000 cells per call, a simple rate limit; all XML goes through the same safe reader as imports (no external entities, decompression capped); anything invalid returns a clear error and changes nothing.

## **4. Data Model**

### **4.1 Swift types (port of mxGraph, as plain value types)**

```
Diagram  (SwiftData @Model, the library item — like Sereia's MermaidDiagram)
  id: UUID
  title: String
  xml: String                           // the full .drawio (<mxfile>) XML, uncompressed; external storage so the gallery stays light
  createdAt, modifiedAt: Date
  isFavorite: Bool
  createdByClaude: Bool                 // made through the Claude integration (3.9); only these may be touched by Claude
  deletedAt: Date?                      // Recently Deleted; purged after 30 days
  zoom, panX, panY: Double
  currentPageID: String?
  canvasBackground: String              // dark | light | solarized | sepia
  showsGrid: Bool
  thumbnail: Data?                      // small PNG, external storage
  sourceBookmark: Data?                 // security-scoped bookmark of the imported file, for Save Back to Original
  sourceFileName: String?

DiagramFile                  // the parsed .drawio content of one Diagram
  pages: [DiagramPage]
  attributes: [String: String]          // mxfile attributes, kept as-is

DiagramPage
  id, name: String
  model: GraphModel
  extraAttributes: [String: String]     // mxGraphModel attributes (grid, page, background, …)

GraphModel
  cells: [String: Cell]                 // by id
  rootID: String                        // "0"
  childOrder: [String: [String]]        // parent id → ordered child ids (z-order)

Cell
  id: String
  parent: String?
  value: CellValue                      // .text(String) or .object(label, attributes)
  style: Style
  kind: .vertex | .edge | .layer | .root
  geometry: Geometry?
  source, target: String?               // edges
  collapsed, visible, connectable: Bool
  unknownAttributes: [String: String]   // round-trip

Geometry
  x, y, width, height: Double
  relative: Bool
  points: [CGPoint]                     // edge waypoints
  sourcePoint, targetPoint: CGPoint?
  offset: CGPoint?
  alternateBounds: CGRect?

Style                                   // ordered key/value list, keeps unknown keys and order
  baseName: String?                     // "ellipse", "rhombus", "text", …
  entries: [(key: String, value: String)]
```

- One `@Observable` `DiagramEditor` per open diagram owns the parsed `DiagramFile`, the current page, the selection, and the `UndoManager`. It writes the XML back to its `Diagram` after each change (debounced), which is the autosave.
- All edits go through a small set of **model operations** (add, remove, setGeometry, setStyle, setValue, setParent, setTerminal, reorder), each registering its own inverse with the `UndoManager`. This replaces `mxGraphModel`'s change/codec machinery.
- Rendering never mutates the model; derived data (absolute bounds, routed edge points) is computed, not stored (Sereia convention).

### **4.2 Styles**

- Parse `key=value;` strings into `Style`; resolve defaults per shape (draw.io's default stylesheet values for `fillColor`, `strokeColor`, `fontSize`, etc.).
- Colors: `#RRGGBB`, `none`, `default`, and `light-dark(light, dark)`. `default` and `light-dark` resolve against the canvas palette (section 3.2) in v1.

### **4.3 Round-trip rule**

Opening and saving a file without edits must give back an equivalent diagram in draw.io: same cells, ids, geometry, styles (including unknown keys), values, and pages. Formatting/whitespace may differ; compression follows the export option. This is the main regression test (section 8).

## **5. Rendering**

### **5.1 Approach**

- **Native rendering** with SwiftUI `Canvas` (Core Graphics underneath), driven by the model. No `WKWebView` for the diagram itself. Reasons: Mac feel, performance, no JS bridge, direct hit-testing. (Rejected alternative: embed draw.io's own JS editor in a web view — faster to build but it would be draw.io with a Mac frame, not a native app.)
- The canvas view is an `NSViewRepresentable` hosting an `NSView` (or `NSScrollView` document view) for precise mouse, trackpad, keyboard, cursor, and accessibility handling, as Sereia's `CanvasInteractionView` does. Drawing inside uses Core Graphics.
- Only cells intersecting the visible rect are drawn; bounds are cached per render pass.

### **5.2 Shapes**

- **Built-in (Swift `Path` builders):** rectangle, rounded rectangle, ellipse, double ellipse, rhombus, triangle, hexagon, parallelogram, trapezoid, cylinder, cloud, actor, document, process, step, card, callout, note, swimlane, image, text, line, arrow.
- **Stencils:** a port of `mxStencil` that reads stencil XML (`<shape><foreground><path><move/><line/><curve/>…`) and draws it scaled to the cell bounds.
- **Unknown shape names** fall back to a rectangle with a small marker, and the style is kept, so nothing is lost on save.
- **Markers (arrowheads):** classic, classicThin, block, blockThin, open, openThin, oval, diamond, diamondThin, none; filled or hollow (`endFill`).
- **Edge routers:** straight, `orthogonalEdgeStyle` (port of `mxEdgeStyle.OrthConnector`), `elbowEdgeStyle` (`ElbowConnector`), `entityRelationEdgeStyle`, curved (`curved=1`), loop for self-edges.
- **Effects:** fill, gradient, opacity, dashed patterns, rounded corners (`arcSize`), shadow, rotation, flipH/flipV.

### **5.3 Text**

- Plain labels: `NSAttributedString` with the style's font, size, color, alignment, wrapping, spacing.
- HTML labels (`html=1`): convert the common subset (`<b> <i> <u> <br> <font color/size/face> <span style> <div> <p> <ul>/<li>`, entities) to `NSAttributedString` with a small converter. `NSAttributedString(html:)` is a fallback only, because it's slow and runs WebKit. Unsupported tags show as plain text, and the original HTML is kept on save.
- Math labels (`math=1`, LaTeX): out of scope for v1; shown as raw text.

### **5.4 SVG input**

- draw.io SVGs: extract `content`, then parse as `.drawio`.
- Plain SVGs: shown as an image cell. Drawing an SVG natively needs a check on macOS 26 (whether `NSImage` can load SVG data directly). If not, rasterize it once at high resolution in an off-screen `WKWebView` (the Sereia renderer pattern) and keep the original SVG data in the cell for saving and export.

## **6. UI Design**

### **6.1 Principles**

Same as Sereia: Mac-native window, toolbar, sidebar and inspector; SF Symbols; system colors; light and dark mode; content first; Liquid Glass only for floating canvas controls; Reduce Transparency/Motion respected.

### **6.2 Window layout**

```
┌──────────────────────────────────────────────────────────────────────────┐
│ ● ● ●  ‹ Gallery  [≡]  Diagram title   [+Shape][Connect][Text] … [Format] │  toolbar
├────────────┬───────────────────────────────────────────────┬────────────┤
│ 🔍 Search   │   · · · · · · · · · · · · · · · · · · · ·     │ Style│Text │
│ ▾ General  │   ·     ┌──────┐        ┌──────┐         ·     │ │Arrange   │
│  ▭ ◯ ◇ △  │   ·     │Start │──────▶ │ Step │         ·     │ Fill  ■    │
│ ▸ Flowchart│   ·     └──────┘        └──────┘         ·     │ Line  ■ 1pt│
│ ▸ UML      │   ·  [Light Dark Solar Sepia | ⊞]        ·     │ Opacity ━━ │
│ ▸ ER       │   ┌minimap┐                  ┌───────────┐     │ Shadow ☐   │
│ ▸ Arrows   │   └───────┘                  │ − 100% + ⤢│     │            │
├────────────┴──┬──────────────────────────────────────┴────┴────────────┤
│ Page-1 │ Page-2 │ +                                                     │  page tabs
└──────────────────────────────────────────────────────────────────────────┘
```

- **Sidebar** (`NavigationSplitView`, collapsible): shape library (section 3.4).
- **Canvas:** fills the center; hidden toolbar background so it reaches the edge (as in Sereia).
- **Floating controls (Liquid Glass, `GlassEffectContainer`):** zoom capsule bottom right (−, %, +, Fit, 100%); canvas palette + grid group top center (Sereia's group, reused); minimap bottom left; layers popover.
- **Inspector** (`.inspector`): Format panel (section 3.5).
- **Page tabs:** a thin bar at the bottom, draw.io style, with a context menu (rename, duplicate, delete, move).
- **Gallery:** the home view, as in Sereia (section 3.1); opening a card shows the editor below.
- **Toolbar:** back to Gallery, sidebar toggle, title (editable, with a menu for Rename, Duplicate, Export), undo/redo, insert menu (shape, text, image, link), connector style menu, zoom menu, arrange menu, Format toggle, Share/Export.
- **Context menu on the canvas** mirrors draw.io's: cut/copy/paste/duplicate/delete, edit label, edit style, to front/back, group/ungroup, add/clear waypoints, select all.

### **6.3 Selection look**

- Selection: system accent color handles (8 resize squares, rotation handle), dashed accent outline for multi-selection.
- Connection arrows on hover: small accent-tinted chevrons on each side.
- Alignment guides: thin accent lines while dragging.
- Drop target highlight: accent outline on containers and connectable shapes.

### **6.4 Settings**

- General: default canvas palette (Dark, Light, Solarized, Sepia, or follow the system appearance), grid on/off and size, page view default (off = infinite), default font.
- Editing: snap to grid, snap to guides, connection arrows on hover.
- Export defaults: format, scale, background, border, compressed `.drawio` on/off (off by default).

### **6.5 Menus and shortcuts**

Standard macOS menus (File, Edit, View, Arrange, Format, Window, Help). Shortcuts follow draw.io's sheet, mapped to Mac conventions (Ctrl → ⌘):

| **Action** | **Shortcut** |
| --- | --- |
| New / Import | ⌘N / ⌘O |
| Export | ⌘E |
| Undo / Redo | ⌘Z / ⌘⇧Z |
| Cut / Copy / Paste / Duplicate | ⌘X / ⌘C / ⌘V / ⌘D |
| Delete / Delete with connections | ⌫ / ⌘⌫ |
| Select all / none / vertices / edges | ⌘A / ⌘⇧A / ⌘⇧I / ⌘⇧E |
| Edit label / stop editing | ↩ or F2 / Esc or ⌘↩ |
| Bold / Italic / Underline (in label) | ⌘B / ⌘I / ⌘U |
| Group / Ungroup | ⌘G / ⌘⇧U |
| To front / To back | ⌘⇧F / ⌘⇧B |
| Zoom in / out / 100% / fit | ⌘+ / ⌘− / ⌘0 / ⌘9 (⌘⇧H fit as in draw.io) |
| Toggle grid | ⌘⇧G |
| Toggle Format inspector / sidebar / layers / minimap | ⌘⌥I / ⌘⌥S / ⌘⇧L / ⌘⇧O |
| Edit style | ⌘⌥E |
| Find | ⌘F |
| Move 1 pt / grid step | arrows / ⇧ arrows |
| Resize 1 pt / grid step | ⌥⇧ arrows / ⌘⇧ arrows |
| Previous / next page | ⌘⇧PgUp / ⌘⇧PgDn |
| Copy as image | ⌘⇧C |

draw.io's shortcuts win for now (Decision 15): ⌘⇧F is "to front" (it is full screen in Sereia), and full screen stays on the system ⌃⌘F.

### **6.6 Accessibility**

VoiceOver element per cell ("Rectangle, Start, connected to Step"), keyboard-only selection (Tab/⇧Tab cycles cells as in draw.io), labels on all controls, sufficient contrast, Reduce Transparency/Motion.

## **7. Architecture**

### **7.1 Code structure**

```
DisegnoApp.swift                 // App, WindowGroup, SwiftData container, Settings, Commands
Models/
  DiagramFile.swift                // DiagramFile, DiagramPage
  GraphModel.swift                 // GraphModel, Cell, Geometry
  Style.swift                      // parse, serialize, defaults
  Diagram.swift                    // SwiftData library item
  DiagramEditor.swift              // @Observable editor state, selection, model operations + undo
  CanvasBackground.swift           // palette table (from Sereia) + light/dark color resolution
Services/
  DiagramStore.swift               // CRUD, Recently Deleted, purge (from Sereia)
  ThumbnailService.swift           // renders a fitted thumbnail with the native renderer
  PresetLibrary.swift              // built-in presets (Resources/presets) and My Presets (Application Support)
  ClaudeBridge/                    // Unix socket server, token, JSON messages, tool handlers (3.9)
  ImportService.swift              // .drawio/.xml/.svg → new Diagram (copy), errors
IO/
  DrawioReader.swift               // XMLDocument → DiagramFile (handles compressed pages)
  DrawioWriter.swift               // DiagramFile → XML (uncompressed or compressed)
  DrawioCompression.swift          // base64 + raw inflate/deflate (Compression framework, COMPRESSION_ZLIB is raw deflate)
  SVGImporter.swift                // content attribute or image cell
  Exporter.swift                   // SVG, PNG, PDF
  FileTypes.swift                  // UTTypes, FileDocument wrappers for fileExporter
Rendering/
  ShapeRegistry.swift              // shape name → path builder
  Shapes/*.swift                   // built-in shapes
  StencilShape.swift               // mxStencil port
  Markers.swift                    // arrowheads
  EdgeRouter.swift                 // straight, orthogonal, elbow, ER, curved, loop
  LabelRenderer.swift              // plain + HTML subset → NSAttributedString
  CellRenderer.swift               // draws one cell into a CGContext
  HitTesting.swift                 // point → cell / handle
Views/
  Gallery/…                        // GalleryView, DiagramCard, Recently Deleted (from Sereia)
  Editor/EditorView.swift          // split view: shape sidebar, canvas, inspector, page tabs
  Canvas/CanvasView.swift          // NSViewRepresentable
  Canvas/CanvasNSView.swift        // drawing, mouse, keyboard, scroll, zoom
  Canvas/Interaction/*.swift       // move, resize, rotate, connect, rubber band, guides, label editing
  Canvas/FloatingControls.swift    // zoom capsule, palette+grid group (from Sereia)
  Canvas/Minimap.swift
  Sidebar/ShapeLibraryView.swift
  Inspector/FormatInspector.swift  // Style, Text, Arrange, Edge, Diagram tabs
  Inspector/StyleEditorSheet.swift
  Pages/PageTabBar.swift
  Layers/LayersPanel.swift
  Templates/NewDiagramSheet.swift
  SettingsView.swift
Resources/
  stencils/*.xml                   // curated draw.io stencils (Apache 2.0)
  templates/*.drawio               // curated templates
  presets/*/*.drawio               // built-in shape presets: Notes & Cards (3.4a)
  NOTICE                           // Apache 2.0 attribution for draw.io assets
```

Conventions (from Sereia): `@Observable` instead of Combine, async/await, Swift Testing, no nested ternaries, no stored derived data.

### **7.2 File types**

- Imported UTIs: `.drawio` (declared as an imported type conforming to `public.xml`, matching draw.io Desktop's identifier if it has one), `public.svg-image`. `CFBundleTypeRole` Viewer/Editor with `LSHandlerRank` **Alternate**, so Disegno appears in "Open With" but does **not** become the default app for `.drawio` (Decision 16; you can change that in Finder yourself).
- Export uses `fileExporter` with the `.drawio`, SVG, PNG, and PDF types.

### **7.3 Compression**

- Decompress: Base64 decode → raw inflate (`Compression` framework, `COMPRESSION_ZLIB` = raw DEFLATE) → `removingPercentEncoding`.
- Compress (export option): XML → percent-encode (as `encodeURIComponent`) → raw deflate → Base64, written as the text of each `<diagram>`, with `compressed="true"` on `<mxfile>`.

## **8. Testing**

Every relevant element has tests (Swift Testing for unit tests, XCUIAutomation for UI). "Relevant" means logic that can be wrong without it being visible: parsing, serialization, geometry, routing, model operations, undo. Plain SwiftUI layout is checked by hand.

- **I/O (M1):** `Style` parse/serialize (order, unknown keys, bare base name, empty values); compression (decode real draw.io compressed pages, reject bad Base64/Deflate without crashing); reader (plain and compressed pages, bare `<mxGraphModel>`, `<object>` wrappers, waypoints, terminal points, dangling ids reported, not crashing); writer output reparses to the same model.
- **Round-trip corpus (M1):** every `templates/**/*.xml` from the draw.io repo, bundled in the test target, opens → saves → reopens with the same cells, ids, styles, values, geometry, and pages.
- **Geometry and rendering logic (M2):** absolute bounds with nested parents and relative geometry; perimeter points (rectangle, ellipse, rhombus, triangle); edge routers (straight, orthogonal, elbow, entity-relation, loop) on fixed inputs; marker geometry; stencil interpreter on small stencil XML; HTML label subset → attributed string; unknown shape fallback.
- **Navigation (M3):** zoom clamping (5%–800%), zoom around a point, fit, view-state save/restore, palette contrast (from Sereia).
- **Editing (M4–M6):** each model operation and its undo/redo; hit-testing (shape, edge, label, handle); grid snapping and alignment guides; resize with aspect/center; delete with connected edges; copy/paste XML on the pasteboard (ids remapped, edges reconnected inside the pasted set); grouping/ungrouping keeps absolute positions; align/distribute; z-order; layer operations; inspector edits write the right style keys; mixed values in multi-selection.
- **Presets (M5–M6):** every built-in preset parses, renders and gets a thumbnail; inserting equals pasting (new ids, one undo step, selected, first text in edit mode); dropping onto a frame or container sets the parent and relative position; a frame moves its children; saving a selection as a preset and inserting it gives the same cells; rename and delete; user presets survive a restart.
- **Library (M3):** store CRUD, duplicate, favorite, Recently Deleted and the 30-day purge, restore; import adds a copy on success and nothing on failure; view state saved per diagram.
- **Colors (M2):** `default` and `light-dark()` resolve correctly on each of the four palettes; explicit colors unchanged.
- **SVG and export (M7):** `content` attribute extraction; plain SVG → image cell; exported SVG reparses to the same diagram; compressed `.drawio` export decompresses to the same model and opens in draw.io.
- **UI tests:** create a diagram from the gallery, import a file, create a shape, connect two shapes, undo, save, reopen.
- **Manual checks per milestone** listed in `progress.md` (visual fidelity against draw.io, feel of interactions).

## **9. Non-Functional Requirements**

- **Performance:** 1,000 cells pan/zoom at 60 fps on Apple silicon; open a 1,000-cell file in under 1 s.
- **Reliability:** a failed import adds nothing and never touches the source; autosave on every change and on quit; unknown content preserved.
- **Privacy:** no network access at all; sandboxed; user-selected file read/write entitlement only. The Claude integration uses a local Unix socket in the app's container, with no network entitlement, off by default, behind a per-session token (3.9).
- **Licensing:** draw.io assets (stencils, templates) are Apache 2.0 — bundle the license and a NOTICE. The stencil LICENSE adds one restriction: no use in Atlassian products or the Atlassian marketplace (not relevant here). Do not use the draw.io name or logo.

## **10. Out of Scope for v1**

Cloud storage (Google Drive, OneDrive, GitHub, GitLab, Dropbox, Trello), real-time collaboration and comments, plugins, Visio/Gliffy/GraphML/Lucid importers, Mermaid/PlantUML insertion, math/LaTeX labels, automatic layouts (tree, organic, ELK), freehand drawing, line jumps, tags, placeholders and data-driven labels (`%name%`), tooltips and links on cells, printing, iOS/iPadOS, the 70+ vendor icon libraries (AWS, Azure, GCP, Cisco…; license and size), `.drawio.png` embedded files (read later), sketch/rough style, editing the inside of plain SVGs, making Disegno the default app for `.drawio` (you do that in Finder), editing files in place (the library holds copies; saving back is an explicit command), Claude editing or reading the user's own diagrams, and Claude deleting diagrams.

## **11. Milestones**

See `progress.md` for the checklist.

- **M0 Project setup**
- **M1 File model and I/O** — read/write `.drawio` with round-trip, no UI beyond a debug dump.
- **M2 Read-only renderer** — draw any file on an infinite canvas: shapes, edges, labels, pages.
- **M3 Library, gallery and canvas shell** — SwiftData library, gallery, import, zoom/pan, floating glass controls, grid, palettes, page tabs.
- **M4 Selection and basic editing** — select, move, resize, delete, undo, label editing, copy/paste.
- **M5 Creating diagrams** — shape library sidebar, shape presets (notes, cards, frames), connecting, edge editing, routing.
- **M6 Format inspector and arrange** — style editing, text, arrange, align/distribute, groups, layers, My Presets.
- **M7 SVG and export** — SVG import, `.drawio` (plain/compressed)/SVG/PNG/PDF export, copy as image.
- **M8 Polish** — minimap, settings, accessibility, performance, edit data.
- **M9 Release packaging** — Release build, install into `/Applications`, `.dmg` for other Macs.
- **M10 Claude integration** — MCP helper, local socket bridge, create/open/edit/export tools, settings switch (3.9); the app and `.dmg` are rebuilt at the end so they include the helper.

## **12. Decisions**

1. Native Swift rendering, not draw.io's JS in a web view (Open Question 2, decided 25 Nov 2026).
2. Sereia-style library (SwiftData, gallery, favorites, Recently Deleted) instead of Finder documents; files come in through Import and go out through Export (Open Question 5).
3. Infinite canvas by default; page view is an option.
4. `.drawio` is exported uncompressed by default, compressed as an option (Open Question 3).
5. Unknown style keys, attributes and cells are preserved.
6. Plain SVGs become image cells, as in draw.io; draw.io SVGs open as editable diagrams (Open Question 4).
7. Reuse Sereia's look: floating Liquid Glass zoom capsule, palette + grid group, dotted grid, hidden toolbar background.
8. The app is called **Disegno** (Open Question 1).
9. Relevant elements always have tests: Swift Testing for logic, XCUIAutomation for key flows (Open Question 12).
10. Sereia's four canvas palettes, same colors (Open Question 6).
11. `default` and `light-dark()` colors follow the canvas palette in v1, and the interface follows the system Light/Dark appearance (Open Question 9).
12. Delete works as in draw.io: ⌫ leaves connected edges loose, ⌘⌫ deletes them too (Open Question 8).
13. No single-letter quick-add keys (Open Question 7).
14. v1 shape libraries: General, Flowchart, Basic, Arrows, UML, Entity Relation, Misc (Open Question 14).
15. draw.io's shortcuts win where they clash with Sereia, for now (Open Question 10).
16. Disegno does not register as the default app for `.drawio` (Open Question 11).
17. The project lives at `~/Local/LocalCode/Disegno` with a GitHub repository (Open Question 13).
18. No cap on the number of diagrams; the gallery lists from metadata and thumbnails only, so many diagrams stay fast. Revisit in M8 if profiling shows a problem (decided 30 Nov 2026).
19. Import always makes a copy; File > Save Back to Original and File > Save as New Version write to disk on request only (decided 30 Nov 2026).
20. The GitHub repository is public and named `Disegno` (decided 30 Nov 2026).
21. Shape presets (post-its, cards, kanban card, label, callout, banner, quote box, frame) live in a sidebar section and are inserted like a paste; built-ins are `.drawio` snippets in `Resources/presets` (decided 1 Dec 2026).
22. My Presets (saving a selection as a preset) comes with M6, not M8; notes are not tilted (decided 1 Dec 2026).
23. Claude connects through a Unix domain socket in the app's container (no network entitlement); a watched folder is the fallback if the spike fails (decided 1 Dec 2026).
24. Claude can create diagrams, open the ones it created and edit them; it cannot delete diagrams and cannot touch diagrams it did not create (decided 1 Dec 2026).
25. The Claude integration is the last milestone, M10, after packaging; the app and `.dmg` are rebuilt at its end (decided 1 Dec 2026).

All decided 25 Nov 2026.

## **13. Open Questions**

Questions 1–14 were answered on 25 Nov 2026 (section 12).

1. ~~App name~~ → Disegno (Decision 8).
2. ~~Rendering approach~~ → native Swift (Decision 1).
3. ~~Compressed saving~~ → export option (Decision 4).
4. ~~Plain SVG editing~~ → image cell is enough (Decision 6).
5. ~~Library vs. files~~ → Sereia-like library (Decision 2).
6. ~~Canvas palettes~~ → Sereia's four (Decision 10).
7. ~~Quick-add keys~~ → none (Decision 13).
8. ~~Delete behavior~~ → draw.io's (Decision 12).
9. ~~Light/dark colors~~ → now, interface too (Decision 11).
10. ~~Shortcut conflicts~~ → draw.io's for now (Decision 15).
11. ~~File association~~ → not now (Decision 16).
12. ~~Tests~~ → always for relevant elements (Decision 9).
13. ~~Project location~~ → `~/Local/LocalCode/Disegno` + GitHub (Decision 17).
14. ~~Shape libraries~~ → base set (Decision 14).

New, raised by the library decision (answered 30 Nov 2026):

1. ~~Diagram limit~~ → no cap (Decision 18).
2. ~~Opening a `.drawio` from Finder~~ → open a copy, with Save Back to Original and Save as New Version (Decision 19).
3. ~~GitHub repository~~ → public, named `Disegno` (Decision 20).

New, raised by the shape presets (answered 1 Dec 2026):

1. ~~Which presets~~ → post-it ×4 colors, card, kanban card, label/tag, callout box, banner, quote box, and a frame (Decision 21).
2. ~~When My Presets~~ → M6 (Decision 22).
3. ~~Tilt for post-its~~ → no tilt (Decision 22).

New, raised by the Claude integration (answered 1 Dec 2026):

1. ~~Channel~~ → Unix socket, folder fallback, no network (Decision 23).
2. ~~Scope~~ → create, open and edit its own diagrams; no deleting; nothing else (Decision 24).
3. ~~Milestone~~ → last, M10 (Decision 25).

# Progress

# Disegno — Progress

Legend: `[ ]` to do, `[x]` done. See `spec.md` (v2) for details. Each milestone ends with something you can open and look at.

## Where we are (25 Nov 2026)

**Status.** Spec v2 and this plan are written. No code yet. The draw.io repo (v32.7.4) was analysed: structure, file format, commands, shortcuts, shapes (spec section 2). Open questions 1–14 are answered (spec section 12, Decisions 1–17): Sereia-style library, native renderer, tests always, compressed export option, Sereia's palettes, light/dark colors now.

**Next.** Answer the three new questions (spec 13: 15 diagram limit, 16 Finder open = copy or in place, 17 GitHub repo private), then start M0 in `~/Local/LocalCode/Disegno`.

## M0: Project setup

- [x]  Analyse the draw.io repo (structure, file format, actions, shortcuts, stencils, templates, licenses)
- [x]  Write `spec.md`
- [x]  Write `progress.md`
- [x]  Resolve open questions 1–14; update `spec.md` to v2
- [ ]  Resolve open questions 15–17
- [ ]  Create the Xcode project: macOS App, SwiftUI, Swift 6, macOS 26.0, macOS-only, App template with SwiftData storage (not the Document App template), at `~/Local/LocalCode/Disegno`
- [ ]  Bundle id `com.zakzangrando.Disegno`, product and display name "Disegno"
- [ ]  App Sandbox: user-selected files read/write; no network entitlement; no iCloud
- [ ]  Declare UTTypes as imported: `.drawio`, `public.svg-image`; document types with `LSHandlerRank` Alternate (shows in Open With, not the default app)
- [ ]  Folder structure: Models, Services, IO, Rendering, Views, Resources (spec section 7.1)
- [ ]  Keep `spec.md` / `progress.md` at the project root, outside target membership (Sereia lesson)
- [ ]  Set App Icon name in Build Settings (Sereia lesson)
- [ ]  Unit test target (Swift Testing) and UI test target, with **Host Application** set and both added to the scheme's test plan; run one empty test to prove it works (Sereia lesson: its tests never ran because of this)
- [ ]  Copy draw.io's Apache 2.0 `LICENSE` into `Resources/NOTICE`
- [ ]  git init, first commit
- [ ]  Create the GitHub repository (private, per Open Question 17) and push — only after you confirm

## M1: File model and I/O

Goal: any `.drawio` file goes in and comes back out the same. No drawing yet.

- [ ]  `Style`: parse `key=value;` strings, keep order and unknown keys, serialize back
- [ ]  `Cell`, `Geometry`, `GraphModel` (cells by id, ordered children, root and layers)
- [ ]  `DiagramFile`, `DiagramPage`; keep `mxfile` and `mxGraphModel` attributes as-is
- [ ]  `DrawioCompression`: Base64 → raw inflate → URL-decode, and the reverse (percent-encode → raw deflate → Base64) for compressed export
- [ ]  `DrawioReader` (`XMLDocument`): `<mxfile>` with plain or compressed pages, bare `<mxGraphModel>`, `<object>`/`<UserObject>` wrappers, `Array as="points"`, `mxPoint as="sourcePoint|targetPoint|offset"`, `alternateBounds`
- [ ]  Graceful errors: missing ids, dangling parents/terminals, bad numbers → load what can be loaded and report what was skipped; never crash
- [ ]  `DrawioWriter`: uncompressed XML (default) or compressed pages, stable attribute order
- [ ]  Round-trip check over all `templates/**/*.xml` from the draw.io repo (open → save → reopen → same cells, ids, styles, geometry)
- [ ]  Debug view: pick a file, show page list and cell count
- [ ]  Tests: `Style` parse/serialize, compression, reader edge cases, writer reparse, compressed write → read, round-trip corpus (spec 8)

## M2: Read-only renderer

Goal: open any file and see it drawn correctly, still not editable.

- [ ]  `CanvasNSView` in an `NSViewRepresentable`; Core Graphics drawing; visible-rect culling
- [ ]  Absolute bounds: relative geometry, nested parents (groups, containers, swimlanes), offsets
- [ ]  Built-in shapes: rectangle, rounded, ellipse, double ellipse, rhombus, triangle, hexagon, parallelogram, trapezoid, cylinder, cloud, actor, document, process, note, card, callout, step, swimlane, text, image, line, arrow
- [ ]  Unknown shapes: rectangle fallback with a marker (style kept)
- [ ]  Style effects: fill, stroke, width, dashed/dotted, opacity, rounded/arcSize, gradient, shadow, rotation, flip
- [ ]  Stencil interpreter (`mxStencil` port) + bundle `basic`, `flowchart`, `arrows`, `uml`, `er` stencil XML
- [ ]  Markers: classic, block, open, oval, diamond (+ thin variants), filled/hollow, start/end sizes
- [ ]  Edge routing: straight with waypoints, orthogonal, elbow, entity-relation, curved, loop; perimeter points (rectangle, ellipse, rhombus, triangle)
- [ ]  Connection constraints (`exitX/exitY/entryX/entryY`)
- [ ]  Labels: plain text with font, size, color, alignment, wrapping, spacing, label background/border; edge labels at their position
- [ ]  HTML label subset → `NSAttributedString` (spec 5.3)
- [ ]  Layers: visibility; z-order from child order
- [ ]  Color resolution: `default` and `light-dark(light, dark)` follow the canvas palette (dark variant on Dark/Solarized, light on Light/Sepia)
- [ ]  Check visually against draw.io on the bundled templates (side-by-side screenshots)
- [ ]  Tests: absolute bounds, perimeter points, edge routers, markers, stencil interpreter, HTML label subset, unknown-shape fallback, color resolution per palette

## M3: Library, gallery and canvas shell

Goal: it looks and feels like Sereia — gallery first, then a full-window canvas.

**Library and gallery** (reuse Sereia's code where it fits)

- [ ]  `Diagram` SwiftData model (spec 4.1), local store only
- [ ]  `DiagramStore`: create, duplicate, rename, delete, favorite, restore
- [ ]  Recently Deleted: kept 30 days, purged at launch; Restore, Delete Permanently, Delete All
- [ ]  Diagram limit, if Open Question 15 says so (enforced in the data layer, as in Sereia)
- [ ]  Gallery: card grid and list toggle, thumbnails (`ThumbnailService`, native renderer, fitted, on the diagram's palette)
- [ ]  Sidebar: All, Favorites, Recently Deleted; search (title and labels) and sort (modified, created, name)
- [ ]  Card context menu; delete confirmation; empty state with "Create your first diagram"
- [ ]  `ImportService`: File > Import (⌘O), drag onto gallery, Finder "Open With" → a new `Diagram` (copy) that opens; failed import adds nothing and shows what failed
- [ ]  Autosave: the editor writes XML back to its `Diagram` after each change (debounced) and on quit

**Canvas shell**

- [ ]  Editor view: back to Gallery, editable title, hidden toolbar background
- [ ]  Infinite canvas: scroll area grows with content in all directions
- [ ]  Zoom 5%–800%: ⌘+ ⌘− ⌘0 ⌘9, pinch, ⌘-scroll; zoom around the cursor
- [ ]  Pan: two-finger scroll, Space+drag, middle/right-drag, hand cursor
- [ ]  Floating Liquid Glass zoom capsule (reuse Sereia's `FloatingControls`)
- [ ]  Palette + grid group with Sereia's four palettes (reuse `CanvasBackground` and `GridDots`); a new diagram follows the Mac's appearance
- [ ]  Interface follows system Light/Dark
- [ ]  Page tabs at the bottom: switch, add, rename, duplicate, delete, reorder
- [ ]  Save view state (zoom, pan, page, palette, grid) per diagram in the library
- [ ]  Optional page view (`page="1"`): draw page boundaries
- [ ]  Reduce Transparency / Reduce Motion fallbacks
- [ ]  Look through the running app with several imported real `.drawio` files
- [ ]  Tests: store CRUD, Recently Deleted purge and restore, import success/failure, zoom clamping, zoom around a point, fit, view-state save/restore, palette contrast
- [ ]  UI test: create a diagram from the gallery, reopen it

## M4: Selection and basic editing

Goal: change an imported diagram; edits autosave to the library.

- [ ]  `DiagramDocument` model operations (add, remove, setGeometry, setStyle, setValue, setParent, setTerminal, reorder), each registered with `UndoManager`
- [ ]  Hit-testing: shapes (by path), edges (by distance to the polyline), labels, handles
- [ ]  Select: click, Shift/⌘-click, rubber band, ⌘A, select none, select vertices/edges
- [ ]  Selection look: handles, multi-selection outline (spec 6.3)
- [ ]  Move by drag; grid snapping; ⌥ to ignore; arrow keys (1 pt / grid)
- [ ]  Alignment guides while moving
- [ ]  Resize with 8 handles; Shift keeps aspect; ⌥ from center; ⌥⇧ arrows
- [ ]  Rotate handle; Shift snaps to 15°
- [ ]  Connected edges follow moved/resized shapes
- [ ]  Delete as in draw.io: ⌫ leaves connected edges loose, ⌘⌫ deletes them too
- [ ]  In-place label editing (double-click, ↩, F2; Esc/⌘↩ to finish); ⌘B/⌘I/⌘U in labels
- [ ]  Undo/redo grouped per gesture
- [ ]  Copy/cut/paste/duplicate within and across documents (draw.io XML on the pasteboard; paste offset)
- [ ]  Paste images and SVG from other apps as image cells
- [ ]  Canvas context menu (cut, copy, paste, duplicate, delete, edit label, to front/back)
- [ ]  Check: import a draw.io file, edit it, export `.drawio`, open it in draw.io
- [ ]  Tests: model operations + undo/redo, hit-testing, snapping and guides, resize rules, delete with edges, copy/paste id remapping
- [ ]  UI test: import a file, move a shape, undo, return to gallery, reopen

## M5: Creating diagrams

Goal: build a new diagram from scratch.

- [ ]  Shape library sidebar (`NavigationSplitView`): collapsible sections, search, live thumbnails
- [ ]  Sections: General, Flowchart, Basic, Arrows, UML, Entity Relation, Misc
- [ ]  Drag a shape onto the canvas; click to insert at view center
- [ ]  Drop onto a container/swimlane → becomes its child
- [ ]  Hover connection arrows: click to clone-and-connect, drag to connect
- [ ]  Drag from a shape's outline to another shape to connect; loose edges with free end points
- [ ]  Drop a library shape on a hover arrow → insert and connect
- [ ]  Edge editing: move end points (reconnect), drag/add/remove waypoints, clear waypoints, move edge label
- [ ]  Connection points on shapes (fixed points) and their highlight
- [ ]  Default style for new shapes and edges (set as default / clear default)
- [ ]  New-diagram sheet (and gallery empty state): Blank + templates (flowchart, org chart, ER, class, mind map, kanban)
- [ ]  Tests: connect/reconnect, waypoint add/remove, drop into container (parent change, coordinates), insert-and-connect, default styles
- [ ]  UI test: create two shapes from the library and connect them

## M6: Format inspector, arrange, layers

Goal: style everything without touching the raw style string.

- [ ]  `.inspector` with tabs that follow the selection (spec 3.5)
- [ ]  Style tab: fill (color, gradient, none), stroke (color, width, pattern), opacity, rounded, shadow, quick-style swatches
- [ ]  Text tab: font family, size, bold/italic/underline, color, horizontal/vertical alignment, position, wrap, spacing, label background
- [ ]  Edge tab: line style, width, color, routing, start/end arrows and sizes
- [ ]  Arrange tab: position, size, rotation, flip, z-order
- [ ]  Diagram tab (no selection): background, grid size, page view, default edge style
- [ ]  Multi-selection editing (mixed values shown as "—")
- [ ]  Edit Style… sheet (raw style string)
- [ ]  Arrange menu: to front/back, forward/backward, align ×6, distribute ×2
- [ ]  Group / ungroup / remove from group; enter/exit group; collapse/expand containers
- [ ]  Layers panel: add, rename, delete, reorder, show/hide, lock, move selection to layer
- [ ]  Menu bar commands and shortcuts (spec 6.5, draw.io's where they clash with Sereia: ⌘⇧F = to front) wired to the same actions
- [ ]  Tests: inspector edits → style keys, mixed values, group/ungroup positions, align/distribute, z-order, layer operations

## M7: SVG and export

- [ ]  Import `.svg`: draw.io SVG (`content` attribute) → editable; plain SVG → image cell (`data:image/svg+xml`, as draw.io does)
- [ ]  Check whether `NSImage` draws SVG data on macOS 26; otherwise rasterize via off-screen `WKWebView` (Sereia pattern) and keep the SVG source
- [ ]  Export `.drawio`: uncompressed by default, "Compressed" checkbox (default from Settings)
- [ ]  Export SVG (vector, with embedded `<mxfile>` in `content`)
- [ ]  Export PNG (1×/2×/3×, transparent or background, border)
- [ ]  Export PDF (vector, Core Graphics)
- [ ]  Export selection only or whole page
- [ ]  Copy as image (⌘⇧C); drag selection out as PNG
- [ ]  Check: exported SVG and compressed `.drawio` reopen in Disegno and in draw.io
- [ ]  Tests: `content` extraction, plain SVG → image cell, exported SVG reparses to the same diagram, compressed `.drawio` export decompresses to the same model

## M8: Polish

- [ ]  Minimap (floating glass panel, drag to navigate)
- [ ]  Find (⌘F) over labels
- [ ]  Settings window (spec 6.4)
- [ ]  Edit Data… for `<object>` cells (custom properties)
- [ ]  Scratchpad / custom library from selection
- [ ]  VoiceOver element per cell, Tab/⇧Tab cycling, labels on all controls
- [ ]  Performance: 1,000-cell file at 60 fps pan/zoom, opens in under 1 s (profile with Instruments)
- [ ]  Read `.drawio.png` (embedded XML in the PNG `tEXt` chunk) — later
- [ ]  Final pass over the draw.io templates corpus for rendering fidelity

## Optional / later (spec section 10)

Automatic layouts (tree, circle, organic), line jumps, math labels, more shape libraries, printing, tooltips/links, placeholders, sketch style, `.vsdx` import, iPad.

## Decisions

See `spec.md` section 12.

## Open questions

See `spec.md` section 13: 1–14 answered, 15–17 open.