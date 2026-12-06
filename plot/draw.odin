package plot

import "core:fmt"
import "core:strings"
import ui "../ui"

// Scratch buffer reused by draw_plot for projected screen points so rendering allocates nothing per frame.
@(private="file") screen_pts: [dynamic]ui.Vec2

// draw_plot is the ui.Custom callback that paints a Cartesian plot at ui.End().
@(private)
draw_plot :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	ref := (^PlotDrawRef)(User)
	if int(ref.Index) >= len(frame_plots) do return

	f := &frame_plots[ref.Index]
	style := &f.Style
	t := plot_transform(f, Rect)
	area := t.Rect
	if area.w <= 1 || area.h <= 1 do return

	// 1. Title
	if f.Title != "" && .NoTitle not_in f.Config.Flags {
		title_size := style.FontSize + 2
		tw := ui.MeasureText(f.Title, style.Font, title_size)
		tx := area.x + (area.w - tw.x) * 0.5
		ty := Rect.y + style.Box.BorderWidth.Top + style.Pad.Top
		ui.AddText({tx, ty}, f.Title, style.TitleColor, style.Font, title_size)
	}

	// 2. Plot area background
	ui.AddRectFilled(area, style.PlotBg, ui.Corners(4))

	// 3. Grid and ticks
	draw_axes_and_grid(Rect, f, t)

	// 4. Clipped series (inset by 1px so strokes never paint over the plot border)
	ui.PushClipRect({area.x + 1, area.y + 1, max(area.w - 2, 0), max(area.h - 2, 0)})
	series := frame_series[f.SeriesStart : f.SeriesStart + f.SeriesCount]
	for &s in series {
		if s.Hidden do continue
		draw_series(&s, t)
	}

	// 5. Box-zoom selection overlay
	if f.State.Selecting {
		x0 := min(f.State.SelectStart.x, f.State.SelectEnd.x)
		y0 := min(f.State.SelectStart.y, f.State.SelectEnd.y)
		x1 := max(f.State.SelectStart.x, f.State.SelectEnd.x)
		y1 := max(f.State.SelectStart.y, f.State.SelectEnd.y)
		sel := ui.Rect{x0, y0, x1 - x0, y1 - y0}
		ui.AddRectFilled(sel, style.Selection)
		ui.AddRectStroke(sel, with_alpha(style.Selection, 200), 1)
	}

	// 6. Crosshairs
	mouse := ui.MousePos()
	hovered := ui.Hovered(Element) && ui.RectContains(area, mouse)
	if hovered && .Crosshairs in f.Config.Flags {
		ui.AddLine({area.x, mouse.y}, {area.x + area.w, mouse.y}, style.Crosshair, 1)
		ui.AddLine({mouse.x, area.y}, {mouse.x, area.y + area.h}, style.Crosshair, 1)
	}

	// 7. Hover coordinate readout
	if hovered && .NoMouseText not_in f.Config.Flags {
		pos := to_plot(t, mouse)
		buf: [64]u8
		txt := fmt.bprintf(buf[:], "%.2f, %.2f", pos.x, pos.y)
		sz := ui.MeasureText(txt, style.Font, style.FontSize - 1)
		pad :: f32(6)
		ui.AddText(
			{area.x + area.w - sz.x - pad, area.y + area.h - sz.y - pad},
			txt,
			style.AxisText,
			style.Font,
			style.FontSize - 1,
		)
	}
	ui.PopClipRect()

	// 8. Plot area border on top of clipped series
	ui.AddRectStroke(area, style.PlotBorder, 1, ui.Corners(4))

	// 9. Legend (also records hit rects for next frame's click toggle)
	if .NoLegend not_in f.Config.Flags {
		draw_legend(f, area, series)
	} else {
		f.State.LegendRect = {}
	}
}

