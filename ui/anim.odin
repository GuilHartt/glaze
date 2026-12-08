package ui

import "base:runtime"
import "core:math"

// Ease names the shaping curve a tween runs through from 0 to 1.
Ease :: enum u8 {
	OutCubic,
	InOutCubic,
	OutQuad,
	OutExpo,
	Linear,
	OutBack,
}

@(private="file")
reduce_motion: bool

// SetReduceMotion toggles global motion reduction, snapping animations directly to their targets.
SetReduceMotion :: proc(Enabled: bool) {
	reduce_motion = Enabled
}

// ReduceMotion reports whether global motion reduction is enabled.
ReduceMotion :: proc() -> bool {
	return reduce_motion
}

// Animating reports whether any animation was still moving this frame.
Animating :: proc() -> bool {
	return state.animating
}

// NodeTransform holds a paint-only visual transform for one node in the current frame. Stored in a
// sparse side array indexed O(1) by `Node.transform` (1-based; 0 means none).
@(private)
NodeTransform :: struct {
	offset:  Vec2,
	scale:   Vec2,
	origin:  Vec2,
	opacity: f32,
}

// SetTransform applies a paint-only offset, scale (around normalized `Origin`) and opacity to
// `Element` and its subtree, without affecting layout or hit testing.
SetTransform :: proc(
	Element: ElementId = 0,
	Offset:  Vec2 = {},
	Scale:   Vec2 = {1, 1},
	Origin:  Vec2 = {0.5, 0.5},
	Opacity: f32 = 1,
) {
	i := node_of(target_id(Element))
	if i == NO_NODE {
		report("ui: SetTransform without a matching element")
		return
	}

	opacity := clamp(Opacity, 0, 1)
	identity := Offset == {} && Scale == {1, 1} && opacity >= 0.9999
	n := &state.nodes[i]

	if n.transform != 0 {
		tr := &state.transforms[n.transform - 1]
		tr.offset = Offset
		tr.scale = Scale
		tr.origin = Origin
		tr.opacity = opacity
		return
	}

	if identity do return
	append(&state.transforms, NodeTransform{
		offset  = Offset,
		scale   = Scale,
		origin  = Origin,
		opacity = opacity,
	})
	n.transform = u32(len(state.transforms))
}

// transform_of returns the paint transform attached to node `n` in O(1), if any.
@(private)
transform_of :: #force_inline proc(n: ^Node) -> (NodeTransform, bool) #no_bounds_check {
	if n.transform == 0 do return {}, false
	return state.transforms[n.transform - 1], true
}

// EaseValue evaluates the curve `Kind` at normalized progress `T` in 0..1.
EaseValue :: proc(Kind: Ease, T: f32) -> f32 {
	if T <= 0 do return 0
	if T >= 1 do return 1

	switch Kind {
	case .OutCubic:
		u := 1 - T
		return 1 - u * u * u
	case .InOutCubic:
		if T < 0.5 do return 4 * T * T * T
		u := -2 * T + 2
		return 1 - u * u * u * 0.5
	case .OutQuad:
		u := 1 - T
		return 1 - u * u
	case .OutExpo:
		return 1 - math.pow(f32(2), -10 * T)
	case .Linear:
		return T
	case .OutBack:
		C1 :: f32(1.70158)
		C3 :: C1 + 1
		u := T - 1
		return 1 + C3 * u * u * u + C1 * u * u
	}
	return T
}

// Animate runs a timed tween toward `Target` over `Duration` seconds using `Ease`.
// Snaps on the first frame unless `From` is given; pass `Seed` for loops on one element.
Animate :: proc{
	animate_f32,
	animate_vec2,
	animate_color,
	animate_box,
}

// Smooth approaches `Target` with a frame-rate-independent exponential damp (`Speed`).
Smooth :: proc{
	smooth_f32,
	smooth_vec2,
	smooth_color,
}

// Spring drives a value toward `Target` with a damped harmonic spring (`Stiffness`, `Damping`).
Spring :: proc{
	spring_f32,
	spring_vec2,
}

@(private="file")
anim_key :: #force_inline proc(Element: ElementId, Seed: u32, loc: runtime.Source_Code_Location) -> ElementId {
	key := id_mix(target_id(Element), site_id(loc))
	if Seed != 0 do key = id_mix(key, Seed)
	return key
}

@(private="file")
TweenState :: struct($T: typeid) {
	Start:   T,
	Target:  T,
	Current: T,
	Elapsed: f32,
	Init:    bool,
}

@(private="file")
SmoothState :: struct($T: typeid) {
	Current: T,
	Init:    bool,
}

@(private="file")
SpringState :: struct($T: typeid) {
	Current:  T,
	Velocity: T,
	Init:     bool,
}

