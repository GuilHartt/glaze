package extensions

import "core:fmt"
import "core:math"
import cv "../ui/canvas"
import ui "../ui"

// CurveFlag toggles optional behaviors and visual elements of a curve editor.
CurveFlag :: enum u8 {
	NoPan,       // Disables middle/right-drag panning.
	NoZoom,      // Disables scroll-wheel zooming.
	ClampBounds, // Clamps edited points inside [MinX..MaxX, MinY..MaxY].
	NoAdd,       // Disables double-click point creation.
	NoDelete,    // Disables Delete/Backspace point removal.
	NoHandles,   // Hides Bézier tangent handles.
	NoGrid,      // Hides grid lines and axis tick labels.
	NoCrosshair, // Hides hover crosshair and coordinate readout.
	NoLegend,    // Hides channel legend in `MultiCurveEditor`.
	SnapGrid,    // Snaps dragged points to grid step (Shift toggles live).
	Shaded,      // Fills a translucent area beneath each curve.
}

// CurveFlags is the set of active options for a curve editor.
CurveFlags :: bit_set[CurveFlag]

// CurveConfig configures a `CurveEditor` or `MultiCurveEditor`.
CurveConfig :: struct {
	Width, Height: Maybe(ui.Sizing),
	Flags:         CurveFlags,
	MinX, MaxX:    f32, // Initial/clamped X domain (defaults to 0..1 when MinX == MaxX).
	MinY, MaxY:    f32, // Initial/clamped Y range (defaults to 0..1 when MinY == MaxY).
	SnapX, SnapY:  f32, // Explicit snap increment (0 uses active grid step when snapping).
	Playhead:      ^f32, // Optional vertical time scrubber shared with timelines.
	Disabled:      bool,
}

// CurveResult reports per-frame changes, selection, and hover state from a curve editor.
CurveResult :: struct {
	Changed:         bool,
	SelectedChannel: int,
	SelectedPoint:   int,
	SelectedCount:   int,
	Hovered:         bool,
	HoveredPoint:    ui.Vec2,
}

// CurveEditor renders an interactive Bézier curve editor for a single curve and returns whether
// `Points` was modified this frame.
CurveEditor :: proc(
	Points: ^[dynamic]CurvePoint,
	Config: CurveConfig = {},
	Style:  ^CurveStyle = nil,
	Result: ^CurveResult = nil,
	loc := #caller_location,
) -> bool {
	channels := [1]CurveChannel{{Points = Points}}
	cfg := Config
	cfg.Flags += {.NoLegend}
	return MultiCurveEditor(channels[:], cfg, Style, Result, loc)
}

// MultiCurveEditor renders an interactive curve editor for one or more overlaid curves (such as
// X/Y/Z animation channels) and returns whether any curve was modified this frame.
MultiCurveEditor :: proc(
	Channels: []CurveChannel,
	Config:   CurveConfig = {},
	Style:    ^CurveStyle = nil,
	Result:   ^CurveResult = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &curve_style
	el := ui.OpenNode(
		{
			Width     = Config.Width.? or_else ui.Fill(),
			Height    = Config.Height.? or_else ui.Fixed(240),
			Pad       = style.Pad,
			Hit       = .Ignore if Config.Disabled else .Stop,
			Focusable = !Config.Disabled,
		},
		style.Box,
		.Column,
		loc,
	)

	st := ui.Storage(el, curve_state, destroy_curve_state)
	bx := cv.Range{0, 1} if Config.MinX == Config.MaxX else cv.Range{f64(Config.MinX), f64(Config.MaxX)}
	by := cv.Range{0, 1} if Config.MinY == Config.MaxY else cv.Range{f64(Config.MinY), f64(Config.MaxY)}

	if !st.Init {
		st.Init = true
		st.ViewX = cv.FitRange(bx.Min, bx.Max, 0.06)
		st.ViewY = cv.FitRange(by.Min, by.Max, 0.08)
		st.Primary = NO_POINT
	}

	for &ch in Channels {
		if ch.Points != nil do AutoTangents(ch.Points^[:])
	}

	inner := ui.ContentRect(el)
	rect := inner
	if .NoGrid not_in Config.Flags && inner.w > 60 && inner.h > 40 {
		left_m, bottom_m := style.FontSize * 3.3, style.FontSize + 10
		rect = {inner.x + left_m, inner.y + 4, max(inner.w - left_m - 6, 1), max(inner.h - bottom_m - 4, 1)}
	}

	xf := cv.Transform{Rect = rect, X = st.ViewX, Y = st.ViewY}
	changed, hovered: bool
	hover_data: ui.Vec2
	if !Config.Disabled && rect.w > 4 && rect.h > 4 {
		changed, hovered, hover_data = curve_interact(el, st, Channels, xf, Config, style, bx, by)
	}

	// Snapshot channels into persistent per-element storage so draw_curve_editor never reads a
	// caller stack slice (such as CurveEditor's local [1]CurveChannel) during ui.End().
	clear(&st.DrawChannels)
	for ch in Channels do append(&st.DrawChannels, ch)

	ui.Custom(
		draw_curve_editor,
		{Width = ui.Fill(), Height = ui.Fill(), Hit = .Ignore},
		User = curve_draw_payload{
			State = st, Config = Config, Style = style^, Canvas = rect,
			BoundsX = bx, BoundsY = by, Hovered = hovered, HoverPos = ui.MousePos(), HoverVal = hover_data,
		},
	)
	ui.CloseNode()

	prune_selection(st, Channels)
	if Result != nil {
		Result^ = {
			Changed = changed, SelectedChannel = st.Primary.Channel, SelectedPoint = st.Primary.Point,
			SelectedCount = len(st.Selected), Hovered = hovered, HoveredPoint = hover_data,
		}
	}
	return changed
}

