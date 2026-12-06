package plot

import "base:intrinsics"
import ui "../ui"

// SeriesKind names how a Cartesian series is painted inside a Plot.
@(private)
SeriesKind :: enum u8 {
	Line,
	Shaded,
	Scatter,
	Bars,
	HLine,
	VLine,
}

// PlotSeries stores one submitted series inside the per-frame buffer.
@(private)
PlotSeries :: struct {
	Kind:       SeriesKind,
	Label:      string,
	Color:      ui.Color,
	Thickness:  f32,
	Marker:     Marker,
	MarkerSize: f32,
	FillAlpha:  u8,
	PointStart: u32,
	PointCount: u32,
	Ref:        f64,
	BarWidth:   f64,
	Hidden:     bool,
}

// Line plots a continuous mitered polyline through Y values (implicit X = 0, 1, 2...) or (X, Y) pairs.
Line :: proc{ line_y, line_xy }

// Shaded plots a filled area between a curve and `Ref` (default 0).
Shaded :: proc{ shaded_y, shaded_xy }

// Scatter plots disconnected markers at each data point.
Scatter :: proc{ scatter_y, scatter_xy }

// Bars plots vertical bars of width `Width` (in X data units) from 0 to each Y value.
Bars :: proc{ bars_y, bars_xy }

// HLine plots a horizontal reference line across the entire plot at `Y`.
HLine :: proc(Label: string, Y: f64, Style: SeriesStyle = {}) {
	f := current_plot()
	if f == nil do return
	push_series(f, .HLine, Label, Style, 0, 0, Y, 0)
	if !is_series_hidden(f.State, Label) {
		extend_y(f, Y)
	}
}

// VLine plots a vertical reference line across the entire plot at `X`.
VLine :: proc(Label: string, X: f64, Style: SeriesStyle = {}) {
	f := current_plot()
	if f == nil do return
	push_series(f, .VLine, Label, Style, 0, 0, X, 0)
	if !is_series_hidden(f.State, Label) {
		extend_x(f, X)
	}
}

@(private="file")
line_y :: proc(Label: string, Ys: []$T, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	submit_y(.Line, Label, Ys, 0, 0, Style)
}

@(private="file")
line_xy :: proc(Label: string, Xs, Ys: []$T, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	submit_xy(.Line, Label, Xs, Ys, 0, 0, Style)
}

@(private="file")
shaded_y :: proc(Label: string, Ys: []$T, Ref: f64 = 0, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	submit_y(.Shaded, Label, Ys, Ref, 0, Style)
}

@(private="file")
shaded_xy :: proc(Label: string, Xs, Ys: []$T, Ref: f64 = 0, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	submit_xy(.Shaded, Label, Xs, Ys, Ref, 0, Style)
}

@(private="file")
scatter_y :: proc(Label: string, Ys: []$T, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	s := Style
	if s.Marker == .None do s.Marker = .Circle
	submit_y(.Scatter, Label, Ys, 0, 0, s)
}

@(private="file")
scatter_xy :: proc(Label: string, Xs, Ys: []$T, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	s := Style
	if s.Marker == .None do s.Marker = .Circle
	submit_xy(.Scatter, Label, Xs, Ys, 0, 0, s)
}

@(private="file")
bars_y :: proc(Label: string, Ys: []$T, Width: f64 = 0.67, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	submit_y(.Bars, Label, Ys, 0, Width, Style)
}

@(private="file")
bars_xy :: proc(Label: string, Xs, Ys: []$T, Width: f64 = 0.67, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	submit_xy(.Bars, Label, Xs, Ys, 0, Width, Style)
}

@(private="file")
current_plot :: proc() -> ^PlotFrame {
	assert(active_plot >= 0, "plot: series call outside of Plot/OpenPlot")
	if active_plot < 0 do return nil
	return &frame_plots[active_plot]
}

@(private="file")
submit_y :: proc(Kind: SeriesKind, Label: string, Ys: []$T, Ref, BarWidth: f64, Style: SeriesStyle) where intrinsics.type_is_ordered_numeric(T) {
	f := current_plot()
	if f == nil do return

	hidden := is_series_hidden(f.State, Label)
	start := u32(len(frame_points))
	count := u32(len(Ys))
	reserve(&frame_points, len(frame_points) + len(Ys))

	half_bar := BarWidth * 0.5
	for v, i in Ys {
		x, y := f64(i), f64(v)
		append(&frame_points, [2]f64{x, y})
		if !hidden {
			if Kind == .Bars {
				extend_bounds(f, x - half_bar, min(y, 0))
				extend_bounds(f, x + half_bar, max(y, 0))
			} else {
				extend_bounds(f, x, y)
			}
		}
	}

	push_series(f, Kind, Label, Style, start, count, Ref, BarWidth)
}

