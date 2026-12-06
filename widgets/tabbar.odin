package widgets

import ui "../ui"

// TabClose is how a tab's close button shows. Every mode keeps the button's room, so the label never moves.
TabClose :: enum u8 {
	Disabled,
	Hover,
	Always,
}

// TabItem is one tab of the bar: what it shows, the icon before its text, and whether it offers a
// close button. `Icon` at `Unknown` leaves the icon out.
TabItem :: struct {
	Text:  string,
	Icon:  ui.Icon,
	Close: TabClose,
}

// TabArrows is the paging control that jumps one tab at a time. `Always` keeps it even when the tabs fit.
TabArrows :: enum u8 {
	Disabled,
	Auto,
	Always,
}

// TabEdge is the side of the tab the indicator hugs.
TabEdge :: enum u8 {
	Bottom,
	Top,
}

// TabIndicator is the mark the selected tab carries, as a stroke on one side of the tab. `Thickness` at
// zero paints none, for a bar whose selected tab already reads as current on its own tone alone.
TabIndicator :: struct {
	Edge:      TabEdge,
	Thickness: f32,
	Color:     [WidgetState]ui.Color,
}

// TabBarStyle paints the bar. It is a composite, not a box, so it declares what the bar itself reads
// instead of composing `WidgetStyle`: the font of every tab, the strip the tabs sit on, one tab, the
// page under the strip, and the chrome the bar draws on its own. The selected tab carries the page's
// own tone, so it merges with the page and covers the hairline the strip paints under itself.
// `Scrollbar` styles the bars of the strip and of the page, so one bar can be thin without touching
// the rest of the frame.
TabBarStyle :: struct {
	Font:         ui.Font,
	FontSize:     f32,
	Strip:        ui.BoxStyle,
	StripPad:     ui.Edges,
	TabHeight:    f32,
	TabGap:       f32,
	Tab:          [WidgetState]ui.BoxStyle,
	TabText:      [WidgetState]ui.Color,
	TabPad:       ui.Edges,
	Selected:     [WidgetState]ui.BoxStyle,
	SelectedText: [WidgetState]ui.Color,
	Icon:         [WidgetState]ui.Color,
	IconGap:      f32,
	CloseGap:     f32,
	Indicator:    TabIndicator,
	PageCorners:  ui.CornerRadius,
	PagePad:      ui.Edges,
	PageGap:      f32,
	Close:        [WidgetState]ui.Color,
	CloseSize:    f32,
	Arrows:       ButtonStyle,
	Scrollbar:    Maybe(ui.ScrollbarStyle),
}

// TabBarConfig is what a bar takes: the shared widget fields, plus how its strip pages when the tabs do not fit.
TabBarConfig :: struct {
	using widget: WidgetConfig,
	Arrows:       TabArrows,
}

// shortcut_frame is the frame a bar last answered Ctrl+Tab in, so one bar switches per frame.
@(private="file") shortcut_frame: u32