@(private="file") point_ref   :: struct { Channel, Point: int }
@(private="file") drag_kind   :: enum u8 { None, Points, InHandle, OutHandle, Playhead }
@(private="file") drag_origin :: struct { Ref: point_ref, Time, Value: f32 }
@(private="file") NO_POINT    :: point_ref{-1, -1}

@(private="file")
curve_state :: struct {
	Init:          bool,
	ViewX, ViewY:  cv.Range,
	Pan:           cv.PanState,
	Box:           cv.BoxSelectState,
	ActiveChannel: int,
	Primary:       point_ref,
	Selected:      [dynamic]point_ref,
	Drag:          drag_kind,
	DragTarget:    point_ref,
	DragStartData: ui.Vec2,
	DragOrigins:   [dynamic]drag_origin,
	HoverKind:     drag_kind,
	HoverRef:      point_ref,
	DrawChannels:  [dynamic]CurveChannel,
}

@(private="file")
curve_draw_payload :: struct {
	State:    ^curve_state,
	Config:   CurveConfig,
	Style:    CurveStyle,
	Canvas:   ui.Rect,
	BoundsX:  cv.Range,
	BoundsY:  cv.Range,
	Hovered:  bool,
	HoverPos: ui.Vec2,
	HoverVal: ui.Vec2,
}

@(private="file")
destroy_curve_state :: proc(Ptr: rawptr) {
	st := (^curve_state)(Ptr)
	delete(st.Selected)
	delete(st.DragOrigins)
	delete(st.DrawChannels)
}

@(private="file") to_px   :: #force_inline proc "contextless" (Xf: cv.Transform, T, V: f32) -> ui.Vec2 { return cv.ToPixels(Xf, f64(T), f64(V)) }
@(private="file") to_data :: #force_inline proc "contextless" (Xf: cv.Transform, Pos: ui.Vec2) -> ui.Vec2 { w := cv.ToWorld(Xf, Pos); return {f32(w.x), f32(w.y)} }
@(private="file") dist_sq :: #force_inline proc "contextless" (A, B: ui.Vec2) -> f32 { d := A - B; return d.x * d.x + d.y * d.y }

@(private="file")
resolve_point :: proc(Channels: []CurveChannel, Ref: point_ref, VisibleOnly := false) -> (^CurvePoint, bool) {
	if Ref.Channel < 0 || Ref.Channel >= len(Channels) do return nil, false
	ch := Channels[Ref.Channel]
	if (VisibleOnly && ch.Hidden) || ch.Points == nil || Ref.Point < 0 || Ref.Point >= len(ch.Points^) do return nil, false
	return &ch.Points^[Ref.Point], true
}

@(private="file")
channel_color :: proc(Channels: []CurveChannel, Index: int, Style: ^CurveStyle) -> ui.Color {
	return Channels[Index].Color.? or_else Style.Palette[Index % len(Style.Palette)]
}

@(private="file")
is_selected :: proc(St: ^curve_state, Ref: point_ref) -> bool {
	for s in St.Selected do if s == Ref do return true
	return false
}

@(private="file")
point_handles :: proc(Channels: []CurveChannel, Ref: point_ref, Pt: CurvePoint) -> [2]struct{ ok: bool, kind: drag_kind, vec: ui.Vec2 } {
	edit := Pt.Mode == .Auto || Pt.Mode == .Aligned || Pt.Mode == .Free
	return {
		{edit && Ref.Point > 0, .InHandle, Pt.InHandle},
		{edit && Ref.Point < len(Channels[Ref.Channel].Points^) - 1, .OutHandle, Pt.OutHandle},
	}
}

