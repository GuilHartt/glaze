<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/glaze-logo-dark.svg">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/glaze-logo-light.svg">
    <img alt="Glaze" width="420" src="docs/images/glaze-logo-light.svg">
  </picture>
</p>

<p align="center">
  <strong>A fast, backend-agnostic immediate-mode UI library for Odin.</strong>
</p>

<p align="center">
  <a href="https://guilhartt.github.io/glaze/"><strong>Live Demo</strong></a> ·
  <a href="#highlights">Highlights</a> ·
  <a href="#gallery">Gallery</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#core-engine">Core engine</a> ·
  <a href="#widgets">Widgets</a> ·
  <a href="#plotting">Plotting</a> ·
  <a href="#extensions">Extensions</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="CONTRIBUTING.md">Contributing</a> ·
  <a href="docs/CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="https://guilhartt.github.io/glaze/"><img alt="Live Demo" src="https://img.shields.io/badge/demo-WebAssembly%20Live-5B8CFF?logo=webassembly&logoColor=white"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-1f1f1f"></a>
  <img alt="Odin" src="https://img.shields.io/badge/odin-dev--2026--12-1f1f1f">
  <a href="https://github.com/sponsors/GuilHartt"><img alt="Sponsor" src="https://img.shields.io/badge/sponsor-GuilHartt-1f1f1f?logo=github-sponsors&logoColor=ea4aaa"></a>
</p>

<p align="center">
  <img alt="Glaze UI telemetry dashboard showcase" src="docs/images/showcase.png" width="880">
</p>

<p align="center">
  <a href="https://guilhartt.github.io/glaze/"><strong>Try the interactive WebAssembly showcase live in your browser &rarr;</strong></a>
</p>

---

Glaze is an immediate-mode UI library for Odin with zero platform dependencies. You own the window and main loop; every frame Glaze lays out your declarative UI tree, resolves interaction, focus, scrolling, animations, typography, and plotting, and emits a single batched vertex/index draw list for any renderer backend.

## Highlights

- **CSS-order Flexbox layout.** Four-pass sizing (`Fit`, `Fixed`, `Grow`, `Fill`) with `Row`/`Column`/`RowReverse`/`ColumnReverse`, `Shrink`, `Min`/`Max` bounds, `SpaceBetween`/`SpaceAround`/`SpaceEvenly`, wrapped text feeding back into measurement, per-axis scrolling (`Overlay` included), floating panels, and focus-trapped popup stacks.
- **Automatic element IDs & typed storage.** Stable IDs derived from the call tree (`MakeId`, `SetLastId`, and overloaded `PushId` accepting `u32`, `int`, `string`, or `ElementId`), paired with per-element `Storage` supporting both incremental-sweep transient entries and persistent UI state (`Persist = true`).
- **Full interaction model.** Hover, press, click, double-click, multi-click count, keyboard focus navigation, `HitMode` routing, engine-owned key repeat, clipboard hooks, and type-safe drag-and-drop payloads.
- **Rich typography & embedded icons.** Ships with Lato Regular and 594 Lucide icons merged into one atlas, plus custom/fallback fonts, word wrap, left/center/right/justified alignment, `MaxLines` truncation, `Ellipsis` (`…`), and cached line measurement.
- **Batched vector renderer & custom drawing.** Dear ImGui-style draw list emitting one vertex/index buffer per frame with per-corner radii, per-side borders, 4-corner gradients, analytic drop shadows (`BoxStyle.Shadow`), winding-safe geometric antialiasing, clip/AA stacks, and zero-allocation `ui.Custom` callbacks.
- **Immediate-mode animations & paint transforms.** Built-in `Animate` (tweens), `Smooth` (exponential damp), `Spring`, O(1) paint-only `SetTransform` (`Offset`, `Scale`, `Opacity` without affecting layout), idle detection (`Animating`), and global `ReduceMotion`.
- **Themeable widget kit, JSON themes, plotting & editor extensions.** Separate `widgets/` package (buttons, `Selectable` framed toggles/radios, sliders, scrubbers, dropdowns, immediate-mode `TabBar`/`Tab`, scrollable `TreeNode`, `Modal` dialogs, text editors, color pickers) with a JSON/JSON5 theme loader (`LoadThemeFile`, `LoadThemeData`, `BuildTheme`) and 17 ready-to-use dark and light themes in `themes/`, plus `plot/` (Cartesian, Pie/Donut, Radar) and `extensions/` (cubic Bézier curve editor and gradient ramp editor) that synchronize automatically with `widgets.SetTheme`.
- **Modular one-file backends (desktop & WebAssembly) & DPI/UI zoom.** No platform types in `ui/`. Ships with Raylib, OpenGL 3.3 Core, GLFW, SDL3, and WebAssembly/WebGL2 (`backends/web`) backends, or implement `Setup`, `Update`, and `Render` to target any graphics API.

