package extensions

import "core:fmt"
import "core:math"
import ui "../ui"
import widgets "../widgets"

// GradientFlag toggles optional behaviors and visual elements of a gradient editor.
GradientFlag :: enum u8 {
	ColorPicker, // Opens a color picker popup when double-clicking a stop.
	NoAdd,       // Disables adding stops by clicking the track or double-clicking the bar.
	NoDelete,    // Disables removing stops via Delete/Backspace or vertical tear-off.
	NoTearOff,   // Disables dragging a stop away vertically to delete it.
	NoChecker,   // Hides the transparency checkerboard behind the gradient bar and swatches.
	NoReadout,   // Hides the live position pill shown while dragging a stop.
	SnapGrid,    // Snaps dragged stops to `SnapStep` (Shift toggles live).
}

// GradientFlags is the set of active options for a gradient editor.
GradientFlags :: bit_set[GradientFlag]

// GradientConfig configures a `GradientEditor`.
GradientConfig :: struct {
	Width, Height: Maybe(ui.Sizing),
	Blend:         GradientBlend,
	Flags:         GradientFlags,
	SnapStep:      f32, // Position snap increment when snapping (defaults to 0.05).
	Disabled:      bool,
}

// GradientResult reports per-frame changes, selection, and hover state from a gradient editor.
GradientResult :: struct {
	Changed:           bool,
	Selected:          int, // Index of the currently selected stop, or -1.
	DoubleClickedStop: int, // Index of a stop double-clicked this frame (e.g. to open a picker), or -1.
	Hovered:           bool,
	HoveredPos:        f32,
}

// GradientEditor renders an interactive color ramp bar with draggable stops and returns whether
// `Stops` was modified this frame.
GradientEditor :: proc(
	Stops:  ^[dynamic]GradientStop,
	Config: GradientConfig = {},
	Style:  ^GradientStyle = nil,
	Result: ^GradientResult = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &gradient_style
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(84)

	el := ui.OpenNode(
		{
			Width     = width,
			Height    = height,
			Pad       = style.Pad,
			Hit       = .Ignore if Config.Disabled else .Stop,
			Focusable = !Config.Disabled,
		},
		style.Box,
		.Column,
		loc,
	)

	st := ui.Storage(el, gradient_state, destroy_gradient_state)
	if !st.Init {
		st.Init = true
		st.Selected = 0 if (Stops != nil && len(Stops^) > 0) else -1
	}

	if Stops != nil && len(Stops^) > 0 {
		st.Selected = clamp(st.Selected, -1, len(Stops^) - 1)
	} else {
		st.Selected = -1
	}

	// Layout bar and stop-marker track with side inset so 0.0 and 1.0 stops sit cleanly inside the box.
	inner := ui.ContentRect(el)
	inset := style.MarkerSize * 0.5 + 2
	bar_w := max(inner.w - inset * 2, 1)
	bar_h := max(inner.h - style.TrackHeight, 12)
	bar := ui.Rect{inner.x + inset, inner.y, bar_w, bar_h}
	track := ui.Rect{bar.x, bar.y + bar.h, bar.w, max(inner.h - bar_h, 1)}

	changed := false
	hovered := false
	hover_pos: f32 = 0
	dbl_stop := -1

	if !Config.Disabled && Stops != nil && bar.w > 4 && bar.h > 4 {
		changed, hovered, hover_pos, dbl_stop = gradient_interact(el, st, Stops, bar, track, Config, style)
	}

	// Optional built-in color picker popup opened on double-clicking a stop.
	if Config.Disabled || .ColorPicker not_in Config.Flags || Stops == nil {
		if ui.IsPopupVisible(el) do ui.HidePopup(el)
	} else {
		POPUP_W :: f32(268)
		if dbl_stop >= 0 && dbl_stop < len(Stops^) {
			box := ui.ElementRect(el)
			stop_x := bar.x + clamp(Stops^[dbl_stop].Pos, 0, 1) * bar.w
			st.PopupStop = dbl_stop
			st.PopupOffset = {stop_x - box.x - POPUP_W * 0.5, box.h + 6}
			ui.ShowPopup(el)
		}
		if ui.IsPopupVisible(el) {
			if st.PopupStop < 0 || st.PopupStop >= len(Stops^) {
				ui.HidePopup(el)
			} else {
				popup_style := ui.BoxStyle{
					Background   = ui.Hex(0x1B1B1B),
					BorderColor  = ui.Hex(0x2F2F2F),
					BorderWidth  = ui.Edge(1),
					CornerRadius = ui.Corners(8),
					Shadow       = {Offset = {0, 10}, Blur = 24, Spread = -2, Color = ui.Hex(0x000000, 130)},
				}
				if ui.Popup(
					el,
					.Parent,
					st.PopupOffset,
					{},
					{Width = ui.Fixed(POPUP_W), Pad = ui.Edge(12), Hit = .Stop},
					popup_style,
				) {
					if widgets.ColorPicker(
						&Stops^[st.PopupStop].Color,
						{.Field, .Hue, .Alpha, .Hex, .Chip},
						{Width = ui.Fill()},
					) {
						changed = true
					}
				}
			}
		}
	}

	// Snapshot stops into persistent element state so draw_gradient_editor never reads transient memory.
	clear(&st.DrawStops)
	if Stops != nil {
		for s in Stops^ do append(&st.DrawStops, s)
	}

	ui.Custom(
		draw_gradient_editor,
		{Width = ui.Fill(), Height = ui.Fill(), Hit = .Ignore},
		User = gradient_draw_payload{
			State  = st,
			Config = Config,
			Style  = style^,
			Bar    = bar,
			Track  = track,
		},
	)
	ui.CloseNode()

	if Stops != nil && len(Stops^) > 0 {
		st.Selected = clamp(st.Selected, -1, len(Stops^) - 1)
	} else {
		st.Selected = -1
	}

	if Result != nil {
		Result^ = {
			Changed           = changed,
			Selected          = st.Selected,
			DoubleClickedStop = dbl_stop,
			Hovered           = hovered,
			HoveredPos        = hover_pos,
		}
	}
	return changed
}