@(private="file")
draw_axes_and_grid :: proc(Outer: ui.Rect, f: ^PlotFrame, t: PlotTransform) {
	style := &f.Style
	area := t.Rect
	buf: [64]u8

	// Vertical grid lines + X ticks
	if .NoGrid not_in f.Config.X.Flags || .NoTicks not_in f.Config.X.Flags {
		target := max(int(area.w / 85), 2)
		step := nice_step(range_span(t.X), target)
		v := first_tick(t.X.Min, step)
		for iter := 0; v <= t.X.Max + step * 1e-6 && iter < 64; iter += 1 {
			px := to_pixels(t, v, t.Y.Min).x
			if px >= area.x - 0.5 && px <= area.x + area.w + 0.5 {
				if .NoGrid not_in f.Config.X.Flags && px > area.x + 1 && px < area.x + area.w - 1 {
					ui.AddLine({px, area.y}, {px, area.y + area.h}, style.Grid, 1)
				}
				if .NoTicks not_in f.Config.X.Flags {
					txt := format_tick(buf[:], v, step)
					sz := ui.MeasureText(txt, style.Font, style.FontSize)
					tx := clamp(px - sz.x * 0.5, area.x, area.x + area.w - sz.x)
					ui.AddText({tx, area.y + area.h + 5}, txt, style.AxisText, style.Font, style.FontSize)
				}
			}
			v += step
		}
	}

	// Horizontal grid lines + Y ticks
	if .NoGrid not_in f.Config.Y.Flags || .NoTicks not_in f.Config.Y.Flags {
		target := max(int(area.h / 45), 2)
		step := nice_step(range_span(t.Y), target)
		v := first_tick(t.Y.Min, step)
		for iter := 0; v <= t.Y.Max + step * 1e-6 && iter < 64; iter += 1 {
			py := to_pixels(t, t.X.Min, v).y
			if py >= area.y - 0.5 && py <= area.y + area.h + 0.5 {
				if .NoGrid not_in f.Config.Y.Flags && py > area.y + 1 && py < area.y + area.h - 1 {
					ui.AddLine({area.x, py}, {area.x + area.w, py}, style.Grid, 1)
				}
				if .NoTicks not_in f.Config.Y.Flags {
					txt := format_tick(buf[:], v, step)
					sz := ui.MeasureText(txt, style.Font, style.FontSize)
					ui.AddText({area.x - sz.x - 8, py - sz.y * 0.5}, txt, style.AxisText, style.Font, style.FontSize)
				}
			}
			v += step
		}
	}

	// X axis label
	if f.Config.X.Label != "" && .NoLabel not_in f.Config.X.Flags {
		sz := ui.MeasureText(f.Config.X.Label, style.Font, style.FontSize)
		ly := Outer.y + Outer.h - style.Box.BorderWidth.Bottom - style.Pad.Bottom - sz.y
		ui.AddText({area.x + (area.w - sz.x) * 0.5, ly}, f.Config.X.Label, style.AxisText, style.Font, style.FontSize)
	}

	// Y axis label (right-aligned directly above the Y tick column)
	if f.Config.Y.Label != "" && .NoLabel not_in f.Config.Y.Flags {
		sz := ui.MeasureText(f.Config.Y.Label, style.Font, style.FontSize)
		lx := max(area.x - sz.x - 8, Outer.x + style.Box.BorderWidth.Left + style.Pad.Left)
		ly := area.y - style.FontSize - 6
		ui.AddText({lx, max(ly, Outer.y + style.Pad.Top)}, f.Config.Y.Label, style.AxisText, style.Font, style.FontSize)
	}
}

@(private="file")
draw_series :: proc(s: ^PlotSeries, t: PlotTransform) {
	pts := frame_points[s.PointStart : s.PointStart + s.PointCount]

	switch s.Kind {
	case .Line:
		if len(pts) == 0 do return
		clear(&screen_pts)
		reserve(&screen_pts, len(pts))
		for p in pts do append(&screen_pts, to_pixels(t, p.x, p.y))
		if len(screen_pts) >= 2 {
			ui.AddPolygonStroke(screen_pts[:], s.Color, s.Thickness, Closed = false)
		}
		if s.Marker != .None {
			for p in screen_pts do draw_marker(p, s.Marker, s.MarkerSize, s.Color)
		}

	case .Shaded:
		if len(pts) < 2 do return
		ref_y := to_pixels(t, t.X.Min, s.Ref).y
		top_col := with_alpha(s.Color, s.FillAlpha)
		bot_col := with_alpha(s.Color, 0)
		ui.PushAntialias(false)
		for i in 0 ..< len(pts) - 1 {
			p0 := to_pixels(t, pts[i].x, pts[i].y)
			p1 := to_pixels(t, pts[i + 1].x, pts[i + 1].y)
			quad := [4]ui.Vec2{p0, p1, {p1.x, ref_y}, {p0.x, ref_y}}
			ui.AddPolygonGradient(quad[:], {top_col, top_col, bot_col, bot_col})
		}
		ui.PopAntialias()

	case .Scatter:
		for p in pts {
			draw_marker(to_pixels(t, p.x, p.y), s.Marker, s.MarkerSize, s.Color)
		}

	case .Bars:
		base_y := to_pixels(t, t.X.Min, 0).y
		fill := with_alpha(s.Color, s.FillAlpha)
		half := s.BarWidth * 0.5
		for p in pts {
			x0 := to_pixels(t, p.x - half, 0).x
			x1 := to_pixels(t, p.x + half, 0).x
			py := to_pixels(t, p.x, p.y).y
			rx := min(x0, x1)
			rw := max(abs(x1 - x0), 1)
			ry := min(py, base_y)
			rh := max(abs(base_y - py), 1)
			corners := ui.CornerRadius{TopLeft = 3, TopRight = 3} if p.y >= 0 else ui.CornerRadius{BottomLeft = 3, BottomRight = 3}
			ui.AddRectFilled({rx, ry, rw, rh}, fill, corners)
			ui.AddRectStroke({rx, ry, rw, rh}, s.Color, 1, corners)
		}

	case .HLine:
		py := to_pixels(t, t.X.Min, s.Ref).y
		ui.AddLine({t.Rect.x, py}, {t.Rect.x + t.Rect.w, py}, s.Color, s.Thickness)

	case .VLine:
		px := to_pixels(t, s.Ref, t.Y.Min).x
		ui.AddLine({px, t.Rect.y}, {px, t.Rect.y + t.Rect.h}, s.Color, s.Thickness)
	}
}

