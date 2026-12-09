# Changelog

## [Unreleased]

### Added

* `backends/web`: WebAssembly (`js_wasm32`) + WebGL2 backend built on Odin's standard `core:sys/wasm/js` and `vendor:wasm/WebGL` (`Setup`, `Shutdown`, `Update`, `Clear`, `Render`, `WrapTexture`), with HiDPI/UI zoom scaling, fast-tap mouse and key protection, CSS cursors, and bidirectional browser system clipboard support
* interactive WebAssembly feature showcase in `examples/web` deployed automatically to GitHub Pages (`.github/workflows/pages.yml`), covering Widgets, Flexbox Layout, Tree/Tabs/Menus, Typography & Text, Color & Icons, Animations & Custom Drawing, Plotting, and Extensions
* `widgets.Selectable` (`SelectableStyle`, `CurrentSelectableStyle`): unified framed toggle (`^bool`) and radio/choice (`^$T, Value`) widget supporting labels, icons, or both
* JSON/JSON5 theme loader in `widgets` (`LoadThemeFile`, `LoadThemeData`, `BuildTheme`, `OnThemeChange`) supporting semantic color palettes with automatic dark/light token derivation, metrics, padding, and per-widget global overrides under `"widgets"`
* 17 curated open-source dark and light JSON themes in `widgets/themes/` (`glaze_dark`, `glaze_light`, `nord`, `gruvbox_dark`, `gruvbox_light`, `catppuccin_mocha`, `catppuccin_latte`, `dracula`, `tokyo_night`, `rose_pine`, `solarized_dark`, `solarized_light`, `one_dark`, `everforest_dark`, `kanagawa`, `monokai`, `github_light`)
* automatic theme synchronization for `plot` (`PlotStyleFromTheme`) and `extensions` (`CurveStyleFromTheme`, `GradientStyleFromTheme`) whenever `widgets.SetTheme` is called, while preserving explicit `SetPlotStyle` / `SetCurveStyle` / `SetGradientStyle` overrides
* `ColorFieldStyle.PanelWidth` (default `280`) so `ColorField` popups open at a consistent compact width instead of stretching to wide fields
* `CONTRIBUTING.md` and `.github/FUNDING.yml`

### Fixed

* `ui` auto-clipping for `.Text` nodes now checks both horizontal and vertical overflow (`n.content_size.y > inner.h`) so wrapped or oversized labels stay clipped inside fixed-height boxes
* `ui` scrollable containers (`children_space`) now expose `max(content_size, inner)` instead of `content_size` alone, keeping `Justify`, `Align`, `Grow`, and `Fill` accurate across the full visible area when content fits
* `extensions.MultiCurveEditor` places the channel legend in the top-left corner and paints curve pins/handles before the legend so pins never overlap or block legend clicks
* `ui.AddFontFile` and `widgets.LoadThemeFile` compile cleanly on `js_wasm32` alongside native targets

## [0.12.0] - 2026-12-08

### Added

* analytic box drop shadows in `ui`: `Shadow` (`Offset`, `Blur`, `Spread`, `Color`) on `BoxStyle` and standalone `AddRectShadow`, tessellated as an adaptive concentric Gaussian mesh with independent per-corner radii, zero extra draw calls, shadow-aware clip culling, and interpolation in `ui.Animate`
* `Direction.RowReverse` and `Direction.ColumnReverse` (plus `ui.RowReverse` and `ui.ColumnReverse` helpers) laying out children in reverse declaration order along either axis in a single zero-allocation pass
* `Justify.SpaceAround` and `Justify.SpaceEvenly` main-axis distribution modes in `ui`
* `ui.MakeId` for deriving stable element IDs without adding a layout node, `ui.SetLastId` for pointing implicit follow-up queries on composite widgets at their interactive header, and `ui.PushId` procedure overloads accepting `u32`, `int`, `string` (FNV-1a hashed), or `ElementId`
* persistent storage support in `ui`: `Persist: bool = false` parameter on `ui.Storage` and `ui.ClearStorage()`, preserving `Scroll` offsets, collapsed `TreeNode` states, and nested `TabBar` state across hidden subtrees
* modular backends:
  * `backends/opengl`: pure OpenGL 3.3 Core renderer (`Setup`, `Shutdown`, `Render`, `WrapTexture`, `AddTextureFile`, `RemoveTexture`) with swizzled `GL_R8` font atlas and full host GL state save/restore
  * `backends/glfw`: GLFW platform input, clipboard, DPI, and cursor adapter (`Setup`, `Shutdown`, `Update`, `OnScroll`, `OnChar`)
  * `backends/sdl3`: SDL3 event, clipboard, DPI, cursor, and IME text-input adapter (`Setup`, `Shutdown`, `ProcessEvent`, `Update`)
