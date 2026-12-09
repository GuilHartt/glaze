#+build js
package main

import "core:fmt"
import "core:math"
import "core:strings"
import backend "../../backends/web"
import ext "../../extensions"
import plot "../../plot"
import ui "../../ui"
import widgets "../../widgets"

THEME_NAMES := [?]string{
	"Glaze Dark",
	"Glaze Light",
	"Nord",
	"Gruvbox Dark",
	"Gruvbox Light",
	"Catppuccin Mocha",
	"Catppuccin Latte",
	"Dracula",
	"Tokyo Night",
	"Rosé Pine",
	"Solarized Dark",
	"Solarized Light",
	"One Dark",
	"Everforest Dark",
	"Kanagawa",
	"Monokai Pro",
	"GitHub Light",
}

THEME_FILES := [?][]u8{
	#load("../../widgets/themes/glaze_dark.json"),
	#load("../../widgets/themes/glaze_light.json"),
	#load("../../widgets/themes/nord.json"),
	#load("../../widgets/themes/gruvbox_dark.json"),
	#load("../../widgets/themes/gruvbox_light.json"),
	#load("../../widgets/themes/catppuccin_mocha.json"),
	#load("../../widgets/themes/catppuccin_latte.json"),
	#load("../../widgets/themes/dracula.json"),
	#load("../../widgets/themes/tokyo_night.json"),
	#load("../../widgets/themes/rose_pine.json"),
	#load("../../widgets/themes/solarized_dark.json"),
	#load("../../widgets/themes/solarized_light.json"),
	#load("../../widgets/themes/one_dark.json"),
	#load("../../widgets/themes/everforest_dark.json"),
	#load("../../widgets/themes/kanagawa.json"),
	#load("../../widgets/themes/monokai.json"),
	#load("../../widgets/themes/github_light.json"),
}

ACCENTS := [5]ui.Color{
	ui.Hex(0x5B8CFF), // Blue
	ui.Hex(0x8B5CF6), // Violet
	ui.Hex(0x10B981), // Emerald
	ui.Hex(0xF59E0B), // Amber
	ui.Hex(0xF43F5E), // Rose
}

DROPDOWN_ITEMS := [?]string{
	"Item 01 — Alpha", "Item 02 — Beta", "Item 03 — Gamma", "Item 04 — Delta",
	"Item 05 — Epsilon", "Item 06 — Zeta", "Item 07 — Eta", "Item 08 — Theta",
	"Item 09 — Iota", "Item 10 — Kappa", "Item 11 — Lambda", "Item 12 — Omega",
}

DIR_NAMES     := [?]string{"Row", "RowReverse", "Column", "ColumnReverse"}
JUSTIFY_NAMES := [?]string{"Start", "Center", "End", "SpaceBetween", "SpaceAround", "SpaceEvenly"}
ALIGN_NAMES   := [?]string{"Start", "Center", "End", "Stretch"}
SIZING_NAMES  := [?]string{"Fit", "Fixed", "Grow", "Fill"}

ARROW_NAMES     := [?]string{"Disabled", "Auto", "Always"}
EDGE_NAMES      := [?]string{"Bottom", "Top"}
WRAP_NAMES      := [?]string{"None", "Word"}
TEXTALIGN_NAMES := [?]string{"Left", "Center", "Right", "Justify"}
VALIGN_NAMES    := [?]string{"Top", "Center", "Bottom"}
FILTER_NAMES    := [?]string{"None", "FilterDigits", "FilterDecimal", "FilterHexadecimal", "FilterUppercase"}

TREE_ASSETS := [?]string{
	"hero_mesh.glb", "floor_tile.png", "studio_hdri.exr", "pbr_shader.glsl",
	"ui_theme.json", "camera_rig.odin", "audio_bank.wav", "readme.md",
}

SAMPLE_TEXT :: "Glaze lays out declarative immediate-mode trees in four CSS-order Flexbox passes. Wrapped text feeds back into height measurement, supports Left, Center, Right, and Justify alignment, MaxLines truncation, and UTF-8 safe Ellipsis (…)."

DemoTab :: struct {
	Name:    string,
	Summary: string,
	Icon:    ui.Icon,
	Open:    bool,
}

State :: struct {
	// Global bar
	ThemeIdx:     int,
	AccentIdx:    int,
	UiScale:      f32,
	ReduceMotion: bool,
	ShowModal:    bool,
	ModalFlags:   widgets.ModalFlags,
	FpsSmooth:    f32,
	FrameHistory: [120]f64,
	Elapsed:      f64,

	// Tab 1: Widgets & Shadows
	WidgetDisabled:  bool,
	TooltipAllowDis: bool,
	ActionStatus:    string,
	SelBold:         bool,
	SelItalic:       bool,
	SelUnderline:    bool,
	SelLock:         bool,
	SelView:         int,
	SelMode:         int,
	CheckA, CheckB:  bool,
	RadioVal:        int,
	SwitchVal:       bool,
	DropVal:         int,
	HVal:            f64,
	HIntVal:         int,
	V1, V2, V3:      f64,
	NumX, NumY, NumZ: f64,
	NumCount:        int,
	NumAngle:        f32,
	NumScale:        f32,
	NumVal:          f64,
	NumStep:         f64,
	NumDecimals:     f64,
	ShadowX:         f64,
	ShadowY:         f64,
	ShadowBlur:      f64,
	ShadowSpread:    f64,
	ShadowAlpha:     f64,
	ShadowRadius:    f64,

	// Tab 2: Flexbox Layout
	FlexDir:     int,
	FlexJustify: int,
	FlexAlign:   int,
	FlexSizing:  int,
	FlexFixed:   f64,
	FlexGap:     f64,
	FlexPad:     f64,

	// Tab 3: Tree, Tabs & Menus
	TreeFlags:     widgets.TreeFlags,
	TreeSelected:  string,
	SubTabArrows:  int,
	SubTabReorder: bool,
	SubTabEdge:    int,
	SubTabs:       [4]DemoTab,
	MenuGrid:      bool,
	MenuSnap:      bool,
	MenuStatus:    string,

	// Tab 4: Typography, Text, Color & Icons
	TextWrap:       int,
	TextAlign:      int,
	TextVAlign:     int,
	TextMaxLines:   f64,
	TextEllipsis:   bool,
	TextFontSize:   f64,
	TextBoxW:       f64,
	InputFilter:    int,
	InputMask:      bool,
	InputReadOnly:  bool,
	InputDisabled:  bool,
	EditWrap:       bool,
	InputBuf:       [dynamic]u8,
	EditBuf:        [dynamic]u8,
	ColorParts:     widgets.ColorParts,
	PickerColor:    ui.Color,
	FieldColor:     ui.Color,
	FieldCompact:   ui.Color,
	FieldSliders:   ui.Color,
	IconSearch:     [dynamic]u8,
	SelectedIcon:   ui.Icon,

	// Tab 5: Animations & Custom
	Segment:   int,
	GaugeVal:  f64,
	PolySides: f64,

	// Tab 6: Plotting
	PlotFlags: plot.PlotFlags,
	PieDonut:  f64,
	PlotSinX:  [64]f64,
	PlotSinY:  [64]f64,
	PlotCosY:  [64]f64,

	// Tab 7: Extensions
	CurveA:      [dynamic]ext.CurvePoint,
	CurveB:      [dynamic]ext.CurvePoint,
	CurveFlags:  ext.CurveFlags,
	Playhead:    f32,
	Playing:     bool,
	CurvePreset: int,
	GradStops:   [dynamic]ext.GradientStop,
	GradBlend:   int,
	GradPreset:  int,
	GradPicker:  bool,
}

g: State

apply_theme :: proc(idx: int) {
	g.ThemeIdx = clamp(idx, 0, len(THEME_FILES) - 1)
	if parsed, ok := widgets.LoadThemeData(THEME_FILES[g.ThemeIdx]); ok {
		widgets.SetTheme(parsed)
		g.AccentIdx = -1
	}
}

apply_accent :: proc(idx: int) {
	g.AccentIdx = clamp(idx, 0, len(ACCENTS) - 1)
	acc := ACCENTS[g.AccentIdx]
	common := widgets.CurrentTheme().common
	common.Color[.Accent] = acc
	common.Color[.Focus] = {acc.r, acc.g, acc.b, 190}
	widgets.SetTheme(widgets.BuildTheme(common))
}