@(private="file")
animate_f32 :: proc(
	Target:   f32,
	Duration: f32 = 0.15,
	Ease:     Ease = .OutCubic,
	From:     Maybe(f32) = nil,
	Element:  ElementId = 0,
	Seed:     u32 = 0,
	loc := #caller_location,
) -> f32 {
	if reduce_motion || Duration <= 0 do return Target
	return tween_step(Target, Duration, Ease, From, Element, Seed, lerp_f32, loc)
}

@(private="file")
animate_vec2 :: proc(
	Target:   Vec2,
	Duration: f32 = 0.15,
	Ease:     Ease = .OutCubic,
	From:     Maybe(Vec2) = nil,
	Element:  ElementId = 0,
	Seed:     u32 = 0,
	loc := #caller_location,
) -> Vec2 {
	if reduce_motion || Duration <= 0 do return Target
	return tween_step(Target, Duration, Ease, From, Element, Seed, lerp_vec2, loc)
}

@(private="file")
animate_color :: proc(
	Target:   Color,
	Duration: f32 = 0.15,
	Ease:     Ease = .OutCubic,
	From:     Maybe(Color) = nil,
	Element:  ElementId = 0,
	Seed:     u32 = 0,
	loc := #caller_location,
) -> Color {
	if reduce_motion || Duration <= 0 do return Target
	return tween_step(Target, Duration, Ease, From, Element, Seed, lerp_color, loc)
}

@(private="file")
animate_box :: proc(
	Target:   BoxStyle,
	Duration: f32 = 0.15,
	Ease:     Ease = .OutCubic,
	From:     Maybe(BoxStyle) = nil,
	Element:  ElementId = 0,
	Seed:     u32 = 0,
	loc := #caller_location,
) -> BoxStyle {
	if reduce_motion || Duration <= 0 do return Target
	return tween_step(Target, Duration, Ease, From, Element, Seed, lerp_box, loc)
}

@(private="file")
tween_step :: proc(
	Target:   $T,
	Duration: f32,
	Ease:     Ease,
	From:     Maybe(T),
	Element:  ElementId,
	Seed:     u32,
	Lerp:     proc(A, B: T, U: f32) -> T,
	loc:      runtime.Source_Code_Location,
) -> T {
	s := Storage(anim_key(Element, Seed, loc), TweenState(T))
	if !s.Init {
		s.Init = true
		s.Target = Target
		if start, ok := From.?; ok && start != Target {
			s.Start = start
			s.Current = start
			s.Elapsed = 0
		} else {
			s.Start = Target
			s.Current = Target
			s.Elapsed = Duration
			return Target
		}
	} else if s.Target != Target {
		s.Start = s.Current
		s.Target = Target
		s.Elapsed = 0
	}

	if s.Elapsed < Duration {
		s.Elapsed = min(s.Elapsed + max(time.Delta, 0), Duration)
		if s.Elapsed + 1e-5 >= Duration {
			s.Elapsed = Duration
			s.Current = s.Target
		} else {
			u := EaseValue(Ease, s.Elapsed / Duration)
			s.Current = Lerp(s.Start, s.Target, u)
			state.animating = true
		}
	}
	return s.Current
}

@(private="file")
smooth_f32 :: proc(
	Target:  f32,
	Speed:   f32 = 14,
	From:    Maybe(f32) = nil,
	Element: ElementId = 0,
	Seed:    u32 = 0,
	loc := #caller_location,
) -> f32 {
	if reduce_motion || Speed <= 0 do return Target

	s := Storage(anim_key(Element, Seed, loc), SmoothState(f32))
	if !s.Init {
		s.Init = true
		s.Current = From.? or_else Target
	}

	diff := Target - s.Current
	if abs(diff) <= 1e-4 {
		s.Current = Target
		return Target
	}

	dt := max(time.Delta, 0)
	if dt > 0 {
		alpha := 1 - math.exp(-Speed * dt)
		s.Current += diff * alpha
		if abs(Target - s.Current) <= 1e-4 {
			s.Current = Target
			return Target
		}
	}

	state.animating = true
	return s.Current
}

@(private="file")
smooth_vec2 :: proc(
	Target:  Vec2,
	Speed:   f32 = 14,
	From:    Maybe(Vec2) = nil,
	Element: ElementId = 0,
	Seed:    u32 = 0,
	loc := #caller_location,
) -> Vec2 {
	if reduce_motion || Speed <= 0 do return Target

	s := Storage(anim_key(Element, Seed, loc), SmoothState(Vec2))
	if !s.Init {
		s.Init = true
		s.Current = From.? or_else Target
	}

	diff := Target - s.Current
	if abs(diff.x) <= 1e-4 && abs(diff.y) <= 1e-4 {
		s.Current = Target
		return Target
	}

	dt := max(time.Delta, 0)
	if dt > 0 {
		alpha := 1 - math.exp(-Speed * dt)
		s.Current += diff * alpha
		rem := Target - s.Current
		if abs(rem.x) <= 1e-4 && abs(rem.y) <= 1e-4 {
			s.Current = Target
			return Target
		}
	}

	state.animating = true
	return s.Current
}

