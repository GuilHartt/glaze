#+feature global-context
package plot

import ui "../ui"

// Marker is the shape drawn at each data point in a scatter plot or on a line series.
Marker :: enum u8 {
    None,
    Circle,
    Square,
    Diamond,
    Triangle,
}

// SeriesStyle customizes one series (a line, shaded area, scatter, bar set, or radar polygon).
// Zero/nil fields fall back to the active PlotStyle and the auto-cycling palette.
SeriesStyle :: struct {
	Color:      Maybe(ui.Color),
	Thickness:  f32,
	Marker:     Marker,
	MarkerSize: f32,
	FillAlpha:  Maybe(u8),
}

// PlotStyle holds the colors, spacing and defaults shared by Plot, Pie and Radar.
PlotStyle :: struct {
	Box:        ui.BoxStyle,
	PlotBg:     ui.Color,
	PlotBorder: ui.Color,
	Grid:       ui.Color,
	AxisText:   ui.Color,
	TitleColor: ui.Color,
	Crosshair:  ui.Color,
	Selection:  ui.Color,
	Legend:     ui.BoxStyle,
	Palette:    [8]ui.Color,
	LineWidth:  f32,
	MarkerSize: f32,
	FillAlpha:  u8,
	Pad:        ui.Edges,
	Font:       ui.Font,
	FontSize:   f32,
}

// DefaultPlotStyle returns the built-in neutral dark style for plots.
DefaultPlotStyle :: proc() -> PlotStyle {
	return {
		Box = {
			Background   = ui.Hex(0x151515),
			BorderColor  = ui.Hex(0x2B2B2B),
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(8),
		},
		PlotBg     = ui.Hex(0x111111),
		PlotBorder = ui.Hex(0x2B2B2B),
		Grid       = ui.Hex(0x222222),
		AxisText   = ui.Hex(0x8E8E8E),
		TitleColor = ui.Hex(0xF2F2F2),
		Crosshair  = ui.Hex(0xFFFFFF, 80),
		Selection  = ui.Hex(0x5B8CFF, 50),
		Legend = {
			Background   = ui.Hex(0x151515, 230),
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
		LineWidth  = 2,
		MarkerSize = 4,
		FillAlpha  = 64,
		Pad        = ui.Edge(14),
		Font       = 0,
		FontSize   = 12,
	}
}

@(private)
plot_style: PlotStyle = DefaultPlotStyle()

// CurrentPlotStyle returns the active global plot style.
CurrentPlotStyle :: proc() -> PlotStyle {
	return plot_style
}

// SetPlotStyle replaces the global plot style. Passing nil resets to the default.
SetPlotStyle :: proc(Style: Maybe(PlotStyle) = nil) {
	plot_style = Style.? or_else DefaultPlotStyle()
}

// palette_color picks the color of series `Index`, cycling through `Style.Palette`.
@(private)
palette_color :: proc(Style: ^PlotStyle, Index: int) -> ui.Color {
	return Style.Palette[Index % len(Style.Palette)]
}

// series_color resolves the color of a series: its explicit override when given, or the next
// palette color for `Index`.
@(private)
series_color :: proc(Style: ^PlotStyle, Series: SeriesStyle, Index: int) -> ui.Color {
	if c, ok := Series.Color.?; ok do return c
	return palette_color(Style, Index)
}

// with_alpha returns `Color` with its alpha channel replaced by `Alpha`.
@(private)
with_alpha :: #force_inline proc "contextless" (Color: ui.Color, Alpha: u8) -> ui.Color {
	return {Color.r, Color.g, Color.b, Alpha}
}