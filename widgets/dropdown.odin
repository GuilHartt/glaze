package widgets

import ui "../ui"

// DropDownStyle is the drop down's visual: the closed box, the row each item paints, the chevron,
// and the gap between the text and it.
DropDownStyle :: struct {
	using common: WidgetStyle,
	Item:        [WidgetState]ui.Color,
	Chevron:     ui.Color,
	Gap:         f32,
}

// DropDown shows the item `Selected` points at and opens the list under the box. It stores the
// chosen index in `Selected` and returns whether it changed. Up and Down walk the open list,
// Enter takes the marked item, and Escape or a click outside closes it.
DropDown :: proc(
	Selected: ^int,
	Items:    []string,
	Config:   WidgetConfig = {},
	Style:    ^DropDownStyle = nil,
	loc := #caller_location,
) -> bool {
	if len(Items) == 0 do return false

	style := Style if Style != nil else &theme.DropDown
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}
	Selected^ = clamp(Selected^, 0, len(Items) - 1)

	changed := false
	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.Gap, Justify = .SpaceBetween, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		ui.SetStyle(element, widget_style(&style.common, state))
		widget_cursor(element, Config.Disabled)

		// A click toggles the list, and a key opens the box that has the focus. Neither goes through
		// `Activated`: Enter on a focused box would close it in the same frame the list was about to
		// take the item.
		drop := ui.Storage(element, DropState)
		opened := false
		if !Config.Disabled {
			pressed := ui.KeyPressed(.Enter) || ui.KeyPressed(.Space) || ui.KeyPressed(.Down)
			if ui.Clicked(element) || (ui.Focused(element) && !drop.Open && pressed) {
				drop.Open = !drop.Open
				drop.Highlight = Selected^
				opened = drop.Open
			}
		}

		ui.Label(Items[Selected^], {Width = ui.Fill(), Hit = .Ignore}, {Color = style.Text[state], Size = style.FontSize, Font = style.Font})
		ui.Custom(draw_chevron, {Width = ui.Fixed(9), Height = ui.Fixed(9), Hit = .Pass}, {}, style.Chevron)

		if drop.Open && !Config.Disabled {
			changed = drop_list(element, drop, Selected, Items, style, !opened && ui.Focused(element))
		}
	}
	return changed
}

// drop_list runs the open list of the drop down and, when `Walk` is set, the keys that walk it.
@(private="file")
drop_list :: proc(Element: ui.ElementId, Drop: ^DropState, Selected: ^int, Items: []string, Style: ^DropDownStyle, Walk: bool) -> bool {
	if Walk {
		if ui.KeyPressed(.Down, Repeat = true) do Drop.Highlight = min(Drop.Highlight + 1, len(Items) - 1)
		if ui.KeyPressed(.Up, Repeat = true) do Drop.Highlight = max(Drop.Highlight - 1, 0)
		if ui.KeyPressed(.Escape) do Drop.Open = false
		if ui.KeyPressed(.Enter) {
			Selected^ = Drop.Highlight
			Drop.Open = false
			return true
		}
	}

	changed := false
	rect := ui.ElementRect(Element)
	panel := widget_style(&Style.common, .Default)
	if ui.Floating(Element, {0, rect.h + 2}, {}, {Width = ui.Fixed(rect.w), Pad = ui.Edge(4), Hit = .Pass}, panel) {
		for item, i in Items {
			ui.PushId(u32(i + 1))
			if ui.Row({Width = ui.Fill(), Pad = Style.Pad, Hit = .Stop}) {
				row := ui.LastId()
				state := widget_state(row, false)
				if ui.Hovered(row) do Drop.Highlight = i
				if Drop.Highlight == i && state == .Default do state = .Hovered
				ui.SetStyle(row, {Background = Style.Item[state], CornerRadius = Style.common.Corners})
				ui.Label(item, {Width = ui.Fill(), Hit = .Ignore}, {Color = Style.Text[.Default], Size = Style.FontSize, Font = Style.Font})

				if ui.Activated(row) {
					Selected^ = i
					Drop.Open = false
					changed = true
				}
			}
			ui.PopId()
		}
	}

	if !changed && Drop.Open && ui.ClickedId() != 0 && ui.ClickedId() != Element do Drop.Open = false
	return changed
}

// DropState is what a drop down keeps between frames: whether the list is open and the item the
// keys marked.
@(private="file")
DropState :: struct {
	Open:      bool,
	Highlight: int,
}

// draw_chevron paints the caret that marks the box as a list. Both strokes are one polyline, so the
// tessellator miters the vertex instead of overlapping two segments and leaving a seam there.
@(private="file")
draw_chevron :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	color := (^ui.Color)(User)
	thickness := max(Rect.w * 0.15, 1)
	points := [3]ui.Vec2{
		{Rect.x + Rect.w * 0.2, Rect.y + Rect.h * 0.36},
		{Rect.x + Rect.w * 0.5, Rect.y + Rect.h * 0.64},
		{Rect.x + Rect.w * 0.8, Rect.y + Rect.h * 0.36},
	}
	ui.AddPolygonStroke(points[:], color^, thickness, Closed = false)
}
