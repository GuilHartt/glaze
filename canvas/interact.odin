package canvas

import "core:math"
import ui "../ui"

// PanState tracks an in-progress 2D viewport pan gesture across frames.
PanState :: struct {
	Active:     bool,
	StartMouse: ui.Vec2,
	StartX:     Range,
	StartY:     Range,
}

// BeginPan starts a pan drag from `Mouse` with the current axis ranges `(X, Y)`.
BeginPan :: proc(P: ^PanState, Mouse: ui.Vec2, X, Y: Range) {
	P.Active = true
	P.StartMouse = Mouse
	P.StartX = X
	P.StartY = Y
}

// UpdatePan advances an active pan while `Held` is true, translating `X` and `Y` proportionally
// to screen movement. Returns whether the pan is still active.
UpdatePan :: proc(
	P:       ^PanState,
	T:       Transform,
	X, Y:    ^Range,
	Mouse:   ui.Vec2,
	Held:    bool,
	LockX    := false,
	LockY    := false,
) -> bool {
	if !P.Active do return false
	if !Held {
		P.Active = false
		return false
	}
	delta := Mouse - P.StartMouse
	dx := f64(delta.x) / f64(max(T.Rect.w, 1)) * Span(P.StartX)
	dy := f64(delta.y) / f64(max(T.Rect.h, 1)) * Span(P.StartY)
	if T.XInvert do dx = -dx
	if T.YInvert do dy = -dy
	if !LockX do X^ = {P.StartX.Min - dx, P.StartX.Max - dx}
	if !LockY do Y^ = {P.StartY.Min + dy, P.StartY.Max + dy}
	return true
}

// BoxSelectState tracks an in-progress marquee / box-select drag across frames.
BoxSelectState :: struct {
	Active: bool,
	Start:  ui.Vec2,
	End:    ui.Vec2,
}

// BeginBoxSelect starts a marquee rectangle from `Start`.
BeginBoxSelect :: proc(B: ^BoxSelectState, Start: ui.Vec2) {
	B.Active = true
	B.Start = Start
	B.End = Start
}

// UpdateBoxSelect updates `B` while `Held` is true; on release it clears `B.Active` and returns
// the normalized rectangle and `Committed = true` when either dimension exceeds `MinSize`.
UpdateBoxSelect :: proc(
	B:         ^BoxSelectState,
	Mouse:     ui.Vec2,
	Held:      bool,
	ClampRect: Maybe(ui.Rect) = nil,
	MinSize:   f32 = 4,
	BothAxes   := false,
) -> (Rect: ui.Rect, Committed: bool) {
	if !B.Active do return {}, false
	end := Mouse
	if cr, ok := ClampRect.?; ok {
		end = {clamp(end.x, cr.x, cr.x + cr.w), clamp(end.y, cr.y, cr.y + cr.h)}
	}
	B.End = end
	if Held do return RectFromPoints(B.Start, B.End), false

	B.Active = false
	Rect = RectFromPoints(B.Start, B.End)
	Committed = (Rect.w > MinSize && Rect.h > MinSize) if BothAxes else (Rect.w > MinSize || Rect.h > MinSize)
	return
}

// GridStyle configures `DrawGrid` for Cartesian plots, curve editors, and timelines.
GridStyle :: struct {
	GridColor:     ui.Color,
	ZeroColor:     Maybe(ui.Color), // Highlights the 0 axis line when set.
	TextColor:     ui.Color,
	Font:          ui.Font,
	FontSize:      f32,
	ShowGridX:     bool,
	ShowGridY:     bool,
	ShowTicksX:    bool,
	ShowTicksY:    bool,
	TickSpacingX:  f32, // Target pixels between X ticks (defaults to 84).
	TickSpacingY:  f32, // Target pixels between Y ticks (defaults to 52).
	TickOffsetX:   f32, // Vertical gap below canvas for X tick labels (defaults to 5).
	TickOffsetY:   f32, // Horizontal gap left of canvas for Y tick labels (defaults to 8).
	ClampTickY:    bool, // Clamps Y tick labels vertically inside T.Rect.
}

