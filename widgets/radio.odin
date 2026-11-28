package widgets

import "base:intrinsics"
import ui "../ui"

// RadioStyle is the radio button's visual: the same fields a checkbox uses, since only the paint
// differs.
RadioStyle :: CheckboxStyle

// RadioButton draws `Value` as one choice of a group and stores it in `Selected` when activated.
// Every button of a group shares `Selected`, and it returns whether the choice changed.
RadioButton :: proc(
	Text:     string,
	Selected: ^$T,
	Value:    T,
	Config:   WidgetConfig = {},
	Style:    ^RadioStyle = nil,
	loc := #caller_location,
) -> bool where intrinsics.type_is_comparable(T) {
	style := Style if Style != nil else &theme.Radio
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}

	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.Gap, Justify = .Start, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		widget_cursor(element, Config.Disabled)

		changed := !Config.Disabled && ui.Activated(element)
		if changed do Selected^ = Value

		dot := RadioDot{Color = style.Check[state], Checked = Selected^ == Value}
		circle := widget_style(&style.common, state)
		circle.CornerRadius = ui.Corners(style.Box / 2)
		ui.Custom(
			draw_radio,
			Config = {Width = ui.Fixed(style.Box), Height = ui.Fixed(style.Box), Hit = .Pass},
			Style  = circle,
			User   = dot,
		)
		ui.Label(Text, {Hit = .Ignore}, {Color = style.Text[state], Size = style.FontSize, Font = style.Font})

		return changed
	}
	return false
}

// RadioDot is what the radio callback paints, resolved where the button was declared.
@(private="file")
RadioDot :: struct {
	Color:   ui.Color,
	Checked: bool,
}

// draw_radio paints the dot inside the circle the node already filled and outlined.
@(private="file")
draw_radio :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	dot := (^RadioDot)(User)
	if !dot.Checked do return

	center := ui.Vec2{Rect.x + Rect.w * 0.5, Rect.y + Rect.h * 0.5}
	ui.AddCircleFilled(center, Rect.w * 0.28, dot.Color)
}