* `widgets.Modal` (`ModalConfig`, `ModalFlags`: `CloseOnBackdrop`, `CloseOnEscape`, `NoCloseButton`, `NoHeader`, `ModalStyle`, `CurrentModalStyle`): centered focus-trapped modal dialog with dimmed backdrop, spring entrance, and strict manual dismissal by default
* `widgets.ContainerConfig` (`using widget: WidgetConfig`, `Gap`, `Justify`, `Align`, `Scroll`) shared across all container widgets (`TreeNode`, `TreeItem`, `TabBar`, `Modal`, `TooltipBox`)
* immediate-mode `widgets.Tab` and `widgets.SelectTab` paired with `widgets.TabBar`, tracking active selection and visual drag order by stable `ElementId` without parallel slices or index tracking
* `CheckboxStyle.BoxChecked` for smooth filled checked states and `DropDownStyle.MaxHeight` with automatic vertical scrolling, selected-item checkmark, and keyboard `EnsureVisible`
* live 3D OpenGL 3.3 Core + GLFW inspector demo in `examples/opengl` and refreshed Retina 2x screenshots (`opengl.png`, `modal.png`, `tree.png`, `controls.png`, `tabs.png`) in `README.md`

### Changed

* refactored `widgets.TabBar` from a slice/index API (`Items: []TabItem`, `Current: ^int`, `Result: ^TabBarResult`) to an immediate-mode container (`if widgets.TabBar(...) { if widgets.Tab(..., &open) { ... } }`) with `ContainerConfig` and `Direction`
* `widgets.TreeNode` applies `Height`, `Scroll`, `Gap`, `Justify`, `Align`, and `Direction` to its expanded body (scrolling branch guidelines together with children), and sets `ui.LastId()` to its header row so `ui.Clicked()`, `ui.DoubleClicked()`, `ui.Hovered()`, and `widgets.Tooltip()` work directly without a result struct
* modernized `DefaultTheme`: 18x18 accent-filled `Checkbox` with 4px corners, raised `Button` vs. recessed `Text` inputs, clearly visible accent-tinted hover/pressed states in `DropDown` and `Menu`, pure neutral dark `Modal` card, and subtle default elevated drop shadows on popups (`DropDown`, `Menu`, `ColorField`, `Tooltip`, `Modal`, `GradientEditor`)
* core `ui` engine refactored to O(1) ID lookups (`node_index`, `prev_index`), per-node `parent` links, sparse `texts`/`images`/`customs` side arrays, and O(1) duplicate ID detection in debug builds
* rewrote `examples/tabbar` and `examples/tree` to showcase the simplified immediate-mode APIs and scrollable `TreeNode`

### Removed

* `widgets.TabItem`, `widgets.TabMove`, and `widgets.TabBarResult` (replaced by `widgets.Tab` + `Open: ^bool` + `widgets.SelectTab`)
* `widgets.TreeResult` (replaced by standard `ui.Clicked()`, `ui.DoubleClicked()`, `ui.Hovered()`, and `ui.LastId()` queries)

### Fixed

* `Justify.SpaceBetween` no longer produces negative spacing when children overflow the container
* `resolve_flex` locks initial grow/shrink direction and clamps shrunk sizes at `max(min, 0)` instead of going negative
* leaf `ContentSize` is preserved accurately in `arrange`, and `Floating` nodes with `Grow > 0` (`ui.Fill()`/`ui.Grow()`) resolve against `viewport_size()`
* `ui.EnsureVisible` walks `state.nodes[i].parent` cleanly with O(1) placement lookup
* single-line `LabelStyle.Ellipsis` works without requiring `Wrap` or `MaxLines`, and long words truncate safely on UTF-8 rune boundaries
* `FirstChild` and `NextSibling` work reliably even while the parent node is still open