// TabBar draws the strip of tabs and opens the node of the current tab's content, as
// `if _, ok := TabBar(...); ok { ... }`. `closed` is the index whose button was clicked, or -1.
@(require_results, deferred_none = close_bar)
TabBar :: proc(
	Items:   []TabItem,
	Current: ^int,
	Config:  TabBarConfig = {},
	Style:   ^TabBarStyle = nil,
	loc := #caller_location,
) -> (closed: int, ok: bool) {
	closed = -1
	if len(Items) == 0 do return

	style := Style if Style != nil else &theme.TabBar
	width := Config.Width.? or_else ui.Fill()
	Current^ = clamp(Current^, 0, len(Items) - 1)
	before := Current^

	// The page is the bar's box, painted with the selected tab's own tone so the two read as one piece,
	// with the gap that keeps the strip off it. It takes the tone the selected tab actually paints, so a
	// disabled bar merges the same way an enabled one does.
	selected := widget_state(0, Config.Disabled, Activated = false)
	page := ui.BoxStyle{
		Background   = style.Selected[selected].Background,
		BorderColor  = style.Strip.BorderColor,
		BorderWidth  = ui.Edge(style.Strip.BorderWidth.Bottom),
		CornerRadius = style.PageCorners,
	}
	page_node := ui.OpenNode({Width = width, Height = ui.Fill(), Gap = style.PageGap, Clip = true, Hit = .Ignore if Config.Disabled else .Stop}, page, .Column, loc)
	if bar, ok := style.Scrollbar.?; ok do ui.SetScrollbar(page_node, bar)

	// Ctrl+Tab and Ctrl+Shift+Tab walk the tabs and wrap, like an editor or a browser.
	if !Config.Disabled && shortcut_frame != ui.FrameCount() && ui.KeyPressed(.Tab) && ui.ModifierDown(.Ctrl) {
		step := -1 if ui.ModifierDown(.Shift) else 1
		Current^ = (Current^ + step + len(Items)) % len(Items)
		shortcut_frame = ui.FrameCount()
	}

	// The strip is one row: the paging control, then the tabs in their own scrolling row. `StripPad`
	// keeps the tabs off the left, right and top edges, while the tabs row reaches past the strip's
	// bottom hairline and its antialias fringe so the selected tab merges seamlessly into the page.
	bar := ui.Storage(page_node, TabBarState)

	reach := style.TabHeight + style.Strip.BorderWidth.Bottom + 1
	strip_pad := ui.Edges{Left = style.StripPad.Left, Right = style.StripPad.Right, Top = style.StripPad.Top}
	strip_height := style.TabHeight + style.StripPad.Top + style.Strip.BorderWidth.Bottom
	if ui.Row({Width = ui.Fill(), Height = ui.Fixed(strip_height), Pad = strip_pad, Align = .Start}, style.Strip) {
		if Config.Arrows == .Always || (Config.Arrows == .Auto && bar.Row != 0 && ui.ContentExtent(bar.Row).x > 0) {
			tab_arrows(Current, len(Items), style, Config.Disabled)
		}

		if ui.Row({Width = ui.Fill(), Height = ui.Fixed(reach), Gap = style.TabGap, Align = .Start, Scroll = {Horizontal = .Overlay}}) {
			bar.Row = ui.LastId()

			// Only a selection the bar moved is scrolled into view, so a strip the caller or the pointer moved stays.
			moved := Current^ != before
			for item, i in Items {
				ui.PushId(u32(i) + 1)
				picked, closing := tab(item, i == Current^, moved && i == Current^, style, Config.Disabled)
				ui.PopId()
				switch {
				case closing: closed = i
				case picked:  Current^ = i
				}
			}
		}
	}

	if !bar.Init {
		bar.Init = true
		bar.PrevIndex = Current^
		bar.SlideDir = 0
	} else if Current^ != bar.PrevIndex {
		bar.SlideDir = 1 if Current^ > bar.PrevIndex else -1
		bar.PrevIndex = Current^
	}

	// The block the caller writes lands here, padded off the strip and the page's edges.
	content_node := ui.OpenNode({Width = ui.Fill(), Height = ui.Fill(), Pad = style.PagePad}, {}, .Column, loc)
	page_t := ui.Animate(f32(1), 0.20, .OutCubic, From = f32(0), Element = content_node, Seed = u32(Current^ + 1))
	if bar.SlideDir != 0 && page_t < 0.9999 {
		ui.SetTransform(content_node, Offset = {bar.SlideDir * (1 - page_t) * 14, 0}, Opacity = 0.25 + 0.75 * page_t)
	}

	return closed, true
}

// close_bar closes the two scopes `TabBar` hands the caller's block: the page it writes into and the bar
// around it.
@(private="file")
close_bar :: proc() {
	ui.CloseNode()
	ui.CloseNode()
}

// tab_arrows is the paging control: a back and a forward button that jump one tab. Each turns off at
// its end. It centers inside the tab height and keeps a gap to the tabs beside it.
@(private="file")
tab_arrows :: proc(Current: ^int, Count: int, Style: ^TabBarStyle, Disabled: bool) {
	size := ui.Fixed(Style.TabHeight - Style.StripPad.Top - Style.StripPad.Bottom)
	group := ui.Edges{Right = Style.StripPad.Right}
	if ui.Row({Width = ui.Fit(), Height = ui.Fill(), Pad = group, Gap = Style.TabGap, Align = .Center}) {
		if ButtonIcon(.ChevronLeft, {Width = size, Height = size, Disabled = Disabled || Current^ == 0, Focusable = false}, &Style.Arrows) {
			Current^ = max(Current^ - 1, 0)
		}
		if ButtonIcon(.ChevronRight, {Width = size, Height = size, Disabled = Disabled || Current^ == Count - 1, Focusable = false}, &Style.Arrows) {
			Current^ = min(Current^ + 1, Count - 1)
		}
	}
}

// TabBarState keeps the strip row and previous tab index for directional page transitions.
@(private="file")
TabBarState :: struct {
	Row:       ui.ElementId,
	PrevIndex: int,
	SlideDir:  f32,
	Init:      bool,
}

