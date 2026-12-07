package extensions

import "core:math"
import ui "../ui"

// TangentMode controls how the Bézier handles around a keyframe behave.
TangentMode :: enum u8 {
	Auto,    // Smooth auto-clamped handles derived from neighboring points.
	Aligned, // Manual handles kept collinear (opposite handle mirrors angle).
	Free,    // Independent broken handles for sharp corners and bounces.
	Linear,  // Straight segment to/from this point.
	Step,    // Constant hold until the next keyframe.
}

// CurvePoint is one keyframe along a curve, with relative cubic Bézier handles.
CurvePoint :: struct {
	Time:      f32,
	Value:     f32,
	InHandle:  ui.Vec2, // Relative offset from {Time, Value} (x <= 0).
	OutHandle: ui.Vec2, // Relative offset from {Time, Value} (x >= 0).
	Mode:      TangentMode,
}

// CurveChannel binds a named, colored curve point list for multi-channel editing (e.g. X/Y/Z).
CurveChannel :: struct {
	Label:  string,
	Points: ^[dynamic]CurvePoint,
	Color:  Maybe(ui.Color),
	Hidden: bool,
}

// CurvePreset names built-in easing and envelope shapes for `ApplyCurvePreset`.
CurvePreset :: enum u8 {
	Linear,
	EaseIn,
	EaseOut,
	EaseInOut,
	SmoothStep,
	Bell,
	Bounce,
}

// ApplyCurvePreset replaces `Points` with a standard [0..1] curve preset.
ApplyCurvePreset :: proc(Points: ^[dynamic]CurvePoint, Preset: CurvePreset) {
	clear(Points)
	switch Preset {
	case .Linear:
		append(Points,
			CurvePoint{Time = 0, Value = 0, Mode = .Linear},
			CurvePoint{Time = 1, Value = 1, Mode = .Linear},
		)
	case .EaseIn:
		append(Points,
			CurvePoint{Time = 0, Value = 0, OutHandle = {0.42, 0}, Mode = .Aligned},
			CurvePoint{Time = 1, Value = 1, InHandle = {0, 0}, Mode = .Aligned},
		)
	case .EaseOut:
		append(Points,
			CurvePoint{Time = 0, Value = 0, OutHandle = {0, 0}, Mode = .Aligned},
			CurvePoint{Time = 1, Value = 1, InHandle = {-0.42, 0}, Mode = .Aligned},
		)
	case .EaseInOut:
		append(Points,
			CurvePoint{Time = 0, Value = 0, OutHandle = {0.42, 0}, Mode = .Aligned},
			CurvePoint{Time = 1, Value = 1, InHandle = {-0.42, 0}, Mode = .Aligned},
		)
	case .SmoothStep:
		append(Points,
			CurvePoint{Time = 0, Value = 0, OutHandle = {0.33, 0}, Mode = .Aligned},
			CurvePoint{Time = 0.5, Value = 0.5, Mode = .Auto},
			CurvePoint{Time = 1, Value = 1, InHandle = {-0.33, 0}, Mode = .Aligned},
		)
	case .Bell:
		append(Points,
			CurvePoint{Time = 0, Value = 0, OutHandle = {0.18, 0}, Mode = .Aligned},
			CurvePoint{Time = 0.5, Value = 1, InHandle = {-0.22, 0}, OutHandle = {0.22, 0}, Mode = .Aligned},
			CurvePoint{Time = 1, Value = 0, InHandle = {-0.18, 0}, Mode = .Aligned},
		)
	case .Bounce:
		append(Points,
			CurvePoint{Time = 0.00, Value = 0.0, OutHandle = {0.18, 0.0}, Mode = .Free},
			CurvePoint{Time = 0.45, Value = 1.0, InHandle = {-0.12, 0.0}, OutHandle = {0.10, 0.0}, Mode = .Free},
			CurvePoint{Time = 0.72, Value = 0.72, InHandle = {-0.08, 0.0}, OutHandle = {0.08, 0.0}, Mode = .Free},
			CurvePoint{Time = 0.88, Value = 1.0, InHandle = {-0.05, 0.0}, OutHandle = {0.04, 0.0}, Mode = .Free},
			CurvePoint{Time = 1.00, Value = 1.0, InHandle = {-0.04, 0.0}, Mode = .Free},
		)
	}
	AutoTangents(Points^[:])
}