## Gallery

<table>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Color picker and popups" src="docs/images/color-picker.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Controls, sliders, toggles and dropdowns" src="docs/images/controls.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Color picker & popups.</strong> HSV square, hue and alpha rails, RGBA/HSV/Hex inputs, and swatches.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Controls & scrubbers.</strong> Buttons, icon buttons, horizontal and vertical sliders, number scrubbers, switches, radios, and dropdowns.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Text inputs and multi-line editor" src="docs/images/text-input.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Scrollable tab bars and inspector views" src="docs/images/tabs.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Text input & editor.</strong> Input filters, password masks, read-only and disabled states, word wrap, selection, and scrolling.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Tab bars.</strong> Scrollable strips, paging arrows, close buttons, drag reordering, and keyboard cycling.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Tree views with guidelines and embedded controls" src="docs/images/tree.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Engine menu bar with nested submenus" src="docs/images/menu.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Tree views.</strong> Collapsible hierarchies, curved guidelines, scrollable nodes, custom leaf items, and embedded controls.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Menus & tooltips.</strong> Engine-style menu bars, multi-level cascading submenus, shortcuts, checkboxes, and tooltips.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Live OpenGL 3.3 Core 3D viewport with docked Glaze inspector" src="docs/images/opengl.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Centered Glaze modal dialog with drop shadow over dimmed workspace" src="docs/images/modal.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>OpenGL 3.3 Core & GLFW.</strong> Live 3D viewport with a docked inspector panel built with <code>TreeNode</code>, XYZ scrubbers, sliders, and color pickers.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Modal dialogs & drop shadows.</strong> Focus-trapped modal cards with dimmed backdrops, spring entrance, and analytic Gaussian drop shadows.</sub>
    </td>
  </tr>
</table>

## Quick start

Every frame runs the same four steps. Containers scope naturally with `if` blocks and close automatically at the end of the block:

```odin
backend.Setup() // once, after creating the window

for !rl.WindowShouldClose() {
	backend.Update()

	ui.Begin()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 12}) {
		ui.Label("Settings", Style = {Size = 20})
		widgets.Checkbox("Enable shadows", &shadows)
		widgets.HSlider(&roughness, f32(0), f32(1))
		if widgets.Button("Save", {Width = ui.Fixed(120)}, Icon = .Check) {
			save()
		}
	}
	ui.End()

	rl.BeginDrawing()
	rl.ClearBackground(rl.BLACK)
	backend.Render()
	rl.EndDrawing()
}
```

Run any example directly with Odin:

```sh
odin run examples/color
```

Development builds trap misuse (unbalanced `PushId`, duplicate IDs, invalid calls) via assertions. Release builds turn on optimizations and route runtime reports to `ui.BindError`:

```sh
odin build examples/color -o:speed -disable-assert
```

## Core engine

### Layout, sizing & scrolling

`Row`, `Column`, `RowReverse`, and `ColumnReverse` lay out children along their main axis using CSS-style sizing: `ui.Fit()` hugs content, `ui.Fixed(px)` sets an exact size, `ui.Grow(weight)` expands from content size, and `ui.Fill(weight)` divides available space ignoring content. `Shrink`, `Min`, and `Max` live on the same `Sizing` struct (`{Kind = .Fit, Min = 120, Max = 320}`).

