#+feature global-context
package extensions

import ui "../ui"
import widgets "../widgets"

// CurveStyle holds colors, metrics, and defaults for the curve editor.
CurveStyle :: struct {
	Box:           ui.BoxStyle,
	CanvasBg:      ui.Color,
	CanvasBorder:  ui.Color,
	Grid:          ui.Color,
	AxisZero:      ui.Color,
	AxisText:      ui.Color,
	ReadoutText:   ui.Color,
	Crosshair:     ui.Color,
	SelectionFill: ui.Color,
	SelectionEdge: ui.Color,
	HandleLine:    ui.Color,
	HandleKnob:    ui.Color,
	PointFill:     ui.Color,
	PointSelected: ui.Color,
	Playhead:      ui.Color,
	Legend:        ui.BoxStyle,
	Palette:       [8]ui.Color,
	LineWidth:     f32,
	PointRadius:   f32,
	HandleRadius:  f32,
	FillAlpha:     u8,
	Pad:           ui.Edges,
	Font:          ui.Font,
	FontSize:      f32,
}

// DefaultCurveStyle returns the built-in neutral dark style for curve editors.
DefaultCurveStyle :: proc() -> CurveStyle {
	return CurveStyleFromTheme(widgets.DefaultTheme())
}

// CurveStyleFromTheme derives a cohesive `CurveStyle` from a `widgets.Theme` (dark or light).
CurveStyleFromTheme :: proc(Theme: widgets.Theme) -> CurveStyle {
	bg := Theme.Color[.Background]
	surf := Theme.Color[.Surface]
	border := Theme.Color[.BorderColor]
	txt := Theme.Color[.Text]
	muted := Theme.Color[.Muted]
	acc := Theme.Color[.Accent]
	light := (0.2126 * f32(bg.r) + 0.7152 * f32(bg.g) + 0.0722 * f32(bg.b)) > 148

	canvas_bg := ui.Blend(surf, bg, 0.55) if light else bg
	grid := ui.Blend(canvas_bg, border, 0.55 if light else 0.72)

	return {
		Box = {
			Background   = surf,
			BorderColor  = border,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(Theme.Metric[.Radius] + 2),
		},
		CanvasBg      = canvas_bg,
		CanvasBorder  = border,
		Grid          = grid,
		AxisZero      = ui.Blend(border, txt, 0.20),
		AxisText      = muted,
		ReadoutText   = txt,
		Crosshair     = {txt.r, txt.g, txt.b, 60},
		SelectionFill = {acc.r, acc.g, acc.b, 42},
		SelectionEdge = {acc.r, acc.g, acc.b, 185},
		HandleLine    = {muted.r, muted.g, muted.b, 180},
		HandleKnob    = ui.Blend(muted, txt, 0.55),
		PointFill     = surf,
		PointSelected = txt,
		Playhead      = txt,
		Legend = {
			Background   = ui.Color{surf.r, surf.g, surf.b, 235},
			BorderColor  = border,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(Theme.Metric[.Radius]),
		},
		Palette = {
			acc,
			ui.Hex(0x10B981 if light else 0x34D399), // emerald
			ui.Hex(0xD97706 if light else 0xF59E0B), // amber
			ui.Hex(0xE11D48 if light else 0xF43F5E), // rose
			ui.Hex(0x7C3AED if light else 0xA855F7), // violet
			ui.Hex(0x0891B2 if light else 0x06B6D4), // cyan
			ui.Hex(0xEA580C if light else 0xFB923C), // orange
			ui.Hex(0xDB2777 if light else 0xEC4899), // pink
		},
		LineWidth    = 2,
		PointRadius  = 5,
		HandleRadius = 3.5,
		FillAlpha    = 36,
		Pad          = ui.Edge(12),
		Font         = Theme.Font,
		FontSize     = 13,
	}
}

@(private)
curve_style: CurveStyle

@(private="file")
curve_style_custom: bool

// CurrentCurveStyle returns a copy of the active global curve editor style.
CurrentCurveStyle :: proc() -> CurveStyle {
	return curve_style
}