init_state :: proc() {
	g.UiScale = 1.2
	g.FpsSmooth = 60

	g.ActionStatus = "Interact with any widget to inspect its behavior."
	g.TooltipAllowDis = true
	g.SelBold = true
	g.SelView = 1
	g.SelMode = 0
	g.CheckA = true
	g.RadioVal = 1
	g.SwitchVal = true
	g.HVal = 65
	g.HIntVal = 4
	g.V1, g.V2, g.V3 = 76, 44, 88
	g.NumX, g.NumY, g.NumZ = 128.0, 64.5, -12.0
	g.NumCount = 42
	g.NumAngle = 45.0
	g.NumScale = 1.25
	g.NumVal = 199.95
	g.NumStep = 0.5
	g.NumDecimals = 2
	g.ShadowX = 0
	g.ShadowY = 12
	g.ShadowBlur = 28
	g.ShadowSpread = -2
	g.ShadowAlpha = 150
	g.ShadowRadius = 12

	g.FlexDir = 0
	g.FlexJustify = 3 // SpaceBetween
	g.FlexAlign = 1   // Center
	g.FlexSizing = 1  // Fixed
	g.FlexFixed = 64
	g.FlexGap = 10
	g.FlexPad = 14

	g.TreeFlags = {.Lines}
	g.TreeSelected = "Camera"
	g.SubTabArrows = 1 // Auto
	g.SubTabReorder = true
	g.SubTabEdge = 1 // Top
	g.SubTabs = {
		{Name = "main.odin",   Summary = "Application entry point and main frame loop.", Icon = .Code,     Open = true},
		{Name = "layout.odin", Summary = "Four-pass flexbox layout engine.",             Icon = .Layout,   Open = true},
		{Name = "draw.odin",   Summary = "Batched tessellation and drop shadows.",       Icon = .Image,    Open = true},
		{Name = "tabbar.odin", Summary = "Immediate-mode TabBar and Tab widgets.",       Icon = .Terminal, Open = true},
	}
	g.MenuGrid = true
	g.MenuStatus = "Open File or View to test cascading submenus."

	g.TextWrap = 1 // Word
	g.TextAlign = 0
	g.TextVAlign = 1 // Center
	g.TextMaxLines = 0
	g.TextEllipsis = true
	g.TextFontSize = 15
	g.TextBoxW = 360
	g.EditWrap = true
	append(&g.InputBuf, "Hello Glaze 2026")
	append(&g.EditBuf, "Multi-line TextEdit with word wrap, selection (Shift+Arrows), Tab indent, and automatic horizontal + vertical scroll.\nThis is an intentionally long single line designed to overflow even wide desktop monitors so unchecking Wrap immediately activates the horizontal scrollbar and horizontal caret auto-scrolling inside the editor without resizing the window.\n\nTry toggling Wrap, ReadOnly, or Disabled above!")
	g.ColorParts = {.Field, .Hue, .Alpha, .RGBA, .HSV, .Hex, .Chip}
	g.PickerColor = ui.Hex(0x5B8CFF)
	g.FieldColor = ui.Hex(0x10B981)
	g.FieldCompact = ui.Hex(0x8B5CF6)
	g.FieldSliders = ui.Hex(0xF59E0B, 180)
	g.SelectedIcon = .Sparkles

	g.GaugeVal = 0.74
	g.PolySides = 6

	g.PlotFlags = {.Crosshairs}
	g.PieDonut = 0.56
	for i in 0 ..< len(g.FrameHistory) do g.FrameHistory[i] = 16.6
	for i in 0 ..< len(g.PlotSinX) {
		t := f64(i) / f64(len(g.PlotSinX) - 1) * 4.0 * math.PI
		g.PlotSinX[i] = t
		g.PlotSinY[i] = math.sin(t)
		g.PlotCosY[i] = math.cos(t) * 0.75
	}

	g.CurveFlags = {.ClampBounds, .Shaded}
	ext.ApplyCurvePreset(&g.CurveA, .EaseInOut)
	append(&g.CurveB,
		ext.CurvePoint{Time = 0.0, Value = 0.15, Mode = .Auto},
		ext.CurvePoint{Time = 0.35, Value = 0.85, Mode = .Auto},
		ext.CurvePoint{Time = 0.7, Value = 0.35, Mode = .Auto},
		ext.CurvePoint{Time = 1.0, Value = 0.9, Mode = .Auto},
	)
	ext.AutoTangents(g.CurveB[:])
	g.Playhead = 0.35
	g.Playing = true
	g.CurvePreset = 3

	ext.ApplyGradientPreset(&g.GradStops, .Sunset)
	g.GradPreset = 2
	g.GradPicker = true

	apply_accent(0)
}

main :: proc() {
	if !backend.Setup("glaze") do return
	init_state()
}

@(export)
step :: proc "odin" (delta_time: f64) -> (keep_going: bool) {
	dt := clamp(f32(delta_time), 0.0001, 0.1)
	g.Elapsed += f64(dt)

	fps := 1.0 / dt
	g.FpsSmooth = g.FpsSmooth * 0.92 + fps * 0.08
	ms := f64(dt) * 1000.0
	copy(g.FrameHistory[:len(g.FrameHistory) - 1], g.FrameHistory[1:])
	g.FrameHistory[len(g.FrameHistory) - 1] = clamp(ms, 0, 50)

	if g.Playing {
		g.Playhead = math.mod(g.Playhead + dt * 0.32, 1.0)
	}

	// Apply UI scale BEFORE backend.Update and ui.Begin so pointer coordinates and root size stay in sync.
	ui.SetUiScale(g.UiScale)
	backend.Update(dt)
	ui.Begin()

	if ui.Column({Width = ui.Fill(), Height = ui.Fill()}) {
		draw_header()
		draw_tabs()
	}
	draw_modal()

	ui.End()
	backend.Clear(widgets.CurrentTheme().Color[.Background])
	backend.Render()
	free_all(context.temp_allocator)
	return true
}

card_box :: proc() -> ui.BoxStyle {
	theme := widgets.CurrentTheme()
	return {
		Background   = theme.Color[.Surface],
		BorderColor  = theme.Color[.BorderColor],
		BorderWidth  = ui.Edge(1),
		CornerRadius = ui.Corners(8),
	}
}

accent_button_style :: proc() -> widgets.ButtonStyle {
	theme := widgets.CurrentTheme()
	acc := theme.Color[.Accent]
	b := widgets.CurrentButtonStyle()
	b.Box[.Default].Background = acc
	b.Box[.Default].BorderColor = acc
	b.Box[.Hovered].Background = ui.Blend(acc, ui.Hex(0xFFFFFF), 0.12)
	b.Box[.Hovered].BorderColor = b.Box[.Hovered].Background.(ui.Color)
	b.Box[.Pressed].Background = ui.Blend(acc, ui.Hex(0x000000), 0.14)
	b.Box[.Pressed].BorderColor = b.Box[.Pressed].Background.(ui.Color)
	fg := theme.Checkbox.Check[.Default]
	b.Text[.Default] = fg
	b.Text[.Hovered] = fg
	b.Text[.Pressed] = fg
	return b
}

bit_toggle :: proc(Label: string, Set: ^bit_set[$E], Flag: E, loc := #caller_location) {
	on := Flag in Set^
	if widgets.Checkbox(Label, &on, loc = loc) {
		if on do Set^ += {Flag}
		else do Set^ -= {Flag}
	}
}

labeled_slider :: proc(Label: string, Val: ^f64, Min, Max: f64, Fmt: string, LabelW: f32 = 72, loc := #caller_location) {
	theme := widgets.CurrentTheme()
	if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}, loc = loc) {
		ui.Label(Label, {Width = ui.Fixed(LabelW), Hit = .Ignore}, {Size = 12.5, Color = theme.Color[.Muted]})
		widgets.HSlider(Val, Min, Max, {Width = ui.Fill()})
		ui.Label(fmt.tprintf(Fmt, Val^), {Width = ui.Fixed(48), Hit = .Ignore}, {Size = 12, Color = theme.Color[.Text], TextAlign = .Right})
	}
}

draw_header :: proc() {
	theme := widgets.CurrentTheme()
	bar_box := ui.BoxStyle{
		Background  = theme.Color[.Background],
		BorderColor = theme.Color[.BorderColor],
		BorderWidth = {Bottom = 1},
	}

	quiet_icon := widgets.CurrentButtonIconStyle()
	quiet_icon.FontSize = 14
	quiet_icon.Text[.Default] = theme.Color[.Muted]
	quiet_icon.Text[.Hovered] = theme.Color[.Text]

	quiet_check := widgets.CurrentCheckboxStyle()
	quiet_check.FontSize = 13
	quiet_check.Metric = 16
	quiet_check.Gap = 7
	quiet_check.Text[.Default] = theme.Color[.Muted]
	quiet_check.Text[.Hovered] = theme.Color[.Text]

	quiet_dd := widgets.CurrentDropDownStyle()
	quiet_dd.FontSize = 12.5
	quiet_dd.Pad = ui.Edge(10, 4)

	if ui.Row({Width = ui.Fill(), Height = ui.Fixed(44), Pad = ui.Edge(16, 0), Justify = .SpaceBetween, Align = .Center}, bar_box) {
		if ui.Row({Gap = 9, Align = .Center}) {
			ui.Glyph(.Sparkles, {Hit = .Ignore}, {Color = theme.Color[.Accent], Size = 16})
			ui.Label("Glaze", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})
			ui.Label(fmt.tprintf("·  %.0f FPS", g.FpsSmooth), {Hit = .Ignore}, {Size = 12.5, Color = theme.Color[.Muted]})
		}

		if ui.Row({Gap = 12, Align = .Center}) {
			if widgets.DropDown(&g.ThemeIdx, THEME_NAMES[:], {Width = ui.Fixed(158)}, &quiet_dd) {
				apply_theme(g.ThemeIdx)
			}

			if ui.Row({Gap = 6, Align = .Center}) {
				for col, i in ACCENTS {
					ui.PushId(i)
					sel := i == g.AccentIdx
					ring := ui.BoxStyle{
						Background   = col if sel else ui.Color{col.r, col.g, col.b, 195},
						BorderColor  = theme.Color[.Text] if sel else ui.Color{0, 0, 0, 80},
						BorderWidth  = ui.Edge(2 if sel else 1),
						CornerRadius = ui.Corners(99),
					}
					if ui.Row({Width = ui.Fixed(16), Height = ui.Fixed(16), Hit = .Stop}, ring) {
						if ui.Hovered() do ui.SetCursor(.Hand)
						if ui.Clicked() do apply_accent(i)
					}
					ui.PopId()
				}
			}

			widgets.VSeparator(ui.Fixed(18))

			if ui.Row({Gap = 3, Align = .Center}) {
				if widgets.ButtonIcon(.Minus, {Width = ui.Fixed(24), Height = ui.Fixed(24)}, &quiet_icon) {
					g.UiScale = clamp(math.round((g.UiScale - 0.1) * 10) / 10, 0.8, 1.6)
				}
				ui.Label(fmt.tprintf("%.0f%%", g.UiScale * 100), {Width = ui.Fixed(40), Hit = .Ignore}, {Size = 12.5, Color = theme.Color[.Muted], TextAlign = .Center})
				if widgets.ButtonIcon(.Plus, {Width = ui.Fixed(24), Height = ui.Fixed(24)}, &quiet_icon) {
					g.UiScale = clamp(math.round((g.UiScale + 0.1) * 10) / 10, 0.8, 1.6)
				}
			}
			widgets.Tooltip("UI Scale (ui.SetUiScale)")

			widgets.VSeparator(ui.Fixed(18))

			if widgets.Checkbox("Reduce Motion", &g.ReduceMotion, Style = &quiet_check) {
				ui.SetReduceMotion(g.ReduceMotion)
			}
		}
	}
}

