package plot

import "core:fmt"
import "core:math"
import ui "../ui"

// PieSlice is one slice of a Pie / Donut chart.
PieSlice :: struct {
	Label: string,
	Value: f64,
	Color: Maybe(ui.Color),
}

// PieFlag turns Pie / Donut features on or off.
PieFlag :: enum u8 {
	NoTitle,
	NoLegend,
	NoPercent,
}

PieFlags :: bit_set[PieFlag]

// PieConfig configures a Pie / Donut chart. `Donut` is the inner hole ratio in 0..<1 (0 = solid pie).
PieConfig :: struct {
	Width:      Maybe(ui.Sizing),
	Height:     Maybe(ui.Sizing),
	Donut:      f32,
	StartAngle: f32, // radians; 0 defaults to -PI/2 (12 o'clock)
	Flags:      PieFlags,
}

@(private)
PieSliceData :: struct {
	Label: string,
	Value: f64,
	Color: ui.Color,
}

@(private)
PieFrame :: struct {
	Id:         ui.ElementId,
	Title:      string,
	Config:     PieConfig,
	Style:      PlotStyle,
	SliceStart: u32,
	SliceCount: u32,
	Total:      f64,
}

@(private)
PieDrawRef :: struct {
	Index: u32,
}

// Pie draws a pie or donut chart as a leaf widget and returns its ElementId.
Pie :: proc(
	Title:  string = "",
	Slices: []PieSlice = {},
	Config: PieConfig = {},
	Style:  ^PlotStyle = nil,
	loc := #caller_location,
) -> ui.ElementId {
	reset_frame_buffers()

	style := Style^ if Style != nil else plot_style
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(240)

	start := u32(len(frame_pie_slices))
	total: f64
	for sl, i in Slices {
		val := max(sl.Value, 0)
		col := sl.Color.? or_else palette_color(&style, i)
		append(&frame_pie_slices, PieSliceData{Label = sl.Label, Value = val, Color = col})
		total += val
	}

	idx := u32(len(frame_pies))
	id := ui.Custom(
		draw_pie,
		{Width = width, Height = height, Hit = .Stop},
		style.Box,
		PieDrawRef{Index = idx},
		loc = loc,
	)

	append(&frame_pies, PieFrame{
		Id         = id,
		Title      = Title,
		Config     = Config,
		Style      = style,
		SliceStart = start,
		SliceCount = u32(len(Slices)),
		Total      = total,
	})
	return id
}

