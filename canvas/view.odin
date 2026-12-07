package canvas

import "core:fmt"
import "core:math"
import ui "../ui"

// Range is a visible [Min, Max] interval along one axis in world/data coordinates.
Range :: struct {
	Min, Max: f64,
}

// Transform maps between world/data coordinates (x, y) and layout pixels inside `Rect`.
Transform :: struct {
	Rect:    ui.Rect,
	X, Y:    Range,
	XInvert: bool,
	YInvert: bool,
}

// Span returns the positive width of `R`, clamped away from zero so divisions never blow up.
Span :: #force_inline proc "contextless" (R: Range) -> f64 {
	s := R.Max - R.Min
	return s if s > 1e-12 else 1e-12
}

// ToPixels projects a world/data coordinate `(X, Y)` into layout-unit screen coordinates inside `T.Rect`.
// Screen Y grows downward while world Y grows upward unless `T.YInvert` is set.
ToPixels :: #force_inline proc "contextless" (T: Transform, X, Y: f64) -> ui.Vec2 {
	tx := (X - T.X.Min) / Span(T.X)
	ty := (Y - T.Y.Min) / Span(T.Y)
	if T.XInvert do tx = 1 - tx
	if !T.YInvert do ty = 1 - ty
	return {
		T.Rect.x + f32(tx) * T.Rect.w,
		T.Rect.y + f32(ty) * T.Rect.h,
	}
}

// ToWorld maps a screen position `Pos` back to world/data coordinates `(x, y)`.
ToWorld :: #force_inline proc "contextless" (T: Transform, Pos: ui.Vec2) -> [2]f64 {
	tx := f64(Pos.x - T.Rect.x) / f64(max(T.Rect.w, 1))
	ty := f64(Pos.y - T.Rect.y) / f64(max(T.Rect.h, 1))
	if T.XInvert do tx = 1 - tx
	if !T.YInvert do ty = 1 - ty
	return {
		T.X.Min + tx * Span(T.X),
		T.Y.Min + ty * Span(T.Y),
	}
}

// RectFromPoints returns the normalized rectangle spanning two arbitrary corner points.
RectFromPoints :: #force_inline proc "contextless" (A, B: ui.Vec2) -> ui.Rect {
	x0, x1 := min(A.x, B.x), max(A.x, B.x)
	y0, y1 := min(A.y, B.y), max(A.y, B.y)
	return {x0, y0, x1 - x0, y1 - y0}
}

// FitRange expands `[Min, Max]` by `Pad` on each side and turns degenerate flat spans into a readable interval.
FitRange :: proc "contextless" (Min, Max: f64, Pad: f64 = 0.05) -> Range {
	if Min > Max do return {0, 1}
	span := Max - Min
	if span <= 1e-12 {
		half := max(abs(Min) * 0.1, 1.0)
		return {Min - half, Max + half}
	}
	margin := span * Pad
	return {Min - margin, Max + margin}
}

// ZoomRange scales `R` by `Factor` anchored at `Pivot`, respecting optional axis locks and span limits.
ZoomRange :: proc(
	R:        ^Range,
	Pivot:    f64,
	Factor:   f64,
	LockMin   := false,
	LockMax   := false,
	MinSpan:  f64 = 1e-9,
	MaxSpan:  f64 = 1e12,
) {
	if LockMin && LockMax do return
	lo := R.Min if LockMin else Pivot + (R.Min - Pivot) * Factor
	hi := R.Max if LockMax else Pivot + (R.Max - Pivot) * Factor
	if hi - lo < MinSpan || hi - lo > MaxSpan do return
	R^ = {lo, hi}
}

// NiceStep picks a readable tick spacing (1, 2, or 5 times a power of 10) for roughly `TargetTicks` divisions.
NiceStep :: proc(SpanVal: f64, TargetTicks: int) -> f64 {
	if SpanVal <= 0 || math.is_nan(SpanVal) || math.is_inf(SpanVal, 0) do return 1
	raw := SpanVal / f64(max(TargetTicks, 1))
	mag := math.pow10(math.floor(math.log10(raw)))
	norm := raw / mag
	factor: f64 = 10
	switch {
	case norm <= 1.5: factor = 1
	case norm <= 3.0: factor = 2
	case norm <= 7.0: factor = 5
	}
	return max(factor * mag, 1e-12)
}

// FirstTick returns the first multiple of `Step` at or above `Min`.
FirstTick :: proc(Min, Step: f64) -> f64 {
	if Step <= 0 do return Min
	return math.ceil(Min / Step - 1e-9) * Step
}

// FormatTick formats `Value` into `Buf` with precision matching `Step`, snapping values near zero to "0".
FormatTick :: proc(Buf: []u8, Value, Step: f64) -> string {
	v := Value
	if abs(v) < Step * 1e-6 do v = 0

	abs_v := abs(v)
	if abs_v != 0 && (abs_v >= 1e6 || abs_v < 1e-4) {
		return fmt.bprintf(Buf, "%.2e", v)
	}

	decimals := 0
	if Step < 1 {
		decimals = clamp(int(math.ceil(-math.log10(Step) - 1e-9)), 0, 6)
	}
	return fmt.bprintf(Buf, "%.*[1][0]f", v, decimals)
}