// SortCurve keeps `Points` ordered by ascending `Time` using insertion sort (nearly O(N) on
// interactive drags) and returns the updated index of `Tracked` (or -1 if `Tracked < 0`).
SortCurve :: proc(Points: []CurvePoint, Tracked := -1) -> int {
	tracked := Tracked
	for i := 1; i < len(Points); i += 1 {
		key := Points[i]
		j := i - 1
		is_tracked := tracked == i
		for j >= 0 && Points[j].Time > key.Time {
			Points[j + 1] = Points[j]
			if tracked == j do tracked = j + 1
			j -= 1
		}
		Points[j + 1] = key
		if is_tracked do tracked = j + 1
	}
	return tracked
}

// AutoTangents computes smooth, overshoot-clamped cubic Bézier handles for every `.Auto` point
// in `Points` (and resets `.Linear`/`.Step` handles to clean defaults).
AutoTangents :: proc(Points: []CurvePoint) {
	n := len(Points)
	if n < 2 do return

	for i in 0 ..< n {
		p := &Points[i]
		if p.Mode != .Auto do continue

		if i == 0 {
			dx := max(Points[1].Time - p.Time, 0)
			dy := Points[1].Value - p.Value
			p.InHandle = {}
			p.OutHandle = {dx / 3, dy / 3}
		} else if i == n - 1 {
			dx := max(p.Time - Points[n - 2].Time, 0)
			dy := p.Value - Points[n - 2].Value
			p.InHandle = {-dx / 3, -dy / 3}
			p.OutHandle = {}
		} else {
			prev, next := Points[i - 1], Points[i + 1]
			dx_in := max(p.Time - prev.Time, 0)
			dx_out := max(next.Time - p.Time, 0)
			d0 := p.Value - prev.Value
			d1 := next.Value - p.Value

			// Flatten local extrema to prevent ringing/overshoot (monotonic Fritsch-Carlson style).
			slope: f32
			if d0 * d1 > 0 && dx_in + dx_out > 1e-6 {
				slope = (next.Value - prev.Value) / (next.Time - prev.Time)
				max_s := min(abs(d0 / max(dx_in, 1e-6)), abs(d1 / max(dx_out, 1e-6))) * 2.5
				slope = clamp(slope, -max_s, max_s)
			}
			p.InHandle = {-dx_in / 3, -slope * (dx_in / 3)}
			p.OutHandle = {dx_out / 3, slope * (dx_out / 3)}
		}
	}
}

// segment_controls returns the four Bézier control points (P0, P1, P2, P3) for segment `A -> B`,
// clamping handle X coordinates inside `[A.Time, B.Time]` so `X(u)` stays strictly monotonic.
@(private)
segment_controls :: proc "contextless" (A, B: CurvePoint) -> (p0, p1, p2, p3: ui.Vec2) {
	p0 = {A.Time, A.Value}
	p3 = {B.Time, B.Value}
	span := max(B.Time - A.Time, 0)

	if A.Mode == .Linear {
		p1 = {A.Time + span / 3, A.Value + (B.Value - A.Value) / 3}
	} else {
		ox := clamp(A.OutHandle.x, 0, span)
		oy := A.OutHandle.y
		if A.OutHandle.x > span && A.OutHandle.x > 1e-6 {
			oy *= span / A.OutHandle.x
		}
		p1 = {A.Time + ox, A.Value + oy}
	}

	if B.Mode == .Linear {
		p2 = {B.Time - span / 3, B.Value - (B.Value - A.Value) / 3}
	} else {
		ix := clamp(B.InHandle.x, -span, 0)
		iy := B.InHandle.y
		if B.InHandle.x < -span && B.InHandle.x < -1e-6 {
			iy *= -span / B.InHandle.x
		}
		p2 = {B.Time + ix, B.Value + iy}
	}
	return
}

