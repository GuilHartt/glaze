package widgets

import ui "../ui"

// CheckboxStyle is the checkbox's visual: the shared text style, the box each state paints, the
// check color, the size of the box it paints inside, and the gap between that box and the label.
CheckboxStyle :: struct {
	using common: WidgetStyle,
	Box:          [WidgetState]ui.BoxStyle,
	BoxChecked:   [WidgetState]ui.BoxStyle,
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

		t := ui.Animate(f32(1) if Checked^ else f32(0), ANIM_BASE, .OutCubic, Element = element)
		box := CheckboxBox{
			Check = ui.Animate(style.Check[state], ANIM_FAST, Element = element),
			Size  = style.Metric,
			T     = t,
		}
		target_box := style.Box[state]
		if Checked^ && style.BoxChecked[state] != {} {
			target_box = style.BoxChecked[state]
		}
		ui.Custom(
			draw_checkbox,
			Config = {Width = ui.Fixed(style.Metric), Height = ui.Fixed(style.Metric), Hit = .Pass},
			Style  = ui.Animate(target_box, ANIM_FAST, Element = element),
			User   = box,
		)
		if len(Text) > 0 {
			ui.Label(Text, {Hit = .Ignore}, {Color = ui.Animate(style.Text[state], ANIM_FAST, Element = element), Size = style.FontSize, Font = style.Font})
		}

		return changed
	}
	return false
}

// CheckboxBox is what the box callback paints, resolved where the checkbox was declared. It is
// copied because the caller's style may be a local gone by the time the callback runs.
@(private="file")
CheckboxBox :: struct {
	Check: ui.Color,
	Size:  f32,
	T:     f32,
}

// draw_checkbox paints the check progressively inside a box the node already filled and outlined.
@(private="file")
draw_checkbox :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	box := (^CheckboxBox)(User)
	t := clamp(box.T, 0, 1)
	if t <= 0.01 do return

	color := box.Check
	if t < 0.25 {
		color.a = u8(f32(color.a) * (t / 0.25) + 0.5)
	}

	p0 := ui.Vec2{Rect.x + Rect.w * 0.24, Rect.y + Rect.h * 0.52}
	p1 := ui.Vec2{Rect.x + Rect.w * 0.43, Rect.y + Rect.h * 0.72}
	p2 := ui.Vec2{Rect.x + Rect.w * 0.76, Rect.y + Rect.h * 0.30}
	thick := box.Size * 0.12

	ELBOW :: f32(0.34)
	if t >= 0.999 {
		points := [3]ui.Vec2{p0, p1, p2}
		ui.AddPolygonStroke(points[:], color, thick, Closed = false)
	} else if t < ELBOW {
		u := t / ELBOW
		points := [2]ui.Vec2{p0, p0 + (p1 - p0) * u}
		ui.AddPolygonStroke(points[:], color, thick, Closed = false)
	} else {
		u := (t - ELBOW) / (1 - ELBOW)
		points := [3]ui.Vec2{p0, p1, p1 + (p2 - p1) * u}
		ui.AddPolygonStroke(points[:], color, thick, Closed = false)
	}
}