draw_tabs :: proc() {
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16)}) {
		if widgets.TabBar({Arrows = .Auto, Reorder = true, Gap = 16, Scroll = {Vertical = .Auto}}) {
			if widgets.Tab("Widgets", {Icon = .SlidersVertical}) {
				tab_widgets()
			}
			if widgets.Tab("Flexbox Layout", {Icon = .Layout}) {
				tab_layout()
			}
			if widgets.Tab("Tree, Tabs & Menus", {Icon = .Folder}) {
				tab_navigation()
			}
			if widgets.Tab("Text & Typography", {Icon = .Type}) {
				tab_text()
			}
			if widgets.Tab("Color & Icons", {Icon = .Palette}) {
				tab_color_icons()
			}
			if widgets.Tab("Animations & Custom", {Icon = .Sparkles}) {
				tab_animations_custom()
			}
			if widgets.Tab("Plotting", {Icon = .Activity}) {
				tab_plotting()
			}
			if widgets.Tab("Extensions", {Icon = .Pencil}) {
				tab_extensions()
			}
		}
	}
}

// -----------------------------------------------------------------------------
// Tab 1: Widgets & Shadows (egui-style widget gallery with live option toggles)
// -----------------------------------------------------------------------------
tab_widgets :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 12.5, Color = theme.Color[.Muted]}
	dis := g.WidgetDisabled
	acc_btn := accent_button_style()

	// Global disabled toggle + live interaction readout
	if ui.Row({Width = ui.Fill(), Pad = ui.Edge(14, 10), Gap = 18, Align = .Center}, card_box()) {
		widgets.Checkbox("Disable All Widgets", &g.WidgetDisabled)
		ui.Label(g.ActionStatus, {Width = ui.Fill(), Hit = .Ignore}, {Size = 12.5, Color = theme.Color[.Muted], TextAlign = .Right, Ellipsis = true})
	}

	// Row 1: Buttons & LinkButton | Selection & Sliders
	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		// Buttons & LinkButton (all LinkUnderline modes shown side-by-side)
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card_box()) {
			ui.Label("Buttons & ButtonIcon", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 8, Align = .Center}) {
				if widgets.Button("Default", {Disabled = dis}) do g.ActionStatus = "Default Button clicked"
				if widgets.Button("Primary", {Disabled = dis}, &acc_btn, Icon = .Check) do g.ActionStatus = "Primary Button clicked"
				if widgets.Button("With Icon", {Disabled = dis}, Icon = .Sparkles) do g.ActionStatus = "Icon Button clicked"
				if widgets.ButtonIcon(.Settings, {Width = ui.Fixed(34), Height = ui.Fixed(34), Disabled = dis}) do g.ActionStatus = "Settings ButtonIcon clicked"
				if widgets.ButtonIcon(.Heart, {Width = ui.Fixed(34), Height = ui.Fixed(34), Disabled = dis}) do g.ActionStatus = "Heart ButtonIcon clicked"
				if widgets.ButtonIcon(.Plus, {Width = ui.Fixed(34), Height = ui.Fixed(34), Disabled = dis}) do g.ActionStatus = "Plus ButtonIcon clicked"
			}

			widgets.HSeparator()
			ui.Label("LinkButton (LinkUnderline Modes)", {Hit = .Ignore}, heading)
			ui.Label("Hover each link to compare Hover, Always, and Never underline styles:", {Hit = .Ignore}, muted)
			if ui.Row({Gap = 18, Align = .Center}) {
				link_hover := widgets.CurrentLinkButtonStyle()
				link_hover.Underline = .Hover
				if widgets.LinkButton("Hover (default)", {Disabled = dis}, &link_hover) do g.ActionStatus = "LinkButton (.Hover) clicked"

				link_always := widgets.CurrentLinkButtonStyle()
				link_always.Underline = .Always
				if widgets.LinkButton("Always", {Disabled = dis}, &link_always) do g.ActionStatus = "LinkButton (.Always) clicked"

				link_never := widgets.CurrentLinkButtonStyle()
				link_never.Underline = .Never
				if widgets.LinkButton("Never", {Disabled = dis}, &link_never) do g.ActionStatus = "LinkButton (.Never) clicked"

				if widgets.LinkButton("With Icon", {Disabled = dis}, &link_hover, Icon = .Link) do g.ActionStatus = "LinkButton (Icon) clicked"
			}

			widgets.HSeparator()
			ui.Label("Selectable (Framed Toggles & Radio Groups)", {Hit = .Ignore}, heading)
			if ui.Row({Width = ui.Fill(), Gap = 14, Align = .Center}) {
				// Multi-toggle icon & label toolbar (^bool)
				if ui.Row({Gap = 4, Align = .Center}) {
					if widgets.Selectable(.Bold, &g.SelBold, {Disabled = dis}) do g.ActionStatus = "Toggled Bold"
					widgets.Tooltip("Bold", {Placement = .Top, Delay = 0.08})
					if widgets.Selectable(.Italic, &g.SelItalic, {Disabled = dis}) do g.ActionStatus = "Toggled Italic"
					widgets.Tooltip("Italic", {Placement = .Top, Delay = 0.08})
					if widgets.Selectable(.Underline, &g.SelUnderline, {Disabled = dis}) do g.ActionStatus = "Toggled Underline"
					widgets.Tooltip("Underline", {Placement = .Top, Delay = 0.08})
					if widgets.Selectable("Lock", &g.SelLock, {Disabled = dis}, Icon = .Lock) do g.ActionStatus = "Toggled Lock"
				}

				widgets.VSeparator(ui.Fixed(22))

				// Icon-only framed radio group (^int, Value)
				if ui.Row({Gap = 4, Align = .Center}) {
					if widgets.Selectable(.List, &g.SelView, 0, {Disabled = dis}) do g.ActionStatus = "View: List"
					widgets.Tooltip("List View", {Placement = .Top, Delay = 0.08})
					if widgets.Selectable(.Layout, &g.SelView, 1, {Disabled = dis}) do g.ActionStatus = "View: Grid"
					widgets.Tooltip("Grid View", {Placement = .Top, Delay = 0.08})
					if widgets.Selectable(.Table, &g.SelView, 2, {Disabled = dis}) do g.ActionStatus = "View: Table"
					widgets.Tooltip("Table View", {Placement = .Top, Delay = 0.08})
				}

				widgets.VSeparator(ui.Fixed(22))

				// Framed label radio group (^int, Value)
				if ui.Row({Gap = 4, Align = .Center}) {
					if widgets.Selectable("Solid", &g.SelMode, 0, {Disabled = dis}) do g.ActionStatus = "Mode: Solid"
					if widgets.Selectable("Wire", &g.SelMode, 1, {Disabled = dis}) do g.ActionStatus = "Mode: Wire"
					if widgets.Selectable("Shaded", &g.SelMode, 2, {Disabled = dis}) do g.ActionStatus = "Mode: Shaded"
				}
			}
		}

		// Selection & Sliders
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card_box()) {
			ui.Label("Selection & Sliders", {Hit = .Ignore}, heading)
			if ui.Row({Width = ui.Fill(), Gap = 20}) {
				if ui.Column({Gap = 8}) {
					widgets.Checkbox("Checkbox A", &g.CheckA, {Disabled = dis})
					widgets.Checkbox("Checkbox B", &g.CheckB, {Disabled = dis})
					widgets.Switch("Switch", &g.SwitchVal, {Disabled = dis})
				}
				if ui.Column({Gap = 8}) {
					widgets.RadioButton("Radio 0", &g.RadioVal, 0, {Disabled = dis})
					widgets.RadioButton("Radio 1", &g.RadioVal, 1, {Disabled = dis})
					widgets.RadioButton("Radio 2", &g.RadioVal, 2, {Disabled = dis})
				}
				if ui.Row({Width = ui.Fill(), Height = ui.Fixed(94), Justify = .SpaceEvenly, Align = .Stretch}) {
					widgets.VSlider(&g.V1, 0, 100, {Height = ui.Fill(), Disabled = dis})
					widgets.VSlider(&g.V2, 0, 100, {Height = ui.Fill(), Disabled = dis})
					widgets.VSlider(&g.V3, 0, 100, {Height = ui.Fill(), Disabled = dis})
				}
			}

			widgets.DropDown(&g.DropVal, DROPDOWN_ITEMS[:], {Width = ui.Fill(), Disabled = dis})

			if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
				ui.Label("Float (f64)", {Width = ui.Fixed(72), Hit = .Ignore}, muted)
				widgets.HSlider(&g.HVal, 0, 100, {Width = ui.Fill(), Disabled = dis})
				ui.Label(fmt.tprintf("%.1f", g.HVal), {Width = ui.Fixed(40), Hit = .Ignore}, {Size = 12.5, Color = theme.Color[.Text], TextAlign = .Right})
			}

			if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
				ui.Label("Step (int)", {Width = ui.Fixed(72), Hit = .Ignore}, muted)
				widgets.HSlider(&g.HIntVal, 0, 10, {Width = ui.Fill(), Disabled = dis})
				ui.Label(fmt.tprintf("%d / 10", g.HIntVal), {Width = ui.Fixed(40), Hit = .Ignore}, {Size = 12.5, Color = theme.Color[.Text], TextAlign = .Right})
			}
		}
	}

	// Row 2: NumberInput Spotlight | Tooltips (all placements + TooltipBox) & Modal
	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		// Dedicated NumberInput Card
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
			ui.Label("NumberInput (Generic Drag-to-Scrub & Type)", {Hit = .Ignore}, heading)
			ui.Label("Drag horizontally to scrub, or click to type (Enter commits, Esc reverts).", {Hit = .Ignore}, muted)

			// 3D Vec3 row (f64, colored X/Y/Z Prefix via TextStyle.Prefix + Suffix + Bounds)
			if ui.Row({Width = ui.Fill(), Gap = 8, Align = .Center}) {
				ui.Label("Position", {Width = ui.Fixed(58), Hit = .Ignore}, muted)
				sx := widgets.CurrentTextStyle(); sx.Prefix = ui.Hex(0xE04F5F)
				sy := widgets.CurrentTextStyle(); sy.Prefix = ui.Hex(0x45B966)
				sz := widgets.CurrentTextStyle(); sz.Prefix = ui.Hex(0x4A89F3)
				widgets.NumberInput(&g.NumX, widgets.NumberConfig(f64){Width = ui.Fill(), Disabled = dis, Min = -500, Max = 500, Step = 1, Decimals = 1, Prefix = "X", Suffix = "px"}, &sx)
				widgets.NumberInput(&g.NumY, widgets.NumberConfig(f64){Width = ui.Fill(), Disabled = dis, Min = -500, Max = 500, Step = 1, Decimals = 1, Prefix = "Y", Suffix = "px"}, &sy)
				widgets.NumberInput(&g.NumZ, widgets.NumberConfig(f64){Width = ui.Fill(), Disabled = dis, Min = -500, Max = 500, Step = 1, Decimals = 1, Prefix = "Z", Suffix = "px"}, &sz)
			}

			// Generic int + f32 fields
			if ui.Row({Width = ui.Fill(), Gap = 8, Align = .Center}) {
				ui.Label("Typed", {Width = ui.Fixed(58), Hit = .Ignore}, muted)
				widgets.NumberInput(&g.NumCount, widgets.NumberConfig(int){Width = ui.Fill(), Disabled = dis, Min = 0, Max = 999, Step = 1, Prefix = "#"})
				widgets.NumberInput(&g.NumAngle, widgets.NumberConfig(f32){Width = ui.Fill(), Disabled = dis, Min = 0, Max = 360, Step = 0.5, Decimals = 1, Suffix = "°"})
				widgets.NumberInput(&g.NumScale, widgets.NumberConfig(f32){Width = ui.Fill(), Disabled = dis, Min = 0.1, Max = 10, Step = 0.05, Decimals = 2, Prefix = "×"})
			}

			widgets.HSeparator()
			// Interactive NumberConfig sandbox
			if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
				ui.Label("Custom", {Width = ui.Fixed(58), Hit = .Ignore}, muted)
				widgets.NumberInput(&g.NumVal, widgets.NumberConfig(f64){
					Width    = ui.Fill(),
					Disabled = dis,
					Min      = -100,
					Max      = 500,
					Step     = max(g.NumStep, 0.05),
					Decimals = u8(clamp(math.round(g.NumDecimals), 0, 3)),
					Prefix   = "$",
					Suffix   = " USD",
				})
			}
			if ui.Row({Width = ui.Fill(), Gap = 16}) {
				labeled_slider("Step", &g.NumStep, 0.05, 5.0, "%.2f", 46)
				labeled_slider("Decimals", &g.NumDecimals, 0, 3, "%.0f", 58)
			}
		}

		// Dedicated Tooltips & Modal Card
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
			if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
				ui.Label("Tooltips (TooltipPlacement & TooltipBox)", {Hit = .Ignore}, heading)
				widgets.Checkbox("AllowDisabled", &g.TooltipAllowDis)
			}
			ui.Label("Hover each badge to inspect all 5 placements and a rich TooltipBox:", {Hit = .Ignore}, muted)

			placements := [5]struct{ name: string, place: widgets.TooltipPlacement }{
				{"Pointer", .Pointer},
				{"Top",     .Top},
				{"Bottom",  .Bottom},
				{"Left",    .Left},
				{"Right",   .Right},
			}
			if ui.Row({Width = ui.Fill(), Gap = 6, Align = .Center}) {
				for p, i in placements {
					ui.PushId(i)
					_ = widgets.Button(p.name, {Width = ui.Fill(), Disabled = dis})
					widgets.Tooltip(fmt.tprintf("TooltipPlacement.%s", p.name), {
						Placement     = p.place,
						Delay         = 0.05,
						AllowDisabled = g.TooltipAllowDis,
					})
					ui.PopId()
				}
			}

			if ui.Row({Width = ui.Fill(), Gap = 8, Align = .Center}) {
				_ = widgets.Button("Hover for Rich TooltipBox", {Width = ui.Fill(), Disabled = dis}, Icon = .Info)
				if widgets.TooltipBox({Placement = .Top, Delay = 0.05, AllowDisabled = g.TooltipAllowDis, Gap = 4}) {
					if ui.Row({Gap = 6, Align = .Center}) {
						ui.Glyph(.Sparkles, {Hit = .Ignore}, {Color = theme.Color[.Accent], Size = 14})
						ui.Label("widgets.TooltipBox", {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Text]})
					}
					ui.Label("Supports arbitrary child widgets, icons, and custom layout.", {Hit = .Ignore}, {Size = 12, Color = theme.Color[.Muted]})
				}

				_ = widgets.Button("Disabled Target", {Disabled = true})
				widgets.Tooltip("Shown because AllowDisabled is on!", {
					Placement     = .Top,
					Delay         = 0.05,
					AllowDisabled = g.TooltipAllowDis,
				})
			}

			widgets.HSeparator()
			if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
				ui.Label("Modal Dialog (widgets.ModalFlags)", {Hit = .Ignore}, heading)
				if widgets.Button("Open Modal", {Disabled = dis}, &acc_btn, Icon = .Layers3) {
					g.ShowModal = true
				}
			}
			if ui.Row({Width = ui.Fill(), Gap = 14, Align = .Center}) {
				bit_toggle("CloseOnBackdrop", &g.ModalFlags, .CloseOnBackdrop)
				bit_toggle("CloseOnEscape", &g.ModalFlags, .CloseOnEscape)
			}
			if ui.Row({Width = ui.Fill(), Gap = 14, Align = .Center}) {
				bit_toggle("NoCloseButton", &g.ModalFlags, .NoCloseButton)
				bit_toggle("NoHeader", &g.ModalFlags, .NoHeader)
			}
		}
	}

	// BoxStyle.Shadow & CornerRadius Inspector
	if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card_box()) {
		ui.Label("Analytic Box Drop Shadow (ui.BoxStyle.Shadow)", {Hit = .Ignore}, heading)
		if ui.Row({Width = ui.Fill(), Gap = 24, Align = .Center}) {
			if ui.Column({Width = ui.Fill(), Gap = 8}) {
				labeled_slider("Offset X", &g.ShadowX, -24, 24, "%.0f px")
				labeled_slider("Offset Y", &g.ShadowY, -24, 32, "%.0f px")
				labeled_slider("Blur", &g.ShadowBlur, 0, 48, "%.0f px")
				labeled_slider("Spread", &g.ShadowSpread, -12, 16, "%.0f px")
				labeled_slider("Alpha", &g.ShadowAlpha, 0, 230, "%.0f")
				labeled_slider("Radius", &g.ShadowRadius, 0, 36, "%.0f px")
			}
			if ui.Row({Width = ui.Fill(), Height = ui.Fixed(190), Justify = .Center, Align = .Center}, {
				Background   = theme.Color[.SurfaceHovered],
				BorderColor  = theme.Color[.BorderColor],
				BorderWidth  = ui.Edge(1),
				CornerRadius = ui.Corners(8),
			}) {
				preview := ui.BoxStyle{
					Background   = theme.Color[.Surface],
					BorderColor  = theme.Color[.BorderColor],
					BorderWidth  = ui.Edge(1),
					CornerRadius = ui.Corners(f32(g.ShadowRadius)),
					Shadow = {
						Offset = {f32(g.ShadowX), f32(g.ShadowY)},
						Blur   = f32(g.ShadowBlur),
						Spread = f32(g.ShadowSpread),
						Color  = {0, 0, 0, u8(clamp(g.ShadowAlpha, 0, 255))},
					},
				}
				if ui.Column({Width = ui.Fixed(220), Height = ui.Fixed(96), Pad = ui.Edge(16), Justify = .Center, Align = .Center, Gap = 4}, preview) {
					ui.Label("BoxStyle.Shadow", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})
					ui.Label("Gaussian mesh · 0 extra draw calls", {Hit = .Ignore}, {Size = 12, Color = theme.Color[.Muted]})
				}
			}
		}
	}
}