Layout runs four passes in CSS order: intrinsic widths (inside-out), final widths (outside-in), intrinsic heights once every width is known (so wrapped text feeds back into height measurement), and positions (outside-in), followed by floating overlays.

- **Alignment & spacing:** `Pad` (`ui.Edge(all)` or `ui.Edge(x, y)`), `Gap`, `Justify` (`Start`, `Center`, `End`, `SpaceBetween`, `SpaceAround`, `SpaceEvenly`), `Align` (`Start`, `Center`, `End`, `Stretch`), and `Clip`.
- **Scrolling:** configured per axis via `Scroll` (`Auto`, `Reserve`, `Always`, `Hidden`, `Overlay`). Query or control scroll state with `ScrollOffset`, `SetScroll`, and `EnsureVisible`, and style bars globally (`SetScrollbarStyle`) or per subtree (`SetScrollbar`). Scroll offsets persist across collapsed tree nodes and inactive tabs.
- **Floating & manual scopes:** `Floating` places an out-of-flow subtree anchored to an `ElementId`, `Parent`, `Root`, or `Pointer` with `Offset` and `Pivot` (clamped to the viewport). Pair `OpenNode`, `OpenFloating`, and `OpenPopup` with `CloseNode` when authoring custom scoped widgets.
- **Geometry queries:** `ElementRect`, `ContentRect`, `ContentSize`, and `ContentExtent` report the previous finished layout.

```odin
if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16), Gap = 16}) {
	if ui.Column({Width = ui.Fixed(240), Height = ui.Fill(), Scroll = {Vertical = .Overlay}}) {
		// scrollable sidebar
	}
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 12}) {
		// main content
	}
}
```

### Interaction, focus & drag-and-drop

Element IDs derive automatically from the parent scope and call site (`LastId` returns the element just declared, `MakeId` derives a stable ID without adding a node, and `SetLastId` lets composite widgets point follow-up queries at their interactive header). Use `PushId`/`PopId` inside loops (`PushId` is overloaded for `u32`, `int`, `string`, and `ElementId`). All interaction queries default to `LastId()` when `Element` is omitted.

- **Pointer queries:** `Hovered`, `Pressed`, `Clicked`, `DoubleClicked`, `ClickCount`, `Activated`, plus global ID queries (`HoveredId`, `PressedId`, `ClickedId`, `FocusedId`).
- **Hit routing & input capture:** `HitMode` controls pointer ownership per node (`Auto`, `Stop`, `Pass`, `Ignore`). For games and editors, `WantCaptureMouse`, `WantCaptureKeyboard`, and `WantTextInput` report whether the UI owns pointer, keyboard, or text input (backed by per-frame `CaptureMouse`, `CaptureKeyboard`, `CaptureTextInput` hooks).
- **Keyboard focus & input:** `Focusable`, `Focused`, `FocusVisible`, `RequestFocus`, `ClearFocus`, and `ClaimTab` (`Tab` / `Shift+Tab` navigate focusable elements; `Ctrl+Tab` escapes tab-claiming controls). Focus rings paint outside the box without shifting layout (`SetFocusStyle`, `CurrentFocusStyle`, `FocusMode`: `Keyboard` default, `Always`, `Never`). Key repeat (`SetKeyRepeat`), cursor shapes (`SetCursor`, `Cursor`), and clipboard access (`BindClipboard`) are engine-managed.
- **Drag and drop:** type-safe payloads copied into the frame (zero heap allocation) via `Dragging`, `SetDragDropPayload`, `DragTarget`, and `AcceptDragDropPayload`.
- **Per-element storage:** `ui.Storage(Element, T, Destroy, Persist)` persists state across frames keyed by `(ElementId, typeid)`. Transient entries (`Persist = false`) are reclaimed automatically via a fixed-budget incremental purge; persistent entries (`Persist = true`) survive hidden subtrees (collapsed `TreeNode`s, inactive `Tab`s) until `ui.ClearStorage()` is called.

```odin
if ui.Dragging(item_id) {
	ui.SetDragDropPayload(&item_index)
}
if ui.DragTarget(int, slot_id) {
	if payload, ok := ui.AcceptDragDropPayload(int, slot_id); ok {
		move_item(payload^, slot_index)
	}
}
```

