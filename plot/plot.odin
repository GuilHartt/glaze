package plot

import "core:math"
import "core:strings"
import ui "../ui"

// PlotFlag turns built-in plot features on or off.
PlotFlag :: enum u8 {
	NoTitle,
	NoLegend,
	NoMouseText,
	NoPan,
	NoZoom,
	NoBoxSelect,
	Crosshairs,
	Equal,
}

PlotFlags :: bit_set[PlotFlag]

// AxisFlag controls how one axis displays ticks, grid lines and limits.
AxisFlag :: enum u8 {
	NoLabel,
	NoTicks,
	NoGrid,
	AutoFit,
	LockMin,
	LockMax,
	Invert,
}

AxisFlags :: bit_set[AxisFlag]

// AxisConfig configures one axis (X or Y).
AxisConfig :: struct {
	Label:    string,
	Flags:    AxisFlags,
	Min, Max: Maybe(f64),
}

// LegendCorner picks which corner of the plot area holds the legend box.
LegendCorner :: enum u8 {
	TopLeft,
	TopRight,
	BottomLeft,
	BottomRight,
}

// PlotConfig configures a Cartesian plot's size, interaction flags, legend placement and axes.
PlotConfig :: struct {
	Width:  Maybe(ui.Sizing),
	Height: Maybe(ui.Sizing),
	Flags:  PlotFlags,
	Legend: LegendCorner,
	X, Y:   AxisConfig,
}

// LegendHit records one clickable legend row from the previous frame.
@(private)
LegendHit :: struct {
	Label: string,
	Rect:  ui.Rect,
}

// PlotState is the persistent per-plot state kept across frames via ui.Storage.
@(private)
PlotState :: struct {
	Initialized:   bool,
	X, Y:          Range,
	Panning:       bool,
	PanStartMouse: ui.Vec2,
	PanStartX:     Range,
	PanStartY:     Range,
	Selecting:     bool,
	SelectStart:   ui.Vec2,
	SelectEnd:     ui.Vec2,
	LegendRect:    ui.Rect,
	LegendHits:    [dynamic]LegendHit,
	Hidden:        map[string]bool,
}

@(private)
destroy_plot_state :: proc(Value: rawptr) {
	s := (^PlotState)(Value)
	for k in s.Hidden do delete(k)
	delete(s.Hidden)
	for h in s.LegendHits do delete(h.Label)
	delete(s.LegendHits)
}

// PlotFrame holds everything collected during one `if plot.Plot(...) { ... }` scope in the current frame.
@(private)
PlotFrame :: struct {
	Id:          ui.ElementId,
	Title:       string,
	Config:      PlotConfig,
	Style:       PlotStyle,
	State:       ^PlotState,
	SeriesStart: u32,
	SeriesCount: u32,
	HasBounds:   bool,
	DataXMin:    f64,
	DataXMax:    f64,
	DataYMin:    f64,
	DataYMax:    f64,
	ForceFit:    bool,
}

// PlotDrawRef is the tiny payload copied into ui.Custom so draw_plot finds its PlotFrame at ui.End().
@(private)
PlotDrawRef :: struct {
	Index: u32,
}

@(private) frame_number:       u32
@(private) frame_plots:        [dynamic]PlotFrame
@(private) frame_series:       [dynamic]PlotSeries
@(private) frame_points:       [dynamic][2]f64
@(private) frame_radars:       [dynamic]RadarFrame
@(private) frame_radar_series: [dynamic]RadarSeries
@(private) frame_radar_values: [dynamic]f64
@(private) frame_pies:         [dynamic]PieFrame
@(private) frame_pie_slices:   [dynamic]PieSliceData
@(private) active_plot:        int = -1
@(private) active_radar:       int = -1

// reset_frame_buffers clears per-frame plot storage once per UI frame, keeping backing capacity.
@(private)
reset_frame_buffers :: proc() {
	if frame_number == ui.FrameCount() do return
	frame_number = ui.FrameCount()
	clear(&frame_plots)
	clear(&frame_series)
	clear(&frame_points)
	clear(&frame_radars)
	clear(&frame_radar_series)
	clear(&frame_radar_values)
	clear(&frame_pies)
	clear(&frame_pie_slices)
	active_plot = -1
	active_radar = -1
}