// -----------------------------------------------------------------------------
// Tab 2: Full Flexbox Layout Playground (Direction, Justify, Align, Sizing, Gap, Pad)
// -----------------------------------------------------------------------------
tab_layout :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 12.5, Color = theme.Color[.Muted]}

	if ui.Column({Width = ui.Fill(), Height = ui.Grow(1), Pad = ui.Edge(18), Gap = 14}, card_box()) {
		ui.Label("Flexbox Layout Playground", {Hit = .Ignore}, heading)

		if ui.Row({Width = ui.Fill(), Gap = 12}) {
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("Direction", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.FlexDir, DIR_NAMES[:], {Width = ui.Fill()})
			}
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("Justify (Main Axis)", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.FlexJustify, JUSTIFY_NAMES[:], {Width = ui.Fill()})
			}
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("Align (Cross Axis)", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.FlexAlign, ALIGN_NAMES[:], {Width = ui.Fill()})
			}
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("Child Sizing", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.FlexSizing, SIZING_NAMES[:], {Width = ui.Fill()})
			}
		}

		if ui.Row({Width = ui.Fill(), Gap = 20}) {
			labeled_slider("Gap", &g.FlexGap, 0, 32, "%.0f px", 52)
			labeled_slider("Pad", &g.FlexPad, 0, 32, "%.0f px", 52)
			labeled_slider("Fixed", &g.FlexFixed, 44, 120, "%.0f px", 52)
		}

		dir: ui.Direction
		switch g.FlexDir {
		case 0: dir = .Row
		case 1: dir = .RowReverse
		case 2: dir = .Column
		case 3: dir = .ColumnReverse
		}
		just := ui.Justify(clamp(g.FlexJustify, 0, int(ui.Justify.SpaceEvenly)))
		align := ui.Align(clamp(g.FlexAlign, 0, int(ui.Align.Stretch)))

		horiz := dir == .Row || dir == .RowReverse
		child_main: ui.Sizing
		switch g.FlexSizing {
		case 0: child_main = ui.Fit()
		case 1: child_main = ui.Fixed(f32(g.FlexFixed))
		case 2: child_main = ui.Grow(1)
		case 3: child_main = ui.Fill(1)
		}
		child_cross := ui.Fill() if align == .Stretch else (ui.Fixed(56) if horiz else ui.Fixed(160))

		stage := ui.BoxStyle{
			Background   = theme.Color[.Background],
			BorderColor  = theme.Color[.Accent],
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(8),
		}

		stage_h := ui.Fill()
		stage_h.Min = 340
		ui.OpenNode({
			Width   = ui.Fill(),
			Height  = stage_h,
			Pad     = ui.Edge(f32(g.FlexPad)),
			Gap     = f32(g.FlexGap),
			Justify = just,
			Align   = align,
			Scroll  = {Vertical = .Auto, Horizontal = .Auto},
		}, stage, dir)

		colors := [4]ui.Color{ui.Hex(0x5B8CFF), ui.Hex(0x8B5CF6), ui.Hex(0x10B981), ui.Hex(0xF59E0B)}
		labels := [4]string{"#1 Short", "#2 Medium Item", "#3 Wide", "#4"}
		for i in 0 ..< 4 {
			ui.PushId(i)
			w := child_main if horiz else child_cross
			h := child_cross if horiz else child_main
			if ui.Column({Width = w, Height = h, Pad = ui.Edge(10, 6), Justify = .Center, Align = .Center, Gap = 2, Clip = true}, {
				Background   = colors[i],
				CornerRadius = ui.Corners(6),
			}) {
				r := ui.ElementRect()
				ui.Label(labels[i], {Hit = .Ignore}, {Size = 13, Color = ui.Hex(0xFFFFFF), Ellipsis = true})
				ui.Label(fmt.tprintf("%.0f×%.0f", r.w, r.h), {Hit = .Ignore}, {Size = 11, Color = ui.Hex(0xFFFFFF, 195)})
			}
			ui.PopId()
		}
		ui.CloseNode()
	}
}