// tab draws one tab and reports whether the pointer picked it and whether its button was clicked. `Reveal`
// marks the tab the selection just moved to, which the engine scrolls into view.
@(private="file")
tab :: proc(Item: TabItem, Selected, Reveal: bool, Style: ^TabBarStyle, Disabled: bool) -> (picked, closed: bool) {
	// The tab fills the strip and reaches one border past its bottom, so the box covers the hairline drawn
	// under the strip. The text stays centered in the tab: only the box is glued to the bottom edge.
	// `CloseGap` keeps the close button off the label.
	if widget_box({Height = ui.Fill(), Pad = Style.TabPad, Gap = Style.CloseGap, Align = .Center}, Disabled, Focusable = false) {
		box := ui.LastId()
		if Reveal do ui.EnsureVisible(box)

		hovered := !Disabled && ui.Hovered(box)
		state := widget_state(box, Disabled, Activated = false)

		// The selected tab carries the page tone, so it merges with the page it opens, and the hairline the
		// strip paints across its bottom is hidden under it. The indicator rides the border of the box, so it
		// is painted with the tab, under its content, and follows the corners.
		target_panel := Style.Selected[state] if Selected else Style.Tab[state]
		if Selected do target_panel = tab_indicator_box(target_panel, Style.Indicator, state)
		panel := ui.Animate(target_panel, 0.20, Element = box)
		panel.BorderWidth = target_panel.BorderWidth
		ui.SetStyle(box, panel)

		// The icon and the label answer nothing: the whole tab does. They sit in their own ignored row so
		// the icon gap is measured apart from the gap to the close button, which stays a child of the box
		// and so keeps the press.
		if Item.Icon != .Unknown {
			if ui.Row({Height = ui.Fit(), Gap = Style.IconGap, Align = .Center, Hit = .Ignore}) {
				ui.Glyph(Item.Icon, {Hit = .Ignore}, {Color = ui.Animate(Style.Icon[state], ANIM_FAST, Element = box), Size = Style.FontSize})
				tab_label(box, Item, Selected, Style, state)
			}
		} else {
			tab_label(box, Item, Selected, Style, state)
		}

		// The button answers before the tab, so a click on it closes instead of selecting.
		closed = Item.Close != .Disabled && tab_close(Style, Disabled, Item.Close == .Always || (Item.Close == .Hover && hovered))
		picked = !Disabled && !closed && ui.Clicked(box)
	}
	return
}

// tab_label draws the text of a tab in the tone its selection and state pick.
@(private="file")
tab_label :: proc(Box: ui.ElementId, Item: TabItem, Selected: bool, Style: ^TabBarStyle, State: WidgetState) {
	text_color := Style.SelectedText[State] if Selected else Style.TabText[State]
	ui.Label(Item.Text, {Hit = .Ignore}, {Color = ui.Animate(text_color, ANIM_FAST, Element = Box), Size = Style.FontSize, Font = Style.Font})
}

// tab_indicator_box adds the indicator to the box of the selected tab as a border on its side. The engine
// paints a one-sided border along the corner arcs, so the mark bends with the tab instead of cutting across
// the corners.
@(private="file")
tab_indicator_box :: proc(Panel: ui.BoxStyle, Indicator: TabIndicator, State: WidgetState) -> ui.BoxStyle {
	if Indicator.Thickness <= 0 do return Panel

	panel := Panel
	#partial switch Indicator.Edge {
	case .Bottom: panel.BorderWidth.Bottom = Indicator.Thickness
	case .Top:    panel.BorderWidth.Top = Indicator.Thickness
	}
	panel.BorderColor = Indicator.Color[State]
	return panel
}

// tab_close draws the tab's close button and reports whether it was clicked. A hidden one keeps its room.
@(private="file")
tab_close :: proc(Style: ^TabBarStyle, Disabled: bool, Shown: bool) -> bool {
	box := ui.ElementConfig{Width = ui.Fixed(Style.CloseSize), Height = ui.Fixed(Style.CloseSize), Hit = .Stop if Shown else .Ignore}
	element := ui.Glyph(.X, box, {Size = Style.CloseSize * 0.8, TextAlign = .Center, VerticalAlign = .Center})

	state := widget_state(element, Disabled)
	col := ui.Animate(Style.Close[state], ANIM_FAST, Element = element)
	alpha := ui.Animate(f32(1) if Shown else f32(0), 0.14, Element = element)
	col.a = u8(f32(col.a) * clamp(alpha, 0, 1) + 0.5)
	ui.SetTextStyle(element, {Color = col, Size = Style.CloseSize * 0.8, TextAlign = .Center, VerticalAlign = .Center})
	return Shown && !Disabled && ui.Clicked(element)
}