// DrawGrid renders vertical/horizontal grid lines and formatted axis tick labels for `T`.
DrawGrid :: proc(T: Transform, Style: GridStyle) {
	area := T.Rect
	if area.w <= 1 || area.h <= 1 do return

	sx_px := Style.TickSpacingX if Style.TickSpacingX > 0 else f32(84)
	sy_px := Style.TickSpacingY if Style.TickSpacingY > 0 else f32(52)
	off_x := Style.TickOffsetX if Style.TickOffsetX > 0 else f32(5)
	off_y := Style.TickOffsetY if Style.TickOffsetY > 0 else f32(8)
	buf: [64]u8

	if Style.ShowGridX || Style.ShowTicksX {
		step := NiceStep(Span(T.X), max(int(area.w / sx_px), 2))
		v := FirstTick(T.X.Min, step)
		for iter := 0; v <= T.X.Max + step * 1e-6 && iter < 64; iter += 1 {
			px := ToPixels(T, v, T.Y.Min).x
			if px >= area.x - 0.5 && px <= area.x + area.w + 0.5 {
				if Style.ShowGridX && px > area.x + 1 && px < area.x + area.w - 1 {
					col := Style.GridColor
					if zc, ok := Style.ZeroColor.?; ok && abs(v) < step * 1e-4 do col = zc
					lx := math.floor(px) + 0.5
					ui.AddLine({lx, area.y}, {lx, area.y + area.h}, col, 1)
				}
				if Style.ShowTicksX {
					txt := FormatTick(buf[:], v, step)
					sz := ui.MeasureText(txt, Style.Font, Style.FontSize)
					tx := clamp(px - sz.x * 0.5, area.x, area.x + area.w - sz.x)
					ui.AddText({tx, area.y + area.h + off_x}, txt, Style.TextColor, Style.Font, Style.FontSize)
				}
			}
			v += step
		}
	}

	if Style.ShowGridY || Style.ShowTicksY {
		step := NiceStep(Span(T.Y), max(int(area.h / sy_px), 2))
		v := FirstTick(T.Y.Min, step)
		for iter := 0; v <= T.Y.Max + step * 1e-6 && iter < 64; iter += 1 {
			py := ToPixels(T, T.X.Min, v).y
			if py >= area.y - 0.5 && py <= area.y + area.h + 0.5 {
				if Style.ShowGridY && py > area.y + 1 && py < area.y + area.h - 1 {
					col := Style.GridColor
					if zc, ok := Style.ZeroColor.?; ok && abs(v) < step * 1e-4 do col = zc
					ly := math.floor(py) + 0.5
					ui.AddLine({area.x, ly}, {area.x + area.w, ly}, col, 1)
				}
				if Style.ShowTicksY {
					txt := FormatTick(buf[:], v, step)
					sz := ui.MeasureText(txt, Style.Font, Style.FontSize)
					ty := py - sz.y * 0.5
					if Style.ClampTickY do ty = clamp(ty, area.y, area.y + area.h - sz.y)
					ui.AddText({area.x - sz.x - off_y, ty}, txt, Style.TextColor, Style.Font, Style.FontSize)
				}
			}
			v += step
		}
	}
}

// DrawBoxSelect paints an active marquee selection rectangle when larger than `MinSize`.
DrawBoxSelect :: proc(B: BoxSelectState, Fill, Edge: ui.Color, MinSize: f32 = 2) {
	if !B.Active do return
	if r := RectFromPoints(B.Start, B.End); r.w > MinSize || r.h > MinSize {
		ui.AddRectFilled(r, Fill)
		ui.AddRectStroke(r, Edge, 1)
	}
}

