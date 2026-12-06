package widgets

import "base:intrinsics"
import "base:runtime"
import ui "../ui"

// SliderStyle is the slider's visual. It paints a line and a knob, not a box or a label, so it declares
// its own colors and metrics instead of composing `WidgetStyle`: `Inset` keeps the line and the knob off
// the ends of the box, `Height` is how thick the box is on the axis the slider does not run on,
// `TrackHeight` is the thickness of the track, and `KnobRadius` the radius of the knob.
SliderStyle :: struct {
	Track:       [WidgetState]ui.Color,
	Fill:        [WidgetState]ui.Color,
	Knob:        [WidgetState]ui.Color,
	Height:      f32,
	TrackHeight: f32,
	KnobRadius:  f32,
	Inset:       f32,
}

// HSlider edits the numeric `Value` inside `Min`..`Max` and reports a change; an integer snaps
// and steps by one. The slider fills its width and is as thick as the style says, unless `Config`
// overrides either. `Step` sizes the keys, zero meaning a hundredth of the range, and Shift times ten.
HSlider :: proc(
	Value:    ^$T,
	Min, Max: T,
	Config:   SliderConfig = {},
	Style:    ^SliderStyle = nil,
	loc := #caller_location,
) -> bool where intrinsics.type_is_ordered_numeric(T) {
	style := Style if Style != nil else &theme.Slider
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(style.Height)
	return slider(Value, Min, Max, Config.Step, width, height, .Horizontal, style, Config.Disabled, loc)
}

// VSlider is HSlider on the vertical axis: `Min` sits at the bottom and `Max` at the top. It fills
// its height and is as wide as a horizontal slider is tall.
VSlider :: proc(
	Value:    ^$T,
	Min, Max: T,
	Config:   SliderConfig = {},
	Style:    ^SliderStyle = nil,
	loc := #caller_location,
) -> bool where intrinsics.type_is_ordered_numeric(T) {
	style := Style if Style != nil else &theme.Slider
	width := Config.Width.? or_else ui.Fixed(style.Height)
	height := Config.Height.? or_else ui.Fill()
	return slider(Value, Min, Max, Config.Step, width, height, .Vertical, style, Config.Disabled, loc)
}

@(private="file")
SliderAxis :: enum u8 {
	Horizontal,
	Vertical,
}

// slider declares the box, turns the interaction into a value and paints it. The arithmetic runs
// in f64, so one core serves every numeric type.
@(private="file")
slider :: proc(
	Value:         ^$T,
	Min, Max:      T,
	Step:          f64,
	Width, Height: ui.Sizing,
	Axis:          SliderAxis,
	Style:         ^SliderStyle,
	Disabled:      bool,
	loc:           runtime.Source_Code_Location,
) -> bool where intrinsics.type_is_ordered_numeric(T) {
	low, high := f64(Min), f64(Max)
	value := f64(Value^)

	if widget_box({Width = Width, Height = Height}, Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Disabled)
		widget_cursor(element, Disabled, .ResizeEW if Axis == .Horizontal else .ResizeNS)

		if rect := ui.ElementRect(element); !Disabled && rect.w > 0 && rect.h > 0 {
			if ui.Pressed(element) {
				inset := Style.Inset
				span := rect.w - inset * 2
				offset := ui.MousePos().x - rect.x - inset
				if Axis == .Vertical {
					span = rect.h - inset * 2
					offset = rect.y + rect.h - ui.MousePos().y - inset
				}
				value = low + (high - low) * f64(clamp(offset / max(span, 1), 0, 1))
			} else if ui.Focused(element) && high > low {
				step := Step if Step > 0 else (high - low) / 100
				when intrinsics.type_is_integer(T) {
					step = max(f64(i64(step)), 1)
				}
				if ui.ModifierDown(.Shift) do step *= 10

				up, down := ui.Key.Right, ui.Key.Left
				if Axis == .Vertical do up, down = .Up, .Down

				switch {
				case ui.KeyPressed(up, true):
					value = min(value + step, high)
				case ui.KeyPressed(down, true):
					value = max(value - step, low)
				case ui.KeyPressed(.PageUp, true):
					value = min(value + step * 10, high)
				case ui.KeyPressed(.PageDown, true):
					value = max(value - step * 10, low)
				case ui.KeyPressed(.Home):
					value = low
				case ui.KeyPressed(.End):
					value = high
				}
			}
		}

		when intrinsics.type_is_integer(T) {
			value = f64(i64(value + (0.5 if value >= 0 else -0.5)))
		}
		value = clamp(value, low, high)

		changed := value != f64(Value^)
		if changed do Value^ = T(value)

		target_t := f32(clamp((value - low) / (high - low), 0, 1)) if high > low else 0
		anim_t := ui.Smooth(target_t, Speed = 32, Element = element)

		knob_target: f32 = 1.0
		halo_target: f32 = 0.0
		track_scale_target: f32 = 1.0
		if state == .Pressed {
			knob_target = 1.26
			halo_target = 1.0
			track_scale_target = 1.25
		} else if state == .Hovered {
			knob_target = 1.16
			halo_target = 0.5
			track_scale_target = 1.15
		}
		knob_scale := ui.Spring(knob_target, Stiffness = 440, Damping = 26, Element = element)
		halo := ui.Animate(halo_target, ANIM_BASE, .OutCubic, Element = element)
		track_scale := ui.Animate(track_scale_target, ANIM_FAST, .OutCubic, Element = element)

		visual := SliderVisual{
			Track       = ui.Animate(Style.Track[state], ANIM_FAST, Element = element),
			Fill        = ui.Animate(Style.Fill[state], ANIM_FAST, Element = element),
			Knob        = ui.Animate(Style.Knob[state], ANIM_FAST, Element = element),
			Inset       = Style.Inset,
			TrackHeight = Style.TrackHeight * track_scale,
			KnobRadius  = Style.KnobRadius * clamp(knob_scale, 0.5, 1.4),
			HaloRadius  = Style.KnobRadius * (1.2 + 0.55 * clamp(halo, 0, 1)),
			HaloAlpha   = clamp(halo, 0, 1),
			T           = clamp(anim_t, 0, 1),
			Axis        = Axis,
		}

		ui.Custom(draw_slider, {Width = ui.Fill(1), Height = ui.Fill(1), Hit = .Ignore}, {}, visual)
		return changed
	}
	return false
}