// -----------------------------------------------------------------------------
// Tab 3: TreeNode, Nested TabBar & Cascading Menus
// -----------------------------------------------------------------------------
tab_navigation :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 12.5, Color = theme.Color[.Muted]}

	// Cascading Menu Bar
	if ui.Row({Width = ui.Fill(), Pad = ui.Edge(12, 8), Gap = 8, Align = .Center, Justify = .SpaceBetween}, card_box()) {
		if ui.Row({Gap = 6, Align = .Center}) {
			if widgets.MenuButton("File") {
				if widgets.MenuItem("New Scene", {Icon = .File, Shortcut = "Ctrl+N"}) do g.MenuStatus = "File > New Scene"
				if widgets.MenuItem("Save", {Icon = .Save, Shortcut = "Ctrl+S"}) do g.MenuStatus = "File > Save"
				if widgets.MenuButton("Export As...", Icon = .Download) {
					if widgets.MenuItem("glTF Binary (.glb)") do g.MenuStatus = "Exported .glb"
					if widgets.MenuItem("PNG Screenshot") do g.MenuStatus = "Exported .png"
				}
				widgets.HSeparator()
				if widgets.MenuItem("Open Modal", {Icon = .Layers3}) do g.ShowModal = true
			}
			if widgets.MenuButton("View") {
				if widgets.MenuItem("Show Grid", {Icon = .Check if g.MenuGrid else .Unknown}) {
					g.MenuGrid = !g.MenuGrid
					g.MenuStatus = "Toggled Grid"
				}
				if widgets.MenuItem("Snap to Grid", {Icon = .Check if g.MenuSnap else .Unknown}) {
					g.MenuSnap = !g.MenuSnap
					g.MenuStatus = "Toggled Snap"
				}
			}
		}
		ui.Label(g.MenuStatus, {Hit = .Ignore}, muted)
	}

	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		// TreeNode with ALL flags + scrollable body + persistent state
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
			ui.Label("TreeNode / TreeLeaf / TreeItem (All TreeFlags)", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 12, Align = .Center}) {
				bit_toggle("Lines", &g.TreeFlags, .Lines)
				bit_toggle("OpenOnArrow", &g.TreeFlags, .OpenOnArrow)
				bit_toggle("OpenOnDoubleClick", &g.TreeFlags, .OpenOnDoubleClick)
			}
			if ui.Row({Gap = 12, Align = .Center}) {
				bit_toggle("NoArrow", &g.TreeFlags, .NoArrow)
				bit_toggle("Bullet", &g.TreeFlags, .Bullet)
				bit_toggle("Framed", &g.TreeFlags, .Framed)
			}

			nflags :: proc(name: string, def := false) -> widgets.TreeFlags {
				f := g.TreeFlags - {.Bullet}
				if def do f += {.DefaultOpen}
				if g.TreeSelected == name do f += {.Selected}
				return f
			}
			lflags :: proc(name: string) -> widgets.TreeFlags {
				f := g.TreeFlags & {.NoArrow, .Bullet}
				if g.TreeSelected == name do f += {.Selected}
				return f
			}

			if widgets.TreeNode("Scene", {Icon = .Globe, Flags = nflags("Scene", true)}) {
				if widgets.TreeNode("Camera", {Icon = .Camera, Flags = nflags("Camera", true)}) {
					if widgets.TreeLeaf("Perspective Lens", {Icon = .Eye, Flags = lflags("Perspective Lens")}) {
						g.TreeSelected = "Perspective Lens"
					}
				}
				if ui.Clicked() do g.TreeSelected = "Camera"

				if widgets.TreeNode("Assets (Scrollable Body)", {
					Icon   = .Folder,
					Flags  = nflags("Assets", true),
					Height = ui.Sizing{Kind = .Fit, Max = 115},
					Scroll = {Vertical = .Auto},
				}) {
					for a in TREE_ASSETS {
						ui.PushId(a)
						if widgets.TreeLeaf(a, {Icon = .File, Flags = lflags(a)}) do g.TreeSelected = a
						ui.PopId()
					}
				}
				if ui.Clicked() do g.TreeSelected = "Assets"

				if widgets.TreeItem({Flags = lflags("Custom TreeItem")}) {
					ui.Label("Custom TreeItem", {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Text]})
					widgets.Switch("", &g.SwitchVal)
				}
				if ui.Clicked() do g.TreeSelected = "Custom TreeItem"
			}
			if ui.Clicked() do g.TreeSelected = "Scene"
			ui.Label("Collapse & reopen Scene: child open states and scroll position persist!", {Hit = .Ignore}, muted)
		}

		// Nested TabBar Playground
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
			ui.Label("TabBar & Tab Playground", {Hit = .Ignore}, heading)
			if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
				widgets.Checkbox("Reorder", &g.SubTabReorder)
				ui.Label("Arrows", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.SubTabArrows, ARROW_NAMES[:], {Width = ui.Fixed(104)})
				ui.Label("Edge", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.SubTabEdge, EDGE_NAMES[:], {Width = ui.Fixed(96)})
			}

			tb_style := widgets.CurrentTabBarStyle()
			tb_style.Indicator.Edge = widgets.TabEdge(g.SubTabEdge)
			if widgets.TabBar({
				Height  = ui.Fixed(210),
				Arrows  = widgets.TabArrows(g.SubTabArrows),
				Reorder = g.SubTabReorder,
				Gap     = 8,
			}, &tb_style) {
				for &tab in g.SubTabs {
					ui.PushId(tab.Name)
					if widgets.Tab(tab.Name, {Icon = tab.Icon}, &tab.Open) {
						ui.Label(tab.Name, {Hit = .Ignore}, {Size = 16, Color = theme.Color[.Text]})
						ui.Label(tab.Summary, {Width = ui.Fill(), Hit = .Ignore}, {Size = 13.5, Color = theme.Color[.Muted], Wrap = .Word})
					}
					ui.PopId()
				}
				if widgets.Tab("pinned.md", {Icon = .Book}) {
					ui.Label("pinned.md", {Hit = .Ignore}, {Size = 16, Color = theme.Color[.Text]})
					ui.Label("Omitting Open creates a pinned tab without a close button.", {Width = ui.Fill(), Hit = .Ignore}, {Size = 13.5, Color = theme.Color[.Muted], Wrap = .Word})
				}
			}

			any_closed := false
			for t in g.SubTabs do if !t.Open do any_closed = true
			if widgets.LinkButton("Restore closed tabs", {Disabled = !any_closed}, Icon = .Undo) {
				for &t in g.SubTabs do t.Open = true
			}
		}
	}
}