@(private="file")
smooth_color :: proc(
	Target:  Color,
	Speed:   f32 = 14,
	From:    Maybe(Color) = nil,
	Element: ElementId = 0,
	Seed:    u32 = 0,
	loc := #caller_location,
) -> Color {
	if reduce_motion || Speed <= 0 do return Target

	s := Storage(anim_key(Element, Seed, loc), SmoothState([4]f32))
	target_f := color_to_f32(Target)
	if !s.Init {
		s.Init = true
		s.Current = color_to_f32(From.? or_else Target)
	}

	// Keep transparent endpoints from bleeding black RGB while fading in or out.
	if s.Current[3] <= 0.5 && target_f[3] > 0.5 {
		s.Current[0], s.Current[1], s.Current[2] = target_f[0], target_f[1], target_f[2]
	} else if target_f[3] <= 0.5 && s.Current[3] > 0.5 {
		target_f[0], target_f[1], target_f[2] = s.Current[0], s.Current[1], s.Current[2]
	}

	diff := target_f - s.Current
	if abs(diff[0]) <= 0.25 && abs(diff[1]) <= 0.25 && abs(diff[2]) <= 0.25 && abs(diff[3]) <= 0.25 {
		s.Current = color_to_f32(Target)
		return Target
	}

	dt := max(time.Delta, 0)
	if dt > 0 {
		alpha := 1 - math.exp(-Speed * dt)
		s.Current += diff * alpha
		rem := target_f - s.Current
		if abs(rem[0]) <= 0.25 && abs(rem[1]) <= 0.25 && abs(rem[2]) <= 0.25 && abs(rem[3]) <= 0.25 {
			s.Current = color_to_f32(Target)
			return Target
		}
	}

	state.animating = true
	return f32_to_color(s.Current)
}

@(private="file")
spring_f32 :: proc(
	Target:    f32,
	Stiffness: f32 = 300,
	Damping:   f32 = 26,
	From:      Maybe(f32) = nil,
	Element:   ElementId = 0,
	Seed:      u32 = 0,
	loc := #caller_location,
) -> f32 {
	if reduce_motion || Stiffness <= 0 do return Target

	s := Storage(anim_key(Element, Seed, loc), SpringState(f32))
	if !s.Init {
		s.Init = true
		s.Current = From.? or_else Target
		s.Velocity = 0
	}

	if abs(Target - s.Current) <= 1e-3 && abs(s.Velocity) <= 1e-3 {
		s.Current = Target
		s.Velocity = 0
		return Target
	}

	SUBSTEP :: f32(1.0 / 240.0)
	rem := min(max(time.Delta, 0), 0.1)
	damping := max(Damping, 0)
	for rem > 0 {
		step := min(rem, SUBSTEP)
		accel := Stiffness * (Target - s.Current) - damping * s.Velocity
		s.Velocity += accel * step
		s.Current += s.Velocity * step
		rem -= step
	}

	if abs(Target - s.Current) <= 1e-3 && abs(s.Velocity) <= 1e-3 {
		s.Current = Target
		s.Velocity = 0
		return Target
	}

	state.animating = true
	return s.Current
}

@(private="file")
spring_vec2 :: proc(
	Target:    Vec2,
	Stiffness: f32 = 300,
	Damping:   f32 = 26,
	From:      Maybe(Vec2) = nil,
	Element:   ElementId = 0,
	Seed:      u32 = 0,
	loc := #caller_location,
) -> Vec2 {
	if reduce_motion || Stiffness <= 0 do return Target

	s := Storage(anim_key(Element, Seed, loc), SpringState(Vec2))
	if !s.Init {
		s.Init = true
		s.Current = From.? or_else Target
		s.Velocity = {}
	}

	d := Target - s.Current
	if abs(d.x) <= 1e-3 && abs(d.y) <= 1e-3 && abs(s.Velocity.x) <= 1e-3 && abs(s.Velocity.y) <= 1e-3 {
		s.Current = Target
		s.Velocity = {}
		return Target
	}

	SUBSTEP :: f32(1.0 / 240.0)
	rem := min(max(time.Delta, 0), 0.1)
	damping := max(Damping, 0)
	for rem > 0 {
		step := min(rem, SUBSTEP)
		accel := (Target - s.Current) * Stiffness - s.Velocity * damping
		s.Velocity += accel * step
		s.Current += s.Velocity * step
		rem -= step
	}

	d = Target - s.Current
	if abs(d.x) <= 1e-3 && abs(d.y) <= 1e-3 && abs(s.Velocity.x) <= 1e-3 && abs(s.Velocity.y) <= 1e-3 {
		s.Current = Target
		s.Velocity = {}
		return Target
	}

	state.animating = true
	return s.Current
}

