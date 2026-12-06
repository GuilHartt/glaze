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
  <a href="#highlights">Highlights</a> ·
  <a href="#gallery">Gallery</a> ·
  <a href="#custom-widgets--drawing">Custom widgets</a> ·
  <a href="#plotting">Plotting</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#core-concepts">Core concepts</a> ·
  <a href="#widgets">Widgets</a> ·
  <a href="docs/CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-1f1f1f"></a>
  <img alt="Odin" src="https://img.shields.io/badge/odin-dev--2026--11-1f1f1f">
</p>

<p align="center">
  <img alt="Glaze UI desktop app showcase" src="docs/images/showcase.png" width="880">
</p>

---

Glaze turns declarative per-frame Odin code into a single batched vertex/index draw list. You own the window and main loop; Glaze handles layout, interaction, focus, scrolling, typography, and vector rendering with zero platform dependencies.

## Highlights

- **CSS-style Flexbox layout.** Four-pass sizing (`Fit`, `Fixed`, `Grow`, `Fill`) with bounds, scrolling, floating panels, and focus-trapped popups.
- **Automatic element IDs.** Derived from the call tree with no string keys at call sites; use `PushId` only inside loops.
- **Ready-to-use widgets and theming.** Includes buttons, sliders, numeric scrubbers, dropdowns, tab bars, text editors, and color pickers, all customizable at runtime via `Theme`.
- **Interactive plotting.** Standalone `plot/` package built on `ui/` with Cartesian charts (`Line`, `Shaded`, `Scatter`, `Bars`, `HLine`, `VLine`), `Pie` / donut charts, and N-axis `Radar` charts.
- **Immediate-mode animations.** Built-in `Animate` (tweens), `Smooth` (exponential damp), `Spring`, and paint-only `SetTransform`, backed by `Storage` with automatic cleanup and global `ReduceMotion`.
- **Embedded font and icons.** Ships with Lato Regular and 594 Lucide icons merged into a single atlas, ready to render with zero asset setup.
- **Batched vector renderer.** Emits a single vertex and index buffer per frame with per-corner radii, gradients, antialiasing, and custom draw callbacks.
- **One-file backends.** The core engine has no platform dependencies. Implement `Setup`, `Update`, and `Render` to target any renderer, with Raylib included.

## Gallery

<table>
  <tr>
    <td align="center" width="50%">
      <img alt="Color picker and popups" src="docs/images/color-picker.png" width="100%"><br>
      <sub><strong>Color picker & popups.</strong> HSV square, alpha rail, and RGBA/HSV/Hex inputs.</sub>
    </td>
    <td align="center" width="50%">
      <img alt="Controls, sliders, toggles and dropdowns" src="docs/images/controls.png" width="100%"><br>
      <sub><strong>Controls & scrubbers.</strong> Buttons, icon buttons, sliders, switches, radios, and dropdowns.</sub>
    </td>
  </tr>
  <tr>
    <td align="center" width="50%">
      <img alt="Text inputs and multi-line editor" src="docs/images/text-input.png" width="100%"><br>
      <sub><strong>Text input & editor.</strong> Filters, masks, selection, word wrap, and scrolling.</sub>
    </td>
    <td align="center" width="50%">
      <img alt="Scrollable tab bar with icons and close buttons" src="docs/images/tabs.png" width="100%"><br>
      <sub><strong>Tab bars.</strong> Scrollable strips, paging arrows, close buttons, and disabled states.</sub>
    </td>
  </tr>
</table>

## Custom widgets & drawing

Beyond the built-in widget kit, `ui.Custom` lets any element paint directly into the frame's batched draw list once its layout rect is resolved. Pass a local struct as `User` and the engine copies it into the frame buffer with zero heap allocation, giving custom controls full access to gradients, independent corner radii, arcs, polygons, lines, and text.

<p align="center">
  <img alt="Custom vector drawing primitives in Glaze" src="docs/images/custom-drawing.png" width="880">
</p>

```odin
Gauge :: struct {
	Value: f32,
	Color: ui.Color,
}

draw_gauge :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	g := (^Gauge)(User)
	center := ui.Vec2{Rect.x + Rect.w / 2, Rect.y + Rect.h / 2}
	radius := min(Rect.w, Rect.h) * 0.42
	start := f32(-math.PI * 0.5)

	ui.AddCircleStroke(center, radius, ui.Hex(0x23232D), 8)
	ui.AddArc(center, radius, start, start + math.TAU * g.Value, g.Color, 8)
}

// Inside your frame:
ui.Custom(draw_gauge, {Width = ui.Fixed(140), Height = ui.Fixed(140)}, {}, Gauge{0.78, ui.Hex(0x5B8CFF)})
```

Available draw list primitives include `AddRectFilled`, `AddRectStroke`, `AddRectGradient`, `AddCircleFilled`, `AddCircleStroke`, `AddCircleGradient`, `AddArc`, `AddTriangleFilled`, `AddTriangleStroke`, `AddTriangleGradient`, `AddPolygonFilled`, `AddPolygonStroke`, `AddPolygonGradient`, `AddRegularPolygonFilled`, `AddRegularPolygonStroke`, `AddRegularPolygonGradient`, `AddLine`, `AddImage`, `AddImageGradient`, and `AddText`.

## Plotting