// SetCurveStyle replaces the global curve editor style. Passing nil restores automatic
// synchronization with `widgets.CurrentTheme()`.
SetCurveStyle :: proc(Style: Maybe(CurveStyle) = nil) {
	if s, ok := Style.?; ok {
		curve_style = s
		curve_style_custom = true
	} else {
		curve_style_custom = false
		curve_style = CurveStyleFromTheme(widgets.CurrentTheme())
	}
}

// GradientStyle holds colors, metrics, and defaults for the gradient editor.
GradientStyle :: struct {
	Box:            ui.BoxStyle,
	BarBorder:      ui.Color,
	CheckerLight:   ui.Color,
	CheckerDark:    ui.Color,
	StopBorder:     ui.Color,
	StopSelected:   ui.Color,
	StopHover:      ui.Color,
	StopDelete:     ui.Color,
	ReadoutBg:      ui.Color,
	ReadoutBorder:  ui.Color,
	ReadoutText:    ui.Color,
	BarRadius:      f32,
	MarkerSize:     f32,
	TrackHeight:    f32,
	CheckerSize:    f32,
	Pad:            ui.Edges,
	Font:           ui.Font,
	FontSize:       f32,
}

// DefaultGradientStyle returns the built-in neutral dark style for gradient editors.
DefaultGradientStyle :: proc() -> GradientStyle {
	return GradientStyleFromTheme(widgets.DefaultTheme())
}

// GradientStyleFromTheme derives a cohesive `GradientStyle` from a `widgets.Theme` (dark or light).
GradientStyleFromTheme :: proc(Theme: widgets.Theme) -> GradientStyle {
	bg := Theme.Color[.Background]
	surf := Theme.Color[.Surface]
	border := Theme.Color[.BorderColor]
	txt := Theme.Color[.Text]
	muted := Theme.Color[.Muted]
	light := (0.2126 * f32(bg.r) + 0.7152 * f32(bg.g) + 0.0722 * f32(bg.b)) > 148

	return {
		Box = {
			Background   = surf,
			BorderColor  = border,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(Theme.Metric[.Radius] + 2),
		},
		BarBorder     = ui.Blend(border, txt, 0.14),
		CheckerLight  = ui.Blend(surf, txt, 0.08) if !light else ui.Blend(surf, ui.Hex(0xFFFFFF), 0.5),
		CheckerDark   = bg if !light else ui.Blend(surf, txt, 0.12),
		StopBorder    = ui.Blend(border, txt, 0.30),
		StopSelected  = txt,
		StopHover     = ui.Blend(muted, txt, 0.5),
		StopDelete    = ui.Hex(0xE11D48 if light else 0xF43F5E),
		ReadoutBg     = {surf.r, surf.g, surf.b, 238},
		ReadoutBorder = border,
		ReadoutText   = txt,
		BarRadius     = 0,
		MarkerSize    = 14,
		TrackHeight   = 26,
		CheckerSize   = 7,
		Pad           = ui.Edge(14, 12),
		Font          = Theme.Font,
		FontSize      = 13,
	}
}

@(private)
gradient_style: GradientStyle

@(private="file")
gradient_style_custom: bool

@(init, private="file")
init_extension_styles :: proc() {
	cur := widgets.CurrentTheme()
	curve_style = CurveStyleFromTheme(cur)
	gradient_style = GradientStyleFromTheme(cur)
	widgets.OnThemeChange(on_theme_change)
}

@(private="file")
on_theme_change :: proc(Theme: widgets.Theme) {
	if !curve_style_custom    do curve_style = CurveStyleFromTheme(Theme)
	if !gradient_style_custom do gradient_style = GradientStyleFromTheme(Theme)
}

// CurrentGradientStyle returns a copy of the active global gradient editor style.
CurrentGradientStyle :: proc() -> GradientStyle {
	return gradient_style
}

// SetGradientStyle replaces the global gradient editor style. Passing nil restores automatic
// synchronization with `widgets.CurrentTheme()`.
SetGradientStyle :: proc(Style: Maybe(GradientStyle) = nil) {
	if s, ok := Style.?; ok {
		gradient_style = s
		gradient_style_custom = true
	} else {
		gradient_style_custom = false
		gradient_style = GradientStyleFromTheme(widgets.CurrentTheme())
	}
}

@(private)
bg_color :: proc(Bg: ui.Background, Fallback: ui.Color) -> ui.Color {
	if col, ok := Bg.(ui.Color); ok do return col
	return Fallback
}