// -----------------------------------------------------------------------------
// Tab 4: Typography Flags & Text Inputs (TextInput + TextEdit with H/V scroll)
// -----------------------------------------------------------------------------
tab_text :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 12.5, Color = theme.Color[.Muted]}

	// 1. Live Typography & LabelStyle Flags Playground
	if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card_box()) {
		ui.Label("Typography & LabelStyle Playground", {Hit = .Ignore}, heading)

		if ui.Row({Width = ui.Fill(), Gap = 12, Align = .End}) {
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("Wrap", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.TextWrap, WRAP_NAMES[:], {Width = ui.Fill()})
			}
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("TextAlign", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.TextAlign, TEXTALIGN_NAMES[:], {Width = ui.Fill()})
			}
			if ui.Column({Width = ui.Fill(), Gap = 4}) {
				ui.Label("VerticalAlign", {Hit = .Ignore}, muted)
				widgets.DropDown(&g.TextVAlign, VALIGN_NAMES[:], {Width = ui.Fill()})
			}
			widgets.Checkbox("Ellipsis (…)", &g.TextEllipsis)
		}

		if ui.Row({Width = ui.Fill(), Gap = 18}) {
			labeled_slider("Box Width", &g.TextBoxW, 140, 620, "%.0f px", 68)
			labeled_slider("Font Size", &g.TextFontSize, 12, 28, "%.0f px", 68)
			labeled_slider("MaxLines", &g.TextMaxLines, 0, 5, "%.0f", 64)
		}

		if ui.Row({Width = ui.Fill(), Pad = ui.Edge(14), Justify = .Center}, {Background = theme.Color[.Background], BorderColor = theme.Color[.BorderColor], BorderWidth = ui.Edge(1), CornerRadius = ui.Corners(8)}) {
			ui.Label(SAMPLE_TEXT, {
				Width  = ui.Fixed(f32(g.TextBoxW)),
				Height = ui.Fixed(116),
				Pad    = ui.Edge(12),
				Clip   = true,
			}, {
				Box           = {Background = theme.Color[.Surface], BorderColor = theme.Color[.Accent], BorderWidth = ui.Edge(1), CornerRadius = ui.Corners(6)},
				Color         = theme.Color[.Text],
				Size          = f32(g.TextFontSize),
				Wrap          = ui.WrapMode(g.TextWrap),
				TextAlign     = ui.TextAlign(g.TextAlign),
				VerticalAlign = ui.VerticalAlign(g.TextVAlign),
				MaxLines      = u16(math.round(g.TextMaxLines)),
				Ellipsis      = g.TextEllipsis,
			})
		}
	}

	// 2. TextInput & TextEdit with live filter/mode toggles + horizontal & vertical auto-scroll
	if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
		ui.Label("TextInput & TextEdit Options", {Hit = .Ignore}, heading)

		if ui.Row({Width = ui.Fill(), Gap = 12, Align = .Center}) {
			ui.Label("Filter", {Hit = .Ignore}, muted)
			widgets.DropDown(&g.InputFilter, FILTER_NAMES[:], {Width = ui.Fixed(180)})
			widgets.Checkbox("Mask", &g.InputMask)
			widgets.Checkbox("ReadOnly", &g.InputReadOnly)
			widgets.Checkbox("Disabled", &g.InputDisabled)
		}

		filter: widgets.CharFilter
		switch g.InputFilter {
		case 1: filter = widgets.FilterDigits
		case 2: filter = widgets.FilterDecimal
		case 3: filter = widgets.FilterHexadecimal
		case 4: filter = widgets.FilterUppercase
		}

		widgets.TextInput(&g.InputBuf, {
			Width       = ui.Fill(),
			Placeholder = "Type to test filter / mask / selection...",
			Filter      = filter,
			Mask        = '*' if g.InputMask else 0,
			ReadOnly    = g.InputReadOnly,
			Disabled    = g.InputDisabled,
		})

		if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
			ui.Label("TextEdit (horizontal + vertical auto-scroll when Wrap is off)", {Hit = .Ignore}, muted)
			widgets.Checkbox("Wrap", &g.EditWrap)
		}
		widgets.TextEdit(&g.EditBuf, {
			Width    = ui.Fill(),
			Height   = ui.Fixed(170),
			Wrap     = g.EditWrap,
			ReadOnly = g.InputReadOnly,
			Disabled = g.InputDisabled,
			Scroll   = ui.Scroll{Vertical = .Auto, Horizontal = .Auto},
		})
	}
}