// Plot opens a Cartesian plot scoped to an `if` block and closes it automatically at the end.
// Only plot series calls (Line, Shaded, Scatter, Bars, HLine, VLine) are allowed inside the block.
@(require_results, deferred_none = ClosePlot)
Plot :: proc(
	Title:  string = "",
	Config: PlotConfig = {},
	Style:  ^PlotStyle = nil,
	loc := #caller_location,
) -> bool {
	OpenPlot(Title, Config, Style, loc)
	return true
}

// OpenPlot starts a Cartesian plot manually, to be paired with `ClosePlot`.
// Emits a single ui.Custom leaf immediately so no UI container stays open during the plot scope.
OpenPlot :: proc(
	Title:  string = "",
	Config: PlotConfig = {},
	Style:  ^PlotStyle = nil,
	loc := #caller_location,
) -> ui.ElementId {
	reset_frame_buffers()
	assert(active_plot < 0, "plot: nested plots are not allowed")

	style := Style^ if Style != nil else plot_style
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(260)

	idx := u32(len(frame_plots))
	id := ui.Custom(
		draw_plot,
		{Width = width, Height = height, Hit = .Stop},
		style.Box,
		PlotDrawRef{Index = idx},
		loc = loc,
	)

	state := ui.Storage(id, PlotState, destroy_plot_state)

	append(&frame_plots, PlotFrame{
		Id          = id,
		Title       = Title,
		Config      = Config,
		Style       = style,
		State       = state,
		SeriesStart = u32(len(frame_series)),
	})
	active_plot = int(idx)

	handle_plot_input(&frame_plots[idx])
	return id
}

// ClosePlot finalizes auto-fit limits and closes the active plot scope.
ClosePlot :: proc() {
	assert(active_plot >= 0, "plot: ClosePlot without a matching OpenPlot")
	f := &frame_plots[active_plot]
	active_plot = -1

	// Guard: no UI node may have been declared between OpenPlot and ClosePlot.
	assert(ui.LastId() == f.Id, "plot: UI elements cannot be declared inside a Plot")

	finalize_plot_limits(f)
}

// IsPlotHovered reports whether the pointer is inside the active plot's data area.
IsPlotHovered :: proc() -> bool {
	if active_plot < 0 do return false
	f := &frame_plots[active_plot]
	rect := compute_plot_rect(ui.ElementRect(f.Id), f.Title, f.Config, &f.Style)
	return ui.Hovered(f.Id) && ui.RectContains(rect, ui.MousePos())
}

// PlotMousePos returns the pointer position in data coordinates (x, y) of the active plot.
PlotMousePos :: proc() -> [2]f64 {
	if active_plot < 0 do return {}
	f := &frame_plots[active_plot]
	return to_plot(plot_transform(f, ui.ElementRect(f.Id)), ui.MousePos())
}

// PlotToPixels converts a data point (X, Y) in the active plot to screen coordinates.
PlotToPixels :: proc(X, Y: f64) -> ui.Vec2 {
	if active_plot < 0 do return {}
	f := &frame_plots[active_plot]
	return to_pixels(plot_transform(f, ui.ElementRect(f.Id)), X, Y)
}

// PixelsToPlot converts a screen position to data coordinates (x, y) in the active plot.
PixelsToPlot :: proc(Pos: ui.Vec2) -> [2]f64 {
	if active_plot < 0 do return {}
	f := &frame_plots[active_plot]
	return to_plot(plot_transform(f, ui.ElementRect(f.Id)), Pos)
}

// plot_transform builds the current PlotTransform for `f` inside its outer `OuterRect`.
@(private)
plot_transform :: proc(f: ^PlotFrame, OuterRect: ui.Rect) -> PlotTransform {
	return {
		Rect    = compute_plot_rect(OuterRect, f.Title, f.Config, &f.Style),
		X       = f.State.X,
		Y       = f.State.Y,
		XInvert = .Invert in f.Config.X.Flags,
		YInvert = .Invert in f.Config.Y.Flags,
	}
}

