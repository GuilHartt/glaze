#+feature global-context
package extensions

import ui "../ui"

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
	return {
		Box = {
			Background   = ui.Hex(0x151515),
			BorderColor  = ui.Hex(0x2B2B2B),
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(8),
		},
		CanvasBg      = ui.Hex(0x111111),
		CanvasBorder  = ui.Hex(0x2B2B2B),
		Grid          = ui.Hex(0x202020),
		AxisZero      = ui.Hex(0x343434),
		AxisText      = ui.Hex(0xA3A3A3),
		ReadoutText   = ui.Hex(0xEDEDED),
		Crosshair     = ui.Hex(0xFFFFFF, 44),
		SelectionFill = ui.Hex(0x5B8CFF, 42),
		SelectionEdge = ui.Hex(0x5B8CFF, 180),
		HandleLine    = ui.Hex(0x9A9A9A, 170),
		HandleKnob    = ui.Hex(0xD4D4D4),
		PointFill     = ui.Hex(0x1A1A1A),
		PointSelected = ui.Hex(0xFFFFFF),
		Playhead      = ui.Hex(0xE8E8E8),
		Legend = {
			Background   = ui.Hex(0x161616, 230),
			BorderColor  = ui.Hex(0x2B2B2B),
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(6),
		},
		Palette = {
			ui.Hex(0x5B8CFF), // blue
			ui.Hex(0x34D399), // emerald
			ui.Hex(0xF59E0B), // amber
			ui.Hex(0xF43F5E), // rose
			ui.Hex(0xA855F7), // violet
			ui.Hex(0x06B6D4), // cyan
			ui.Hex(0xFB923C), // orange
			ui.Hex(0xEC4899), // pink
		},
		LineWidth    = 2,
		PointRadius  = 5,
		HandleRadius = 3.5,
		FillAlpha    = 36,
		Pad          = ui.Edge(12),
		Font         = 0,
		FontSize     = 13,
	}
}

@(private)
curve_style: CurveStyle = DefaultCurveStyle()

// CurrentCurveStyle returns a copy of the active global curve editor style.
CurrentCurveStyle :: proc() -> CurveStyle {
	return curve_style
}

// SetCurveStyle replaces the global curve editor style. Passing nil resets to the default.
SetCurveStyle :: proc(Style: Maybe(CurveStyle) = nil) {
	curve_style = Style.? or_else DefaultCurveStyle()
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
	return {
		Box = {
			Background   = ui.Hex(0x151515),
			BorderColor  = ui.Hex(0x2B2B2B),
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(8),
		},
		BarBorder     = ui.Hex(0x343434),
		CheckerLight  = ui.Hex(0x2B2B2B),
		CheckerDark   = ui.Hex(0x1C1C1C),
		StopBorder    = ui.Hex(0x525252),
		StopSelected  = ui.Hex(0xFFFFFF),
		StopHover     = ui.Hex(0xB8B8B8),
		StopDelete    = ui.Hex(0xF43F5E),
		ReadoutBg     = ui.Hex(0x161616, 235),
		ReadoutBorder = ui.Hex(0x2B2B2B),
		ReadoutText   = ui.Hex(0xEDEDED),
		BarRadius     = 0,
		MarkerSize    = 14,
		TrackHeight   = 26,
		CheckerSize   = 7,
		Pad           = ui.Edge(14, 12),
		Font          = 0,
		FontSize      = 13,
	}
}

@(private)
gradient_style: GradientStyle = DefaultGradientStyle()

// CurrentGradientStyle returns a copy of the active global gradient editor style.
CurrentGradientStyle :: proc() -> GradientStyle {
	return gradient_style
}

// SetGradientStyle replaces the global gradient editor style. Passing nil resets to the default.
SetGradientStyle :: proc(Style: Maybe(GradientStyle) = nil) {
	gradient_style = Style.? or_else DefaultGradientStyle()
}

@(private)
bg_color :: proc(Bg: ui.Background, Fallback: ui.Color) -> ui.Color {
	if col, ok := Bg.(ui.Color); ok do return col
	return Fallback
}
