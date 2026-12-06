package plot

import "base:intrinsics"
import "core:math"
import "core:strings"
import ui "../ui"

// RadarFlag turns Radar / Spider chart features on or off.
RadarFlag :: enum u8 {
	NoTitle,
	NoLegend,
	NoGrid,
	NoLabels,
	NoFill,
	NoMarkers,
}

RadarFlags :: bit_set[RadarFlag]

// RadarConfig configures a Radar / Spider chart (pentagon, hexagon, or any N >= 3 axes).
RadarConfig :: struct {
	Width:  Maybe(ui.Sizing),
	Height: Maybe(ui.Sizing),
	Min:    f64,
	Max:    f64, // 0 auto-fits to the largest value
	Rings:  int, // 0 defaults to 4 concentric web rings
	Flags:  RadarFlags,
}

@(private)
RadarState :: struct {
	LegendRect: ui.Rect,
	LegendHits: [dynamic]LegendHit,
	Hidden:     map[string]bool,
}

@(private)
destroy_radar_state :: proc(Value: rawptr) {
	s := (^RadarState)(Value)
	for k in s.Hidden do delete(k)
	delete(s.Hidden)
	for h in s.LegendHits do delete(h.Label)
	delete(s.LegendHits)
}

@(private)
RadarSeries :: struct {
	Label:      string,
	Color:      ui.Color,
	Thickness:  f32,
	MarkerSize: f32,
	FillAlpha:  u8,
	ValueStart: u32,
	ValueCount: u32,
	Hidden:     bool,
}

@(private)
RadarFrame :: struct {
	Id:          ui.ElementId,
	Title:       string,
	Axes:        []string,
	Config:      RadarConfig,
	Style:       PlotStyle,
	State:       ^RadarState,
	SeriesStart: u32,
	SeriesCount: u32,
	MaxValue:    f64,
}

@(private)
RadarDrawRef :: struct {
	Index: u32,
}

// Radar opens a Radar / Spider chart scoped to an `if` block and closes it automatically.
// Only `Polygon` calls are allowed inside the block.
@(require_results, deferred_none = CloseRadar)
Radar :: proc(
	Title:  string = "",
	Axes:   []string = {},
	Config: RadarConfig = {},
	Style:  ^PlotStyle = nil,
	loc := #caller_location,
) -> bool {
	OpenRadar(Title, Axes, Config, Style, loc)
	return true
}

// OpenRadar starts a Radar chart manually, to be paired with `CloseRadar`.
OpenRadar :: proc(
	Title:  string = "",
	Axes:   []string = {},
	Config: RadarConfig = {},
	Style:  ^PlotStyle = nil,
	loc := #caller_location,
) -> ui.ElementId {
	reset_frame_buffers()
	assert(active_radar < 0, "plot: nested radars are not allowed")

	style := Style^ if Style != nil else plot_style
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(260)

	idx := u32(len(frame_radars))
	id := ui.Custom(
		draw_radar,
		{Width = width, Height = height, Hit = .Stop},
		style.Box,
		RadarDrawRef{Index = idx},
		loc = loc,
	)

	state := ui.Storage(id, RadarState, destroy_radar_state)

	// Legend click toggles series visibility.
	if .NoLegend not_in Config.Flags && ui.Clicked(id, .Left) {
		mouse := ui.MousePos()
		if ui.RectContains(state.LegendRect, mouse) {
			for h in state.LegendHits {
				if ui.RectContains(h.Rect, mouse) {
					if hidden, ok := state.Hidden[h.Label]; ok {
						state.Hidden[h.Label] = !hidden
					} else {
						state.Hidden[strings.clone(h.Label)] = true
					}
					break
				}
			}
		}
	}

	append(&frame_radars, RadarFrame{
		Id          = id,
		Title       = Title,
		Axes        = Axes,
		Config      = Config,
		Style       = style,
		State       = state,
		SeriesStart = u32(len(frame_radar_series)),
	})
	active_radar = int(idx)
	return id
}

