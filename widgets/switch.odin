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
		capsule := ui.BoxStyle{
			Background   = style.TrackOn[state] if On^ else style.Track[state],
			BorderColor  = style.BorderColor[state],
			BorderWidth  = style.BorderWidth,
			CornerRadius = ui.Corners(style.Metric / 2),
		}
		ui.Custom(
			draw_switch,
			Config = {Width = ui.Fixed(style.Metric * 2), Height = ui.Fixed(style.Metric), Hit = .Pass},
			Style  = capsule,
			User   = SwitchKnob{Color = style.Knob[state], On = On^},
		)
		ui.Label(Text, {Hit = .Ignore}, {Color = style.Text[state], Size = style.FontSize, Font = style.Font})

		return changed
	}
	return false
}

// SwitchKnob is what the switch callback paints, resolved where the widget was declared.
@(private="file")
SwitchKnob :: struct {
	Color: ui.Color,
	On:    bool,
}

// draw_switch paints the knob at the end the state picks, over the capsule the node filled.
@(private="file")
draw_switch :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	knob := (^SwitchKnob)(User)
	inset := Rect.h * 0.15
	size := Rect.h - inset * 2
	x := Rect.x + inset
	if knob.On do x = Rect.x + Rect.w - inset - size
	ui.AddRectFilled({x, Rect.y + inset, size, size}, knob.Color, ui.Corners(size * 0.5))
}