## [0.11.1] - 2026-12-07

### Added

* `Direction` parameter on `widgets.TooltipBox` (defaulting to `.Column`) and `widgets.TreeItem` (defaulting to `.Row`)
* `canvas.ReadoutStyle` struct for `canvas.DrawReadout`
* Retina 2x macOS-style typography specimen and Lucide icon browser screenshots in `README.md`

### Changed

* renamed `widgets.TreeLeafRow` to `widgets.TreeItem` with configurable `.Row` or `.Column` child layout while keeping the left tree alignment slot intact
* `widgets.SetTheme` now accepts `Maybe(Theme) = nil`, restoring `DefaultTheme()` when called with no arguments
* standardized `Label` parameter to `Text` across `widgets.MenuItem`, `widgets.TreeNode`, and `widgets.TreeLeaf`, and `PascalCase` return names on `widgets.TextInput`, `widgets.TextEdit`, `canvas.UpdateBoxSelect`, and `canvas.HitPlayhead`
* removed duplicate `widgets.SetReduceMotion` and `widgets.ReduceMotion` aliases in favor of `ui.SetReduceMotion` and `ui.ReduceMotion`
* renamed `canvas.PlayheadHit` to `canvas.HitPlayhead`, `extensions.ApplyPreset` to `extensions.ApplyCurvePreset`, and `extensions.Evaluate` to `extensions.EvaluateCurve`
* improved `TreeStyle.LineColor` contrast and thickness in `DefaultTheme` so tree guidelines remain clearly visible against dark panels
* restructured `README.md` gallery tables into dedicated image rows and caption rows so paired screenshots stay vertically aligned

## [0.11.0] - 2026-12-06

### Added

* immediate-mode animation system in `ui`: `Animate` (timed easing tweens over `f32`, `Vec2`, `Color`, and `BoxStyle` with `OutCubic`, `InOutCubic`, `OutQuad`, `OutExpo`, `Linear`, and `OutBack`), `Smooth` (exponential damp), `Spring` (substepped damped harmonic spring), `EaseValue`, `Blend`, `Animating`, `SetReduceMotion`, and `ReduceMotion`
* paint-only `SetTransform` (`Offset`, `Scale`, `Origin`, and `Opacity`) applied to any element subtree at draw time without affecting layout or hit testing
* `FocusMode` (`Keyboard` default `:focus-visible`, `Always`, `Never`), `FocusVisible`, `RequestFocus(..., ShowRing)`, and tree traversal helpers `FirstChild` and `NextSibling`
* host input capture queries `WantCaptureMouse`, `WantCaptureKeyboard`, and `WantTextInput`, backed by per-frame `CaptureMouse`, `CaptureKeyboard`, and `CaptureTextInput` hooks
* `canvas` package built on `ui` providing shared 2D viewport utilities: `Range`, `Transform`, `Span`, `ToPixels`, `ToWorld`, `FitRange`, `ZoomRange`, `NiceStep`, `FirstTick`, `FormatTick`, `PanState`, `BoxSelectState`, `DrawGrid`, `DrawBoxSelect`, `DrawCrosshair`, `DrawReadout`, `DrawBoundsMask`, `PlayheadHit`, and `DrawPlayhead`
* `plot` package built on `ui` and `canvas`: Cartesian charts (`Plot`, `OpenPlot`, `ClosePlot`, `Line`, `Shaded`, `Scatter`, `Bars`, `HLine`, `VLine`), `Pie` / Donut charts, and `Radar` spider charts (`OpenRadar`, `CloseRadar`, `Polygon`), with pan, wheel zoom, box-zoom, double-click auto-fit, crosshairs, clickable legends, and coordinate queries (`IsPlotHovered`, `PlotMousePos`, `PlotToPixels`, `PixelsToPlot`)
* `extensions` package for editor tools:
  * `CurveEditor` and `MultiCurveEditor` (cubic Bezier curves with `Auto`, `Aligned`, `Free`, `Linear`, and `Step` tangents, `CurvePreset` shapes, multi-select and marquee box-select, `Alt` handle breaking, `1`-`5` tangent hotkeys, `F` auto-fit, grid snap, clickable channel legends, optional `Playhead` scrubber, and `contextless` `Evaluate`)
  * `GradientEditor` (color ramp editor with transparency checkerboard, `Linear` and `Constant` blend modes, `GradientPreset` ramps, double-click stop insertion, optional `.ColorPicker` popup on stop double-click, vertical tear-off and `Delete` removal, `Shift` snapping, keyboard nudge, and `contextless` `EvaluateGradient` / `SampleGradient` 1D LUT sampling)