// -----------------------------------------------------------------------------
// Tab 5: ColorPicker, ColorField & Swatch + 594 Lucide Icon Browser
// -----------------------------------------------------------------------------
tab_color_icons :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 12.5, Color = theme.Color[.Muted]}

	// Row 1 (fixed height): Inline ColorPicker card | Dedicated ColorField (Popup) & Swatch card
	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		// Dedicated fixed-height scrollable inline ColorPicker card
		if ui.Column({Width = ui.Fixed(400), Height = ui.Fixed(450), Pad = ui.Edge(18), Gap = 12, Scroll = {Vertical = .Auto}}, card_box()) {
			ui.Label("ColorPicker (Inline + ColorParts)", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 8, Align = .Center}) {
				bit_toggle("Field", &g.ColorParts, .Field)
				bit_toggle("Hue", &g.ColorParts, .Hue)
				bit_toggle("Alpha", &g.ColorParts, .Alpha)
				bit_toggle("Chip", &g.ColorParts, .Chip)
			}
			if ui.Row({Gap = 10, Align = .Center}) {
				bit_toggle("RGBA", &g.ColorParts, .RGBA)
				bit_toggle("HSV", &g.ColorParts, .HSV)
				bit_toggle("Hex", &g.ColorParts, .Hex)
			}

			parts := g.ColorParts if g.ColorParts != {} else widgets.ColorParts{.Field, .Hue}
			widgets.ColorPicker(&g.PickerColor, parts, {Width = ui.Fill()})
		}

		// Dedicated ColorField (Popup presets) & Swatch (Alpha Checkerboard) card
		if ui.Column({Width = ui.Fill(), Height = ui.Fixed(450), Pad = ui.Edge(18), Gap = 14}, card_box()) {
			ui.Label("ColorField (Popup Presets)", {Hit = .Ignore}, heading)
			ui.Label("Click any field to open a floating ColorPicker popup with custom ColorParts:", {Hit = .Ignore}, muted)

			if ui.Row({Width = ui.Fill(), Gap = 12, Align = .Center}) {
				ui.Label("Full Picker", {Width = ui.Fixed(110), Hit = .Ignore}, muted)
				widgets.ColorField(&g.FieldColor, {.Field, .Hue, .Alpha, .RGBA, .HSV, .Hex, .Chip}, {Width = ui.Fill()})
			}
			if ui.Row({Width = ui.Fill(), Gap = 12, Align = .Center}) {
				ui.Label("Compact", {Width = ui.Fixed(110), Hit = .Ignore}, muted)
				widgets.ColorField(&g.FieldCompact, {.Field, .Hue, .Hex}, {Width = ui.Fill()})
			}
			if ui.Row({Width = ui.Fill(), Gap = 12, Align = .Center}) {
				ui.Label("Sliders + Alpha", {Width = ui.Fixed(110), Hit = .Ignore}, muted)
				widgets.ColorField(&g.FieldSliders, {.Hue, .Alpha, .RGBA, .Hex, .Chip}, {Width = ui.Fill()})
			}

			widgets.HSeparator()
			ui.Label("Swatch (Opaque & Translucent Checkerboard)", {Hit = .Ignore}, heading)
			ui.Label("Click any swatch to load it into the inline ColorPicker on the left:", {Hit = .Ignore}, muted)

			palette := [?]ui.Color{
				ui.Hex(0x5B8CFF), ui.Hex(0x8B5CF6), ui.Hex(0x10B981), ui.Hex(0xF59E0B), ui.Hex(0xF43F5E), ui.Hex(0x06B6D4),
				ui.Hex(0x5B8CFF, 160), ui.Hex(0x8B5CF6, 140), ui.Hex(0x10B981, 120), ui.Hex(0xF59E0B, 100), ui.Hex(0xF43F5E, 80), ui.Hex(0xFFFFFF, 90),
			}
			if ui.Row({Width = ui.Fill(), Gap = 8, Align = .Center}) {
				for col, i in palette {
					ui.PushId(i)
					if widgets.Swatch(col, {Width = ui.Fill(), Height = ui.Fixed(32)}) {
						g.PickerColor = col
					}
					ui.PopId()
				}
			}

			// Live comparison strip of the 4 active colors
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 10, Align = .Stretch}) {
				samples := [4]struct{ label: string, color: ui.Color }{
					{"Inline Picker",   g.PickerColor},
					{"Full Popup",      g.FieldColor},
					{"Compact Popup",   g.FieldCompact},
					{"Sliders + Alpha", g.FieldSliders},
				}
				for s, i in samples {
					ui.PushId(i)
					if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(10), Gap = 6, Justify = .Center, Align = .Center}, {
						Background   = theme.Color[.Background],
						BorderColor  = theme.Color[.BorderColor],
						BorderWidth  = ui.Edge(1),
						CornerRadius = ui.Corners(6),
					}) {
						widgets.Swatch(s.color, {Width = ui.Fill(), Height = ui.Fill()})
						ui.Label(s.label, {Hit = .Ignore}, {Size = 11.5, Color = theme.Color[.Muted]})
					}
					ui.PopId()
				}
			}
		}
	}

	// Row 2: Dedicated full-width 594 Lucide Icon Browser (unaffected by ColorParts toggles)
	if ui.Column({Width = ui.Fill(), Height = ui.Fixed(360), Pad = ui.Edge(18), Gap = 12}, card_box()) {
		if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
			if ui.Row({Gap = 10, Align = .Center}) {
				ui.Glyph(g.SelectedIcon, {Hit = .Ignore}, {Color = theme.Color[.Accent], Size = 22})
				ui.Label(fmt.tprintf("594 Lucide Icons — .%v", g.SelectedIcon), {Hit = .Ignore}, heading)
			}
			widgets.TextInput(&g.IconSearch, {Width = ui.Fixed(240), Placeholder = "Search icons..."})
		}

		query := strings.to_lower(string(g.IconSearch[:]), context.temp_allocator)
		COLS :: 14
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 6, Scroll = {Vertical = .Auto}}) {
			matched: [dynamic]ui.Icon
			matched.allocator = context.temp_allocator
			for icon in ui.Icon {
				if icon == .Unknown do continue
				if len(query) > 0 {
					name := strings.to_lower(fmt.tprintf("%v", icon), context.temp_allocator)
					if !strings.contains(name, query) do continue
				}
				append(&matched, icon)
			}

			for row_start := 0; row_start < len(matched); row_start += COLS {
				ui.PushId(row_start)
				if ui.Row({Width = ui.Fill(), Gap = 6}) {
					end := min(row_start + COLS, len(matched))
					for i in row_start ..< end {
						ic := matched[i]
						ui.PushId(int(ic))
						sel := ic == g.SelectedIcon
						box := ui.BoxStyle{
							Background   = ui.Color{theme.Color[.Accent].r, theme.Color[.Accent].g, theme.Color[.Accent].b, 56} if sel else theme.Color[.Background],
							BorderColor  = theme.Color[.Accent] if sel else theme.Color[.BorderColor],
							BorderWidth  = ui.Edge(1),
							CornerRadius = ui.Corners(6),
						}
						if ui.Row({Width = ui.Fill(), Height = ui.Fixed(40), Justify = .Center, Align = .Center, Hit = .Stop}, box) {
							if ui.Hovered() do ui.SetCursor(.Hand)
							if ui.Clicked() do g.SelectedIcon = ic
							ui.Glyph(ic, {Hit = .Ignore}, {Color = theme.Color[.Text] if sel else theme.Color[.Muted], Size = 18})
						}
						widgets.Tooltip(fmt.tprintf(".%v", ic), {Delay = 0.15})
						ui.PopId()
					}
					for _ in end ..< row_start + COLS {
						if ui.Row({Width = ui.Fill(), Height = ui.Fixed(40), Hit = .Ignore}) {}
					}
				}
				ui.PopId()
			}
		}
	}
}

// -----------------------------------------------------------------------------
// Tab 5: Animations & Custom Vector Drawing
// -----------------------------------------------------------------------------
GaugeUser :: struct {
	Value:   f32,
	Elapsed: f32,
	Sides:   int,
	Accent:  ui.Color,
}

draw_custom_demo :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	d := (^GaugeUser)(User)
	if Rect.w < 20 || Rect.h < 20 do return

	c1 := ui.Vec2{Rect.x + Rect.w * 0.22, Rect.y + Rect.h * 0.5}
	r1 := min(Rect.w * 0.18, Rect.h * 0.38)
	ui.AddCircleStroke(c1, r1, widgets.CurrentTheme().Color[.BorderColor], 9)
	start_a := f32(-math.PI * 0.5)
	ui.AddArc(c1, r1, start_a, start_a + math.TAU * d.Value, d.Accent, 9)
	label := fmt.tprintf("%.0f%%", d.Value * 100)
	sz := ui.MeasureText(label, 0, 18)
	ui.AddText({c1.x - sz.x * 0.5, c1.y - sz.y * 0.5}, label, ui.Hex(0xF2F2F2), Size = 18)

	gw, gh := min(Rect.w * 0.24, 150), min(Rect.h * 0.65, 110)
	gr := ui.Rect{Rect.x + Rect.w * 0.5 - gw * 0.5, Rect.y + Rect.h * 0.5 - gh * 0.5, gw, gh}
	ui.AddRectGradient(gr, ui.Gradient{
		d.Accent,
		ui.Hex(0xA855F7),
		ui.Hex(0xEC4899),
		ui.Hex(0x10B981),
	}, ui.Corners(14))

	c3 := ui.Vec2{Rect.x + Rect.w * 0.78, Rect.y + Rect.h * 0.5}
	r3 := min(Rect.w * 0.16, Rect.h * 0.36)
	ui.AddRegularPolygonFilled(c3, d.Sides, r3, {d.Accent.r, d.Accent.g, d.Accent.b, 55}, Start = d.Elapsed * 0.6)
	ui.AddRegularPolygonStroke(c3, d.Sides, r3, d.Accent, 2.5, Start = d.Elapsed * 0.6)
}

tab_animations_custom :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 13, Color = theme.Color[.Muted]}

	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card_box()) {
			ui.Label("ui.Spring & ui.Animate Segmented Control", {Hit = .Ignore}, heading)
			options := [4]string{"Spring", "Smooth", "Animate", "Transform"}
			if ui.Row({Width = ui.Fill(), Pad = ui.Edge(4), Gap = 4}, {Background = theme.Color[.Background], BorderColor = theme.Color[.BorderColor], BorderWidth = ui.Edge(1), CornerRadius = ui.Corners(8)}) {
				for opt, i in options {
					ui.PushId(i)
					active := i == g.Segment
					target_bg := theme.Color[.Accent] if active else ui.Color{}
					if ui.Row({Width = ui.Fill(), Height = ui.Fixed(34), Justify = .Center, Align = .Center, Hit = .Stop}) {
						id := ui.LastId()
						if ui.Hovered(id) do ui.SetCursor(.Hand)
						if ui.Clicked(id) do g.Segment = i
						bg := ui.Animate(target_bg, 0.18, .OutCubic, Element = id)
						sc := ui.Spring(f32(1.0) if active else f32(0.95), Stiffness = 480, Damping = 26, Element = id)
						ui.SetStyle(id, {Background = bg, CornerRadius = ui.Corners(6)})
						ui.SetTransform(id, Scale = {sc, sc})
						ui.Label(opt, {Hit = .Ignore}, {Size = 13.5, Color = ui.Hex(0xFFFFFF) if active else theme.Color[.Muted]})
					}
					ui.PopId()
				}
			}
			ui.Label("Toggle Reduce Motion in the header bar to compare instant snap vs. spring physics.", {Hit = .Ignore}, muted)
		}

		if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card_box()) {
			ui.Label("Hover Magnification (ui.Spring + Origin)", {Hit = .Ignore}, heading)
			dock_icons := [6]ui.Icon{.Folder, .Terminal, .Code, .Palette, .Activity, .Settings}
			if ui.Row({Width = ui.Fill(), Height = ui.Fixed(74), Justify = .SpaceEvenly, Align = .End, Pad = ui.Edge(12, 8)}, {
				Background   = theme.Color[.Background],
				BorderColor  = theme.Color[.BorderColor],
				BorderWidth  = ui.Edge(1),
				CornerRadius = ui.Corners(12),
			}) {
				for ic, i in dock_icons {
					ui.PushId(i)
					if ui.Row({Width = ui.Fixed(42), Height = ui.Fixed(42), Justify = .Center, Align = .Center, Hit = .Stop}, {
						Background   = theme.Color[.Surface],
						BorderColor  = theme.Color[.BorderColor],
						BorderWidth  = ui.Edge(1),
						CornerRadius = ui.Corners(10),
					}) {
						id := ui.LastId()
						hov := ui.Hovered(id)
						if hov do ui.SetCursor(.Hand)
						s := ui.Spring(f32(1.38) if hov else f32(1.0), Stiffness = 420, Damping = 22, Element = id)
						dy := ui.Spring(f32(-6) if hov else f32(0), Stiffness = 420, Damping = 22, Element = id)
						ui.SetTransform(id, Offset = {0, dy}, Scale = {s, s}, Origin = {0.5, 1.0})
						ui.Glyph(ic, {Hit = .Ignore}, {Color = theme.Color[.Accent] if hov else theme.Color[.Text], Size = 20})
					}
					ui.PopId()
				}
			}
		}
	}

	if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
		ui.Label("Custom Vector Drawing (ui.Custom)", {Hit = .Ignore}, heading)
		ui.Custom(draw_custom_demo, {Width = ui.Fill(), Height = ui.Fixed(185)}, User = GaugeUser{
			Value   = f32(g.GaugeVal),
			Elapsed = f32(g.Elapsed),
			Sides   = int(math.round(g.PolySides)),
			Accent  = theme.Color[.Accent],
		})
		if ui.Row({Width = ui.Fill(), Gap = 20}) {
			labeled_slider("Arc Fill", &g.GaugeVal, 0.05, 1.0, "%.2f", 64)
			labeled_slider("Sides", &g.PolySides, 3, 12, "%.0f", 54)
		}
	}
}