@(private="file")
legend_rect :: proc(Channels: []CurveChannel, Canvas: ui.Rect, Style: ^CurveStyle) -> (box: ui.Rect, row_h: f32) {
	row_h = Style.FontSize + 8
	max_w: f32 = 0
	for ch in Channels do if len(ch.Label) > 0 do max_w = max(max_w, ui.MeasureText(ch.Label, Style.Font, Style.FontSize).x)
	w := max_w + 36
	return {Canvas.x + 8, Canvas.y + 8, w, f32(len(Channels)) * row_h + 8}, row_h
}

@(private="file")
sync_primary :: proc(St: ^curve_state) {
	St.Primary = St.Selected[len(St.Selected) - 1] if len(St.Selected) > 0 else NO_POINT
}

@(private="file")
set_single_selection :: proc(St: ^curve_state, Ref: point_ref) {
	clear(&St.Selected)
	append(&St.Selected, Ref)
	St.Primary, St.ActiveChannel = Ref, Ref.Channel
}

@(private="file")
toggle_selection :: proc(St: ^curve_state, Ref: point_ref) {
	for s, i in St.Selected {
		if s == Ref {
			ordered_remove(&St.Selected, i)
			if St.Primary == Ref do sync_primary(St)
			return
		}
	}
	append(&St.Selected, Ref)
	St.Primary, St.ActiveChannel = Ref, Ref.Channel
}

@(private="file")
prune_selection :: proc(St: ^curve_state, Channels: []CurveChannel) {
	for i := len(St.Selected) - 1; i >= 0; i -= 1 {
		if _, ok := resolve_point(Channels, St.Selected[i]); !ok do ordered_remove(&St.Selected, i)
	}
	if _, ok := resolve_point(Channels, St.Primary); !ok do sync_primary(St)
}

@(private="file")
hit_test_curve :: proc(St: ^curve_state, Channels: []CurveChannel, Xf: cv.Transform, Pos: ui.Vec2, NoHandles: bool) -> (kind: drag_kind, ref: point_ref) {
	if !NoHandles {
		best := f32(9 * 9)
		for s in St.Selected {
			p, ok := resolve_point(Channels, s, VisibleOnly = true)
			if !ok do continue
			for h in point_handles(Channels, s, p^) {
				if !h.ok do continue
				if d := dist_sq(Pos, to_px(Xf, p.Time + h.vec.x, p.Value + h.vec.y)); d <= best {
					best, kind, ref = d, h.kind, s
				}
			}
		}
		if kind != .None do return
	}
	best := f32(10 * 10)
	for ch, ci in Channels {
		if ch.Hidden || ch.Points == nil do continue
		for p, pi in ch.Points^ {
			if d := dist_sq(Pos, to_px(Xf, p.Time, p.Value)); d <= best do best, kind, ref = d, .Points, {ci, pi}
		}
	}
	return
}

