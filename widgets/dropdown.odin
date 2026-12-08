package widgets

import ui "../ui"

// DropDownStyle is the drop down's visual: the shared text style, the box each state paints, the row
// each item paints, the chevron, and the gap between the text and it. `PanelPad` keeps the list off its
// panel, and `PanelGap` separates the list from the box above it.
DropDownStyle :: struct {
	using common: WidgetStyle,
	Box:          [WidgetState]ui.BoxStyle,
	Item:         [WidgetState]ui.Color,
	Chevron:      [WidgetState]ui.Color,
	TextGap:      f32,
	PanelPad:     ui.Edges,
	PanelGap:     f32,
	MaxHeight:    f32,
	PanelShadow:  ui.Shadow,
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
	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.TextGap, Justify = .SpaceBetween, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		ui.SetStyle(element, ui.Animate(style.Box[state], ANIM_FAST, Element = element))
		scale := ui.Spring(f32(0.98) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = element)
		ui.SetTransform(element, Scale = {scale, scale})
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

		ui.Label(Items[Selected^], {Width = ui.Fill(), Hit = .Ignore}, {Color = ui.Animate(style.Text[state], ANIM_FAST, Element = element), Size = style.FontSize, Font = style.Font})
		chev := ui.Glyph(.ChevronDown, {Width = ui.Fixed(16), Height = ui.Fixed(16), Hit = .Pass}, {Color = ui.Animate(style.Chevron[state], ANIM_FAST, Element = element), Size = 16})
		chev_y := ui.Spring(f32(2) if drop.Open else f32(0), Stiffness = 460, Damping = 28, Element = element)
		ui.SetTransform(chev, Offset = {0, chev_y})

		if drop.Open && !Config.Disabled {
			changed = drop_list(element, drop, Selected, Items, style, !opened && ui.Focused(element))
		}
	}
	return changed
}

// drop_list runs the open list of the drop down and, when `Walk` is set, the keys that walk it.
@(private="file")
drop_list :: proc(Element: ui.ElementId, Drop: ^DropState, Selected: ^int, Items: []string, Style: ^DropDownStyle, Walk: bool) -> bool {
	key_moved := false
	if Walk {
		ui.CaptureKeyboard()
		if ui.KeyPressed(.Down, Repeat = true) {
			Drop.Highlight = min(Drop.Highlight + 1, len(Items) - 1)
			key_moved = true
		}
		if ui.KeyPressed(.Up, Repeat = true) {
			Drop.Highlight = max(Drop.Highlight - 1, 0)
			key_moved = true
		}
		if ui.KeyPressed(.Escape) do Drop.Open = false
		if ui.KeyPressed(.Enter) {
			Selected^ = Drop.Highlight
			Drop.Open = false
			return true
		}
	}

	changed := false
	rect := ui.ElementRect(Element)
	panel := Style.Box[.Default]
	panel.Shadow = Style.PanelShadow
	vp_max := max(ui.ViewportSize().y - 24, 60)
	max_h := min(Style.MaxHeight, vp_max) if Style.MaxHeight > 0 else vp_max
	if ui.Floating(Element, {0, rect.h + Style.PanelGap}, {}, {Width = ui.Fixed(rect.w), Height = {Kind = .Fit, Max = max_h}, Pad = Style.PanelPad, Scroll = {Vertical = .Auto}, Hit = .Stop}, panel) {
		panel_id := ui.LastId()
		pop := ui.Spring(f32(1), Stiffness = 400, Damping = 26, From = f32(0), Element = panel_id)
		alpha := ui.Animate(f32(1), 0.15, .OutQuad, From = f32(0), Element = panel_id)
		if abs(1 - pop) > 1e-4 || alpha < 0.9999 {
			s := 0.90 + 0.10 * pop
			ui.SetTransform(panel_id, Offset = {0, (1 - pop) * -10}, Scale = {s, s}, Origin = {0.5, 0}, Opacity = alpha)
		}

		item_corners := ui.CornerRadius{
			TopLeft     = max(Style.Box[.Default].CornerRadius.TopLeft - 2, 0),
			TopRight    = max(Style.Box[.Default].CornerRadius.TopRight - 2, 0),
			BottomRight = max(Style.Box[.Default].CornerRadius.BottomRight - 2, 0),
			BottomLeft  = max(Style.Box[.Default].CornerRadius.BottomLeft - 2, 0),
		}
		for item, i in Items {
			ui.PushId(i + 1)
			if ui.Row({Width = ui.Fill(), Pad = Style.Pad, Gap = 6, Align = .Center, Hit = .Stop}) {
				row := ui.LastId()
				state := widget_state(row, false)
				if ui.Hovered(row) {
					Drop.Highlight = i
					ui.SetCursor(.Hand)
				}
				if Drop.Highlight == i {
					if key_moved do ui.EnsureVisible(row)
					if state == .Default do state = .Hovered
				}
				ui.SetStyle(row, {Background = ui.Animate(Style.Item[state], ANIM_FAST, Element = row), CornerRadius = item_corners})
				lbl := ui.Label(item, {Width = ui.Fill(), Hit = .Ignore}, {Color = Style.Text[.Default], Size = Style.FontSize, Font = Style.Font})
				dx := ui.Smooth(f32(3) if state == .Hovered || state == .Pressed else f32(0), Speed = 22, Element = row)
				ui.SetTransform(lbl, Offset = {dx, 0})
				if i == Selected^ {
					ui.Glyph(.Check, {Hit = .Ignore}, {Color = Style.Text[.Default], Size = min(Style.FontSize, 14)})
				}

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