// -----------------------------------------------------------------------------
// Tab 6: Plotting (with live PlotFlags & Donut controls)
// -----------------------------------------------------------------------------
tab_plotting :: proc() {
	if ui.Row({Width = ui.Fill(), Pad = ui.Edge(14, 10), Gap = 16, Align = .Center}, card_box()) {
		bit_toggle("Crosshairs", &g.PlotFlags, .Crosshairs)
		bit_toggle("NoPan", &g.PlotFlags, .NoPan)
		bit_toggle("NoZoom", &g.PlotFlags, .NoZoom)
		bit_toggle("NoBoxSelect", &g.PlotFlags, .NoBoxSelect)
		labeled_slider("Pie Donut", &g.PieDonut, 0, 0.8, "%.2f", 68)
	}

	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		if ui.Column({Width = ui.Fill(), Height = ui.Fixed(265)}, {}) {
			if plot.Plot("Live Frame Time (ms)", {
				Height = ui.Fill(),
				X      = {Label = "Frames"},
				Y      = {Label = "ms", Min = 0, Max = 35},
				Flags  = {.NoPan, .NoZoom, .NoBoxSelect},
			}) {
				plot.Shaded("Frame", g.FrameHistory[:])
				plot.Line("Frame", g.FrameHistory[:])
				plot.HLine("60 FPS", 16.67)
			}
		}

		if ui.Column({Width = ui.Fill(), Height = ui.Fixed(265)}, {}) {
			if plot.Plot("Interactive Signals (Drag Pan, Wheel Zoom, Right-Drag Box)", {
				Height = ui.Fill(),
				Flags  = g.PlotFlags,
			}) {
				plot.Line("sin(x)", g.PlotSinX[:], g.PlotSinY[:])
				plot.Scatter("cos(x)", g.PlotSinX[:], g.PlotCosY[:])
			}
		}
	}

	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		slices := [?]plot.PieSlice{
			{Label = "Geometry", Value = 42},
			{Label = "Textures", Value = 28},
			{Label = "Shaders",  Value = 18},
			{Label = "Audio",    Value = 12},
		}
		plot.Pie("Pie / Donut", slices[:], {Width = ui.Fill(), Height = ui.Fixed(255), Donut = f32(g.PieDonut)})

		@(static) axes := [?]string{"Speed", "Layout", "Shaders", "Widgets", "Plots", "WASM"}
		v1 := [?]f64{95, 92, 88, 90, 86, 94}
		v2 := [?]f64{72, 80, 68, 84, 70, 62}
		if plot.Radar("Radar Chart", axes[:], {Width = ui.Fill(), Height = ui.Fixed(255), Max = 100}) {
			plot.Polygon("Glaze", v1[:])
			plot.Polygon("Baseline", v2[:])
		}
	}
}

// -----------------------------------------------------------------------------
// Tab 7: Editor Extensions (MultiCurveEditor + GradientEditor with live flags)
// -----------------------------------------------------------------------------
tab_extensions :: proc() {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
	muted := ui.LabelStyle{Size = 12.5, Color = theme.Color[.Muted]}

	if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
		if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
			ui.Label("MultiCurveEditor (Cubic Bézier)", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 12, Align = .Center}) {
				bit_toggle("ClampBounds", &g.CurveFlags, .ClampBounds)
				bit_toggle("Shaded", &g.CurveFlags, .Shaded)
				bit_toggle("NoHandles", &g.CurveFlags, .NoHandles)
				if widgets.Button("Pause" if g.Playing else "Play", Icon = .Pause if g.Playing else .Play) {
					g.Playing = !g.Playing
				}
				presets := [?]string{"Linear", "EaseIn", "EaseOut", "EaseInOut", "SmoothStep", "Bell", "Bounce"}
				if widgets.DropDown(&g.CurvePreset, presets[:], {Width = ui.Fixed(134)}) {
					ext.ApplyCurvePreset(&g.CurveA, ext.CurvePreset(g.CurvePreset))
				}
			}
		}

		channels := [2]ext.CurveChannel{
			{Label = "Channel A", Points = &g.CurveA},
			{Label = "Channel B", Points = &g.CurveB},
		}
		ext.MultiCurveEditor(channels[:], {
			Width    = ui.Fill(),
			Height   = ui.Fixed(245),
			Flags    = g.CurveFlags,
			MinX     = 0, MaxX = 1,
			MinY     = 0, MaxY = 1,
			Playhead = &g.Playhead,
		})

		va := ext.EvaluateCurve(g.CurveA[:], g.Playhead)
		vb := ext.EvaluateCurve(g.CurveB[:], g.Playhead)
		if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
			ui.Label("Double-click to add point · Drag handles · Alt breaks tangents · Delete removes", {Hit = .Ignore}, muted)
			ui.Label(fmt.tprintf("t = %.2f  ·  A = %.2f  ·  B = %.2f", g.Playhead, va, vb), {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Text]})
		}
	}

	if ui.Column({Width = ui.Fill(), Pad = ui.Edge(18), Gap = 12}, card_box()) {
		if ui.Row({Width = ui.Fill(), Justify = .SpaceBetween, Align = .Center}) {
			ui.Label("GradientEditor (Double-click stop for ColorPicker)", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 10, Align = .Center}) {
				widgets.Checkbox("ColorPicker", &g.GradPicker)
				blends := [?]string{"Linear", "Constant"}
				widgets.DropDown(&g.GradBlend, blends[:], {Width = ui.Fixed(116)})
				gpresets := [?]string{"Grayscale", "Heat", "Sunset", "Ocean", "Viridis", "Rainbow", "AlphaFade"}
				if widgets.DropDown(&g.GradPreset, gpresets[:], {Width = ui.Fixed(126)}) {
					ext.ApplyGradientPreset(&g.GradStops, ext.GradientPreset(g.GradPreset))
				}
			}
		}

		gflags: ext.GradientFlags
		if g.GradPicker do gflags += {.ColorPicker}
		ext.GradientEditor(&g.GradStops, {
			Width  = ui.Fill(),
			Height = ui.Fixed(84),
			Blend  = ext.GradientBlend(g.GradBlend),
			Flags  = gflags,
		})
	}
}

draw_modal :: proc() {
	if widgets.Modal("Glaze Modal Dialog", &g.ShowModal, {Width = ui.Fixed(420), Flags = g.ModalFlags, Gap = 12}) {
		theme := widgets.CurrentTheme()
		ui.Label("Toggle ModalFlags below or in the Widgets tab to test backdrop dismiss, Escape dismiss, and header options live.", {Width = ui.Fill(), Hit = .Ignore}, {
			Color = theme.Color[.Muted],
			Size  = 13.5,
			Wrap  = .Word,
		})
		bit_toggle("CloseOnBackdrop", &g.ModalFlags, .CloseOnBackdrop)
		bit_toggle("CloseOnEscape", &g.ModalFlags, .CloseOnEscape)
		bit_toggle("NoCloseButton", &g.ModalFlags, .NoCloseButton)
		bit_toggle("NoHeader", &g.ModalFlags, .NoHeader)
		widgets.HSeparator()
		if ui.Row({Width = ui.Fill(), Justify = .End, Gap = 8}) {
			if widgets.Button("Cancel") do g.ShowModal = false
			acc_btn := accent_button_style()
			if widgets.Button("Confirm", Style = &acc_btn, Icon = .Check) do g.ShowModal = false
		}
	}
}
