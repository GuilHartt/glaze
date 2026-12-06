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

		scale := ui.Spring(f32(1) if Selected^ == Value else f32(0), Stiffness = 460, Damping = 30, Element = element)
		dot := RadioDot{Color = ui.Animate(style.Check[state], ANIM_FAST, Element = element), Scale = scale}
		circle := ui.Animate(style.Box[state], ANIM_FAST, Element = element)
		circle.CornerRadius = ui.Corners(style.Metric / 2)
		ui.Custom(
			draw_radio,
			Config = {Width = ui.Fixed(style.Metric), Height = ui.Fixed(style.Metric), Hit = .Pass},
			Style  = circle,
			User   = dot,
		)
		ui.Label(Text, {Hit = .Ignore}, {Color = ui.Animate(style.Text[state], ANIM_FAST, Element = element), Size = style.FontSize, Font = style.Font})

		return changed
	}
	return false
}

// RadioDot is what the radio callback paints, resolved where the button was declared.
@(private="file")
RadioDot :: struct {
	Color: ui.Color,
	Scale: f32,
}

// draw_radio paints the dot inside the circle the node already filled and outlined.
@(private="file")
draw_radio :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	dot := (^RadioDot)(User)
	scale := clamp(dot.Scale, 0, 1.25)
	if scale <= 0.01 do return

	color := dot.Color
	if scale < 0.3 {
		color.a = u8(f32(color.a) * (scale / 0.3) + 0.5)
	}
	center := ui.Vec2{Rect.x + Rect.w * 0.5, Rect.y + Rect.h * 0.5}
	ui.AddCircleFilled(center, Rect.w * 0.28 * scale, color)
}