### Popups

Popups are managed as a stack keyed by their trigger element, with configurable `PopupFlags` (`TrapFocus`, `CloseOnOutside`, `CloseOnEscape`, `RestoreFocus`) and a built-in spring entrance animation. `Tab` / `Shift+Tab` stay confined inside a trapped popup without auto-focusing elements on open.

```odin
if widgets.Button("Options", {Width = ui.Fixed(140)}) {
	if ui.IsPopupVisible(trigger) do ui.HidePopup(trigger)
	else do ui.ShowPopup(trigger)
}

if ui.Popup(trigger, Offset = {0, 40}, Config = {Width = ui.Fixed(220), Pad = ui.Edge(12)}) {
	if widgets.Button("Export", {Width = ui.Fill()}, Icon = .Download) {
		export_scene()
		ui.HidePopup() // closes the topmost popup
	}
}
```

### Typography & icons

Lato Regular and 594 Lucide icons (`ui/fonts/Lucide-ISC.txt`) are embedded and merged into a single font atlas out of the box, so labels and icons render in the same draw call with zero external assets.

- **Fonts & fallbacks:** load extra fonts with `AddFontFile` or `AddFontData` (`FontStyle` supports `Shift` baseline alignment in em and `Borrow` for static memory), and chain fallback fonts via `AddFallbackFont`.
- **Icons:** render standalone icon leaves with `ui.Glyph(.Sparkles, ...)` or inline inside strings with `ui.IconText(.Check)`.
- **Text wrapping & truncation:** `LabelStyle` supports `WrapMode` (`None`, `Word`), horizontal `TextAlign` (`Left`, `Center`, `Right`, `Justify`), `VerticalAlign` (`Top`, `Center`, `Bottom`), `MaxLines` truncation, and `Ellipsis` (`…`). Measured line layouts are cached across frames and purged automatically. Low-level helpers `MeasureText`, `WrapText`, and `MeasureTextWrapped` are exposed for custom widgets.

<table>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Typography scale, inline icons, word-wrap alignment, and ellipsis truncation" src="docs/images/typography.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Scrollable Lucide icon browser and glyph inspector" src="docs/images/icon-browser.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Typography & wrapping.</strong> Type scale, inline <code>ui.IconText</code> pills, <code>Left</code>/<code>Center</code>/<code>Right</code>/<code>Justify</code> word wrap, and <code>MaxLines</code> ellipsis truncation.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Embedded icon browser.</strong> All 594 Lucide glyphs merged into one atlas with live Unicode codepoint and multi-size glyph inspection.</sub>
    </td>
  </tr>
</table>

```odin
ui.Label(description, {Width = ui.Fill()}, {
	Wrap      = .Word,
	TextAlign = .Justify,
	MaxLines  = 3,
	Ellipsis  = true,
})
```

### Drawing & custom widgets

Every element accepts a `BoxStyle` with a flat `Color` or 4-corner `Gradient` background, independent per-corner `CornerRadius`, independent per-side `BorderWidth` (single-sided and asymmetric borders bend smoothly around rounded corners), and an optional `Shadow` (`Offset`, `Blur`, `Spread`, `Color`) tessellated as an analytic concentric Gaussian mesh with zero extra draw calls. `ui.Image` renders textured quads with `ImageFit` (`Stretch`, `Contain`, `Cover`) and `Tint`.

For custom visuals, `ui.Custom` runs a draw callback once layout resolves, copying a local `User` struct into the frame buffer with zero heap allocation. Everything emitted lands in one batched vertex/index buffer per frame (splitting draw commands only when the texture or clip rect changes), with winding-safe geometric antialiasing, fast paths for axis-aligned rects, `PushClipRect`/`PopClipRect`, and `SetAntialias`/`PushAntialias`/`PopAntialias`.