* new widgets in `widgets`:
  * `TreeNode`, `TreeLeaf`, and `TreeLeafRow` with `TreeFlags` (`DefaultOpen`, `OpenOnArrow`, `OpenOnDoubleClick`, `NoArrow`, `Bullet`, `Lines`, `Selected`, `Framed`, `Leaf`), rotating spring chevron, and curved tree guidelines
  * `Tooltip` and `TooltipBox` with `TooltipPlacement` (`Pointer`, `Bottom`, `Top`, `Right`, `Left`), hover delay, warm re-hover grace period, and `AllowDisabled`
  * `MenuButton`, `MenuButtonIcon`, and `MenuItem` with nestable cascading submenus, sibling hover switching, icons, aligned shortcuts, and arrow-key navigation
  * `LinkButton` with `LinkUnderline` (`Hover`, `Always`, `Never`)
  * drag-and-drop tab reordering (`Reorder`, `TabBarResult`) in `TabBar`
* runnable examples for `plot`, `tree`, `menu`, `curve`, and `gradient`, plus refreshed framed showcase screenshots and animated WebP demos in `README.md`

### Changed

* all built-in widgets use `ui` animations and paint transforms throughout (respecting `widgets.SetReduceMotion`)
* `DefaultTheme` updated to a neutral dark palette with improved contrast on recessed inputs, elevated menu panels, and disabled sliders/switches
* `TabBar` returns a single `bool` and reports close/move events via an optional `Result: ^TabBarResult`
* compacted examples into clean local `State` structs with neutral dark backgrounds

### Fixed

* tessellator winding-safe geometric antialiasing and seamless non-AA fills for adjacent shaded strips
* `LastId` updates on both `OpenNode` and `CloseNode` so queries after composite widgets target their root node
* `MenuItem` labels no longer clip against right-aligned shortcuts inside auto-fitting menu popups
* disabled `Switch` and `Slider` knobs retain clear visual contrast against their tracks

## [0.10.1] - 2026-12-05

### Added

* `TextStyle.Prefix` and `TextStyle.Suffix` colors for `NumberInput`, defaulting to `Color[.Muted]`
* custom widgets and vector drawing showcase in `README.md` with standardized neutral dark screenshots

### Changed

* `TabBar` draws an outer border matching `Strip.BorderColor`, applies `StripPad.Top` above the tabs, and raises the selected indicator thickness to `2`
* `Slider.Track` uses `Color[.BorderColor]` (and `Color[.SurfaceHovered]` when disabled) so the unfilled track remains visible on dark surfaces

### Fixed

* open strokes (`AddArc`, `AddLine`, and unclosed `AddPolygonStroke`) now emit 1px antialias caps on both ends, removing stair-stepping on diagonal cuts
* `ContentRect` reads scroll strips from the last finished layout placement so wrapped `TextEdit` lines no longer collide with a vertical scrollbar
* `Overlay` scrollbars no longer flash on startup before any scroll occurs
* `TabBar` selected tab reaches past the strip hairline's antialias fringe so no faint seam appears beneath the active tab

## [0.10.0] - 2026-12-05

### Added