The `plot/` package is built strictly on top of `ui/` with no dependency on `widgets/`. It supports interactive Cartesian plots (`Line`, `Shaded`, `Scatter`, `Bars`, `HLine`, `VLine`), `Pie` / donut charts, and N-axis `Radar` charts, all accepting any numeric Odin slice. Cartesian plots include left-drag pan, cursor-anchored wheel zoom, right-drag box-zoom, double-click auto-fit, clickable legends, and rolling live windows.

<p align="center">
  <img alt="Glaze plotting package: Cartesian, Bars, Pie, and Radar charts" src="docs/images/plot.png" width="880">
</p>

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

For release builds, turn on optimizations and disable debug assertions (runtime misuse reports route cleanly to `ui.BindError`):

```sh
odin build examples/color -o:speed -disable-assert
```

## Core concepts

### Layout & sizing

`Row` and `Column` lay out children along their main axis using CSS-style sizing: `ui.Fit()` hugs content, `ui.Fixed(px)` sets an exact size, `ui.Grow(w)` expands from content size, and `ui.Fill(w)` divides available space evenly. Scrolling is configured per axis (`Auto`, `Reserve`, `Always`, `Hidden`, `Overlay`).

```odin
if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16), Gap = 16}) {
	if ui.Column({Width = ui.Fixed(240), Height = ui.Fill(), Scroll = {Vertical = .Auto}}) {
		// scrollable sidebar
	}
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 12}) {
		// main content
	}
}
```

### Popups & focus

Popups are managed as a stack keyed by their trigger element, with configurable flags (`TrapFocus`, `CloseOnOutside`, `CloseOnEscape`, `RestoreFocus`). `Tab` / `Shift+Tab` stay confined inside a trapped popup without auto-focusing elements on open.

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

To build custom containers, floating panels, or popups that own their own scope, pair the low-level primitives `OpenNode`, `OpenFloating`, and `OpenPopup` with `CloseNode`.

### Typography, icons & theming

Lato Regular and 594 Lucide icons are embedded and merged out of the box, with no external assets required. Load additional fonts with `ui.AddFontFile` or `ui.AddFontData`, customize every widget through `widgets.Theme` and `widgets.SetTheme`, or paint custom geometry with `ui.Custom` and the draw list (`AddRectGradient`, `AddCircleStroke`, `AddArc`, `AddPolygonFilled`, and more).

```odin
theme := widgets.DefaultTheme()
theme.Color[.Accent] = ui.Hex(0x8B5CF6)
widgets.SetTheme(theme)

ui.Glyph(.Sparkles, Style = {Color = theme.Color[.Accent], Size = 18})
```

### Animations & transforms

`ui.Animate` (timed tweens), `ui.Smooth` (exponential damp), and `ui.Spring` (damped harmonic spring) store state per element and call site in `ui.Storage`, snapping on the first frame unless `From` is given and cleaning up automatically when an element disappears. `ui.SetTransform` applies paint-only `Offset`, `Scale`, and `Opacity` to any element and its subtree without affecting layout or hit testing. Call `widgets.SetReduceMotion(true)` (or `ui.SetReduceMotion(true)`) to disable all animations globally.

```odin
t := ui.Spring(f32(1) if open else 0)
scale := 0.92 + 0.08 * t
ui.SetTransform(panel, Offset = {0, (1 - t) * -10}, Scale = {scale, scale}, Opacity = t)
```

### Backends

A backend is a single file with three entry points (`Setup`, `Update`, `Render`) and owns neither the window nor the loop. Everything enters the engine via `ui.Add*` (pointer, keyboard, typed UTF-8 text, wheel, DPI scale, delta time) and renders out via `ui.DrawData()` and `ui.Cursor()`. Use `ui.SetUiScale` to zoom the entire interface independently of platform DPI.

## Widgets

| Category | Widgets | Examples |
| :--- | :--- | :--- |
| **Actions** | `Button`, `ButtonIcon` | [`examples/buttons`](examples/buttons/main.odin) |
| **Selection** | `Checkbox`, `RadioButton`, `Switch`, `DropDown` | [`checkbox`](examples/checkbox/main.odin) · [`radio`](examples/radio/main.odin) · [`switch`](examples/switch/main.odin) · [`dropdown`](examples/dropdown/main.odin) |
| **Values** | `HSlider`, `VSlider`, `NumberInput` | [`examples/slider`](examples/slider/main.odin) |
| **Color** | `ColorField`, `ColorPicker`, `Swatch` | [`examples/color`](examples/color/main.odin) |
| **Text** | `Label`, `TextInput`, `TextEdit` | [`text`](examples/text/main.odin) · [`textinput`](examples/textinput/main.odin) |
| **Navigation & Layout** | `TabBar`, `Popup`, `Floating`, `HSeparator`, `VSeparator` | [`examples/tabbar`](examples/tabbar/main.odin) |

## Architecture

```text
ui/        Core engine: layout, interaction, focus, popups, scrolling, animations, text, icons, draw list
widgets/   Themeable widget kit built strictly on top of ui/
plot/      Interactive Cartesian, Pie/Donut, and Radar charts built strictly on top of ui/
backends/  Platform adapters (Raylib included: Setup, Update, Render)
examples/  Standalone runnable demos
docs/      Changelog and visual assets
```

## License

MIT License. See [LICENSE](LICENSE). Embedded Lucide icons are licensed under ISC (`ui/fonts/Lucide-ISC.txt`).

Copyright (C) 2026 Guilherme Avelar.