// SliderVisual is what the paint callback receives: the colors resolved for this frame, how far
// the knob sits, and the axis. It is copied into the frame, so it may be a local.
@(private="file")
SliderVisual :: struct {
	Track, Fill, Knob:              ui.Color,
	Inset, TrackHeight, KnobRadius: f32,
	HaloRadius, HaloAlpha:          f32,
	T:                              f32,
	Axis:                           SliderAxis,
}

// draw_slider paints the track, the filled part, the hover/press halo and the knob along the axis.
@(private="file")
draw_slider :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	visual := (^SliderVisual)(User)
	inset := visual.Inset

	if visual.Axis == .Horizontal {
		thickness := min(visual.TrackHeight, Rect.h)
		middle := Rect.y + Rect.h / 2
		track := ui.Rect{Rect.x + inset, middle - thickness / 2, max(Rect.w - inset * 2, 0), thickness}
		knob_pos := ui.Vec2{track.x + track.w * visual.T, middle}

		ui.AddRectFilled(track, visual.Track, ui.Corners(thickness / 2))
		if visual.T > 0 {
			ui.AddRectFilled({track.x, track.y, track.w * visual.T, track.h}, visual.Fill, ui.Corners(thickness / 2))
		}
		if visual.HaloAlpha > 0.01 {
			halo := visual.Fill
			halo.a = u8(clamp(visual.HaloAlpha * 64 + 0.5, 0, 255))
			ui.AddCircleFilled(knob_pos, min(visual.HaloRadius, Rect.h * 0.5), halo)
		}
		ui.AddCircleFilled(knob_pos, visual.KnobRadius, visual.Knob)
	} else {
		thickness := min(visual.TrackHeight, Rect.w)
		middle := Rect.x + Rect.w / 2
		track := ui.Rect{middle - thickness / 2, Rect.y + inset, thickness, max(Rect.h - inset * 2, 0)}
		knob := track.y + track.h * (1 - visual.T)
		knob_pos := ui.Vec2{middle, knob}

		ui.AddRectFilled(track, visual.Track, ui.Corners(thickness / 2))
		if visual.T > 0 {
			ui.AddRectFilled({track.x, knob, track.w, track.h * visual.T}, visual.Fill, ui.Corners(thickness / 2))
		}
		if visual.HaloAlpha > 0.01 {
			halo := visual.Fill
			halo.a = u8(clamp(visual.HaloAlpha * 64 + 0.5, 0, 255))
			ui.AddCircleFilled(knob_pos, min(visual.HaloRadius, Rect.w * 0.5), halo)
		}
		ui.AddCircleFilled(knob_pos, visual.KnobRadius, visual.Knob)
	}
}