<table>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Custom vector arcs, rings, and telemetry curves" src="docs/images/custom-gauges.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Per-corner radii and multi-stop gradient shapes" src="docs/images/custom-primitives.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Arcs & telemetry.</strong> Concentric rings, progress gauges, shaded polylines, and custom markers.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Gradients & shapes.</strong> Independent corner radii, 4-corner gradients, regular polygons, circles, and strokes.</sub>
    </td>
  </tr>
</table>

```odin
draw_ring :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	val := (^f32)(User)^
	c := ui.Vec2{Rect.x + Rect.w / 2, Rect.y + Rect.h / 2}
	r := min(Rect.w, Rect.h) * 0.42

	ui.AddCircleStroke(c, r, ui.Hex(0x23232D), 8)
	ui.AddArc(c, r, -math.PI * 0.5, -math.PI * 0.5 + math.TAU * val, ui.Hex(0x5B8CFF), 8)
}

ui.Custom(draw_ring, {Width = ui.Fixed(140), Height = ui.Fixed(140)}, User = f32(0.78))
```

Available draw list primitives: `AddRectFilled`, `AddRectStroke`, `AddRectGradient`, `AddRectShadow`, `AddCircleFilled`, `AddCircleStroke`, `AddCircleGradient`, `AddArc`, `AddTriangleFilled`, `AddTriangleStroke`, `AddTriangleGradient`, `AddPolygonFilled`, `AddPolygonStroke`, `AddPolygonGradient`, `AddRegularPolygonFilled`, `AddRegularPolygonStroke`, `AddRegularPolygonGradient`, `AddLine`, `AddImage`, `AddImageGradient`, and `AddText`.

### Animations & transforms

Immediate-mode animations store their state in `ui.Storage` keyed by element and call site (plus an optional `Seed` for loops on one element), snap to their initial value on the first frame unless `From` is provided, and are reclaimed automatically when an element disappears.

- **Primitives:** `ui.Animate` (timed tweens over `f32`, `Vec2`, `Color`, and `BoxStyle` with `Ease` curves `OutCubic`, `InOutCubic`, `OutQuad`, `OutExpo`, `Linear`, `OutBack`), `ui.Smooth` (frame-rate-independent exponential damp over `f32`, `Vec2`, `Color`), and `ui.Spring` (substepped damped harmonic spring over `f32`, `Vec2`). Utilities `ui.EaseValue`, `ui.Blend`, and `ui.Animating()` (for throttling idle frames) are also exposed.
- **Paint-only transforms:** `ui.SetTransform` applies `Offset`, `Scale` (around normalized `Origin`), and `Opacity` to an element and its subtree at draw time without affecting layout or hit testing. Stored in an O(1) sparse side array so untouched nodes pay zero memory overhead.
- **Reduced motion:** call `ui.SetReduceMotion(true)` to snap all animations immediately without allocating state.

<table>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Live Glaze Spring segmented control and macOS-style dock magnification" src="docs/images/anim-spring.webp" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Live Glaze Spotlight-style command palette with spring highlight" src="docs/images/anim-palette.webp" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Springs & dock wave.</strong> Elastic segmented pill and spring-magnified dock icons anchored at their base via <code>ui.Spring</code> and <code>ui.SetTransform</code>.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Command palette.</strong> Modal entrance with <code>Offset</code>, <code>Scale</code>, and <code>Opacity</code> transforms paired with a spring-driven selection bar.</sub>
    </td>
  </tr>
</table>

```odin
t := ui.Spring(f32(1) if open else 0)
scale := 0.92 + 0.08 * t
ui.SetTransform(panel, Offset = {0, (1 - t) * -10}, Scale = {scale, scale}, Opacity = t)
```

### Backends & scaling

Backends are single-file adapters that own neither the window nor the main loop. Glaze ships with an all-in-one Raylib backend as well as modular renderer and platform adapters that compose freely:

- **`backends/raylib`:** all-in-one Raylib input + renderer (`Setup`, `Update`, `Render`).
- **`backends/opengl`:** pure OpenGL 3.3 Core renderer (`Setup`, `Shutdown`, `Render`, `WrapTexture`, `AddTextureFile`, `RemoveTexture`) that saves and restores host GL state so Glaze overlays cleanly on top of 3D engines.
- **`backends/glfw`:** GLFW platform input, clipboard, DPI, and cursor adapter (`Setup`, `Shutdown`, `Update`, `OnScroll`, `OnChar`).
- **`backends/sdl3`:** SDL3 event, clipboard, DPI, cursor, and IME text-input adapter (`Setup`, `Shutdown`, `ProcessEvent`, `Update`).
- **`backends/web`:** WebAssembly (`js_wasm32`) + WebGL2 renderer and DOM input/clipboard/cursor adapter built on Odin's standard `core:sys/wasm/js` and `vendor:wasm/WebGL` (`Setup`, `Shutdown`, `Update`, `Clear`, `Render`, `WrapTexture`). Powers the [live interactive showcase](https://guilhartt.github.io/glaze/) (`examples/web`).

Pair `backends/opengl` with `backends/glfw` (see [`examples/opengl`](examples/opengl/main.odin)) or `backends/sdl3`, or write your own backend against `FontAtlas()`, `TakeAtlasUpdate()`, `DrawData()`, `Cursor()`, `BindClipboard`, and `ui.Add*`. Use `ui.SetUiScale` to zoom the entire UI independently of platform DPI, and `ui.BindError` to capture misuse reports in release builds.

## Widgets

The `widgets/` package is built strictly on top of `ui/` and uses `ui/` animations throughout (respecting `ReduceMotion`). Customize every token or widget style globally via `widgets.Theme` and `widgets.SetTheme`, or override a single call with a copy from `widgets.Current*Style()`.

| Category | Widgets & features | Examples |
| :--- | :--- | :--- |
| **Actions** | `Button` (optional `Icon`), `ButtonIcon`, `LinkButton` (`LinkUnderline`: `Hover`, `Always`, `Never`), `MenuButton` / `MenuButtonIcon` (nestable submenus, `MenuItem`) | [`buttons`](examples/buttons/main.odin) · [`menu`](examples/menu/main.odin) |
| **Selection** | `Checkbox`, `RadioButton` (generic), `Selectable` (framed toggle `^bool` and radio `^$T, Value` for labels, icons, or both), `Switch`, `DropDown` (keyboard + mouse, auto-scrolling overflow, selected checkmark) | [`examples/selection`](examples/selection/main.odin) |
| **Values** | `HSlider`, `VSlider`, `NumberInput` (generic numeric, drag scrub, bounds, decimals, `Prefix`/`Suffix`) | [`examples/slider`](examples/slider/main.odin) |
| **Color** | `ColorField` (popup with configurable `PanelWidth`), `ColorPicker` (modular `ColorParts`: HSV square, hue/alpha rails, RGBA/HSV/Hex), `Swatch` | [`examples/color`](examples/color/main.odin) |
| **Text** | `TextInput` (`FilterDigits`, `FilterDecimal`, `FilterHexadecimal`, `FilterUppercase`, `Mask`, `MaxChars`, `ReadOnly`), `TextEdit` (multi-line, wrap, Tab indent, selection, scroll) | [`text`](examples/text/main.odin) · [`textinput`](examples/textinput/main.odin) |
| **Navigation & Layout** | `TabBar` / `Tab` / `SelectTab` (immediate-mode scoped tabs, `TabClose`, `TabArrows`, `TabEdge`, `TabIndicator`, visual drag `Reorder`, `Ctrl+Tab`), `TreeNode` / `TreeLeaf` / `TreeItem` (`TreeFlags`: `DefaultOpen`, `OpenOnArrow`, `OpenOnDoubleClick`, `NoArrow`, `Bullet`, `Lines`, `Selected`, `Framed`, `Leaf`; native body scrolling & persistent state), `Modal` (`ModalFlags`: `CloseOnBackdrop`, `CloseOnEscape`, `NoCloseButton`, `NoHeader`), `Tooltip` / `TooltipBox` (`TooltipPlacement`, delay, warm re-hover, `AllowDisabled`), `HSeparator`, `VSeparator` | [`tabbar`](examples/tabbar/main.odin) · [`tree`](examples/tree/main.odin) · [`opengl`](examples/opengl/main.odin) · [`buttons`](examples/buttons/main.odin) |