@(private="file")
curve_interact :: proc(
	El:       ui.ElementId,
	St:       ^curve_state,
	Channels: []CurveChannel,
	Xf:       cv.Transform,
	Config:   CurveConfig,
	Style:    ^CurveStyle,
	BoundsX:  cv.Range,
	BoundsY:  cv.Range,
) -> (changed: bool, hovered: bool, hover_data: ui.Vec2) {
	pos := ui.MousePos()
	in_canvas := ui.Hovered(El) && ui.RectContains(Xf.Rect, pos)
	near_canvas := ui.Hovered(El) && ui.RectContains({Xf.Rect.x - 12, Xf.Rect.y - 12, Xf.Rect.w + 24, Xf.Rect.h + 24}, pos)
	hovered, hover_data = in_canvas, to_data(Xf, pos)

	if .NoLegend not_in Config.Flags && len(Channels) > 1 && in_canvas {
		lbox, row_h := legend_rect(Channels, Xf.Rect, Style)
		if ui.RectContains(lbox, pos) {
			ui.SetCursor(.Hand)
			if ui.MousePressed(.Left) {
				if idx := int((pos.y - lbox.y - 4) / row_h); idx >= 0 && idx < len(Channels) {
					Channels[idx].Hidden = !Channels[idx].Hidden
					if !Channels[idx].Hidden do St.ActiveChannel = idx
				}
			}
			return false, false, hover_data
		}
	}

	if in_canvas && .NoZoom not_in Config.Flags {
		if wy := ui.MouseWheel().y; wy != 0 {
			factor := math.pow(0.88, f64(wy))
			if !ui.ModifierDown(.Shift) do cv.ZoomRange(&St.ViewX, f64(hover_data.x), factor, MinSpan = 0.02, MaxSpan = 10000)
			if !ui.ModifierDown(.Ctrl) do cv.ZoomRange(&St.ViewY, f64(hover_data.y), factor, MinSpan = 0.02, MaxSpan = 10000)
		}
	}
	if in_canvas && .NoPan not_in Config.Flags && (ui.MousePressed(.Middle) || ui.MousePressed(.Right)) {
		cv.BeginPan(&St.Pan, pos, St.ViewX, St.ViewY)
	}

	on_ph_cap, on_ph_line: bool
	if Config.Playhead != nil do on_ph_cap, on_ph_line = cv.HitPlayhead(Xf, f64(Config.Playhead^), pos)

	if near_canvas && ui.MousePressed(.Left) {
		if on_ph_cap {
			St.Drag = .Playhead
		} else {
			hit_kind, hit_ref := hit_test_curve(St, Channels, Xf, pos, .NoHandles in Config.Flags)
			switch hit_kind {
			case .InHandle, .OutHandle:
				St.Drag, St.DragTarget = hit_kind, hit_ref
				if p, ok := resolve_point(Channels, hit_ref); ok && p.Mode == .Auto do p.Mode = .Aligned
			case .Points:
				if ui.ModifierDown(.Shift) do toggle_selection(St, hit_ref)
				else if !is_selected(St, hit_ref) do set_single_selection(St, hit_ref)
				else do St.Primary, St.ActiveChannel = hit_ref, hit_ref.Channel
				St.Drag, St.DragTarget, St.DragStartData = .Points, hit_ref, hover_data
				clear(&St.DragOrigins)
				for s in St.Selected do if p, ok := resolve_point(Channels, s); ok do append(&St.DragOrigins, drag_origin{s, p.Time, p.Value})
			case .None:
				if on_ph_line {
					St.Drag = .Playhead
				} else if in_canvas {
					if !ui.ModifierDown(.Shift) { clear(&St.Selected); St.Primary = NO_POINT }
					cv.BeginBoxSelect(&St.Box, pos)
				}
			case .Playhead:
			}
		}
	}

	if in_canvas && ui.DoubleClicked(El) && .NoAdd not_in Config.Flags {
		if hit_kind, _ := hit_test_curve(St, Channels, Xf, pos, .NoHandles in Config.Flags); hit_kind == .None {
			if ci := pick_add_channel(St, Channels, Xf, pos); ci >= 0 && Channels[ci].Points != nil {
				pt := hover_data
				if .ClampBounds in Config.Flags {
					pt = {clamp(pt.x, f32(BoundsX.Min), f32(BoundsX.Max)), clamp(pt.y, f32(BoundsY.Min), f32(BoundsY.Max))}
				}
				append(Channels[ci].Points, CurvePoint{Time = pt.x, Value = pt.y, Mode = .Auto})
				idx := SortCurve(Channels[ci].Points^[:], len(Channels[ci].Points^) - 1)
				AutoTangents(Channels[ci].Points^[:])
				set_single_selection(St, {ci, idx})
				St.Drag, St.Box.Active = .None, false
				changed = true
			}
		}
	}

	if cv.UpdatePan(&St.Pan, Xf, &St.ViewX, &St.ViewY, pos, ui.MouseDown(.Middle) || ui.MouseDown(.Right)) {
		ui.SetCursor(.ResizeAll)
	}
	if box, committed := cv.UpdateBoxSelect(&St.Box, pos, ui.MouseDown(.Left), MinSize = 4); committed {
		for ch, ci in Channels {
			if ch.Hidden || ch.Points == nil do continue
			for p, pi in ch.Points^ {
				ref := point_ref{ci, pi}
				if ui.RectContains(box, to_px(Xf, p.Time, p.Value)) && !is_selected(St, ref) {
					append(&St.Selected, ref)
					St.Primary = ref
				}
			}
		}
	}
	if update_drag(St, Channels, Config, hover_data, BoundsX, BoundsY) do changed = true

	St.HoverKind = .None
	active := St.Drag != .None || St.Pan.Active || St.Box.Active
	if active {
		ui.CaptureMouse()
	} else if near_canvas {
		if on_ph_cap {
			ui.SetCursor(.ResizeEW)
		} else {
			St.HoverKind, St.HoverRef = hit_test_curve(St, Channels, Xf, pos, .NoHandles in Config.Flags)
			if St.HoverKind != .None do ui.SetCursor(.Hand)
			else if on_ph_line do ui.SetCursor(.ResizeEW)
		}
	}

	if ui.Focused(El) || (in_canvas && len(St.Selected) > 0) {
		if handle_curve_keys(El, St, Channels, Config, BoundsX, BoundsY) do changed = true
	}
	return
}

