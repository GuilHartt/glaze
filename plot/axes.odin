package plot

import "core:fmt"
import "core:math"
import ui "../ui"

// Range is the visible [Min, Max] interval along one axis in data coordinates.
@(private)
Range :: struct {
	Min, Max: f64,
}

// PlotTransform maps between data coordinates (x, y) and screen coordinates inside `Rect`.
@(private)
PlotTransform :: struct {
	Rect:    ui.Rect,
	X, Y:    Range,
	XInvert: bool,
	YInvert: bool,
}

// range_span returns the width of `R`, clamped to a small positive value so division never blows up.
@(private)
range_span :: #force_inline proc "contextless" (R: Range) -> f64 {
    span := R.Max - R.Min
    if span <= 1e-12 do return 1e-12
    return span
}

// to_pixels maps a data point `(X, Y)` to layout-unit coordinates inside `T.Rect`.
// Note that screen Y grows downward while Cartesian Y grows upward (unless `Y_Invert` is set).
@(private)
to_pixels :: proc "contextless" (T: PlotTransform, X, Y: f64) -> ui.Vec2 {
	tx := (X - T.X.Min) / range_span(T.X)
	ty := (Y - T.Y.Min) / range_span(T.Y)
	if T.XInvert do tx = 1 - tx
	if !T.YInvert do ty = 1 - ty
	return {
		T.Rect.x + f32(tx) * T.Rect.w,
		T.Rect.y + f32(ty) * T.Rect.h,
	}
}

// to_plot maps a screen position `Pos` back to data coordinates `(x, y)`.
@(private)
to_plot :: proc "contextless" (T: PlotTransform, Pos: ui.Vec2) -> [2]f64 {
	tx := f64(Pos.x - T.Rect.x) / f64(max(T.Rect.w, 1))
	ty := f64(Pos.y - T.Rect.y) / f64(max(T.Rect.h, 1))
	if T.XInvert do tx = 1 - tx
	if !T.YInvert do ty = 1 - ty
	return {
		T.X.Min + tx * range_span(T.X),
		T.Y.Min + ty * range_span(T.Y),
	}
}

// fit_range expands a raw [Min, Max] data extent by `Pad` on both sides, and turns a degenerate
// single-value range (e.g. a flat constant line) into a sensible visible span.
@(private)
fit_range :: proc "contextless" (Min, Max: f64, Pad: f64 = 0.05) -> Range {
	if Min > Max do return {0, 1}
	span := Max - Min
	if span <= 1e-12 {
		half := max(abs(Min) * 0.1, 1.0)
		return {Min - half, Max + half}
	}
	margin := span * Pad
	return {Min - margin, Max + margin}
}

// nice_step picks a readable tick spacing (1, 2, or 5 times a power of 10) that produces roughly
// `TargetTicks` divisions across `Span`.
@(private)
nice_step :: proc(Span: f64, TargetTicks: int) -> f64 {
	if Span <= 0 || math.is_nan(Span) || math.is_inf(Span, 0) do return 1
	raw := Span / f64(max(TargetTicks, 1))
	mag := math.pow10(math.floor(math.log10(raw)))
	norm := raw / mag

	factor: f64
	switch {
	case norm <= 1.5: factor = 1
	case norm <= 3.0: factor = 2
	case norm <= 7.0: factor = 5
	case:             factor = 10
	}
	return factor * mag
}

// first_tick returns the first multiple of `Step` that lies at or above `Min`.
@(private)
first_tick :: proc(Min, Step: f64) -> f64 {
	if Step <= 0 do return Min
	return math.ceil(Min / Step - 1e-9) * Step
}

// format_tick writes `Value` into `Buf` with just enough decimals for `Step`, snapping values
// near zero to "0" so floating-point rounding never prints "-0".
@(private)
format_tick :: proc(Buf: []u8, Value, Step: f64) -> string {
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