package widgets

import "base:intrinsics"
import "base:runtime"
import ui "../ui"

// SelectableStyle paints a framed toggle or choice in both unselected and selected states.
SelectableStyle :: struct {
	using common: WidgetStyle,
	Box:          [WidgetState]ui.BoxStyle,
	BoxSelected:  [WidgetState]ui.BoxStyle,
	TextSelected: [WidgetState]ui.Color,
	Gap:          f32,
}

// Selectable draws a framed toggle (`^bool`) or choice (`^$T, Value`) with a label, an icon, or both,
// and reports whether it was activated this frame.
Selectable :: proc{
	selectable_bool,
	selectable_value,
	selectable_icon_bool,
	selectable_icon_value,
}

@(private="file")
selectable_bool :: proc(
	Text:     string,
	Selected: ^bool,
	Config:   WidgetConfig = {},
	Style:    ^SelectableStyle = nil,
	Icon:     ui.Icon = .Unknown,
	loc := #caller_location,
) -> bool {
	if selectable_draw(Text, Icon, Selected^, Config, Style, loc) {
		Selected^ = !Selected^
		return true
	}
	return false
}

@(private="file")
selectable_value :: proc(
	Text:     string,
	Selected: ^$T,
	Value:    T,
	Config:   WidgetConfig = {},
	Style:    ^SelectableStyle = nil,
	Icon:     ui.Icon = .Unknown,
	loc := #caller_location,
) -> bool where intrinsics.type_is_comparable(T) {
	if selectable_draw(Text, Icon, Selected^ == Value, Config, Style, loc) {
		Selected^ = Value
		return true
	}
	return false
}

@(private="file")
selectable_icon_bool :: proc(
	Icon:     ui.Icon,
	Selected: ^bool,
	Config:   WidgetConfig = {},
	Style:    ^SelectableStyle = nil,
	loc := #caller_location,
) -> bool {
	if selectable_draw("", Icon, Selected^, Config, Style, loc) {
		Selected^ = !Selected^
		return true
	}
	return false
}

@(private="file")
selectable_icon_value :: proc(
	Icon:     ui.Icon,
	Selected: ^$T,
	Value:    T,
	Config:   WidgetConfig = {},
	Style:    ^SelectableStyle = nil,
	loc := #caller_location,
) -> bool where intrinsics.type_is_comparable(T) {
	if selectable_draw("", Icon, Selected^ == Value, Config, Style, loc) {
		Selected^ = Value
		return true
	}
	return false
}

@(private="file")
selectable_draw :: proc(
	Text:   string,
	Icon:   ui.Icon,
	Active: bool,
	Config: WidgetConfig,
	Style:  ^SelectableStyle,
	loc:    runtime.Source_Code_Location,
) -> bool {
	style := Style if Style != nil else &theme.Selectable
	icon_only := len(Text) == 0 && Icon != .Unknown
	pad := ui.Edge(style.Pad.Top) if icon_only else style.Pad

	width := Config.Width.? or_else (ui.Fixed(style.FontSize + pad.Left + pad.Right) if icon_only else ui.Sizing{})
	height := Config.Height.? or_else (ui.Fixed(style.FontSize + pad.Top + pad.Bottom) if icon_only else ui.Sizing{})
	focusable := Config.Focusable.? or_else true

	if widget_box({Width = width, Height = height, Pad = pad, Gap = style.Gap, Justify = .Center, Align = .Center}, Config.Disabled, Focusable = focusable, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		widget_cursor(element, Config.Disabled)

		box_target := style.BoxSelected[state] if Active else style.Box[state]
		ui.SetStyle(element, ui.Animate(box_target, ANIM_FAST, Element = element))

		scale := ui.Spring(f32(0.96) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = element)
		ui.SetTransform(element, Scale = {scale, scale})

		text_target := style.TextSelected[state] if Active else style.Text[state]
		tint := ui.Animate(text_target, ANIM_FAST, Element = element)

		if Icon != .Unknown {
			ui.Glyph(Icon, {Hit = .Ignore}, {Color = tint, Size = style.FontSize, TextAlign = .Center, VerticalAlign = .Center})
		}
		if len(Text) > 0 {
			ui.Label(Text, {Hit = .Ignore}, {Color = tint, Size = style.FontSize, Font = style.Font})
		}

		return !Config.Disabled && ui.Activated(element)
	}
	return false
}
