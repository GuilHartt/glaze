package widgets

import ui "../ui"

// ButtonStyle is the button's visual. It composes the common WidgetStyle, so a button can
// override any shared field and add its own when it needs one.
ButtonStyle :: struct {
	using common: WidgetStyle,
}

// Button declares a centered label in a styled box and returns whether it was activated this
// frame. A nil Style uses the theme's button style.
Button :: proc(
	Text:   string,
	Config: ButtonConfig = {},
	Style:  ^ButtonStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Button
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}

	if widget_box({Width = width, Height = height, Pad = style.Pad, Justify = .Center, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		ui.SetStyle(element, widget_style(&style.common, state, ui.Focused(element)))
		widget_cursor(element, Config.Disabled)

		ui.Label(Text, {Hit = .Ignore}, {Color = style.Text[state], Size = style.FontSize, Font = style.Font})

		return !Config.Disabled && ui.Activated(element)
	}
	return false
}