* popup system: `ShowPopup`, `HidePopup`, `IsPopupVisible`, `Popup`, `OpenPopup`, `PopupFlag` and `PopupFlags`, managing a stack of open popups with `TrapFocus`, `CloseOnOutside`, `CloseOnEscape` and `RestoreFocus`
* `OpenFloating`, the manual floating container primitive paired with `CloseNode`
* embedded Lucide icon font (594 glyphs under ISC) merged into Lato via `AddFallbackFont`, with `Icon`, `IconText`, `FontStyle` (`Shift`, `Borrow`), `Glyph` and `GlyphStyle`
* `ColorField`, `ColorPicker`, `Swatch` and `ColorParts`, with a saturation square, hue and alpha rails, RGBA/HSV/Hex inputs and a result chip
* `NumberInput` and `NumberConfig`, generic over ordered numeric types with typing, drag scrubbing, bounds, decimals and prefix/suffix
* `TabBar`, `TabItem`, `TabBarConfig`, `TabClose`, `TabArrows`, `TabEdge` and `TabIndicator`, with scrollable strips, overflow arrows, close buttons and `Ctrl+Tab` cycling
* `DropDown`, `RadioButton`, `Switch`, `ButtonIcon`, `HSeparator` and `VSeparator`
* `Overlay` scroll mode, `ScrollbarStyle`, `SetScrollbarStyle`, `CurrentScrollbarStyle` and per-element `SetScrollbar`
* `FocusStyle`, `SetFocusStyle` and `CurrentFocusStyle`, painting the focus ring outside the focused element
* `ContentRect`, `ContentSize` and `ContentExtent` for querying a node's laid-out inner area and measured content
* per-widget configs (`WidgetConfig`, `SliderConfig`, `TextConfig`, `TextInputConfig`, `TextEditConfig`) and `Current*Style` theme accessors for every widget
* examples for `color`, `dropdown`, `radio`, `slider`, `switch`, `tabbar` and `textinput`, plus README showcase screenshots

### Changed

* `OpenNode` and `CloseNode` replace `Open` and `Close` as the manual container pair
* `InnerRect` is renamed to `ContentRect`, and `ScrollMode.Never` is renamed to `ScrollMode.Hidden`
* `WidgetStyle` holds only text, font and pad, while each widget style declares its own `[WidgetState]ui.BoxStyle` (`Default`, `Hovered`, `Pressed`, `Disable`)
* `Button` takes an optional `Icon`, theme box fields match `BoxStyle` (`BorderColor`, `CornerRadius`), and `SliderStyle.Gap` becomes `Inset`
* `Tab` walks focus forward, `Shift+Tab` walks back, `Ctrl+Tab` escapes a tab-claiming widget, and a press focuses the nearest focusable ancestor
* overlay scroll bars reveal on hover, drag or scroll and float inside the box off its border
* `TextInput` and `TextEdit` share one keyboard handler

### Removed

* `ButtonIconStyle`, replaced by `ButtonStyle`
* `InnerRect`, replaced by `ContentRect`
* `ScrollMode.Never`, replaced by `ScrollMode.Hidden`

### Fixed

* independent per-side borders bend around the corner radius instead of cutting across rounded corners
* dragging a scroll bar thumb no longer registers as a press or click on the content underneath
* labels wider than their box clip to the box instead of painting over neighbours
* a held press keeps its cursor shape until released
* keyboard activation (`Enter` / `Space`) paints the pressed widget state
* saturation square avoids antialias fringe bleeding along dark bottom edges and rounded corners

## [0.9.0] - 2026-11-21

### Added

* `widgets`, a layer on the public surface: `Button`, `Checkbox`, `HSlider`, `VSlider`, `TextInput` and `TextEdit`
* `Theme`, `DefaultTheme`, `CurrentTheme` and `SetTheme`, one theme for the whole widget layer
* `TextEdit`, a multi-line editor that wraps, takes tabs and scrolls through the layout
* `TextInput`, one line, with `Mask`, `ReadOnly`, `MaxChars` and a `CharFilter`
* `FilterDigits`, `FilterDecimal`, `FilterHexadecimal` and `FilterUppercase`
* `Custom`, a leaf that paints its own content, with `CustomProc` and `CustomContent`
* `LabelStyle`, `ImageStyle` and `BoxStyle`, one style per element
* `ContainerConfig` and `ElementConfig`, one config per kind
* `VerticalAlign`, and `MaxLines` with `Ellipsis` on a label
* `InnerRect`, the box a node places its children in
* `SetAntialias`, `PushAntialias` and `PopAntialias`, so the host or a scope decides whether a shape feathers
* `ClaimTab`, which keeps a plain Tab for one element
* `DestroyProc`, so the state stored under an id is freed with its entry
* `SetKeyRepeat`, the delay and the rate a held key repeats at