@(private="file")
update_drag :: proc(St: ^curve_state, Channels: []CurveChannel, Config: CurveConfig, HoverData: ui.Vec2, BoundsX, BoundsY: cv.Range) -> (changed: bool) {
	if St.Drag == .None do return false
	if !ui.MouseDown(.Left) { St.Drag = .None; return false }

	switch St.Drag {
	case .None:
	case .Playhead:
		if Config.Playhead == nil { St.Drag = .None; return }
		ui.SetCursor(.ResizeEW)
		t := HoverData.x
		if .ClampBounds in Config.Flags do t = clamp(t, f32(BoundsX.Min), f32(BoundsX.Max))
		Config.Playhead^ = t
	case .Points:
		ui.SetCursor(.Hand)
		delta := HoverData - St.DragStartData
		snap := (.SnapGrid in Config.Flags) != ui.ModifierDown(.Shift)
		sx := Config.SnapX if Config.SnapX > 0 else f32(cv.NiceStep(cv.Span(St.ViewX), 6) * 0.5)
		sy := Config.SnapY if Config.SnapY > 0 else f32(cv.NiceStep(cv.Span(St.ViewY), 5) * 0.5)
		for &orig in St.DragOrigins {
			p, ok := resolve_point(Channels, orig.Ref)
			if !ok do continue
			nt, nv := orig.Time + delta.x, orig.Value + delta.y
			if snap do nt, nv = math.round(nt / sx) * sx, math.round(nv / sy) * sy
			if .ClampBounds in Config.Flags do nt, nv = clamp(nt, f32(BoundsX.Min), f32(BoundsX.Max)), clamp(nv, f32(BoundsY.Min), f32(BoundsY.Max))
			if p.Time != nt || p.Value != nv { p.Time, p.Value = nt, nv; changed = true }
		}
		if changed {
			for &ch, ci in Channels {
				if ch.Points == nil do continue
				sort_channel_synced(St, ci, ch.Points^[:])
				AutoTangents(ch.Points^[:])
			}
		}
	case .InHandle, .OutHandle:
		ui.SetCursor(.Hand)
		p, ok := resolve_point(Channels, St.DragTarget)
		if !ok do return
		if ui.ModifierDown(.Alt) do p.Mode = .Free
		is_in := St.Drag == .InHandle
		rel := HoverData - ui.Vec2{p.Time, p.Value}
		rel.x = min(rel.x, 0) if is_in else max(rel.x, 0)
		dst := &p.InHandle if is_in else &p.OutHandle
		opp := &p.OutHandle if is_in else &p.InHandle
		if dst^ != rel {
			dst^ = rel
			if p.Mode == .Aligned do sync_aligned_handle(rel, opp, !is_in)
			changed = true
		}
	}
	return
}

@(private="file")
handle_curve_keys :: proc(El: ui.ElementId, St: ^curve_state, Channels: []CurveChannel, Config: CurveConfig, BoundsX, BoundsY: cv.Range) -> (changed: bool) {
	if ui.Focused(El) && ui.ModifierDown(.Ctrl) && ui.KeyPressed(.A) {
		ui.CaptureKeyboard()
		clear(&St.Selected)
		for ch, ci in Channels {
			if ch.Hidden || ch.Points == nil do continue
			for _, pi in ch.Points^ { append(&St.Selected, point_ref{ci, pi}); St.Primary = {ci, pi} }
		}
	}
	if len(St.Selected) > 0 {
		ui.CaptureKeyboard()
		if .NoDelete not_in Config.Flags && (ui.KeyPressed(.Delete) || ui.KeyPressed(.Backspace)) {
			if delete_selected_points(St, Channels) do changed = true
		}
		keys := [5]struct{ k: ui.Key, m: TangentMode }{{.Num1, .Auto}, {.Num2, .Aligned}, {.Num3, .Free}, {.Num4, .Linear}, {.Num5, .Step}}
		for km in keys {
			if !ui.KeyPressed(km.k) do continue
			for s in St.Selected {
				p, ok := resolve_point(Channels, s)
				if !ok do continue
				if (km.m == .Aligned || km.m == .Free) && p.InHandle == {} && p.OutHandle == {} {
					p.Mode = .Auto
					AutoTangents(Channels[s.Channel].Points^[:])
				}
				p.Mode = km.m
				changed = true
			}
			for &ch in Channels do if ch.Points != nil do AutoTangents(ch.Points^[:])
		}
	}
	if ui.KeyPressed(.F) && .NoPan not_in Config.Flags && .NoZoom not_in Config.Flags {
		min_x, max_x, min_y, max_y := f64(1e9), f64(-1e9), f64(1e9), f64(-1e9)
		found := false
		for ch in Channels {
			if ch.Hidden || ch.Points == nil do continue
			for p in ch.Points^ {
				min_x, max_x = min(min_x, f64(p.Time)), max(max_x, f64(p.Time))
				min_y, max_y = min(min_y, f64(p.Value)), max(max_y, f64(p.Value))
				found = true
			}
		}
		St.ViewX = cv.FitRange(min_x, max_x, 0.08) if found else BoundsX
		St.ViewY = cv.FitRange(min_y, max_y, 0.12) if found else BoundsY
	}
	return
}

