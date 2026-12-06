package widgets

import ui "../ui"

// ButtonStyle is the button's visual: the shared text style, the box each state paints, and the gap
// between the icon and the label. One type serves the plain button, the icon button and the button
// that shows both.
ButtonStyle :: struct {
	using common: WidgetStyle,
	Box:          [WidgetState]ui.BoxStyle,
	Gap:          f32,
}

// Button declares a centered label in a styled box and returns whether it was activated this
// frame. `Icon` puts a glyph before the label, and `Unknown` leaves it out. A nil Style uses the
// theme's button style.
Button :: proc(
	Text:   string,
	Config: WidgetConfig = {},
	Style:  ^ButtonStyle = nil,
	Icon:   ui.Icon = .Unknown,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Button
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}
	focusable := Config.Focusable.? or_else true

	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.Gap, Justify = .Center, Align = .Center}, Config.Disabled, Focusable = focusable, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		ui.SetStyle(element, ui.Animate(style.Box[state], ANIM_FAST, Element = element))
		scale := ui.Spring(f32(0.96) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = element)
		ui.SetTransform(element, Scale = {scale, scale})
		widget_cursor(element, Config.Disabled)

		tint := ui.Animate(style.Text[state], ANIM_FAST, Element = element)
		if Icon != .Unknown do ui.Glyph(Icon, {Hit = .Ignore}, {Color = tint, Size = style.FontSize})
		ui.Label(Text, {Hit = .Ignore}, {Color = tint, Size = style.FontSize, Font = style.Font})

		return !Config.Disabled && ui.Activated(element)
	}
	return false
}

// ButtonIcon draws an icon in a styled box and returns whether it was activated this frame. It is the
// button of the icon set, the counterpart of `Button`: the default box is square, sized by the icon, so a
// glyph needs no row around it to be centered. It takes the same `ButtonStyle` a plain button takes.
ButtonIcon :: proc(
	Value:  ui.Icon,
	Config: WidgetConfig = {},
	Style:  ^ButtonStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.ButtonIcon
	width := Config.Width.? or_else ui.Fixed(style.FontSize + style.Pad.Left + style.Pad.Right)
	height := Config.Height.? or_else ui.Fixed(style.FontSize + style.Pad.Top + style.Pad.Bottom)
	focusable := Config.Focusable.? or_else true

	if widget_box({Width = width, Height = height, Pad = style.Pad, Justify = .Center, Align = .Center}, Config.Disabled, Focusable = focusable, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		ui.SetStyle(element, ui.Animate(style.Box[state], ANIM_FAST, Element = element))
		scale := ui.Spring(f32(0.92) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = element)
		ui.SetTransform(element, Scale = {scale, scale})
		widget_cursor(element, Config.Disabled)

		ui.Glyph(Value, {Hit = .Ignore}, {
			Color         = ui.Animate(style.Text[state], ANIM_FAST, Element = element),
			Size          = style.FontSize,
			TextAlign     = .Center,
			VerticalAlign = .Center,
		})

		return !Config.Disabled && ui.Activated(element)
	}
	return false
}