// CloseRadar validates the radar scope and closes it.
CloseRadar :: proc() {
	assert(active_radar >= 0, "plot: CloseRadar without a matching OpenRadar")
	r := &frame_radars[active_radar]
	active_radar = -1

	// Guard: no UI node may have been declared between OpenRadar and CloseRadar.
	assert(ui.LastId() == r.Id, "plot: UI elements cannot be declared inside a Radar")
}

// Polygon adds one data series polygon inside the active `Radar` chart.
Polygon :: proc(Label: string, Values: []$T, Style: SeriesStyle = {}) where intrinsics.type_is_ordered_numeric(T) {
	assert(active_radar >= 0, "plot: Polygon call outside of Radar/OpenRadar")
	if active_radar < 0 do return

	r := &frame_radars[active_radar]
	hidden := Label != "" && r.State.Hidden[Label]
	start := u32(len(frame_radar_values))
	for v in Values {
		val := f64(v)
		append(&frame_radar_values, val)
		if !hidden && val > r.MaxValue do r.MaxValue = val
	}

	color := series_color(&r.Style, Style, int(r.SeriesCount))
	thickness := Style.Thickness if Style.Thickness > 0 else r.Style.LineWidth
	marker_size := Style.MarkerSize if Style.MarkerSize > 0 else r.Style.MarkerSize
	fill_alpha := Style.FillAlpha.? or_else r.Style.FillAlpha

	append(&frame_radar_series, RadarSeries{
		Label      = Label,
		Color      = color,
		Thickness  = thickness,
		MarkerSize = marker_size,
		FillAlpha  = fill_alpha,
		ValueStart = start,
		ValueCount = u32(len(Values)),
		Hidden     = hidden,
	})
	r.SeriesCount += 1
}

@(private="file") radar_pts: [dynamic]ui.Vec2