@(private="file")
sort_channel_synced :: proc(St: ^curve_state, Ch: int, Points: []CurvePoint) {
	swap_idx :: #force_inline proc(Ref: ^point_ref, Ch, A, B: int) {
		if Ref.Channel != Ch do return
		if Ref.Point == A do Ref.Point = B
		else if Ref.Point == B do Ref.Point = A
	}
	for i := 1; i < len(Points); i += 1 {
		for j := i; j > 0 && Points[j - 1].Time > Points[j].Time; j -= 1 {
			Points[j - 1], Points[j] = Points[j], Points[j - 1]
			for &s in St.Selected do swap_idx(&s, Ch, j - 1, j)
			for &o in St.DragOrigins do swap_idx(&o.Ref, Ch, j - 1, j)
			swap_idx(&St.Primary, Ch, j - 1, j)
			swap_idx(&St.DragTarget, Ch, j - 1, j)
		}
	}
}

@(private="file")
pick_add_channel :: proc(St: ^curve_state, Channels: []CurveChannel, Xf: cv.Transform, Pos: ui.Vec2) -> int {
	if len(Channels) == 1 do return 0 if (!Channels[0].Hidden && Channels[0].Points != nil) else -1
	t := to_data(Xf, Pos).x
	best_ci, best_dist := -1, f32(24)
	for ch, ci in Channels {
		if ch.Hidden || ch.Points == nil || len(ch.Points^) == 0 do continue
		if d := abs(Pos.y - to_px(Xf, t, EvaluateCurve(ch.Points^[:], t)).y); d < best_dist do best_dist, best_ci = d, ci
	}
	if best_ci >= 0 do return best_ci
	if St.ActiveChannel >= 0 && St.ActiveChannel < len(Channels) && !Channels[St.ActiveChannel].Hidden && Channels[St.ActiveChannel].Points != nil do return St.ActiveChannel
	for ch, ci in Channels do if !ch.Hidden && ch.Points != nil do return ci
	return -1
}

@(private="file")
delete_selected_points :: proc(St: ^curve_state, Channels: []CurveChannel) -> bool {
	if len(St.Selected) == 0 do return false
	removed := false
	for ch, ci in Channels {
		if ch.Points == nil do continue
		for pi := len(ch.Points^) - 1; pi >= 0 && len(ch.Points^) > 1; pi -= 1 {
			if is_selected(St, {ci, pi}) { ordered_remove(ch.Points, pi); removed = true }
		}
		if removed do AutoTangents(ch.Points^[:])
	}
	clear(&St.Selected)
	St.Primary = NO_POINT
	return removed
}