All container widgets (`TreeNode`, `TreeItem`, `TabBar`, `Modal`, `TooltipBox`) share `widgets.ContainerConfig` (`Width`, `Height`, `Gap`, `Justify`, `Align`, `Scroll`) and accept a `Direction` parameter so children can scroll or lay out directly without extra wrapper containers.

Load any JSON/JSON5 theme from disk (`LoadThemeFile`) or embedded bytes (`LoadThemeData`), or derive a full dark/light theme programmatically via `BuildTheme`. Calling `widgets.SetTheme` automatically updates `widgets`, `ui` scrollbars and focus rings, `plot`, and `extensions`. Seventeen curated open-source themes (including Nord, Gruvbox Dark/Light, Catppuccin Mocha/Latte, Dracula, Tokyo Night, Rosé Pine, Solarized, One Dark, Everforest, Kanagawa, Monokai Pro, and GitHub Light) are included in [`themes/`](themes/):

```odin
// Load from a JSON/JSON5 file at runtime (desktop) or embed with #load (desktop & WASM)
if nord, ok := widgets.LoadThemeFile("themes/nord.json"); ok {
	widgets.SetTheme(nord)
}
```

## Plotting

The `plot/` package is built on top of `ui/` and `canvas/` and synchronizes its colors automatically with `widgets.SetTheme` (while respecting explicit `SetPlotStyle` overrides). All series procedures are generic over Odin numeric slices and styled via `PlotStyle` / `SetPlotStyle` and per-series `SeriesStyle`.

- **Cartesian (`Plot` / `OpenPlot` / `ClosePlot`):** `Line`, `Shaded`, `Scatter`, `Bars`, `HLine`, and `VLine` with marker shapes (`Circle`, `Square`, `Diamond`, `Triangle`, `Cross`). Supports left-drag pan, cursor-anchored wheel zoom, right-drag box-zoom, double-click auto-fit, clickable legends, live rolling windows, `PlotFlags` (`Crosshairs`, `Equal`, `NoPan`, `NoZoom`, `NoBoxSelect`, etc.), `AxisFlags` (`AutoFit`, `LockMin`, `LockMax`, `Invert`, etc.), and coordinate queries (`IsPlotHovered`, `PlotMousePos`, `PlotToPixels`, `PixelsToPlot`).
- **Pie & Donut (`Pie`):** proportional slices with optional inner hole (`Donut`), spring hover pop-out, center percentage readout, and right-side legend.
- **Radar (`Radar` / `OpenRadar` / `CloseRadar` + `Polygon`):** N-axis spider charts with concentric web rings, concave-safe filled polygons, vertex markers, and clickable legends.

<table>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Cartesian line, shaded, and bar plots" src="docs/images/plot-cartesian.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Donut pie chart and multi-series radar chart" src="docs/images/plot-radial.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Cartesian plots.</strong> Live rolling lines, shaded areas, bar charts, reference lines, pan/zoom, and box-zoom.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Pie, Donut & Radar.</strong> Proportional slices with hover pop-out and N-axis spider charts with clickable legends.</sub>
    </td>
  </tr>
</table>

```odin
if plot.Plot("Frame time", {X = {Label = "Seconds"}, Y = {Label = "ms"}}) {
	plot.Shaded("Frame", frame_ms[:])
	plot.Line("Frame", frame_ms[:])
	plot.HLine("60 FPS", 16.67)
}

plot.Pie("Memory usage", slices[:], {Donut = 0.56})

if plot.Radar("Attributes", axes[:], {Max = 100}) {
	plot.Polygon("Knight", knight[:])
	plot.Polygon("Mage", mage[:])
}
```

Run the interactive plot demo with live frame-time profiling:

```sh
odin run examples/plot
```

## Extensions

The `extensions/` package houses higher-level editor tools built on top of `ui/` (and optional `widgets/` popups).

