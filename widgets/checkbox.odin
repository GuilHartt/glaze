package widgets

import ui "../ui"

// CheckboxStyle is the checkbox's visual: the shared text style, the box each state paints, the
// check color, the size of the box it paints inside, and the gap between that box and the label.
CheckboxStyle :: struct {
	using common: WidgetStyle,
	Box:          [WidgetState]ui.BoxStyle,
	Check:        [WidgetState]ui.Color,
	Metric:       f32,
	Gap:          f32,
}

// Checkbox toggles the bool `Checked` points to and returns whether it changed this frame.
Checkbox :: proc(
	Text:    string,
	Checked: ^bool,
	Config:  WidgetConfig = {},
	Style:   ^CheckboxStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Checkbox
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}

	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.Gap, Justify = .Start, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		widget_cursor(element, Config.Disabled)

		changed := !Config.Disabled && ui.Activated(element)
		if changed do Checked^ = !Checked^

		box := CheckboxBox{Check = style.Check[state], Size = style.Metric, Checked = Checked^}
		ui.Custom(
			draw_checkbox,
			Config = {Width = ui.Fixed(style.Metric), Height = ui.Fixed(style.Metric), Hit = .Pass},
			Style  = style.Box[state],
			User   = box,
		)
		ui.Label(Text, {Hit = .Ignore}, {Color = style.Text[state], Size = style.FontSize, Font = style.Font})

		return changed
	}
	return false
}

// CheckboxBox is what the box callback paints, resolved where the checkbox was declared. It is
// copied because the caller's style may be a local gone by the time the callback runs.
@(private="file")
CheckboxBox :: struct {
	Check:   ui.Color,
	Size:    f32,
	Checked: bool,
}

// draw_checkbox paints the check inside a box the node already filled and outlined.
@(private="file")
draw_checkbox :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	box := (^CheckboxBox)(User)
	if !box.Checked do return

	points := [3]ui.Vec2{
		{Rect.x + Rect.w * 0.24, Rect.y + Rect.h * 0.52},
		{Rect.x + Rect.w * 0.43, Rect.y + Rect.h * 0.72},
		{Rect.x + Rect.w * 0.76, Rect.y + Rect.h * 0.30},
	}
	ui.AddPolygonStroke(points[:], box.Check, box.Size * 0.12, Closed = false)
}
