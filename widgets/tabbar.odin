package widgets

import ui "../ui"

// TabClose is how a tab's close button shows. Every mode keeps the button's room, so the label never moves.
TabClose :: enum u8 {
	Disabled,
	Hover,
	Always,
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

// TabBarStyle paints the tab strip, tabs, selection indicator, and page box.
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

// TabBarConfig configures a `TabBar`'s page layout, overflow arrows, and drag reordering.
TabBarConfig :: struct {
	using container: ContainerConfig,
	Arrows:          TabArrows,
	Reorder:         bool,
}

// TabConfig configures a `Tab`'s icon, close button mode, and disabled state.
TabConfig :: struct {
	Icon:     ui.Icon,
	Close:    Maybe(TabClose),
	Disabled: bool,
}

// MAX_TAB_BAR_DEPTH is the maximum nesting depth of a `TabBar` inside another `TabBar`.
@(private="file") MAX_TAB_BAR_DEPTH :: 8

// MAX_ORDERED_TABS is the maximum number of tabs whose visual order is persisted per bar.
@(private="file") MAX_ORDERED_TABS :: 128

// shortcut_frame is the frame a bar last answered Ctrl+Tab in, so one bar switches per frame.
@(private="file") shortcut_frame: u32

// TabDrag is the drag-and-drop payload carried while reordering a tab within its own bar.
@(private="file")
TabDrag :: struct {
	Bar: ui.ElementId,
	Id:  ui.ElementId,
}

// tab_bar_state persists across frames in `ui.Storage` (POD only, zero heap allocations).
@(private="file")
tab_bar_state :: struct {
	Row:         ui.ElementId,
	PrevArrowId: ui.ElementId,
	NextArrowId: ui.ElementId,
	Active:      ui.ElementId,
	PrevActive:  ui.ElementId,
	DragId:      ui.ElementId,
	Order:       [MAX_ORDERED_TABS]ui.ElementId,
	OrderCount:  int,
	SlideDir:    f32,
	Init:        bool,
}

// tab_item_state persists a tab's strip element ids so clicks and closes resolve with zero-frame latency.
@(private="file")
tab_item_state :: struct {
	BoxId:   ui.ElementId,
	CloseId: ui.ElementId,
}

// tab_entry holds one `Tab` declared during the current frame until `close_bar` emits the strip.
@(private="file")
tab_entry :: struct {
	Id:       ui.ElementId,
	Text:     string,
	Icon:     ui.Icon,
	Close:    TabClose,
	Disabled: bool,
}

// tab_bar_ctx holds per-frame state for one open `TabBar` on the nesting stack.
@(private="file")
tab_bar_ctx :: struct {
	Bar:             ^tab_bar_state,
	Style:           TabBarStyle,
	Config:          TabBarConfig,
	PageNode:        ui.ElementId,
	ContentNode:     ui.ElementId,
	ClosedId:        ui.ElementId,
	RevealId:        ui.ElementId,
	LastTabId:       ui.ElementId,
	HasRenderedBody: bool,
	Entries:         [dynamic]tab_entry,
}

@(private="file") tab_bar_stack: [MAX_TAB_BAR_DEPTH]tab_bar_ctx
@(private="file") tab_bar_depth: int

// TabBar opens a tabbed container whose tabs are declared inside with `Tab`.
@(require_results, deferred_out = close_bar)
TabBar :: proc(
	Config:    TabBarConfig = {},
	Style:     ^TabBarStyle = nil,
	Direction: ui.Direction = .Column,
	loc := #caller_location,
) -> bool {
	if tab_bar_depth >= MAX_TAB_BAR_DEPTH do return false

	style := Style if Style != nil else &theme.TabBar
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fill()

	// The page is the bar's box, laid out as ColumnReverse so the content node declared first lands
	// below the strip emitted at close_bar after all Tab calls have registered for this frame.
	selected := widget_state(0, Config.Disabled, Activated = false)
	page := ui.BoxStyle{
		Background   = style.Selected[selected].Background,
		BorderColor  = style.Strip.BorderColor,
		BorderWidth  = ui.Edge(style.Strip.BorderWidth.Bottom),
		CornerRadius = style.PageCorners,
	}
	page_node := ui.OpenNode(
		{Width = width, Height = height, Gap = style.PageGap, Clip = true, Hit = .Ignore if Config.Disabled else .Stop},
		page,
		.ColumnReverse,
		loc,
	)
	if bar_style, ok := style.Scrollbar.?; ok do ui.SetScrollbar(page_node, bar_style)

	bar := ui.Storage(page_node, tab_bar_state, Persist = true)
	closed_id, reveal_id: ui.ElementId

	// Resolve strip interactions from this frame's clicks (already hit-tested in ui.Begin) before any
	// Tab runs so clicking a tab, paging arrow, Ctrl+Tab, or close button takes effect on the same frame.
	if !Config.Disabled && bar.OrderCount > 0 {
		order := bar.Order[:bar.OrderCount]

		// Ctrl+Tab and Ctrl+Shift+Tab walk the visual tab order and wrap, like an editor or browser.
		if shortcut_frame != ui.FrameCount() && ui.KeyPressed(.Tab) && ui.ModifierDown(.Ctrl) {
			if idx := find_id(order, bar.Active); idx >= 0 {
				step := -1 if ui.ModifierDown(.Shift) else 1
				bar.Active = order[(idx + step + len(order)) % len(order)]
				reveal_id = bar.Active
				shortcut_frame = ui.FrameCount()
			}
		}

		// Paging arrows step one tab along the visual order.
		if bar.PrevArrowId != 0 && ui.Clicked(bar.PrevArrowId) {
			if idx := find_id(order, bar.Active); idx > 0 {
				bar.Active = order[idx - 1]
				reveal_id = bar.Active
			}
		} else if bar.NextArrowId != 0 && ui.Clicked(bar.NextArrowId) {
			if idx := find_id(order, bar.Active); idx >= 0 && idx < len(order) - 1 {
				bar.Active = order[idx + 1]
				reveal_id = bar.Active
			}
		}

		// Tab close buttons and tab body clicks.
		for id in order {
			ts := ui.Storage(id, tab_item_state)
			if ts.CloseId != 0 && ui.Clicked(ts.CloseId) {
				closed_id = id
				break
			}
			if bar.DragId == 0 && ts.BoxId != 0 && ui.Clicked(ts.BoxId) {
				bar.Active = id
				break
			}
		}
	}

	if !bar.Init {
		bar.Init = true
		bar.PrevActive = bar.Active
		bar.SlideDir = 0
	} else if bar.Active != bar.PrevActive {
		old_pos := find_id(bar.Order[:bar.OrderCount], bar.PrevActive)
		new_pos := find_id(bar.Order[:bar.OrderCount], bar.Active)
		if old_pos >= 0 && new_pos >= 0 && old_pos != new_pos {
			bar.SlideDir = 1 if new_pos > old_pos else -1
		} else {
			bar.SlideDir = 0
		}
		bar.PrevActive = bar.Active
	}

	// Open child 0: the active tab's content container. Because page_node uses ColumnReverse, this
	// lands beneath the strip emitted in close_bar.
	content_node := ui.OpenNode({
		Width   = ui.Fill(),
		Height  = ui.Fill(),
		Pad     = style.PagePad,
		Gap     = Config.Gap.? or_else 0,
		Justify = Config.Justify,
		Align   = Config.Align,
		Scroll  = Config.Scroll,
	}, {}, Direction, loc)
	if bar.Active != 0 {
		page_t := ui.Animate(f32(1), 0.20, .OutCubic, From = f32(0), Element = content_node, Seed = u32(bar.Active))
		if bar.SlideDir != 0 && page_t < 0.9999 {
			ui.SetTransform(content_node, Offset = {bar.SlideDir * (1 - page_t) * 14, 0}, Opacity = 0.25 + 0.75 * page_t)
		}
	}

	ctx := &tab_bar_stack[tab_bar_depth]
	clear(&ctx.Entries)
	ctx.Bar = bar
	ctx.Style = style^
	ctx.Config = Config
	ctx.PageNode = page_node
	ctx.ContentNode = content_node
	ctx.ClosedId = closed_id
	ctx.RevealId = reveal_id
	ctx.LastTabId = 0
	ctx.HasRenderedBody = false
	tab_bar_depth += 1
	return true
}

// Tab declares one tab inside a `TabBar` and returns whether it is selected.
// Pass `Open` to enable closing (skipped while false, set to false when closed).
@(require_results, deferred_out = close_tab)
Tab :: proc(
	Text:   string,
	Config: TabConfig = {},
	Open:   ^bool = nil,
	loc := #caller_location,
) -> bool {
	if tab_bar_depth <= 0 do return false

	ctx := &tab_bar_stack[tab_bar_depth - 1]
	bar := ctx.Bar
	tab_id := ui.MakeId(loc = loc)

	if Open != nil && !Open^ {
		if bar.Active == tab_id {
			bar.Active = neighbor_id(bar.Order[:bar.OrderCount], tab_id)
			bar.PrevActive = bar.Active
		}
		return false
	}

	disabled := ctx.Config.Disabled || Config.Disabled
	if !disabled && ctx.ClosedId == tab_id && Open != nil {
		Open^ = false
	}

	// Activate the first visible tab on frame 1 or after all previous tabs disappeared.
	if bar.Active == 0 && !disabled {
		bar.Active = tab_id
		bar.PrevActive = tab_id
	}

	close_mode := (Config.Close.? or_else TabClose.Hover) if Open != nil else TabClose.Disabled
	append(&ctx.Entries, tab_entry{
		Id       = tab_id,
		Text     = Text,
		Icon     = Config.Icon,
		Close    = close_mode,
		Disabled = disabled,
	})
	ctx.LastTabId = tab_id

	selected := bar.Active == tab_id && !ctx.HasRenderedBody
	if selected {
		ctx.HasRenderedBody = true
		ui.PushId(tab_id)
	}
	return selected
}

// SelectTab activates `Element` inside the current `TabBar`, defaulting to the last `Tab` declared.
SelectTab :: proc(Element: ui.ElementId = 0) {
	if tab_bar_depth <= 0 do return
	ctx := &tab_bar_stack[tab_bar_depth - 1]
	target := Element if Element != 0 else ctx.LastTabId
	if target == 0 do return
	ctx.Bar.Active = target
	ctx.RevealId = target
}

@(private="file")
close_tab :: proc(Open: bool) {
	if Open do ui.PopId()
}

// close_bar finishes the active tab's content node, reconciles visual tab order, emits the strip
// row (child 1 of ColumnReverse -> placed at the top), and closes the TabBar container.
@(private="file")
close_bar :: proc(Open: bool) {
	if !Open do return

	tab_bar_depth -= 1
	ctx := &tab_bar_stack[tab_bar_depth]
	bar := ctx.Bar
	style := &ctx.Style
	entries := ctx.Entries[:]

	// Close child 0 (content_node) before emitting child 1 (strip).
	ui.CloseNode()

	// Reconcile bar.Order with the entries actually present this frame: keep existing visual order,
	// drop removed tabs, and append newly declared tabs at the end.
	reconcile_order(bar, entries)

	// If the active tab was removed externally, fall back to the first surviving tab.
	if len(entries) == 0 {
		bar.Active = 0
		bar.PrevActive = 0
	} else if find_entry(entries, bar.Active) < 0 {
		bar.Active = bar.Order[0] if bar.OrderCount > 0 else entries[0].Id
		bar.PrevActive = bar.Active
	}

	// Build the visual render list: persisted order first, plus any overflow beyond MAX_ORDERED_TABS.
	dragging_id: ui.ElementId
	move_from, move_to := -1, -1
	has_drop_mark := false
	drop_mark_x: f32
	drop_mark_y: f32
	drag_entry_idx := -1

	active_pos := find_id(bar.Order[:bar.OrderCount], bar.Active)
	active_drag_pos := find_id(bar.Order[:bar.OrderCount], bar.DragId) if bar.DragId != 0 else -1

	reach := style.TabHeight + style.Strip.BorderWidth.Bottom + 1
	strip_pad := ui.Edges{Left = style.StripPad.Left, Right = style.StripPad.Right, Top = style.StripPad.Top}
	strip_height := style.TabHeight + style.StripPad.Top + style.Strip.BorderWidth.Bottom

	if ui.Row({Width = ui.Fill(), Height = ui.Fixed(strip_height), Pad = strip_pad, Align = .Start}, style.Strip) {
		if ctx.Config.Arrows == .Always || (ctx.Config.Arrows == .Auto && bar.Row != 0 && ui.ContentExtent(bar.Row).x > 0) {
			tab_arrows(bar, active_pos, bar.OrderCount, style, ctx.Config.Disabled)
		} else {
			bar.PrevArrowId = 0
			bar.NextArrowId = 0
		}

		if ui.Row({Width = ui.Fill(), Height = ui.Fixed(reach), Gap = style.TabGap, Align = .Start, Scroll = {Horizontal = .Overlay}}) {
			bar.Row = ui.LastId()

			reorder := ctx.Config.Reorder && !ctx.Config.Disabled && bar.OrderCount > 1
			for pos in 0 ..< bar.OrderCount {
				id := bar.Order[pos]
				entry_idx := find_entry(entries, id)
				if entry_idx < 0 do continue
				entry := entries[entry_idx]

				ui.PushId(entry.Id)
				ev := tab_header(
					bar,
					entry,
					pos,
					ctx.PageNode,
					active_drag_pos,
					entry.Id == bar.Active,
					entry.Id == ctx.RevealId,
					reorder,
					style,
				)
				ui.PopId()

				ts := ui.Storage(entry.Id, tab_item_state)
				ts.BoxId = ev.BoxId
				ts.CloseId = ev.CloseId

				if ev.Dragging {
					dragging_id = entry.Id
					drag_entry_idx = entry_idx
					active_drag_pos = pos
				}
				if ev.HasDropMark {
					has_drop_mark = true
					drop_mark_x = ev.DropMarkX
					drop_mark_y = ev.DropMarkY
				}
				if ev.DropFrom >= 0 && ev.DropFrom != ev.DropTo {
					move_from, move_to = ev.DropFrom, ev.DropTo
				}
			}

			// Emit any entries beyond MAX_ORDERED_TABS in declaration order (not reorderable).
			if len(entries) > bar.OrderCount {
				for entry in entries {
					if find_id(bar.Order[:bar.OrderCount], entry.Id) >= 0 do continue
					ui.PushId(entry.Id)
					ev := tab_header(
						bar,
						entry,
						-1,
						ctx.PageNode,
						-1,
						entry.Id == bar.Active,
						entry.Id == ctx.RevealId,
						false,
						style,
					)
					ui.PopId()

					ts := ui.Storage(entry.Id, tab_item_state)
					ts.BoxId = ev.BoxId
					ts.CloseId = ev.CloseId
				}
			}
		}
	}

	bar.DragId = dragging_id

	if move_from >= 0 && move_to >= 0 && move_from < bar.OrderCount && move_to < bar.OrderCount {
		move_order_id(bar.Order[:bar.OrderCount], move_from, move_to)
		bar.SlideDir = 0
	}

	// Draw a standalone vertical insertion bar at the seam between tabs so it never merges with
	// a selected tab's top/bottom indicator into an L-shape.
	if has_drop_mark && dragging_id != 0 {
		strip_rect := ui.ElementRect(bar.Row)
		mark_x := drop_mark_x
		if strip_rect.w > 2 {
			mark_x = clamp(mark_x, strip_rect.x + 1, strip_rect.x + strip_rect.w - 1)
		}
		mark_h := max(style.TabHeight - 10, 8)
		drop_color := style.Indicator.Color[.Default]
		if drop_color.a == 0 do drop_color = style.SelectedText[.Default]
		if ui.Floating(ui.AnchorKind.Root, {mark_x, drop_mark_y}, {0.5, 0.5}, {Width = ui.Fixed(2), Height = ui.Fixed(mark_h), Hit = .Ignore}, {Background = drop_color, CornerRadius = ui.Corners(1)}) {
		}
	}

	// Draw a lightweight floating ghost while dragging a tab, ignored by hit testing so tabs
	// underneath keep receiving hover and drop events.
	if drag_entry_idx >= 0 {
		drag_item := entries[drag_entry_idx]
		ghost := style.Selected[.Default]
		ghost.BorderColor = style.Indicator.Color[.Default]
		if ghost.BorderColor.a == 0 do ghost.BorderColor = style.SelectedText[.Default]
		ghost.BorderWidth = ui.Edge(1)
		ghost.CornerRadius = ui.Corners(4)
		if ui.Floating(ui.AnchorKind.Pointer, {10, 10}, {}, {Height = ui.Fixed(style.TabHeight), Pad = style.TabPad, Gap = style.IconGap, Align = .Center, Hit = .Ignore}, ghost, .Row) {
			ui.SetTransform(ui.LastId(), Opacity = 0.85)
			if drag_item.Icon != .Unknown {
				ui.Glyph(drag_item.Icon, {Hit = .Ignore}, {Color = style.Icon[.Default], Size = style.FontSize})
			}
			ui.Label(drag_item.Text, {Hit = .Ignore}, {Color = style.SelectedText[.Default], Size = style.FontSize, Font = style.Font})
		}
	}

	// Close outer page_node.
	ui.CloseNode()
}

@(private="file")
find_id :: proc(Order: []ui.ElementId, Target: ui.ElementId) -> int {
	if Target == 0 do return -1
	for id, i in Order {
		if id == Target do return i
	}
	return -1
}

@(private="file")
find_entry :: proc(Entries: []tab_entry, Target: ui.ElementId) -> int {
	if Target == 0 do return -1
	for e, i in Entries {
		if e.Id == Target do return i
	}
	return -1
}

// neighbor_id returns the tab immediately after `Target` in visual order, or before it if last.
@(private="file")
neighbor_id :: proc(Order: []ui.ElementId, Target: ui.ElementId) -> ui.ElementId {
	idx := find_id(Order, Target)
	if idx < 0 || len(Order) <= 1 do return 0
	if idx + 1 < len(Order) do return Order[idx + 1]
	return Order[idx - 1]
}

// reconcile_order keeps surviving tabs in their visual drag order and appends new tabs at the end.
@(private="file")
reconcile_order :: proc(Bar: ^tab_bar_state, Entries: []tab_entry) {
	kept := 0
	for i in 0 ..< Bar.OrderCount {
		id := Bar.Order[i]
		if find_entry(Entries, id) >= 0 {
			Bar.Order[kept] = id
			kept += 1
		}
	}
	Bar.OrderCount = kept

	for e in Entries {
		if Bar.OrderCount >= MAX_ORDERED_TABS do break
		if find_id(Bar.Order[:Bar.OrderCount], e.Id) < 0 {
			Bar.Order[Bar.OrderCount] = e.Id
			Bar.OrderCount += 1
		}
	}
}

// drop_target_index returns the destination index in `Order` when dragging `From` onto the left
// (`!After`) or right (`After`) half of `Index`.
@(private="file")
drop_target_index :: proc(From, Index: int, After: bool) -> int {
	if From < Index {
		return Index if After else Index - 1
	}
	if From > Index {
		return Index + 1 if After else Index
	}
	return From
}

// move_order_id shifts `Order[From]` to `Order[To]` in place.
@(private="file")
move_order_id :: proc(Order: []ui.ElementId, From, To: int) {
	if From == To do return
	id := Order[From]
	if From < To {
		copy(Order[From:To], Order[From + 1 : To + 1])
	} else {
		copy(Order[To + 1 : From + 1], Order[To:From])
	}
	Order[To] = id
}

// tab_arrows draws the paging buttons and records their ids for zero-latency click handling at TabBar start.
@(private="file")
tab_arrows :: proc(Bar: ^tab_bar_state, ActivePos, Count: int, Style: ^TabBarStyle, Disabled: bool) {
	size := ui.Fixed(Style.TabHeight - Style.StripPad.Top - Style.StripPad.Bottom)
	group := ui.Edges{Right = Style.StripPad.Right}
	if ui.Row({Width = ui.Fit(), Height = ui.Fill(), Pad = group, Gap = Style.TabGap, Align = .Center}) {
		_ = ButtonIcon(.ChevronLeft, {Width = size, Height = size, Disabled = Disabled || ActivePos <= 0, Focusable = false}, &Style.Arrows)
		Bar.PrevArrowId = ui.LastId()
		_ = ButtonIcon(.ChevronRight, {Width = size, Height = size, Disabled = Disabled || ActivePos < 0 || ActivePos >= Count - 1, Focusable = false}, &Style.Arrows)
		Bar.NextArrowId = ui.LastId()
	}
}

@(private="file")
tab_header_event :: struct {
	BoxId:       ui.ElementId,
	CloseId:     ui.ElementId,
	Dragging:    bool,
	HasDropMark: bool,
	DropMarkX:   f32,
	DropMarkY:   f32,
	DropFrom:    int,
	DropTo:      int,
}

// tab_header draws one tab button in the strip and reports its element ids and reorder drag events.
@(private="file")
tab_header :: proc(
	Bar:             ^tab_bar_state,
	Entry:           tab_entry,
	Pos:             int,
	BarId:           ui.ElementId,
	ActiveDragPos:   int,
	Selected:        bool,
	Reveal:          bool,
	Reorder:         bool,
	Style:           ^TabBarStyle,
) -> (ev: tab_header_event) {
	ev.DropFrom = -1
	ev.DropTo = -1

	// The tab fills the strip and reaches one border past its bottom, so the box covers the hairline drawn
	// under the strip. The text stays centered in the tab: only the box is glued to the bottom edge.
	if widget_box({Height = ui.Fill(), Pad = Style.TabPad, Gap = Style.CloseGap, Align = .Center}, Entry.Disabled, Focusable = false) {
		box := ui.LastId()
		ev.BoxId = box
		if Reveal do ui.EnsureVisible(box)

		hovered := !Entry.Disabled && ui.Hovered(box)
		state := widget_state(box, Entry.Disabled, Activated = false)

		if Reorder && Pos >= 0 && ui.Dragging(box) {
			payload := TabDrag{Bar = BarId, Id = Entry.Id}
			ui.SetDragDropPayload(&payload)
			ui.SetCursor(.ResizeAll)
			ev.Dragging = true
		}

		// Report the seam position for a standalone vertical insertion bar when dropping here would move.
		if Reorder && Pos >= 0 && ActiveDragPos >= 0 && ActiveDragPos != Pos && ui.DragTarget(TabDrag, box) {
			rect := ui.ElementRect(box)
			drop_after := ui.MousePos().x >= rect.x + rect.w * 0.5
			if drop_target_index(ActiveDragPos, Pos, drop_after) != ActiveDragPos {
				ev.HasDropMark = true
				ev.DropMarkX = (rect.x + rect.w + Style.TabGap * 0.5) if drop_after else (rect.x - Style.TabGap * 0.5)
				ev.DropMarkY = rect.y + Style.TabHeight * 0.5
			}
		}

		if Reorder && Pos >= 0 {
			if payload, ok := ui.AcceptDragDropPayload(TabDrag, box); ok && payload.Bar == BarId {
				if from_pos := find_id(Bar.Order[:Bar.OrderCount], payload.Id); from_pos >= 0 {
					rect := ui.ElementRect(box)
					after := ui.MousePos().x >= rect.x + rect.w * 0.5
					ev.DropFrom = from_pos
					ev.DropTo = drop_target_index(from_pos, Pos, after)
				}
			}
		}

		target_panel := Style.Selected[state] if Selected else Style.Tab[state]
		if Selected do target_panel = tab_indicator_box(target_panel, Style.Indicator, state)
		panel := ui.Animate(target_panel, 0.20, Element = box)
		panel.BorderWidth = target_panel.BorderWidth
		ui.SetStyle(box, panel)

		if ev.Dragging {
			ui.SetTransform(box, Opacity = 0.45)
		}

		if Entry.Icon != .Unknown {
			if ui.Row({Height = ui.Fit(), Gap = Style.IconGap, Align = .Center, Hit = .Ignore}) {
				ui.Glyph(Entry.Icon, {Hit = .Ignore}, {Color = ui.Animate(Style.Icon[state], ANIM_FAST, Element = box), Size = Style.FontSize})
				tab_label(box, Entry.Text, Selected, Style, state)
			}
		} else {
			tab_label(box, Entry.Text, Selected, Style, state)
		}

		if Entry.Close != .Disabled {
			shown := Entry.Close == .Always || (Entry.Close == .Hover && hovered && ActiveDragPos < 0)
			ev.CloseId = tab_close(Style, Entry.Disabled, shown)
		}
	}
	return
}

// tab_label draws the text of a tab in the tone its selection and state pick.
@(private="file")
tab_label :: proc(Box: ui.ElementId, Text: string, Selected: bool, Style: ^TabBarStyle, State: WidgetState) {
	text_color := Style.SelectedText[State] if Selected else Style.TabText[State]
	ui.Label(Text, {Hit = .Ignore}, {Color = ui.Animate(text_color, ANIM_FAST, Element = Box), Size = Style.FontSize, Font = Style.Font})
}

// tab_indicator_box adds the indicator to the box of the selected tab as a border on its side.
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

// tab_close draws the tab's close button and returns its element id. A hidden one keeps its room.
@(private="file")
tab_close :: proc(Style: ^TabBarStyle, Disabled: bool, Shown: bool) -> ui.ElementId {
	box := ui.ElementConfig{Width = ui.Fixed(Style.CloseSize), Height = ui.Fixed(Style.CloseSize), Hit = .Stop if Shown else .Ignore}
	element := ui.Glyph(.X, box, {Size = Style.CloseSize * 0.8, TextAlign = .Center, VerticalAlign = .Center})

	state := widget_state(element, Disabled)
	col := ui.Animate(Style.Close[state], ANIM_FAST, Element = element)
	alpha := ui.Animate(f32(1) if Shown else f32(0), 0.14, Element = element)
	col.a = u8(f32(col.a) * clamp(alpha, 0, 1) + 0.5)
	ui.SetTextStyle(element, {Color = col, Size = Style.CloseSize * 0.8, TextAlign = .Center, VerticalAlign = .Center})
	return element
}
