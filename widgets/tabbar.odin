package widgets

import "core:hash"
import ui "../ui"

// TabItem is one tab of the bar. `Text` is what it shows and `Close` says it offers a close button. A tab
// has no id of its own: the bar derives it from the position and the label, so a caller never invents one.
TabItem :: struct {
	Text:  string,
	Close: bool,
}

// TabBarStyle is the strip and its tabs. The shared widget fields carry what every tab paints: the corner
// radius, the border width, the padding, the font and the label color by state. The rest belongs to a bar:
// `Bar` is the strip the tabs sit on, `Tab` and `TabText` paint a tab that is not selected, `Selected` and
// `SelectedText` the one that is, `Close` the button, and `Underline` the mark under the selected tab.
// Focus is not here: the engine paints the ring around the tab, outside its box.
TabBarStyle :: struct {
	using common: WidgetStyle,
	Bar:          ui.BoxStyle,
	Tab:          [WidgetState]ui.Background,
	TabText:      [WidgetState]ui.Color,
	Selected:     [WidgetState]ui.Background,
	SelectedText: [WidgetState]ui.Color,
	Close:        [WidgetState]ui.Color,
	Underline:    ui.Color,
}

// TAB_HEIGHT is the strip's height. A tab fills it, so the strip and the tab share one edge and the tab
// needs no room of its own.
@(private="file") TAB_HEIGHT :: 34

// TAB_BODY and TAB_CLOSE keep the two boxes of one tab in separate id scopes, so the tab and its button
// derive different ids from the same tab key.
@(private="file") TAB_BODY :: 0x7AB_B0D1
@(private="file") TAB_CLOSE :: 0xC105E

// tab_key derives a tab's key from where it sits and what it says, so closing or reordering a bar keeps the
// other tabs' ids and no caller has to pass one.
@(private="file")
tab_key :: proc(Index: int, Item: TabItem) -> u32 {
	h := hash.fnv32a(transmute([]u8)Item.Text)
	h ~= u32(Index) * 0x9E3779B1
	if h == 0 do h = 1
	return h
}

// TabBar draws the strip of tabs and stores the tab the user picked in `Current`, as an index of `Items`. It
// returns the index whose close button was clicked, or -1 for none, and whether `Current` changed. A tab
// keeps the width of its content; a row that does not fit scrolls instead of squeezing the tabs.
TabBar :: proc(
	Items:   []TabItem,
	Current: ^int,
	Config:  WidgetConfig = {},
	Style:   ^TabBarStyle = nil,
	loc := #caller_location,
) -> (closed: int, changed: bool) {
	closed = -1
	if len(Items) == 0 do return

	style := Style if Style != nil else &theme.TabBar
	width := Config.Width.? or_else ui.Fill()
	Current^ = clamp(Current^, 0, len(Items) - 1)

	if widget_box({Width = width, Height = ui.Fixed(TAB_HEIGHT), Pad = {}}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		ui.SetStyle(element, style.Bar)

		// The row scrolls rather than fills, so each tab takes the width of its content and the row cuts
		// the one that does not fit at the border instead of piling it over its neighbours.
		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 2, Align = .End, Scroll = {Horizontal = .Overlay}}) {
			for item, i in Items {
				ui.PushId(tab_key(i, item))
				if tab(item, i == Current^, style, Config.Disabled) {
					Current^ = i
					changed = true
				}
				ui.PopId()
			}
		}
	}
	return
}

// tab draws one tab and reports whether it was picked. The tab is a box, so a click anywhere on it selects
// it, including over the label.
@(private="file")
tab :: proc(Item: TabItem, Selected: bool, Style: ^TabBarStyle, Disabled: bool) -> bool {
	state: WidgetState = .Default
	pressed := false
	clicked := false

	ui.PushId(TAB_BODY)
	if widget_box({Height = ui.Fill(), Pad = Style.Pad, Gap = 6, Align = .Center}, Disabled) {
		element := ui.LastId()
		if !Disabled {
			if ui.Hovered(element) do state = .Hovered
			if ui.Pressed(element) do state = .Pressed
		}

		// A tab rounds only at the top, since its bottom edge meets the content it carries.
		corners := Style.CornerRadius
		corners.BottomLeft, corners.BottomRight = 0, 0

		// The mark under the selected tab is its bottom border and nothing else, so it follows the radius and
		// never covers the panel below. A tab that is not selected has no border at all.
		border := ui.Edges{}
		if Selected do border.Bottom = 2

		ui.SetStyle(element, {
			Background   = (Style.Selected[state] if Selected else Style.Tab[state]),
			CornerRadius = corners,
			BorderColor  = Style.Underline,
			BorderWidth  = border,
		})

		// The close button answers before the tab, so clicking it closes instead of selecting.
		if Item.Close && ui.Hovered(element) {
			if tab_close(Style, Disabled) {
				ui.PopId()
				return false
			}
		}

		text_color := Style.SelectedText[state] if Selected else Style.TabText[state]
		ui.Label(Item.Text, {Hit = .Ignore}, {Color = text_color, Size = Style.FontSize, Font = Style.Font})

		pressed = !Disabled && ui.Pressed(element)
		clicked = !Disabled && ui.Clicked(element)
	}
	ui.PopId()

	_ = pressed
	return clicked
}

// tab_close draws the close button of the tab it belongs to and reports whether it was clicked.
@(private="file")
tab_close :: proc(Style: ^TabBarStyle, Disabled: bool) -> bool {
	state: WidgetState = .Default
	clicked := false

	ui.PushId(TAB_CLOSE)
	if ui.Row({Width = ui.Fixed(18), Height = ui.Fixed(18), Hit = .Stop, Align = .Center, Justify = .Center}) {
		element := ui.LastId()
		if !Disabled {
			if ui.Hovered(element) do state = .Hovered
			if ui.Pressed(element) do state = .Pressed
			clicked = ui.Clicked(element)
		}
		ui.Glyph(.X, {Width = ui.Fill(), Height = ui.Fill(), Hit = .Ignore}, {Color = Style.Close[state], Size = 12})
	}
	ui.PopId()

	return clicked
}