### Changed

* ids come from the call site, so an element inside a conditional no longer shifts the ids below it
* `Storage` is an open-addressed table keyed by id and type, and the dead entries leave by a sweep with a fixed cost per frame
* the tree, the input and the state are private
* the text surface takes `string`, and a backend converts to `cstring` at its own boundary

### Removed

* `Paint`, replaced by `Custom`
* `PaintProc`, replaced by `CustomProc`
* `LayoutConfig`, replaced by `ContainerConfig`
* `ImageConfig`, since `ElementConfig` and `ImageStyle` carry it
* `Screen`, `Node`, `State`, `Input`, `Content`, `Placement` and `Time`, which live inside the package now

### Fixed

* a tab measures and paints as four spaces instead of a missing glyph
* a reserved scroll bar hides when the content fits
* a full circle no longer closes on a duplicate point

## [0.8.0] - 2026-11-17

### Added

* `HitMode`, with `Auto`, `Stop`, `Pass` and `Ignore`, so an element decides whether it is seen, observes or owns a press, and the leaves take `Hit` beside their size
* `Floating`, a block out of the flow anchored to an element, the parent, the root or the pointer, with a pivot and a viewport clamp, above the tree
* `SetStyle`, so a widget picks the hover or pressed look after opening its element
* `LastId`, the id of the last element declared, which the interaction queries use when no id is given
* `SetCursor`, `Cursor` and `CursorIcon`, a cursor request per frame that the backend reads after `End`
* `Focusable`, `Focused`, `RequestFocus` and `ClearFocus`, with Tab walking the declaration order
* `DoubleClicked` and `ClickCount`, counting clicks on one element within 0.30 s and 6 layout units
* `Dragging`, `DragTarget`, `AcceptDragDropPayload` and `SetDragDropPayload`, moving typed data between a source and one target
* `HoveredId`, `PressedId`, `ClickedId` and `FocusedId`, so the host reads the interaction owner without testing every id
* `Activated`, one test for a click or a focused Enter/Space
* `ElapsedTime`, `FrameCount` and `MeasureTextWrapped`
* `ElementRect`, the rect an element had in the last finished layout, readable while the next frame is being declared
* `EnsureVisible`, scrolling the scrolling ancestors of an element after `End`

### Changed

* `HitMode` replaces `Hit`, and `Hovered` answers for the element and its ancestors while `Pressed` and `Clicked` answer for the owner
* `Pressed` and `Clicked` take a mouse button, so each button has its own owner
* the wheel consumes the delta from the deepest container and hands the rest to the parent
* `RequestFocus(0)` targets the last element, and `ClearFocus` clears the focus
* `Id` is `ElementId`, and the public surface takes an `Element`
* `PushId` takes an explicit seed, which stays stable when a list is reordered and does not shift the following automatic ids
* the library reads its checks and asserts from Odin's build mode

### Removed

* `Hit`, replaced by `HitMode`
* `glaze_errors_assert` and `glaze_checks`, since the build mode decides
* `LabelCache` and `LabelKey` are no longer public

### Fixed

* `ElementRect` ignores a placement the arrangement did not write, so a stale rect never answers
* `LastId` returns 0 before the first frame instead of reading an empty array
* only `Auto` scroll writes and reads the strip storage, so a tree without it keeps the map empty

### Performance

* measure and resolve walk the flat pre-order array, and the hover chain and a floating anchor follow parent indices instead of scanning the node array

## [0.7.0] - 2026-11-14

### Added

* `Gradient`, the four corner colors a fade is made of
* `AddCircleGradient`, `AddTriangleGradient`, `AddPolygonGradient`, `AddRegularPolygonGradient` and `AddImageGradient`, so every filled shape takes a fade
* `Edges`, one length per side, and `Edge` to build it

### Changed