@(private)
draw_radar :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	ref := (^RadarDrawRef)(User)
	if int(ref.Index) >= len(frame_radars) do return

	r := &frame_radars[ref.Index]
	style := &r.Style
	sides := len(r.Axes)
	if sides < 3 do return

	pad := style.Pad
	border := style.Box.BorderWidth
	inner := ui.Rect{
		x = Rect.x + border.Left + pad.Left,
		y = Rect.y + border.Top + pad.Top,
		w = max(Rect.w - border.Left - border.Right - pad.Left - pad.Right, 1),
		h = max(Rect.h - border.Top - border.Bottom - pad.Top - pad.Bottom, 1),
	}

	if r.Title != "" && .NoTitle not_in r.Config.Flags {
		title_size := style.FontSize + 2
		ui.AddText({inner.x, inner.y}, r.Title, style.TitleColor, style.Font, title_size)
		inner.y += title_size + 8
		inner.h = max(inner.h - (title_size + 8), 1)
	}

	label_margin := f32(34) if .NoLabels not_in r.Config.Flags else f32(8)
	radius := max(min(inner.w, inner.h) * 0.5 - label_margin, 12)
	center := ui.Vec2{inner.x + inner.w * 0.5, inner.y + inner.h * 0.5}
	start_angle := f32(-math.PI * 0.5)

	// 1. Web rings and radial spokes
	if .NoGrid not_in r.Config.Flags {
		rings := r.Config.Rings if r.Config.Rings > 0 else 4
		for ring in 1 ..< rings + 1 {
			rr := radius * f32(ring) / f32(rings)
			col := style.PlotBorder if ring == rings else style.Grid
			ui.AddRegularPolygonStroke(center, sides, rr, col, 1, start_angle)
		}
		for i in 0 ..< sides {
			ang := start_angle + math.TAU * f32(i) / f32(sides)
			tip := center + {math.cos(ang) * radius, math.sin(ang) * radius}
			ui.AddLine(center, tip, style.Grid, 1)
		}
	}

	// 2. Axis vertex labels
	if .NoLabels not_in r.Config.Flags {
		for axis, i in r.Axes {
			if axis == "" do continue
			ang := start_angle + math.TAU * f32(i) / f32(sides)
			cs, sn := math.cos(ang), math.sin(ang)
			pos := center + {cs * (radius + 10), sn * (radius + 10)}
			sz := ui.MeasureText(axis, style.Font, style.FontSize)

			tx := pos.x - sz.x * 0.5
			if cs > 0.25 do tx = pos.x
			else if cs < -0.25 do tx = pos.x - sz.x

			ty := pos.y - sz.y * 0.5
			if sn < -0.5 do ty = pos.y - sz.y
			else if sn > 0.5 do ty = pos.y

			ui.AddText({tx, ty}, axis, style.AxisText, style.Font, style.FontSize)
		}
	}

	// 3. Series polygons (star-shaped fan from center works for both convex and concave stats!)
	min_v := r.Config.Min
	max_v := r.Config.Max if r.Config.Max > min_v else max(r.MaxValue, min_v + 1)
	span := max(max_v - min_v, 1e-9)

	series := frame_radar_series[r.SeriesStart : r.SeriesStart + r.SeriesCount]
	for &s in series {
		if s.Hidden do continue
		vals := frame_radar_values[s.ValueStart : s.ValueStart + s.ValueCount]
		if len(vals) == 0 do continue

		clear(&radar_pts)
		reserve(&radar_pts, sides)
		for i in 0 ..< sides {
			v := vals[i] if i < len(vals) else min_v
			t := clamp(f32((v - min_v) / span), 0, 1)
			ang := start_angle + math.TAU * f32(i) / f32(sides)
			append(&radar_pts, center + {math.cos(ang) * radius * t, math.sin(ang) * radius * t})
		}

		if .NoFill not_in r.Config.Flags {
			fill := with_alpha(s.Color, s.FillAlpha)
			ui.PushAntialias(false)
			for i in 0 ..< sides {
				j := (i + 1) % sides
				ui.AddTriangleFilled(center, radar_pts[i], radar_pts[j], fill)
			}
			ui.PopAntialias()
		}

		ui.AddPolygonStroke(radar_pts[:], s.Color, s.Thickness, Closed = true)

		if .NoMarkers not_in r.Config.Flags {
			for p in radar_pts {
				ui.AddCircleFilled(p, s.MarkerSize, s.Color)
			}
		}
	}

	// 4. Clickable legend in top-right corner
	for h in r.State.LegendHits do delete(h.Label)
	clear(&r.State.LegendHits)
	if .NoLegend in r.Config.Flags || len(series) == 0 {
		r.State.LegendRect = {}
		return
	}

	lpad :: f32(8)
	row_gap :: f32(4)
	swatch :: f32(10)
	swatch_gap :: f32(7)
	row_h := max(ui.MeasureText("Ag", style.Font, style.FontSize).y, swatch)

	max_w: f32
	count := 0
	for s in series {
		if s.Label == "" do continue
		max_w = max(max_w, ui.MeasureText(s.Label, style.Font, style.FontSize).x)
		count += 1
	}
	if count == 0 {
		r.State.LegendRect = {}
		return
	}

	box_w := lpad * 2 + swatch + swatch_gap + max_w
	box_h := lpad * 2 + f32(count) * row_h + f32(max(count - 1, 0)) * row_gap
	bx := Rect.x + Rect.w - border.Right - pad.Right - box_w
	by := Rect.y + border.Top + pad.Top
	box := ui.Rect{bx, by, box_w, box_h}
	r.State.LegendRect = box

	bg := style.Legend.Background.(ui.Color) or_else ui.Hex(0x151515, 230)
	ui.AddRectFilled(box, bg, style.Legend.CornerRadius)
	if style.Legend.BorderWidth.Top > 0 {
		ui.AddRectStroke(box, style.Legend.BorderColor, style.Legend.BorderWidth.Top, style.Legend.CornerRadius)
	}

	y := by + lpad
	for s in series {
		if s.Label == "" do continue
		append(&r.State.LegendHits, LegendHit{strings.clone(s.Label), {bx + lpad * 0.5, y, box_w - lpad, row_h}})
		sw_col := with_alpha(s.Color, 70) if s.Hidden else s.Color
		txt_col := with_alpha(style.AxisText, 110) if s.Hidden else style.TitleColor
		ui.AddRectFilled({bx + lpad, y + (row_h - swatch) * 0.5, swatch, swatch}, sw_col, ui.Corners(2))
		ui.AddText({bx + lpad + swatch + swatch_gap, y}, s.Label, txt_col, style.Font, style.FontSize)
		y += row_h + row_gap
	}
}