// compute_plot_rect reserves margins for the title, axis ticks and axis labels inside `Outer`.
@(private)
compute_plot_rect :: proc(Outer: ui.Rect, Title: string, Config: PlotConfig, Style: ^PlotStyle) -> ui.Rect {
	pad := Style.Pad
	border := Style.Box.BorderWidth
	left   := Outer.x + border.Left + pad.Left
	right  := Outer.x + Outer.w - border.Right - pad.Right
	top    := Outer.y + border.Top + pad.Top
	bottom := Outer.y + Outer.h - border.Bottom - pad.Bottom

	if Title != "" && .NoTitle not_in Config.Flags {
		top += Style.FontSize + 10
	}
	if .NoTicks not_in Config.Y.Flags {
		left += 48
	}
	if Config.Y.Label != "" && .NoLabel not_in Config.Y.Flags {
		left += Style.FontSize + 6
	}
	if .NoTicks not_in Config.X.Flags {
		bottom -= Style.FontSize + 8
	}
	if Config.X.Label != "" && .NoLabel not_in Config.X.Flags {
		bottom -= Style.FontSize + 6
	}

	return {
		x = left,
		y = top,
		w = max(right - left, 1),
		h = max(bottom - top, 1),
	}
}

// is_series_hidden reports whether `Label` was toggled off in the legend.
@(private)
is_series_hidden :: proc(State: ^PlotState, Label: string) -> bool {
	if Label == "" do return false
	return State.Hidden[Label]
}

// toggle_series_hidden flips the visibility of `Label` in `State.Hidden`.
@(private)
toggle_series_hidden :: proc(State: ^PlotState, Label: string) {
	if Label == "" do return
	if hidden, ok := State.Hidden[Label]; ok {
		State.Hidden[Label] = !hidden
	} else {
		State.Hidden[strings.clone(Label)] = true
	}
}

// handle_plot_input processes legend clicks, double-click auto-fit, pan, wheel zoom and box-zoom.
@(private)
handle_plot_input :: proc(f: ^PlotFrame) {
	s := f.State
	if !s.Initialized do return

	outer := ui.ElementRect(f.Id)
	if outer.w <= 0 || outer.h <= 0 do return

	t := plot_transform(f, outer)
	mouse := ui.MousePos()
	over_plot := ui.Hovered(f.Id) && ui.RectContains(t.Rect, mouse)
	over_legend := .NoLegend not_in f.Config.Flags && ui.RectContains(s.LegendRect, mouse)

	// Legend click toggles series visibility.
	if over_legend && ui.Clicked(f.Id, .Left) {
		for h in s.LegendHits {
			if ui.RectContains(h.Rect, mouse) {
				toggle_series_hidden(s, h.Label)
				return
			}
		}
	}

	// Double-click resets the view to fit all visible series.
	if over_plot && !over_legend && ui.DoubleClicked(f.Id, .Left) {
		f.ForceFit = true
		s.Panning = false
		return
	}

	// Pan with left mouse drag.
	if .NoPan not_in f.Config.Flags {
		if over_plot && !over_legend && ui.MousePressed(.Left) && ui.Pressed(f.Id, .Left) {
			s.Panning = true
			s.PanStartMouse = mouse
			s.PanStartX = s.X
			s.PanStartY = s.Y
		}
		if s.Panning && ui.MouseDown(.Left) {
			delta := mouse - s.PanStartMouse
			dx := f64(delta.x) / f64(max(t.Rect.w, 1)) * range_span(s.PanStartX)
			dy := f64(delta.y) / f64(max(t.Rect.h, 1)) * range_span(s.PanStartY)
			if t.XInvert do dx = -dx
			if t.YInvert do dy = -dy

			if .LockMin not_in f.Config.X.Flags && .LockMax not_in f.Config.X.Flags {
				s.X = {s.PanStartX.Min - dx, s.PanStartX.Max - dx}
			}
			if .LockMin not_in f.Config.Y.Flags && .LockMax not_in f.Config.Y.Flags {
				s.Y = {s.PanStartY.Min + dy, s.PanStartY.Max + dy}
			}
		} else if !ui.MouseDown(.Left) {
			s.Panning = false
		}
	}

	// Zoom around the cursor with mouse wheel.
	if .NoZoom not_in f.Config.Flags && over_plot && !over_legend {
		if wheel := ui.MouseWheel().y; wheel != 0 {
			anchor := to_plot(t, mouse)
			factor := math.pow(0.88, f64(wheel))
			if .LockMin not_in f.Config.X.Flags do s.X.Min = anchor.x + (s.X.Min - anchor.x) * factor
			if .LockMax not_in f.Config.X.Flags do s.X.Max = anchor.x + (s.X.Max - anchor.x) * factor
			if .LockMin not_in f.Config.Y.Flags do s.Y.Min = anchor.y + (s.Y.Min - anchor.y) * factor
			if .LockMax not_in f.Config.Y.Flags do s.Y.Max = anchor.y + (s.Y.Max - anchor.y) * factor
		}
	}

	// Box-zoom with right mouse drag.
	if .NoBoxSelect not_in f.Config.Flags {
		if over_plot && !over_legend && ui.MousePressed(.Right) {
			s.Selecting = true
			s.SelectStart = mouse
			s.SelectEnd = mouse
		}
		if s.Selecting {
			s.SelectEnd = {
				clamp(mouse.x, t.Rect.x, t.Rect.x + t.Rect.w),
				clamp(mouse.y, t.Rect.y, t.Rect.y + t.Rect.h),
			}
			if !ui.MouseDown(.Right) {
				s.Selecting = false
				if abs(s.SelectEnd.x - s.SelectStart.x) > 8 && abs(s.SelectEnd.y - s.SelectStart.y) > 8 {
					p0 := to_plot(t, s.SelectStart)
					p1 := to_plot(t, s.SelectEnd)
					if .LockMin not_in f.Config.X.Flags do s.X.Min = min(p0.x, p1.x)
					if .LockMax not_in f.Config.X.Flags do s.X.Max = max(p0.x, p1.x)
					if .LockMin not_in f.Config.Y.Flags do s.Y.Min = min(p0.y, p1.y)
					if .LockMax not_in f.Config.Y.Flags do s.Y.Max = max(p0.y, p1.y)
				}
			}
		}
	}
}