- **Curve Editor (`CurveEditor`, `MultiCurveEditor`):** interactive cubic Bézier curve editor for easing curves, animation channels, audio envelopes, and particle tracks. Supports five `TangentMode` options (`Auto`, `Aligned`, `Free`, `Linear`, `Step`), `CurvePreset` shapes (`Linear`, `EaseIn`, `EaseOut`, `EaseInOut`, `SmoothStep`, `Bell`, `Bounce`), single and multi-point selection (Shift+click and marquee box-select), double-click insertion, Delete removal, `Alt` handle breaking, grid snapping, middle/right pan, cursor-anchored wheel zoom, clickable multi-channel legends, optional `Playhead` scrubbing, and a pure `contextless` `EvaluateCurve` procedure safe for game/simulation loops.
- **Gradient Editor (`GradientEditor`):** interactive color ramp editor with transparency checkerboard, `Linear` and `Constant` blend modes, `GradientPreset` ramps (`Grayscale`, `Heat`, `Sunset`, `Ocean`, `Viridis`, `Rainbow`, `AlphaFade`), draggable stops with `Shift` grid snapping, vertical tear-off and `Delete` removal, double-click stop insertion, optional `.ColorPicker` flag to open a color picker popup when double-clicking a stop, keyboard nudge, and pure `contextless` `EvaluateGradient` / `SampleGradient` procedures for game loops and 1D LUT textures.

<table>
  <tr>
    <td align="center" valign="middle" width="50%">
      <img alt="Glaze cubic Bézier curve editor" src="docs/images/curve-editor.png" width="100%">
    </td>
    <td align="center" valign="middle" width="50%">
      <img alt="Glaze gradient ramp editor" src="docs/images/gradient-editor.png" width="100%">
    </td>
  </tr>
  <tr>
    <td align="center" valign="top" width="50%">
      <sub><strong>Curve editor.</strong> Multi-channel cubic Bézier curves, tangent handles, clickable legend, playhead scrubbing, and live evaluation.</sub>
    </td>
    <td align="center" valign="top" width="50%">
      <sub><strong>Gradient editor.</strong> Interactive color stops, transparency checkerboard, double-click color picker popup, and 1D LUT sampling.</sub>
    </td>
  </tr>
</table>

```odin
ext.CurveEditor(&points, {
	Flags    = {.ClampBounds, .Shaded},
	MinX     = 0, MaxX = 1,
	MinY     = 0, MaxY = 1,
	Playhead = &playhead,
})
value := ext.EvaluateCurve(points[:], playhead)

ext.GradientEditor(&stops, {Blend = .Linear, Flags = {.ColorPicker}}, Result = &grad_res)
color := ext.EvaluateGradient(stops[:], 0.5)
```

Run the interactive extension demos:

```sh
odin run examples/curve
odin run examples/gradient
```

## Architecture

```text
ui/          Core engine: Flexbox layout, interaction, focus, drag-and-drop, popups, scrolling, animations, transforms, text, icons, draw list
canvas/      Shared 2D viewport utilities built on ui/: transforms, grid/ticks, pan/zoom, marquee box-select, crosshair, readout
widgets/     Themeable widget kit and JSON/JSON5 theme loader built on top of ui/
plot/        Interactive Cartesian, Pie/Donut, and Radar charts built on ui/ and canvas/
extensions/  Editor tools built on ui/, canvas/, and widgets/ (curve editor, gradient editor, etc.)
backends/    Modular platform & renderer adapters (Raylib, OpenGL 3.3 Core, GLFW, SDL3, Web/WebGL2)
themes/      Curated open-source JSON theme files (Nord, Gruvbox, Catppuccin, Dracula, Tokyo Night, and more)
examples/    Standalone runnable demos (including the WebAssembly live showcase in examples/web)
docs/        Changelog and visual assets
```

## Contributing

Contributions are welcome, including bug fixes, new widgets, backends, and JSON themes in `themes/`. Please read [CONTRIBUTING.md](CONTRIBUTING.md) for local setup, coding conventions, and PR guidelines.

## License

MIT License. See [LICENSE](LICENSE). Embedded Lucide icons are licensed under ISC (`ui/fonts/Lucide-ISC.txt`).

Copyright (C) 2026 Guilherme Avelar.