@(private="file")
gradient_state :: struct {
	Init:        bool,
	Selected:    int,
	HoveredStop: int,
	Dragging:    bool,
	TearOff:     bool,
	DragOffsetX: f32,
	PopupStop:   int,
	PopupOffset: ui.Vec2,
	DrawStops:   [dynamic]GradientStop,
}

@(private="file")
destroy_gradient_state :: proc(Ptr: rawptr) {
	st := (^gradient_state)(Ptr)
	delete(st.DrawStops)
}

@(private="file")
gradient_draw_payload :: struct {
	State:  ^gradient_state,
	Config: GradientConfig,
	Style:  GradientStyle,
	Bar:    ui.Rect,
	Track:  ui.Rect,
}

@(private="file")
stop_marker_rect :: #force_inline proc(Bar: ui.Rect, Pos: f32, Style: ^GradientStyle) -> ui.Rect {
	cx := Bar.x + clamp(Pos, 0, 1) * Bar.w
	sz := Style.MarkerSize
	return {cx - sz * 0.5, Bar.y + Bar.h + 7, sz, sz}
}

@(private="file")
hit_test_stop :: proc(Stops: []GradientStop, Bar: ui.Rect, Mouse: ui.Vec2, Style: ^GradientStyle) -> int {
	// Test in reverse so later stops drawn on top win when overlapping, with generous hit margin.
	best := -1
	best_dist := f32(1e9)
	for i := len(Stops) - 1; i >= 0; i -= 1 {
		r := stop_marker_rect(Bar, Stops[i].Pos, Style)
		hit := ui.Rect{r.x - 4, Bar.y + Bar.h - 2, r.w + 8, r.h + 12}
		if ui.RectContains(hit, Mouse) {
			cx := r.x + r.w * 0.5
			if d := abs(Mouse.x - cx); d < best_dist {
				best_dist = d
				best = i
			}
		}
	}
	return best
}