* `PaintProc` replaces `DrawProc` and joins `Content`, so a custom leaf carries its own painting instead of a field on the node
* `Label`, `Image` and `Paint` take `Style`, `Width` and `Height`, so a leaf paints a box and takes a size without a `Row` or `Column` around it
* `Style.Background` is a `Background`, either one flat color or a `Gradient`
* `Style` carries `BorderColor` and `BorderWidth` as two fields, and `BorderWidth` measures each side, so a box underlines one side or rules between children
* `AddRectGradient` takes one `Gradient` instead of four loose colors
* `TextConfig` is gone, and its fields live on `TextContent`
* `Padding` is now `Edges` and `Pad` is now `Edge`, since the type also measures border thickness
* the three leaves take the payload, then the sizing, then the look, then the style, in that order
* an equal border on every side keeps the corner radius, and sides that differ paint as plain edges

### Removed

* `DrawProc`, replaced by `PaintProc`
* `Border`, replaced by `Style.BorderColor` and `Style.BorderWidth`
* `TextConfig`, since its fields moved to `TextContent`

### Fixed

* `inset`, `inner_rect` and the scroll bar measure the border per side instead of twice one width

## [0.6.1] - 2026-11-14

### Added

* `RectOverlaps`, which reports whether two rects share any area

### Fixed

* a scrolling axis clips even when it draws no bar, so `.Never` cuts the content that overflows
* a text wider than its box still draws, since the cull measures the painted block instead of the inner rect
* a stroke fills the wedge at each interior vertex, so corners stop notching

### Performance

* a node whose rect misses the clip skips its background, its border, its paint callback and its bar, and its text and image are culled too
* a convex fill writes one vertex per path point and indexes the fan into them, instead of three vertices per triangle
* a stroke edge writes one quad, four vertices instead of six

## [0.6.0] - 2026-11-08

### Added

* `ImageFit` with `Stretch`, `Contain` and `Cover`, setting how a texture fills the image rect
* `AddImage` on the draw list, with an optional UV range for a cropped quad
* `AddTextureFile` and `RemoveTexture` on the raylib backend, which owns the texture lifetime
* `AddFramebufferSize`, `AddDpiScale` and `SetUiScale`, so the host reports the framebuffer and the zoom
* `Frame.Scale`, the framebuffer pixels per layout unit

### Changed

* `Texture` is a value with the backend handle and the pixel size, and an image takes its intrinsic size from it divided by the DPI
* `Image` takes a `Texture` and `Width` and `Height` sizing instead of a raw handle and a `Size`, and takes a `Fit`
* `ImageConfig` loses `Size` and gains `Fit`
* text measures and rasterizes at the effective scale and stays logical in the layout
* the pointer arrives in screen units, and `AddMousePos` divides it by the UI zoom
* `ViewportSize` returns layout units instead of the surface pixels
* the raylib backend divides the DPI out of `Frame.Scale`, since raylib already applies it
* the atlas uses bilinear filtering when it is recreated

### Removed

* `AddViewportSize`, replaced by `AddFramebufferSize` and `AddDpiScale`
* `ImageConfig.Size`, since the texture carries the pixel size

### Fixed

* the image leaf draws its texture through the list, so an image inside a clip or a scroll paints instead of only measuring
* the draw and the pointer share the framebuffer scale, so a click lands on the element it paints at 125%

## [0.5.1] - 2026-11-07

### Fixed

- the text cache owns the text it keys on, so text built in a temporary buffer no longer leaves a key pointing at freed memory
- the vertex and index buffers grow geometrically, so a large mesh no longer copies the whole buffer for every primitive
- the raylib backend binds the texture after it opens the primitive, so raylib 5.5 paints glyphs instead of solid quads
- the raylib backend uploads the atlas in `Setup`, so the first frame samples text instead of the default white texture
- `odin check -vet` passes with `glaze_errors_assert` on and off

### Removed

- `glaze_text_cache`, since the cache is also what owns the wrapped lines

## [0.5.0] - 2026-11-03

### Added

- `Wrap` on `Label`, with `None` and `Word`: `Word` breaks a line between words when it does not fit the width
- `Align` on `Label`, with `Left`, `Center` and `Right`, placing each line inside the width the label got
- `ScrollMode` for each axis, with `Disabled`, `Auto`, `Always`, `Never` and `Reserve`

### Changed