@(private="file")
lerp_f32 :: #force_inline proc(A, B: f32, T: f32) -> f32 {
	return A + (B - A) * T
}

@(private="file")
lerp_vec2 :: #force_inline proc(A, B: Vec2, T: f32) -> Vec2 {
	return A + (B - A) * T
}

// lerp_color interpolates two colors, inheriting the opaque RGB when fading to or from full
// transparency so alpha transitions do not flash through black.
@(private="file")
lerp_color :: #force_inline proc(A, B: Color, T: f32) -> Color {
	a, b := A, B
	if a.a == 0 && b.a > 0 {
		a.r, a.g, a.b = b.r, b.g, b.b
	} else if b.a == 0 && a.a > 0 {
		b.r, b.g, b.b = a.r, a.g, a.b
	}
	return {
		u8(clamp(f32(a.r) + (f32(b.r) - f32(a.r)) * T + 0.5, 0, 255)),
		u8(clamp(f32(a.g) + (f32(b.g) - f32(a.g)) * T + 0.5, 0, 255)),
		u8(clamp(f32(a.b) + (f32(b.b) - f32(a.b)) * T + 0.5, 0, 255)),
		u8(clamp(f32(a.a) + (f32(b.a) - f32(a.a)) * T + 0.5, 0, 255)),
	}
}

@(private="file")
lerp_background :: proc(A, B: Background, T: f32) -> Background {
	switch av in A {
	case Color:
		switch bv in B {
		case Color:
			return lerp_color(av, bv, T)
		case Gradient:
			return Gradient{
				lerp_color(av, bv[0], T),
				lerp_color(av, bv[1], T),
				lerp_color(av, bv[2], T),
				lerp_color(av, bv[3], T),
			}
		}
	case Gradient:
		switch bv in B {
		case Color:
			return Gradient{
				lerp_color(av[0], bv, T),
				lerp_color(av[1], bv, T),
				lerp_color(av[2], bv, T),
				lerp_color(av[3], bv, T),
			}
		case Gradient:
			return Gradient{
				lerp_color(av[0], bv[0], T),
				lerp_color(av[1], bv[1], T),
				lerp_color(av[2], bv[2], T),
				lerp_color(av[3], bv[3], T),
			}
		}
	}
	return B
}

@(private="file")
lerp_box :: proc(A, B: BoxStyle, T: f32) -> BoxStyle {
	return {
		Background = lerp_background(A.Background, B.Background, T),
		CornerRadius = {
			TopLeft     = max(lerp_f32(A.CornerRadius.TopLeft, B.CornerRadius.TopLeft, T), 0),
			TopRight    = max(lerp_f32(A.CornerRadius.TopRight, B.CornerRadius.TopRight, T), 0),
			BottomRight = max(lerp_f32(A.CornerRadius.BottomRight, B.CornerRadius.BottomRight, T), 0),
			BottomLeft  = max(lerp_f32(A.CornerRadius.BottomLeft, B.CornerRadius.BottomLeft, T), 0),
		},
		BorderColor = lerp_color(A.BorderColor, B.BorderColor, T),
		BorderWidth = {
			Left   = max(lerp_f32(A.BorderWidth.Left, B.BorderWidth.Left, T), 0),
			Right  = max(lerp_f32(A.BorderWidth.Right, B.BorderWidth.Right, T), 0),
			Top    = max(lerp_f32(A.BorderWidth.Top, B.BorderWidth.Top, T), 0),
			Bottom = max(lerp_f32(A.BorderWidth.Bottom, B.BorderWidth.Bottom, T), 0),
		},
		Shadow = {
			Offset = lerp_vec2(A.Shadow.Offset, B.Shadow.Offset, T),
			Blur   = max(lerp_f32(A.Shadow.Blur, B.Shadow.Blur, T), 0),
			Spread = lerp_f32(A.Shadow.Spread, B.Shadow.Spread, T),
			Color  = lerp_color(A.Shadow.Color, B.Shadow.Color, T),
		},
	}
}

@(private="file")
color_to_f32 :: #force_inline proc(C: Color) -> [4]f32 {
	return {f32(C.r), f32(C.g), f32(C.b), f32(C.a)}
}

@(private="file")
f32_to_color :: #force_inline proc(V: [4]f32) -> Color {
	return {
		u8(clamp(V[0] + 0.5, 0, 255)),
		u8(clamp(V[1] + 0.5, 0, 255)),
		u8(clamp(V[2] + 0.5, 0, 255)),
		u8(clamp(V[3] + 0.5, 0, 255)),
	}
}