@(private="file")
gradient_interact :: proc(
	El:     ui.ElementId,
	St:     ^gradient_state,
	Stops:  ^[dynamic]GradientStop,
	Bar:    ui.Rect,
	Track:  ui.Rect,
	Config: GradientConfig,
	Style:  ^GradientStyle,
) -> (changed: bool, hovered: bool, hover_pos: f32, dbl_stop: int) {
	dbl_stop = -1
	pos := ui.MousePos()
	hover_pos = clamp((pos.x - Bar.x) / max(Bar.w, 1), 0, 1)

	in_bar := ui.Hovered(El) && ui.RectContains(Bar, pos)
	track_hit := ui.Rect{Track.x - Style.MarkerSize, Track.y - 2, Track.w + Style.MarkerSize * 2, Track.h + 8}
	in_track := ui.Hovered(El) && ui.RectContains(track_hit, pos)
	hovered = in_bar || in_track

	St.HoveredStop = -1
	if hovered && !St.Dragging {
		St.HoveredStop = hit_test_stop(Stops^[:], Bar, pos, Style)
		if St.HoveredStop >= 0 do ui.SetCursor(.Hand)
	}

	// Dismiss any open color picker popup when clicking back onto the gradient editor itself
	// (ui.Popup's CloseOnOutside intentionally ignores presses on its own trigger element `El`).
	if ui.IsPopupVisible(El) && ui.Hovered(El) && (ui.MousePressed(.Left) || ui.MousePressed(.Right)) {
		ui.HidePopup(El)
	}

	// Left press on an existing stop selects it and starts dragging.
	if hovered && ui.MousePressed(.Left) {
		if hit := hit_test_stop(Stops^[:], Bar, pos, Style); hit >= 0 {
			St.Selected = hit
			St.Dragging = true
			St.TearOff = false
			stop_x := Bar.x + Stops^[hit].Pos * Bar.w
			St.DragOffsetX = pos.x - stop_x
		}
	}

	// Double-click on a stop notifies caller (or opens .ColorPicker); double-click on empty bar/track adds a stop.
	if hovered && ui.DoubleClicked(El) {
		hit := hit_test_stop(Stops^[:], Bar, pos, Style)
		if hit >= 0 {
			St.Selected = hit
			dbl_stop = hit
		} else if .NoAdd not_in Config.Flags {
			col := EvaluateGradient(Stops^[:], hover_pos, Config.Blend)
			append(Stops, GradientStop{Pos = hover_pos, Color = col})
			idx := SortGradient(Stops^[:], len(Stops^) - 1)
			St.Selected = idx
			changed = true
		}
	}

	// Active stop drag (horizontal move + vertical tear-off delete).
	if St.Dragging {
		ui.CaptureMouse()
		can_tear := .NoDelete not_in Config.Flags && .NoTearOff not_in Config.Flags && len(Stops^) > 1
		tear_y := Track.y + Track.h + 36
		St.TearOff = can_tear && pos.y > tear_y

		if ui.MouseDown(.Left) {
			ui.SetCursor(.NotAllowed if St.TearOff else .ResizeEW)
			if St.Selected >= 0 && St.Selected < len(Stops^) {
				raw := clamp((pos.x - St.DragOffsetX - Bar.x) / max(Bar.w, 1), 0, 1)
				snap := (.SnapGrid in Config.Flags) != ui.ModifierDown(.Shift)
				if snap {
					step := Config.SnapStep if Config.SnapStep > 0 else f32(0.05)
					raw = clamp(math.round(raw / step) * step, 0, 1)
				}
				if Stops^[St.Selected].Pos != raw {
					Stops^[St.Selected].Pos = raw
					St.Selected = SortGradient(Stops^[:], St.Selected)
					changed = true
				}
			}
		} else {
			if St.TearOff && St.Selected >= 0 && St.Selected < len(Stops^) && len(Stops^) > 1 {
				ordered_remove(Stops, St.Selected)
				St.Selected = clamp(St.Selected, 0, len(Stops^) - 1)
				changed = true
			}
			St.Dragging = false
			St.TearOff = false
		}
	}

	// Keyboard editing while focused or hovered with a selected stop: Left/Right nudge, Delete remove.
	if !ui.IsPopupVisible(El) && (ui.Focused(El) || hovered) && St.Selected >= 0 && St.Selected < len(Stops^) {
		ui.CaptureKeyboard()
		if .NoDelete not_in Config.Flags && len(Stops^) > 1 && (ui.KeyPressed(.Delete) || ui.KeyPressed(.Backspace)) {
			ordered_remove(Stops, St.Selected)
			St.Selected = clamp(St.Selected, 0, len(Stops^) - 1)
			changed = true
		} else {
			step := f32(0.05) if ui.ModifierDown(.Shift) else f32(0.01)
			delta: f32 = 0
			if ui.KeyPressed(.Left, Repeat = true) do delta = -step
			if ui.KeyPressed(.Right, Repeat = true) do delta = step
			if delta != 0 {
				np := clamp(Stops^[St.Selected].Pos + delta, 0, 1)
				if np != Stops^[St.Selected].Pos {
					Stops^[St.Selected].Pos = np
					St.Selected = SortGradient(Stops^[:], St.Selected)
					changed = true
				}
			}
		}
	}

	return
}