@(private="file")
draw_curve_editor :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	p := (^curve_draw_payload)(User)
	st := p.State
	style := &p.Style
	rect := p.Canvas
	if rect.w <= 2 || rect.h <= 2 do return

	channels := st.DrawChannels[:]
	xf := cv.Transform{Rect = rect, X = st.ViewX, Y = st.ViewY}
	clamped := .ClampBounds in p.Config.Flags

	ui.AddRectFilled(rect, style.CanvasBg, ui.Corners(4))
	if clamped do cv.DrawBoundsMask(xf, p.BoundsX, p.BoundsY, ui.Blend(style.CanvasBg, ui.Hex(0x000000), 0.14))

	if .NoGrid not_in p.Config.Flags {
		cv.DrawGrid(xf, {
			GridColor = style.Grid, ZeroColor = style.AxisZero, TextColor = style.AxisText,
			Font = style.Font, FontSize = style.FontSize,
			ShowGridX = true, ShowGridY = true, ShowTicksX = true, ShowTicksY = true,
			TickSpacingX = 84, TickSpacingY = 56, TickOffsetX = 4, TickOffsetY = 6, ClampTickY = true,
		})
	}

	ui.PushClipRect(rect)
	if clamped {
		btl := cv.ToPixels(xf, p.BoundsX.Min, p.BoundsY.Max)
		bbr := cv.ToPixels(xf, p.BoundsX.Max, p.BoundsY.Min)
		ui.AddRectStroke({btl.x, btl.y, max(bbr.x - btl.x, 0), max(bbr.y - btl.y, 0)}, style.AxisZero, 1)
	}

	for ch, ci in channels {
		if ch.Hidden || ch.Points == nil || len(ch.Points^) == 0 do continue
		draw_curve_polyline(ch.Points^[:], xf, channel_color(channels, ci, style), style, .Shaded in p.Config.Flags)
	}

	if p.Config.Playhead != nil do cv.DrawPlayhead(xf, f64(p.Config.Playhead^), style.Playhead)

	legend_bg := bg_color(style.Legend.Background, ui.Hex(0x161616, 230))
	show_readout := .NoCrosshair not_in p.Config.Flags && ((p.Hovered && st.Drag == .None && !st.Pan.Active && !st.Box.Active) || st.Drag == .Points)
	read_val := p.HoverVal
	if show_readout {
		if st.Drag == .Points {
			if pt, ok := resolve_point(channels, st.Primary); ok do read_val = {pt.Time, pt.Value}
		} else {
			cv.DrawCrosshair(rect, p.HoverPos, style.Crosshair)
		}
	}

	cv.DrawBoxSelect(st.Box, style.SelectionFill, style.SelectionEdge)
	ui.PopClipRect()
	ui.AddRectStroke(rect, style.CanvasBorder, 1, ui.Corners(4))

	// Draw curve pins and tangent handles before legend/readout so overlay chrome never falls behind points.
	pad_r := style.PointRadius + 5
	ui.PushClipRect({rect.x - pad_r, rect.y - pad_r, rect.w + pad_r * 2, rect.h + pad_r * 2})
	draw_curve_overlay(st, channels, xf, p.Config, style)
	ui.PopClipRect()

	ui.PushClipRect(rect)
	has_legend := .NoLegend not_in p.Config.Flags && len(channels) > 1
	legend_h: f32 = 0
	if has_legend {
		lbox, row_h := legend_rect(channels, rect, style)
		legend_h = lbox.h + 6
		ui.AddRectFilled(lbox, legend_bg, style.Legend.CornerRadius)
		ui.AddRectStroke(lbox, style.Legend.BorderColor, 1, style.Legend.CornerRadius)
		for ch, ci in channels {
			ry := lbox.y + 4 + f32(ci) * row_h
			col := channel_color(channels, ci, style)
			if ch.Hidden do col.a = 70
			ui.AddCircleFilled({lbox.x + 12, ry + row_h * 0.5}, 4.5, col)
			if len(ch.Label) > 0 {
				tc := style.ReadoutText
				if ch.Hidden do tc.a = 95
				ui.AddText({lbox.x + 23, ry + (row_h - style.FontSize) * 0.5}, ch.Label, tc, style.Font, style.FontSize)
			}
		}
	}

	if show_readout {
		txt := fmt.tprintf("X: %.2f   Y: %.2f", read_val.x, read_val.y)
		cv.DrawReadout({rect.x + 8, rect.y + 8 + legend_h}, txt, {
			Background = legend_bg,
			Border     = style.Legend.BorderColor,
			TextColor  = style.ReadoutText,
			Font       = style.Font,
			FontSize   = style.FontSize,
		})
	}
	ui.PopClipRect()
}

@(private="file")
draw_curve_overlay :: proc(st: ^curve_state, Channels: []CurveChannel, Xf: cv.Transform, Config: CurveConfig, Style: ^CurveStyle) {
	c := Xf.Rect
	if .NoHandles not_in Config.Flags {
		for s in st.Selected {
			pt, ok := resolve_point(Channels, s, VisibleOnly = true)
			if !ok do continue
			center := to_px(Xf, pt.Time, pt.Value)
			col := channel_color(Channels, s.Channel, Style)
			for hd in point_handles(Channels, s, pt^) {
				if !hd.ok do continue
				hp := to_px(Xf, pt.Time + hd.vec.x, pt.Value + hd.vec.y)
				hot := (st.Drag == hd.kind && st.DragTarget == s) || (st.HoverKind == hd.kind && st.HoverRef == s)
				hr := Style.HandleRadius + (1.0 if hot else 0)
				ui.AddLine(center, hp, Style.HandleLine, 1.2 if hot else 1)
				ui.AddCircleFilled(hp, hr, Style.PointSelected if hot else Style.HandleKnob)
				ui.AddCircleStroke(hp, hr, col, 1.2)
			}
		}
	}

	if Config.Playhead != nil {
		t := Config.Playhead^
		if px := to_px(Xf, t, 0).x; px >= c.x - 1 && px <= c.x + c.w + 1 {
			for ch, ci in Channels {
				if ch.Hidden || ch.Points == nil || len(ch.Points^) == 0 do continue
				dot := to_px(Xf, t, EvaluateCurve(ch.Points^[:], t))
				ui.AddCircleFilled(dot, 4, channel_color(Channels, ci, Style))
				ui.AddCircleStroke(dot, 4, Style.Playhead, 1.5)
			}
		}
	}

	for ch, ci in Channels {
		if ch.Hidden || ch.Points == nil do continue
		col := channel_color(Channels, ci, Style)
		for pt, pi in ch.Points^ {
			center := to_px(Xf, pt.Time, pt.Value)
			if !ui.RectContains({c.x - 1, c.y - 1, c.w + 2, c.h + 2}, center) do continue
			ref := point_ref{ci, pi}
			sel, hot := is_selected(st, ref), st.HoverKind == .Points && st.HoverRef == ref
			r := Style.PointRadius + (1.2 if sel else (0.7 if hot else 0))
			if sel || hot do ui.AddCircleFilled(center, r + 2.5, {col.r, col.g, col.b, 70 if sel else 40})
			fill := Style.PointSelected if sel else Style.PointFill
			if pt.Mode == .Step || pt.Mode == .Linear {
				pts := [4]ui.Vec2{{center.x, center.y - r}, {center.x + r, center.y}, {center.x, center.y + r}, {center.x - r, center.y}}
				ui.AddPolygonFilled(pts[:], fill)
				ui.AddPolygonStroke(pts[:], col, 1.8)
			} else {
				ui.AddCircleFilled(center, r, fill)
				ui.AddCircleStroke(center, r, col, 1.8)
			}
		}
	}
}