// draw_marker paints one scatter/line marker centered at `Pos`.
@(private)
draw_marker :: proc(Pos: ui.Vec2, Kind: Marker, Size: f32, Color: ui.Color) {
	switch Kind {
	case .None:
	case .Circle:
		ui.AddCircleFilled(Pos, Size, Color)
	case .Square:
		ui.AddRectFilled({Pos.x - Size, Pos.y - Size, Size * 2, Size * 2}, Color, ui.Corners(1))
	case .Diamond:
		pts := [4]ui.Vec2{
			{Pos.x, Pos.y - Size * 1.2},
			{Pos.x + Size * 1.2, Pos.y},
			{Pos.x, Pos.y + Size * 1.2},
			{Pos.x - Size * 1.2, Pos.y},
		}
		ui.AddPolygonFilled(pts[:], Color)
	case .Triangle:
		ui.AddTriangleFilled(
			{Pos.x, Pos.y - Size * 1.2},
			{Pos.x - Size * 1.1, Pos.y + Size * 0.9},
			{Pos.x + Size * 1.1, Pos.y + Size * 0.9},
			Color,
		)
	}
}

@(private="file")
LegendItem :: struct {
	Label:  string,
	Color:  ui.Color,
	Hidden: bool,
}

@(private="file")
draw_legend :: proc(f: ^PlotFrame, Area: ui.Rect, Series: []PlotSeries) {
	// Deduplicate legend entries by label (so Shaded + Line with the same label show once).
	items: [dynamic]LegendItem
	defer delete(items)

	for s in Series {
		if s.Label == "" do continue
		seen := false
		for it in items {
			if it.Label == s.Label {
				seen = true
				break
			}
		}
		if !seen do append(&items, LegendItem{s.Label, s.Color, s.Hidden})
	}

	for h in f.State.LegendHits do delete(h.Label)
	clear(&f.State.LegendHits)
	if len(items) == 0 {
		f.State.LegendRect = {}
		return
	}

	style := &f.Style
	pad :: f32(8)
	row_gap :: f32(4)
	swatch :: f32(10)
	swatch_gap :: f32(7)
	font_size := style.FontSize
	row_h := max(ui.MeasureText("Ag", style.Font, font_size).y, swatch)

	max_w: f32
	for it in items {
		max_w = max(max_w, ui.MeasureText(it.Label, style.Font, font_size).x)
	}

	box_w := pad * 2 + swatch + swatch_gap + max_w
	box_h := pad * 2 + f32(len(items)) * row_h + f32(max(len(items) - 1, 0)) * row_gap
	margin :: f32(8)

	bx, by: f32
	switch f.Config.Legend {
	case .TopLeft:     bx, by = Area.x + margin, Area.y + margin
	case .TopRight:    bx, by = Area.x + Area.w - box_w - margin, Area.y + margin
	case .BottomLeft:  bx, by = Area.x + margin, Area.y + Area.h - box_h - margin
	case .BottomRight: bx, by = Area.x + Area.w - box_w - margin, Area.y + Area.h - box_h - margin
	}

	box := ui.Rect{bx, by, box_w, box_h}
	f.State.LegendRect = box

	bg := style.Legend.Background.(ui.Color) or_else ui.Hex(0x151515, 230)
	ui.AddRectFilled(box, bg, style.Legend.CornerRadius)
	if style.Legend.BorderWidth.Top > 0 {
		ui.AddRectStroke(box, style.Legend.BorderColor, style.Legend.BorderWidth.Top, style.Legend.CornerRadius)
	}

	y := by + pad
	for it in items {
		row_rect := ui.Rect{bx + pad * 0.5, y, box_w - pad, row_h}
		append(&f.State.LegendHits, LegendHit{strings.clone(it.Label), row_rect})

		sw_col := with_alpha(it.Color, 70) if it.Hidden else it.Color
		txt_col := with_alpha(style.AxisText, 110) if it.Hidden else style.TitleColor
		ui.AddRectFilled({bx + pad, y + (row_h - swatch) * 0.5, swatch, swatch}, sw_col, ui.Corners(2))
		ui.AddText({bx + pad + swatch + swatch_gap, y}, it.Label, txt_col, style.Font, font_size)
		y += row_h + row_gap
	}
}
