package extensions

import ui "../ui"

// GradientBlend controls how colors transition between adjacent stops.
GradientBlend :: enum u8 {
	Linear,   // Smooth linear RGBA interpolation between stops.
	Constant, // Solid flat bands holding each stop's color until the next stop.
}

// GradientStop is one color keyframe along a normalized [0..1] gradient ramp.
GradientStop :: struct {
	Pos:   f32,
	Color: ui.Color,
}

// GradientPreset names built-in color ramps for `ApplyGradientPreset`.
GradientPreset :: enum u8 {
	Grayscale,
	Heat,
	Sunset,
	Ocean,
	Viridis,
	Rainbow,
	AlphaFade,
}

// ApplyGradientPreset replaces `Stops` with a built-in color ramp.
ApplyGradientPreset :: proc(Stops: ^[dynamic]GradientStop, Preset: GradientPreset) {
	clear(Stops)
	switch Preset {
	case .Grayscale:
		append(Stops,
			GradientStop{0.0, ui.Hex(0x111111)},
			GradientStop{1.0, ui.Hex(0xF5F5F5)},
		)
	case .Heat:
		append(Stops,
			GradientStop{0.00, ui.Hex(0x0D080A)},
			GradientStop{0.32, ui.Hex(0xB91C1C)},
			GradientStop{0.66, ui.Hex(0xF97316)},
			GradientStop{0.90, ui.Hex(0xFDE047)},
			GradientStop{1.00, ui.Hex(0xFFFBEB)},
		)
	case .Sunset:
		append(Stops,
			GradientStop{0.00, ui.Hex(0x1E1B4B)},
			GradientStop{0.38, ui.Hex(0xA21CAF)},
			GradientStop{0.72, ui.Hex(0xF97316)},
			GradientStop{1.00, ui.Hex(0xFDE68A)},
		)
	case .Ocean:
		append(Stops,
			GradientStop{0.00, ui.Hex(0x0B132B)},
			GradientStop{0.40, ui.Hex(0x1D4ED8)},
			GradientStop{0.75, ui.Hex(0x06B6D4)},
			GradientStop{1.00, ui.Hex(0xA7F3D0)},
		)
	case .Viridis:
		append(Stops,
			GradientStop{0.00, ui.Hex(0x440154)},
			GradientStop{0.25, ui.Hex(0x3B528B)},
			GradientStop{0.50, ui.Hex(0x21918C)},
			GradientStop{0.75, ui.Hex(0x5EC962)},
			GradientStop{1.00, ui.Hex(0xFDE725)},
		)
	case .Rainbow:
		append(Stops,
			GradientStop{0.00, ui.Hex(0xEF4444)},
			GradientStop{0.20, ui.Hex(0xF59E0B)},
			GradientStop{0.40, ui.Hex(0x22C55E)},
			GradientStop{0.60, ui.Hex(0x06B6D4)},
			GradientStop{0.80, ui.Hex(0x6366F1)},
			GradientStop{1.00, ui.Hex(0xEC4899)},
		)
	case .AlphaFade:
		append(Stops,
			GradientStop{0.00, ui.Hex(0x5B8CFF, 255)},
			GradientStop{0.60, ui.Hex(0x5B8CFF, 180)},
			GradientStop{1.00, ui.Hex(0x5B8CFF, 0)},
		)
	}
}

// SortGradient keeps `Stops` ordered by ascending `Pos` using insertion sort and returns the
// updated index of `Tracked` (or -1 if `Tracked < 0`).
SortGradient :: proc(Stops: []GradientStop, Tracked := -1) -> int {
	tracked := Tracked
	for i := 1; i < len(Stops); i += 1 {
		key := Stops[i]
		j := i - 1
		is_tracked := tracked == i
		for j >= 0 && Stops[j].Pos > key.Pos {
			Stops[j + 1] = Stops[j]
			if tracked == j do tracked = j + 1
			j -= 1
		}
		Stops[j + 1] = key
		if is_tracked do tracked = j + 1
	}
	return tracked
}

// EvaluateGradient samples `Stops` (assumed sorted by `Pos`) at `T` in `[0..1]`, clamping outside
// the endpoints. Pure math procedure safe to call in game/simulation loops without an active UI frame.
EvaluateGradient :: proc "contextless" (
	Stops: []GradientStop,
	T:     f32,
	Blend: GradientBlend = .Linear,
) -> ui.Color {
	n := len(Stops)
	if n == 0 do return {}
	if n == 1 || T <= Stops[0].Pos do return Stops[0].Color
	if T >= Stops[n - 1].Pos do return Stops[n - 1].Color

	lo, hi := 0, n - 1
	for lo + 1 < hi {
		mid := (lo + hi) / 2
		if Stops[mid].Pos <= T do lo = mid
		else do hi = mid
	}

	a, b := Stops[lo], Stops[lo + 1]
	if Blend == .Constant do return a.Color
	span := b.Pos - a.Pos
	if span <= 1e-6 do return a.Color

	u := clamp((T - a.Pos) / span, 0, 1)
	return {
		u8(f32(a.Color.r) + (f32(b.Color.r) - f32(a.Color.r)) * u + 0.5),
		u8(f32(a.Color.g) + (f32(b.Color.g) - f32(a.Color.g)) * u + 0.5),
		u8(f32(a.Color.b) + (f32(b.Color.b) - f32(a.Color.b)) * u + 0.5),
		u8(f32(a.Color.a) + (f32(b.Color.a) - f32(a.Color.a)) * u + 0.5),
	}
}

// SampleGradient fills `Out` with evenly spaced samples across `[0..1]`, useful for uploading 1D
// color lookup textures (LUTs) for shaders and particle systems.
SampleGradient :: proc "contextless" (
	Stops: []GradientStop,
	Out:   []ui.Color,
	Blend: GradientBlend = .Linear,
) {
	n := len(Out)
	if n == 0 do return
	if n == 1 {
		Out[0] = EvaluateGradient(Stops, 0.5, Blend)
		return
	}
	inv := 1.0 / f32(n - 1)
	for i in 0 ..< n {
		Out[i] = EvaluateGradient(Stops, f32(i) * inv, Blend)
	}
}
