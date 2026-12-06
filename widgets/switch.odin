package widgets

import ui "../ui"

// SwitchStyle is the switch's visual: the shared text style, the track off and on, the knob, the gap
// to its label, and the height of the track, which is as wide as this makes it tall. The switch paints
// no box of its own: the capsule is the track, so it carries the border instead.
SwitchStyle :: struct {
	using common: WidgetStyle,
	Track:       [WidgetState]ui.Color,
	TrackOn:     [WidgetState]ui.Color,
	Knob:        [WidgetState]ui.Color,
	BorderColor: [WidgetState]ui.Color,
	BorderWidth: ui.Edges,
	Gap:         f32,
	Metric:      f32,
}

// Switch toggles `On` and returns whether it changed this frame.
Switch :: proc(
	Text:   string,
	On:     ^bool,
	Config: WidgetConfig = {},
	Style:  ^SwitchStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Switch
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}

	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.Gap, Justify = .Start, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		widget_cursor(element, Config.Disabled)

		changed := !Config.Disabled && ui.Activated(element)
		if changed do On^ = !On^

		// The capsule is the track itself, so it carries the track color the state picks and the border,
		// and the callback only paints the knob over it. The track is one metric tall, and wider than
		// it is tall.
		t := ui.Spring(f32(1) if On^ else f32(0), Stiffness = 440, Damping = 28, Element = element)
		knob_scale := ui.Spring(f32(1.08) if state == .Hovered || state == .Pressed else f32(1), Stiffness = 460, Damping = 30, Element = element)
		knob_press := ui.Spring(f32(1) if state == .Pressed else f32(0), Stiffness = 500, Damping = 30, Element = element)
		track_target := style.TrackOn[state] if On^ else style.Track[state]
		capsule := ui.BoxStyle{
			Background   = ui.Animate(track_target, ANIM_BASE, Element = element),
			BorderColor  = ui.Animate(style.BorderColor[state], ANIM_FAST, Element = element),
			BorderWidth  = style.BorderWidth,
			CornerRadius = ui.Corners(style.Metric / 2),
		}
		cap_id := ui.Custom(
			draw_switch,
			Config = {Width = ui.Fixed(style.Metric * 2), Height = ui.Fixed(style.Metric), Hit = .Pass},
			Style  = capsule,
			User   = SwitchKnob{
				Color = ui.Animate(style.Knob[state], ANIM_FAST, Element = element),
				T     = t,
				Scale = knob_scale,
				Press = knob_press,
			},
		)
		cap_scale := ui.Spring(f32(0.96) if state == .Pressed else f32(1), Stiffness = 500, Damping = 30, Element = element)
		ui.SetTransform(cap_id, Scale = {cap_scale, cap_scale})
		ui.Label(Text, {Hit = .Ignore}, {Color = ui.Animate(style.Text[state], ANIM_FAST, Element = element), Size = style.FontSize, Font = style.Font})

		return changed
	}
	return false
}

// SwitchKnob is what the switch callback paints, resolved where the widget was declared.
@(private="file")
SwitchKnob :: struct {
	Color: ui.Color,
	T:     f32,
	Scale: f32,
	Press: f32,
}

// draw_switch paints the knob with hover growth, press pill-stretch and mid-flight elongation.
@(private="file")
draw_switch :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	knob := (^SwitchKnob)(User)
	inset := Rect.h * 0.15
	base := Rect.h - inset * 2
	t := clamp(knob.T, 0, 1)
	transit := 4 * t * (1 - t)

	h := min(base * clamp(knob.Scale, 0.7, 1.16), Rect.h - 4)
	stretch := base * (0.30 * clamp(knob.Press, 0, 1) + 0.24 * transit)
	w := min(h + stretch, Rect.w - inset * 2)

	left := Rect.x + inset
	right := Rect.x + Rect.w - inset - w
	x := left + (right - left) * t
	y := Rect.y + (Rect.h - h) * 0.5
	ui.AddRectFilled({x, y, w, h}, knob.Color, ui.Corners(h * 0.5))
}