@(private)
draw_pie :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	ref := (^PieDrawRef)(User)
	if int(ref.Index) >= len(frame_pies) do return

	p := &frame_pies[ref.Index]
	style := &p.Style
	slices := frame_pie_slices[p.SliceStart : p.SliceStart + p.SliceCount]

	pad := style.Pad
	border := style.Box.BorderWidth
	inner := ui.Rect{
		x = Rect.x + border.Left + pad.Left,
		y = Rect.y + border.Top + pad.Top,
		w = max(Rect.w - border.Left - border.Right - pad.Left - pad.Right, 1),
		h = max(Rect.h - border.Top - border.Bottom - pad.Top - pad.Bottom, 1),
	}

	// Title
	if p.Title != "" && .NoTitle not_in p.Config.Flags {
		title_size := style.FontSize + 2
		ui.AddText({inner.x, inner.y}, p.Title, style.TitleColor, style.Font, title_size)
		inner.y += title_size + 10
		inner.h = max(inner.h - (title_size + 10), 1)
	}

	if p.Total <= 0 || len(slices) == 0 do return

	// Reserve right-side room for the legend when enabled.
	show_legend := .NoLegend not_in p.Config.Flags
	legend_w: f32
	buf: [64]u8
	if show_legend {
		for sl in slices {
			pct := sl.Value / p.Total * 100
			label := sl.Label
			if .NoPercent not_in p.Config.Flags {
				label = fmt.bprintf(buf[:], "%s  %.0f%%", sl.Label, pct)
			}
			legend_w = max(legend_w, ui.MeasureText(label, style.Font, style.FontSize).x + 22)
		}
		legend_w = min(legend_w, inner.w * 0.45)
	}

	pie_w := inner.w - (legend_w + 16 if show_legend else 0)
	radius := max(min(pie_w, inner.h) * 0.5 - 8, 8)
	center := ui.Vec2{inner.x + pie_w * 0.5, inner.y + inner.h * 0.5}
	donut := clamp(p.Config.Donut, 0, 0.85)
	inner_r := radius * donut
	start_a := p.Config.StartAngle if p.Config.StartAngle != 0 else f32(-math.PI * 0.5)

	// Detect hovered slice
	hovered_idx := -1
	if ui.Hovered(Element) {
		delta := ui.MousePos() - center
		dist := math.sqrt(delta.x * delta.x + delta.y * delta.y)
		if dist >= inner_r && dist <= radius + 6 {
			ang := math.atan2(delta.y, delta.x) - start_a
			for ang < 0 do ang += math.TAU
			for ang >= math.TAU do ang -= math.TAU
			acc: f32
			for sl, i in slices {
				span := f32(sl.Value / p.Total) * math.TAU
				if ang >= acc && ang < acc + span {
					hovered_idx = i
					break
				}
				acc += span
			}
		}
	}

	// Compute per-slice spring pop-out offsets. Draw resting slices first, then dividers between
	// resting neighbors, then lifted slices (with the hovered slice last) so popped slices always
	// sit cleanly in front without any stray divider line crossing them.
	pops := make([]f32, len(slices), context.temp_allocator)
	a0s := make([]f32, len(slices), context.temp_allocator)
	a1s := make([]f32, len(slices), context.temp_allocator)

	ang := start_a
	for sl, i in slices {
		if sl.Value <= 0 do continue
		span := f32(sl.Value / p.Total) * math.TAU
		a0s[i], a1s[i] = ang, ang + span
		target_pop: f32 = 6 if i == hovered_idx else 0
		pops[i] = max(ui.Spring(target_pop, Stiffness = 420, Damping = 30, Element = Element, Seed = u32(i + 1)), 0)
		if pops[i] <= 0.1 {
			draw_pie_slice(center, inner_r, radius, donut, a0s[i], a1s[i], sl.Color)
		}
		ang += span
	}

	if len(slices) > 1 {
		sep_col := style.Box.Background.(ui.Color) or_else ui.Hex(0x151515)
		for sl, i in slices {
			if sl.Value <= 0 do continue
			prev := (i - 1 + len(slices)) % len(slices)
			if pops[i] <= 0.1 && pops[prev] <= 0.1 {
				a := a0s[i]
				p0 := center + {math.cos(a) * max(inner_r - 1, 0), math.sin(a) * max(inner_r - 1, 0)}
				p1 := center + {math.cos(a) * (radius + 1), math.sin(a) * (radius + 1)}
				ui.AddLine(p0, p1, sep_col, 2)
			}
		}
	}

	for sl, i in slices {
		if sl.Value <= 0 || pops[i] <= 0.1 || i == hovered_idx do continue
		mid := (a0s[i] + a1s[i]) * 0.5
		pop := center + {math.cos(mid) * pops[i], math.sin(mid) * pops[i]}
		draw_pie_slice(pop, inner_r, radius, donut, a0s[i], a1s[i], sl.Color)
	}

	if hovered_idx >= 0 && slices[hovered_idx].Value > 0 && pops[hovered_idx] > 0.1 {
		mid := (a0s[hovered_idx] + a1s[hovered_idx]) * 0.5
		pop := center + {math.cos(mid) * pops[hovered_idx], math.sin(mid) * pops[hovered_idx]}
		draw_pie_slice(pop, inner_r, radius, donut, a0s[hovered_idx], a1s[hovered_idx], slices[hovered_idx].Color)
	}

	// Center readout inside donut hole on hover (or total label)
	if donut >= 0.42 && hovered_idx >= 0 {
		sl := slices[hovered_idx]
		pct := sl.Value / p.Total * 100
		top_txt := fmt.bprintf(buf[:], "%.0f%%", pct)
		top_sz := ui.MeasureText(top_txt, style.Font, style.FontSize + 6)
		ui.AddText({center.x - top_sz.x * 0.5, center.y - top_sz.y * 0.5 - 6}, top_txt, style.TitleColor, style.Font, style.FontSize + 6)
		sub_sz := ui.MeasureText(sl.Label, style.Font, style.FontSize - 1)
		ui.AddText({center.x - sub_sz.x * 0.5, center.y + 8}, sl.Label, style.AxisText, style.Font, style.FontSize - 1)
	}

	// Legend on the right
	if show_legend {
		lx := inner.x + pie_w + 16
		swatch :: f32(10)
		row_h := max(ui.MeasureText("Ag", style.Font, style.FontSize).y, swatch)
		row_gap :: f32(8)
		total_h := f32(len(slices)) * row_h + f32(max(len(slices) - 1, 0)) * row_gap
		ly := inner.y + max((inner.h - total_h) * 0.5, 0)

		for sl, i in slices {
			pct := sl.Value / p.Total * 100
			ui.AddRectFilled({lx, ly + (row_h - swatch) * 0.5, swatch, swatch}, sl.Color, ui.Corners(2))
			txt_col := style.TitleColor if (hovered_idx < 0 || hovered_idx == i) else style.AxisText
			ui.AddText({lx + swatch + 8, ly}, sl.Label, txt_col, style.Font, style.FontSize)

			if .NoPercent not_in p.Config.Flags {
				ptxt := fmt.bprintf(buf[:], "%.0f%%", pct)
				psz := ui.MeasureText(ptxt, style.Font, style.FontSize)
				ui.AddText({inner.x + inner.w - psz.x, ly}, ptxt, style.AxisText, style.Font, style.FontSize)
			}
			ly += row_h + row_gap
		}
	}
}

// draw_pie_slice paints either a donut arc or a solid pie wedge for one slice.
@(private="file")
draw_pie_slice :: proc(Center: ui.Vec2, InnerR, OuterR, Donut, A0, A1: f32, Color: ui.Color) {
	if Donut > 0.01 {
		ui.AddArc(Center, (InnerR + OuterR) * 0.5, A0, A1, Color, OuterR - InnerR)
	} else {
		draw_pie_wedge(Center, OuterR, A0, A1, Color)
	}
}

// draw_pie_wedge fills a solid pie slice cleanly without internal seams and with a smooth outer edge.
@(private="file")
draw_pie_wedge :: proc(Center: ui.Vec2, Radius, A0, A1: f32, Color: ui.Color) {
	steps := max(int(math.ceil(abs(A1 - A0) / 0.12)), 4)
	ui.PushAntialias(false)
	for s in 0 ..< steps {
		t0 := A0 + (A1 - A0) * f32(s) / f32(steps)
		t1 := A0 + (A1 - A0) * f32(s + 1) / f32(steps)
		p0 := Center + {math.cos(t0) * Radius, math.sin(t0) * Radius}
		p1 := Center + {math.cos(t1) * Radius, math.sin(t1) * Radius}
		ui.AddTriangleFilled(Center, p0, p1, Color)
	}
	ui.PopAntialias()
	// Smooth antialiased outer arc edge
	ui.AddArc(Center, Radius - 0.5, A0, A1, Color, 1)
}