@(private="file")
add_shaded_strip :: proc(A, B: ui.Vec2, BaseY: f32, Color: ui.Color) {
	da, db := A.y - BaseY, B.y - BaseY
	if da * db < 0 {
		mid := ui.Vec2{A.x + (B.x - A.x) * (-da / (db - da)), BaseY}
		ui.AddTriangleFilled(A, mid, {A.x, BaseY}, Color)
		ui.AddTriangleFilled(mid, B, {B.x, BaseY}, Color)
		return
	}
	quad := [4]ui.Vec2{A, B, {B.x, BaseY}, {A.x, BaseY}}
	ui.AddPolygonFilled(quad[:], Color)
}

@(private="file")
draw_curve_polyline :: proc(Points: []CurvePoint, Xf: cv.Transform, Color: ui.Color, Style: ^CurveStyle, Shaded: bool) {
	n := len(Points)
	if n == 0 do return

	base_y := clamp(to_px(Xf, 0, 0).y, Xf.Rect.y, Xf.Rect.y + Xf.Rect.h)
	fill_col := ui.Color{Color.r, Color.g, Color.b, Style.FillAlpha}
	ext_col := ui.Color{Color.r, Color.g, Color.b, 95}
	shade := Shaded && Style.FillAlpha > 0

	if first_px := to_px(Xf, Points[0].Time, Points[0].Value); first_px.x > Xf.Rect.x {
		ui.AddLine({Xf.Rect.x, first_px.y}, first_px, ext_col, Style.LineWidth * 0.8)
	}
	if last_px := to_px(Xf, Points[n - 1].Time, Points[n - 1].Value); last_px.x < Xf.Rect.x + Xf.Rect.w {
		ui.AddLine(last_px, {Xf.Rect.x + Xf.Rect.w, last_px.y}, ext_col, Style.LineWidth * 0.8)
	}
	if n == 1 do return

	SEGMENTS :: 28
	buf: [SEGMENTS + 1]ui.Vec2
	for i in 0 ..< n - 1 {
		a, b := Points[i], Points[i + 1]
		count := 0
		if a.Mode == .Step {
			buf[0], buf[1], buf[2] = to_px(Xf, a.Time, a.Value), to_px(Xf, b.Time, a.Value), to_px(Xf, b.Time, b.Value)
			count = 3
		} else if a.Mode == .Linear && b.Mode == .Linear {
			buf[0], buf[1] = to_px(Xf, a.Time, a.Value), to_px(Xf, b.Time, b.Value)
			count = 2
		} else {
			c0, c1, c2, c3 := segment_controls(a, b)
			for s in 0 ..= SEGMENTS {
				pt := cubic_bezier(c0, c1, c2, c3, f32(s) / SEGMENTS)
				buf[s] = to_px(Xf, pt.x, pt.y)
			}
			count = SEGMENTS + 1
		}
		if shade {
			ui.PushAntialias(false)
			shade_end := 1 if a.Mode == .Step else count - 1
			for s in 0 ..< shade_end do add_shaded_strip(buf[s], buf[s + 1], base_y, fill_col)
			ui.PopAntialias()
		}
		ui.AddPolygonStroke(buf[:count], Color, Style.LineWidth, Closed = false)
	}
}