// finalize_plot_limits computes initial or auto-fit axis ranges and applies locks and Equal aspect.
@(private)
finalize_plot_limits :: proc(f: ^PlotFrame) {
	s := f.State
	fit_x := !s.Initialized || f.ForceFit || .AutoFit in f.Config.X.Flags
	fit_y := !s.Initialized || f.ForceFit || .AutoFit in f.Config.Y.Flags

	if fit_x {
		s.X = fit_range(f.DataXMin, f.DataXMax, 0.04) if f.HasBounds else Range{0, 1}
	}
	if fit_y {
		s.Y = fit_range(f.DataYMin, f.DataYMax, 0.08) if f.HasBounds else Range{0, 1}
	}

	// Explicit Min/Max from config apply on initial fit or whenever locked.
	if v, ok := f.Config.X.Min.?; ok && (fit_x || .LockMin in f.Config.X.Flags) do s.X.Min = v
	if v, ok := f.Config.X.Max.?; ok && (fit_x || .LockMax in f.Config.X.Flags) do s.X.Max = v
	if v, ok := f.Config.Y.Min.?; ok && (fit_y || .LockMin in f.Config.Y.Flags) do s.Y.Min = v
	if v, ok := f.Config.Y.Max.?; ok && (fit_y || .LockMax in f.Config.Y.Flags) do s.Y.Max = v

	// Equal aspect keeps 1 unit on X equal to 1 unit on Y in layout pixels.
	if .Equal in f.Config.Flags {
		rect := compute_plot_rect(ui.ElementRect(f.Id), f.Title, f.Config, &f.Style)
		if rect.w > 1 && rect.h > 1 {
			x_per_px := range_span(s.X) / f64(rect.w)
			y_per_px := range_span(s.Y) / f64(rect.h)
			if x_per_px > y_per_px {
				half := x_per_px * f64(rect.h) * 0.5
				mid := (s.Y.Min + s.Y.Max) * 0.5
				s.Y = {mid - half, mid + half}
			} else {
				half := y_per_px * f64(rect.w) * 0.5
				mid := (s.X.Min + s.X.Max) * 0.5
				s.X = {mid - half, mid + half}
			}
		}
	}

	s.Initialized = true
}