@(private="file")
draw_checkerboard :: proc(Rect: ui.Rect, Size: f32, Light, Dark: ui.Color) {
	if Rect.w <= 0 || Rect.h <= 0 || Size <= 0 do return
	ui.PushClipRect(Rect)
	ui.PushAntialias(false)
	ui.AddRectFilled(Rect, Dark)
	cols := min(int(math.ceil(Rect.w / Size)), 256)
	rows := min(int(math.ceil(Rect.h / Size)), 64)
	for r in 0 ..< rows {
		for c in 0 ..< cols {
			if (r + c) % 2 == 0 {
				ui.AddRectFilled({Rect.x + f32(c) * Size, Rect.y + f32(r) * Size, Size, Size}, Light)
			}
		}
	}
	ui.PopAntialias()
	ui.PopClipRect()
}

@(private="file")
draw_gradient_editor :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	p := (^gradient_draw_payload)(User)
	st := p.State
	style := &p.Style
	bar := p.Bar
	if bar.w <= 2 || bar.h <= 2 do return

	stops := st.DrawStops[:]

	// 1. Gradient bar: checkerboard + seamless segments + crisp border.
	if .NoChecker not_in p.Config.Flags {
		draw_checkerboard(bar, style.CheckerSize, style.CheckerLight, style.CheckerDark)
	} else {
		ui.AddRectFilled(bar, style.CheckerDark, ui.Corners(style.BarRadius))
	}

	ui.PushClipRect(bar)
	ui.PushAntialias(false)
	if len(stops) == 1 {
		ui.AddRectFilled(bar, stops[0].Color)
	} else if len(stops) > 1 {
		first_x := bar.x + clamp(stops[0].Pos, 0, 1) * bar.w
		if first_x > bar.x {
			ui.AddRectFilled({bar.x, bar.y, first_x - bar.x, bar.h}, stops[0].Color)
		}

		for i in 0 ..< len(stops) - 1 {
			a, b := stops[i], stops[i + 1]
			x0 := bar.x + clamp(a.Pos, 0, 1) * bar.w
			x1 := bar.x + clamp(b.Pos, 0, 1) * bar.w
			if x1 <= x0 do continue
			seg := ui.Rect{x0, bar.y, x1 - x0, bar.h}
			if p.Config.Blend == .Constant {
				ui.AddRectFilled(seg, a.Color)
			} else {
				ui.AddRectGradient(seg, {a.Color, b.Color, b.Color, a.Color})
			}
		}

		last := stops[len(stops) - 1]
		last_x := bar.x + clamp(last.Pos, 0, 1) * bar.w
		if last_x < bar.x + bar.w {
			ui.AddRectFilled({last_x, bar.y, bar.x + bar.w - last_x, bar.h}, last.Color)
		}
	}
	ui.PopAntialias()
	ui.PopClipRect()
	ui.AddRectStroke(bar, style.BarBorder, 1, ui.Corners(style.BarRadius))

	// 2. Stop markers below the bar (draw selected stop last so it always sits cleanly on top).
	draw_stop :: proc(Bar: ui.Rect, Stop: GradientStop, Selected, Hovered, TearOff: bool, NoChecker: bool, Style: ^GradientStyle) {
		r := stop_marker_rect(Bar, Stop.Pos, Style)
		cx := r.x + r.w * 0.5
		tip_y := Bar.y + Bar.h + 1
		base_y := r.y

		alpha_mul: f32 = 0.35 if TearOff else 1.0
		scale_a :: proc(C: ui.Color, Mul: f32) -> ui.Color {
			return {C.r, C.g, C.b, u8(f32(C.a) * Mul)}
		}

		border := Style.StopBorder
		if TearOff do border = Style.StopDelete
		else if Selected do border = Style.StopSelected
		else if Hovered do border = Style.StopHover

		// Upward pointer triangle touching the bottom edge of the gradient bar.
		tri_col := scale_a(border, alpha_mul)
		ui.AddTriangleFilled({cx, tip_y}, {cx - 5, base_y + 1}, {cx + 5, base_y + 1}, tri_col)

		// Subtle selection halo behind the swatch.
		if Selected && !TearOff {
			ui.AddRectFilled({r.x - 2, r.y - 2, r.w + 4, r.h + 4}, ui.Hex(0xFFFFFF, 40), ui.Corners(4))
		}

		// Checkerboard + color swatch + crisp border.
		if !NoChecker && Stop.Color.a < 255 {
			draw_checkerboard({r.x + 1, r.y + 1, r.w - 2, r.h - 2}, 4, Style.CheckerLight, Style.CheckerDark)
		}
		ui.AddRectFilled(r, scale_a(Stop.Color, alpha_mul), ui.Corners(3))
		ui.AddRectStroke(r, tri_col, 1.8 if Selected else 1.2, ui.Corners(3))
	}

	no_chk := .NoChecker in p.Config.Flags
	for s, i in stops {
		if i == st.Selected do continue
		draw_stop(bar, s, false, i == st.HoveredStop, false, no_chk, style)
	}
	if st.Selected >= 0 && st.Selected < len(stops) {
		draw_stop(bar, stops[st.Selected], true, st.Selected == st.HoveredStop, st.Dragging && st.TearOff, no_chk, style)
	}

	// 3. Clean floating position pill while actively dragging a stop.
	if st.Dragging && .NoReadout not_in p.Config.Flags && st.Selected >= 0 && st.Selected < len(stops) {
		s := stops[st.Selected]
		txt := "Release to remove" if st.TearOff else fmt.tprintf("Pos: %.0f%%", s.Pos * 100)
		ts := ui.MeasureText(txt, style.Font, style.FontSize)
		pad := ui.Vec2{9, 4}
		pw := ts.x + pad.x * 2
		ph := ts.y + pad.y * 2
		px := clamp(bar.x + s.Pos * bar.w - pw * 0.5, bar.x + 6, bar.x + bar.w - pw - 6)
		py := bar.y + (bar.h - ph) * 0.5
		pill := ui.Rect{px, py, pw, ph}
		ui.AddRectFilled(pill, style.ReadoutBg, ui.Corners(5))
		ui.AddRectStroke(pill, style.StopDelete if st.TearOff else style.ReadoutBorder, 1, ui.Corners(5))
		ui.AddText({pill.x + pad.x, pill.y + pad.y}, txt, style.StopDelete if st.TearOff else style.ReadoutText, style.Font, style.FontSize)
	}
}