- layout runs in three passes, so text wraps against the width it ends up with and its height follows the lines
- `Scroll` is a mode per axis instead of a set of axes, and `Style.ScrollBar` is gone
- `Paint` takes a width and a height, and its callback receives the element id instead of a user pointer
- `Grow` and `Fill` shrink by default, so siblings give up space before they overflow
- the wrapped lines of a text are cached, keyed by the text, font, size, mode and width

### Fixed

- `Storage` keys on the id and the type, so one element can hold a value of each type
- a label draws inside its padding and border instead of over them

## [0.4.1] - 2026-11-01

### Added

- `Hit` in `LayoutConfig`, so a container claims every hit inside its rect, padding included
- the scroll bar takes its own strip from the layout, keeps a gap from the content, and its thumb can be dragged

### Fixed

- the wheel reads the rects and clips of the previous frame again, since it now runs at the start of the frame
- the clip a node is tested against is the one it was drawn inside, so a box answers over its padding and its bar

## [0.4.0] - 2026-10-31

### Added

- `Hovered`, `Pressed` and `Clicked` read one id each, decided once at the start of the frame
- a click needs the press and the release on the same element
- hover respects the clip and the draw order, so the topmost element wins
- `ErrorProc` and `BindError`, one place for the host to receive a misuse message
- `glaze_errors_assert` and `glaze_checks`, `#config` flags with explicit defaults

### Changed

- `Active` is now `Pressed`, and the state reads `hover_id`, `press_id` and `click_id`
- `Pressed` keeps the press after the pointer leaves, which is what a drag needs
- each node keeps the clip it was drawn with, so the hit test needs no maps
- `Close`, `PopId` and `End` report through the error channel instead of asserting in debug only
- the duplicate id check is a map instead of a quadratic scan

## [0.3.0] - 2026-10-30

### Added

- `PushClipRect` and `PopClipRect` on the draw list, nesting by intersection
- `Clip` and `Scroll` on `LayoutConfig`, independent of each other
- `ScrollAxis` and the `Scroll` set, so a box scrolls on either axis or both
- `Storage`, an id keyed place for widgets to keep their own state
- `ScrollOffset` and `SetScroll` for reading and writing a scroll position
- `Style.ScrollBar`, drawing a bar on every axis that overflows
- `AddTriangleStroke`, `AddRegularPolygonFilled` and `AddRegularPolygonStroke`

### Changed

- `Rounding` is now `CornerRadius`, and `Round` is `Corners`
- `Style.Radius` is a `CornerRadius`, so corners round independently
- `AddRect`, `AddCircle`, `AddPolygon` and `AddRegularPolygon` take a `Stroke` suffix
- `Viewport` became `ViewportSize`, and `AddViewport` became `AddViewportSize`
- the raylib backend scissors each command to its clip

### Fixed

- `justify` now measures the space left after flex, not before
- `Close` asserts a matching `Open` and no open `PushId`

## [0.2.0] - 2026-10-29

### Added

- `DrawData` returns vertices, indices and draw commands instead of a command list, so the backend draws one mesh
- shapes: rounded rectangles with radii per corner, four corner gradients, circles, arcs, triangles, polygons and lines
- `Paint`, a leaf whose drawing runs once its rect is known
- font loading with `AddFontData` and `AddFontFile`, plus `AddFallbackFont` and `MeasureText`
- Lato Regular embedded, so text renders with no setup
- `ui/fonts/OFL.txt`, the license of the embedded font

### Changed

- text is measured and rasterized by the engine through fontstash, no longer by the host
- the backend uploads the glyph atlas and draws the mesh
- `AddText` and `AddTextRune` from input became `AddTypedText` and `AddTypedRune`
- `Label` takes a `Font`

### Removed

- `CommandRect`, `CommandText`, `CommandImage` and the `Command` union
- `MeasureTextProc` and `SetMeasureText`

## [0.1.0] - 2026-10-29

### Added

- two-pass layout: measure bottom-up, arrange top-down
- automatic ids from the parent and position, with `PushId` and `PopId` scopes
- text and image leaves sized by a backend callback
- typed draw-command list for the backend
- input state, delta time and clipboard
- raylib backend
