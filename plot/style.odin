#+feature global-context
package plot

import ui "../ui"
import widgets "../widgets"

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
	return PlotStyleFromTheme(widgets.DefaultTheme())
}

// PlotStyleFromTheme derives a cohesive `PlotStyle` from a `widgets.Theme` (dark or light).
PlotStyleFromTheme :: proc(Theme: widgets.Theme) -> PlotStyle {
	bg := Theme.Color[.Background]
	surf := Theme.Color[.Surface]
	border := Theme.Color[.BorderColor]
	txt := Theme.Color[.Text]
	muted := Theme.Color[.Muted]
	acc := Theme.Color[.Accent]
	light := (0.2126 * f32(bg.r) + 0.7152 * f32(bg.g) + 0.0722 * f32(bg.b)) > 148

	plot_bg := ui.Blend(surf, bg, 0.55) if light else bg
	grid := ui.Blend(plot_bg, border, 0.55 if light else 0.72)

	return {
		Box = {
			Background   = surf,
			BorderColor  = border,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(Theme.Metric[.Radius] + 2),
		},
		PlotBg     = plot_bg,
		PlotBorder = border,
		Grid       = grid,
		AxisText   = muted,
		TitleColor = txt,
		Crosshair  = {txt.r, txt.g, txt.b, 95},
		Selection  = {acc.r, acc.g, acc.b, 55},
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
		LineWidth  = 2,
		MarkerSize = 4,
		FillAlpha  = 64,
		Pad        = ui.Edge(14),
		Font       = Theme.Font,
		FontSize   = 12,
	}
}

@(private)
plot_style: PlotStyle

@(private="file")
plot_style_custom: bool

@(init, private="file")
init_plot_style :: proc() {
	plot_style = PlotStyleFromTheme(widgets.CurrentTheme())
	widgets.OnThemeChange(on_theme_change)
}

@(private="file")
on_theme_change :: proc(Theme: widgets.Theme) {
	if !plot_style_custom {
		plot_style = PlotStyleFromTheme(Theme)
	}
}

// CurrentPlotStyle returns the active global plot style.
CurrentPlotStyle :: proc() -> PlotStyle {
	return plot_style
}

// SetPlotStyle replaces the global plot style. Passing nil restores automatic synchronization with
// `widgets.CurrentTheme()`.
SetPlotStyle :: proc(Style: Maybe(PlotStyle) = nil) {
	if s, ok := Style.?; ok {
		plot_style = s
		plot_style_custom = true
	} else {
		plot_style_custom = false
		plot_style = PlotStyleFromTheme(widgets.CurrentTheme())
	}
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