@(private="file")
submit_xy :: proc(Kind: SeriesKind, Label: string, Xs, Ys: []$T, Ref, BarWidth: f64, Style: SeriesStyle) where intrinsics.type_is_ordered_numeric(T) {
	f := current_plot()
	if f == nil do return

	n := min(len(Xs), len(Ys))
	hidden := is_series_hidden(f.State, Label)
	start := u32(len(frame_points))
	count := u32(n)
	reserve(&frame_points, len(frame_points) + n)

	half_bar := BarWidth * 0.5
	for i in 0 ..< n {
		x, y := f64(Xs[i]), f64(Ys[i])
		append(&frame_points, [2]f64{x, y})
		if !hidden {
			if Kind == .Bars {
				extend_bounds(f, x - half_bar, min(y, 0))
				extend_bounds(f, x + half_bar, max(y, 0))
			} else {
				extend_bounds(f, x, y)
			}
		}
	}

	push_series(f, Kind, Label, Style, start, count, Ref, BarWidth)
}

@(private="file")
push_series :: proc(f: ^PlotFrame, Kind: SeriesKind, Label: string, Style: SeriesStyle, Start, Count: u32, Ref, BarWidth: f64) {
	// If another series in this plot already shares `Label` (e.g. Shaded + Line), reuse its color
	// and count only distinct labels so the palette advances cleanly (0, 1, 2...).
	existing_color: Maybe(ui.Color)
	unique := 0
	existing := frame_series[f.SeriesStart : f.SeriesStart + f.SeriesCount]
	for s, i in existing {
		if Label != "" && Style.Color == nil && s.Label == Label && existing_color == nil {
			existing_color = s.Color
		}
		dup := false
		if s.Label != "" {
			for prev in existing[:i] {
				if prev.Label == s.Label {
					dup = true
					break
				}
			}
		}
		if !dup do unique += 1
	}

	color := existing_color.? or_else series_color(&f.Style, Style, unique)
	thickness := Style.Thickness if Style.Thickness > 0 else f.Style.LineWidth
	marker_size := Style.MarkerSize if Style.MarkerSize > 0 else f.Style.MarkerSize
	fill_alpha := Style.FillAlpha.? or_else (u8(200) if Kind == .Bars else f.Style.FillAlpha)

	append(&frame_series, PlotSeries{
		Kind       = Kind,
		Label      = Label,
		Color      = color,
		Thickness  = thickness,
		Marker     = Style.Marker,
		MarkerSize = marker_size,
		FillAlpha  = fill_alpha,
		PointStart = Start,
		PointCount = Count,
		Ref        = Ref,
		BarWidth   = BarWidth,
		Hidden     = is_series_hidden(f.State, Label),
	})
	f.SeriesCount += 1
}

@(private="file")
extend_bounds :: proc(f: ^PlotFrame, X, Y: f64) {
	if !f.HasBounds {
		f.HasBounds = true
		f.DataXMin, f.DataXMax = X, X
		f.DataYMin, f.DataYMax = Y, Y
		return
	}
	f.DataXMin = min(f.DataXMin, X)
	f.DataXMax = max(f.DataXMax, X)
	f.DataYMin = min(f.DataYMin, Y)
	f.DataYMax = max(f.DataYMax, Y)
}

@(private="file")
extend_x :: proc(f: ^PlotFrame, X: f64) {
	if !f.HasBounds {
		f.HasBounds = true
		f.DataXMin, f.DataXMax = X, X
		f.DataYMin, f.DataYMax = 0, 1
		return
	}
	f.DataXMin = min(f.DataXMin, X)
	f.DataXMax = max(f.DataXMax, X)
}

@(private="file")
extend_y :: proc(f: ^PlotFrame, Y: f64) {
	if !f.HasBounds {
		f.HasBounds = true
		f.DataXMin, f.DataXMax = 0, 1
		f.DataYMin, f.DataYMax = Y, Y
		return
	}
	f.DataYMin = min(f.DataYMin, Y)
	f.DataYMax = max(f.DataYMax, Y)
}