// cubic_bezier evaluates a 2D cubic Bézier curve at parameter `U` in `[0, 1]`.
@(private)
cubic_bezier :: #force_inline proc "contextless" (P0, P1, P2, P3: ui.Vec2, U: f32) -> ui.Vec2 {
	inv := 1 - U
	inv2 := inv * inv
	u2 := U * U
	return P0 * (inv2 * inv) + P1 * (3 * inv2 * U) + P2 * (3 * inv * u2) + P3 * (u2 * U)
}

// eval_segment evaluates the curve value at `Time` inside segment `A -> B`.
@(private)
eval_segment :: proc "contextless" (A, B: CurvePoint, Time: f32) -> f32 {
	if A.Mode == .Step do return A.Value
	span := B.Time - A.Time
	if span <= 1e-6 do return A.Value
	if A.Mode == .Linear && B.Mode == .Linear {
		return A.Value + (B.Value - A.Value) * ((Time - A.Time) / span)
	}

	p0, p1, p2, p3 := segment_controls(A, B)

	// Solve X(u) == Time via Newton-Raphson with bracketed bisection fallback.
	lo, hi: f32 = 0, 1
	u := clamp((Time - A.Time) / span, 0, 1)
	for _ in 0 ..< 8 {
		inv := 1 - u
		x := inv*inv*inv*p0.x + 3*inv*inv*u*p1.x + 3*inv*u*u*p2.x + u*u*u*p3.x
		err := x - Time
		if abs(err) <= 1e-5 do break

		if err < 0 do lo = u
		else do hi = u

		dx := 3*inv*inv*(p1.x - p0.x) + 6*inv*u*(p2.x - p1.x) + 3*u*u*(p3.x - p2.x)
		if dx > 1e-5 {
			next := u - err / dx
			u = next if (next > lo && next < hi) else (lo + hi) * 0.5
		} else {
			u = (lo + hi) * 0.5
		}
	}

	inv := 1 - u
	return inv*inv*inv*p0.y + 3*inv*inv*u*p1.y + 3*inv*u*u*p2.y + u*u*u*p3.y
}

// EvaluateCurve samples `Points` (assumed sorted by `Time`) at `Time`, clamping outside the endpoints.
// Pure math procedure safe to call in game/simulation loops without an active UI frame.
EvaluateCurve :: proc "contextless" (Points: []CurvePoint, Time: f32) -> f32 {
	n := len(Points)
	if n == 0 do return 0
	if n == 1 || Time <= Points[0].Time do return Points[0].Value
	if Time >= Points[n - 1].Time do return Points[n - 1].Value

	// Binary search for segment [lo, lo + 1] containing Time.
	lo, hi := 0, n - 1
	for lo + 1 < hi {
		mid := (lo + hi) / 2
		if Points[mid].Time <= Time do lo = mid
		else do hi = mid
	}
	return eval_segment(Points[lo], Points[lo + 1], Time)
}

// sync_aligned_handle keeps the opposite handle collinear when editing an `.Aligned` handle,
// preserving the opposite handle's existing length.
@(private)
sync_aligned_handle :: proc(Moved: ui.Vec2, Opposite: ^ui.Vec2, IsOut: bool) {
	len_m := math.sqrt(Moved.x * Moved.x + Moved.y * Moved.y)
	if len_m <= 1e-5 do return
	len_o := math.sqrt(Opposite.x * Opposite.x + Opposite.y * Opposite.y)
	if len_o <= 1e-5 do len_o = len_m
	dir := -Moved / len_m
	// Guarantee opposite handle stays on its valid side of the keyframe.
	if IsOut && dir.x > 0 do dir.x = 0
	if !IsOut && dir.x < 0 do dir.x = 0
	Opposite^ = dir * len_o
}