// DrawCrosshair paints crisp pixel-snapped horizontal and vertical hairlines inside `Rect`.
DrawCrosshair :: proc(Rect: ui.Rect, Pos: ui.Vec2, Color: ui.Color) {
	cx, cy := math.floor(Pos.x) + 0.5, math.floor(Pos.y) + 0.5
	ui.AddLine({cx, Rect.y}, {cx, Rect.y + Rect.h}, Color, 1)
	ui.AddLine({Rect.x, cy}, {Rect.x + Rect.w, cy}, Color, 1)
}

// ReadoutStyle configures the floating status pill drawn by `DrawReadout`.
ReadoutStyle :: struct {
	Background: ui.Color,
	Border:     ui.Color,
	TextColor:  ui.Color,
	Font:       ui.Font,
	FontSize:   f32,
	Pad:        ui.Vec2, // Defaults to {10, 5} when zero.
	Radius:     f32,     // Defaults to 5 when <= 0.
}

// DrawReadout paints a rounded coordinate/status pill anchored at `Pos`.
DrawReadout :: proc(Pos: ui.Vec2, Text: string, Style: ReadoutStyle) {
	ts := ui.MeasureText(Text, Style.Font, Style.FontSize)
	pad := Style.Pad if (Style.Pad.x > 0 || Style.Pad.y > 0) else ui.Vec2{10, 5}
	radius := Style.Radius if Style.Radius > 0 else f32(5)
	pill := ui.Rect{Pos.x, Pos.y, ts.x + pad.x * 2, ts.y + pad.y * 2}
	ui.AddRectFilled(pill, Style.Background, ui.Corners(radius))
	ui.AddRectStroke(pill, Style.Border, 1, ui.Corners(radius))
	ui.AddText({pill.x + pad.x, pill.y + pad.y}, Text, Style.TextColor, Style.Font, Style.FontSize)
}

// DrawBoundsMask subtly dims regions outside `[BoundsX, BoundsY]` inside `T.Rect`.
DrawBoundsMask :: proc(T: Transform, BoundsX, BoundsY: Range, DimColor: ui.Color) {
	r := T.Rect
	tl := ToPixels(T, BoundsX.Min, BoundsY.Max)
	br := ToPixels(T, BoundsX.Max, BoundsY.Min)
	ui.PushClipRect(r)
	ui.PushAntialias(false)
	if tl.x > r.x do ui.AddRectFilled({r.x, r.y, tl.x - r.x, r.h}, DimColor)
	if br.x < r.x + r.w do ui.AddRectFilled({br.x, r.y, r.x + r.w - br.x, r.h}, DimColor)
	if x0, x1 := max(tl.x, r.x), min(br.x, r.x + r.w); x1 > x0 {
		if tl.y > r.y do ui.AddRectFilled({x0, r.y, x1 - x0, tl.y - r.y}, DimColor)
		if br.y < r.y + r.h do ui.AddRectFilled({x0, br.y, x1 - x0, r.y + r.h - br.y}, DimColor)
	}
	ui.PopAntialias()
	ui.PopClipRect()
}

// HitPlayhead reports whether `Pos` hits the top scrubber cap or the vertical line of a playhead at `Time`.
HitPlayhead :: proc(T: Transform, Time: f64, Pos: ui.Vec2) -> (OnCap, OnLine: bool) {
	if !ui.RectContains(T.Rect, Pos) do return false, false
	px := ToPixels(T, Time, 0).x
	OnCap = abs(Pos.x - px) <= 9 && Pos.y <= T.Rect.y + 20
	OnLine = abs(Pos.x - px) <= 5
	return
}

// DrawPlayhead paints a vertical time scrubber line and top triangle cap at `Time` inside `T.Rect`.
DrawPlayhead :: proc(T: Transform, Time: f64, Color: ui.Color) {
	r := T.Rect
	px := math.floor(ToPixels(T, Time, 0).x) + 0.5
	if px < r.x || px > r.x + r.w do return
	ui.AddLine({px, r.y}, {px, r.y + r.h}, {Color.r, Color.g, Color.b, 190}, 1.5)
	ui.AddTriangleFilled({px - 5, r.y}, {px + 5, r.y}, {px, r.y + 7}, Color)
}
