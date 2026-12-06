package widgets

import ui "../ui"

// MenuPlacement chooses which side of its trigger button a menu opens on.
MenuPlacement :: enum u8 {
	Bottom,
	Top,
	Right,
	Left,
}

// MenuButtonConfig configures a `MenuButton` or `MenuButtonIcon` trigger and its popup panel.
MenuButtonConfig :: struct {
	using widget: WidgetConfig,
	Placement:    MenuPlacement,
	MinWidth:     Maybe(f32),
	NoChevron:    bool,
}

// MenuItemConfig configures a `MenuItem` entry inside an open menu.
MenuItemConfig :: struct {
	Icon:     ui.Icon,
	Shortcut: string,
	Disabled: bool,
	Close:    Maybe(bool),
}

// MenuStyle paints a menu trigger button, its floating panel, items, icons, and shortcuts.
MenuStyle :: struct {
	using common: WidgetStyle,
	Button:       ButtonStyle,
	IconButton:   ButtonStyle,
	Panel:        ui.BoxStyle,
	PanelPad:     ui.Edges,
	PanelGap:     f32,
	ItemPad:      ui.Edges,
	ItemGap:      f32,
	Item:         [WidgetState]ui.BoxStyle,
	Icon:         [WidgetState]ui.Color,
	Shortcut:     [WidgetState]ui.Color,
	MinWidth:     f32,
	IconSlot:     f32,
	SubGap:       f32,
}

// MenuButton draws a button that toggles a floating menu popup and returns whether the menu is
// open, as `if MenuButton("File") { ... }`. When called inside another open `MenuButton`, it
// automatically renders as a submenu row and opens a nested panel beside it. Place `MenuItem`,
// nested `MenuButton`, `Checkbox`, `HSeparator`, `ui.Label`, or any Glaze widget inside the block.
@(require_results, deferred_out = close_menu)
MenuButton :: proc(
	Text:   string,
	Config: MenuButtonConfig = {},
	Style:  ^MenuStyle = nil,
	Icon:   ui.Icon = .Unknown,
	loc := #caller_location,
) -> bool {
	style := resolve_menu_style(Style)
	if menu_ctx.Depth > 0 {
		return open_submenu(Text, Icon, Config, style, loc)
	}

	btn := &style.Button
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Sizing{}
	focusable := Config.Focusable.? or_else true

	trigger: ui.ElementId
	activated, hovered, key_open: bool
	if widget_box({Width = width, Height = height, Pad = btn.Pad, Gap = btn.Gap, Justify = .Center, Align = .Center}, Config.Disabled, Focusable = focusable, loc = loc) {
		trigger = ui.LastId()
		open := ui.IsPopupVisible(trigger)
		state := widget_state(trigger, Config.Disabled)
		if open && state == .Default do state = .Hovered

		ui.SetStyle(trigger, ui.Animate(btn.Box[state], ANIM_FAST, Element = trigger))
		scale := ui.Spring(f32(0.96) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = trigger)
		ui.SetTransform(trigger, Scale = {scale, scale})
		widget_cursor(trigger, Config.Disabled)

		tint := ui.Animate(btn.Text[state], ANIM_FAST, Element = trigger)
		if Icon != .Unknown do ui.Glyph(Icon, {Hit = .Ignore}, {Color = tint, Size = btn.FontSize})
		ui.Label(Text, {Hit = .Ignore}, {Color = tint, Size = btn.FontSize, Font = btn.Font})
		if !Config.NoChevron {
			chev := ui.Glyph(.ChevronDown, {Width = ui.Fixed(14), Height = ui.Fixed(14), Hit = .Ignore}, {Color = ui.Animate(style.Icon[state], ANIM_FAST, Element = trigger), Size = 14})
			dy := ui.Spring(f32(2) if open else f32(0), Stiffness = 460, Damping = 28, Element = trigger)
			ui.SetTransform(chev, Offset = {0, dy})
		}
		if !Config.Disabled {
			hovered = ui.Hovered(trigger)
			key_open = ui.Focused(trigger) && (ui.KeyPressed(.Enter) || ui.KeyPressed(.Space) || ui.KeyPressed(.Down))
			activated = ui.Clicked(trigger) || key_open
		}
	}

	return open_menu_popup(trigger, activated, hovered, key_open, Config, style, loc)
}

// MenuButtonIcon draws a quiet icon button that toggles a floating menu popup and returns whether
// the menu is open, as `if MenuButtonIcon(.Ellipsis) { ... }`.
@(require_results, deferred_out = close_menu)
MenuButtonIcon :: proc(
	Value:  ui.Icon,
	Config: MenuButtonConfig = {},
	Style:  ^MenuStyle = nil,
	loc := #caller_location,
) -> bool {
	style := resolve_menu_style(Style)
	btn := &style.IconButton
	width := Config.Width.? or_else ui.Fixed(btn.FontSize + btn.Pad.Left + btn.Pad.Right)
	height := Config.Height.? or_else ui.Fixed(btn.FontSize + btn.Pad.Top + btn.Pad.Bottom)
	focusable := Config.Focusable.? or_else true

	trigger: ui.ElementId
	activated, hovered, key_open: bool
	if widget_box({Width = width, Height = height, Pad = btn.Pad, Justify = .Center, Align = .Center}, Config.Disabled, Focusable = focusable, loc = loc) {
		trigger = ui.LastId()
		open := ui.IsPopupVisible(trigger)
		state := widget_state(trigger, Config.Disabled)
		if open && state == .Default do state = .Hovered

		ui.SetStyle(trigger, ui.Animate(btn.Box[state], ANIM_FAST, Element = trigger))
		scale := ui.Spring(f32(0.92) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = trigger)
		ui.SetTransform(trigger, Scale = {scale, scale})
		widget_cursor(trigger, Config.Disabled)

		ui.Glyph(Value, {Hit = .Ignore}, {
			Color         = ui.Animate(btn.Text[state], ANIM_FAST, Element = trigger),
			Size          = btn.FontSize,
			TextAlign     = .Center,
			VerticalAlign = .Center,
		})
		if !Config.Disabled {
			hovered = ui.Hovered(trigger)
			key_open = ui.Focused(trigger) && (ui.KeyPressed(.Enter) || ui.KeyPressed(.Space) || ui.KeyPressed(.Down))
			activated = ui.Clicked(trigger) || key_open
		}
	}

	return open_menu_popup(trigger, activated, hovered, key_open, Config, style, loc)
}

// MenuItem draws a clickable action inside an open menu and returns whether it was activated this
// frame. Closes the menu on activation unless `Config.Close` is explicitly false.
MenuItem :: proc(
	Label:  string,
	Config: MenuItemConfig = {},
	Style:  ^MenuStyle = nil,
	loc := #caller_location,
) -> bool {
	style := resolve_menu_style(Style)
	row_id, activated := menu_item_row(Label, Config.Icon, Config.Shortcut, Config.Disabled, false, style, loc)
	if !Config.Disabled && ui.Hovered(row_id) do close_deeper_submenus()
	if activated && (Config.Close.? or_else true) do close_active_menu()
	return activated
}

@(private="file") MAX_MENU_DEPTH :: 8
@(private="file") MAX_MENU_ITEMS :: 64

@(private="file")
menu_level :: struct {
	PanelId:   ui.ElementId,
	OwnerRow:  ui.ElementId,
	Style:     ^MenuStyle,
	Items:     [MAX_MENU_ITEMS]ui.ElementId,
	ItemCount: int,
}

@(private="file")
menu_panel_state :: struct {
	Items:     [MAX_MENU_ITEMS]ui.ElementId,
	ItemCount: int,
}

@(private="file")
menu_runtime :: struct {
	Trigger:         ui.ElementId, // Trigger of the menu currently being declared
	OpenTrigger:     ui.ElementId, // Last opened top-level menu trigger (for sibling hover switching)
	Depth:           int,
	FocusFirstDepth: int,          // Level index (>= 0) whose first enabled item should take focus
	JustOpened:      bool,         // Suppresses Enter/Space item activation on the opening frame
	Level:           [MAX_MENU_DEPTH]menu_level,
	OpenSubs:        [MAX_MENU_DEPTH]ui.ElementId,
}

@(private="file") menu_ctx: menu_runtime = {FocusFirstDepth = -1}

@(private="file")
resolve_menu_style :: proc(Style: ^MenuStyle) -> ^MenuStyle {
	if Style != nil do return Style
	if menu_ctx.Depth > 0 && menu_ctx.Level[menu_ctx.Depth - 1].Style != nil {
		return menu_ctx.Level[menu_ctx.Depth - 1].Style
	}
	return &theme.Menu
}

@(private="file")
clear_subs_from :: proc(Start: int) {
	for i in Start ..< MAX_MENU_DEPTH do menu_ctx.OpenSubs[i] = 0
}

@(private="file")
close_deeper_submenus :: proc() {
	if menu_ctx.Depth > 0 do clear_subs_from(menu_ctx.Depth - 1)
}

@(private="file")
close_active_menu :: proc() {
	if menu_ctx.Trigger != 0 {
		ui.HidePopup(menu_ctx.Trigger)
		if menu_ctx.OpenTrigger == menu_ctx.Trigger do menu_ctx.OpenTrigger = 0
		clear_subs_from(0)
	}
}

@(private="file")
push_menu_level :: proc(PanelId, OwnerRow: ui.ElementId, Style: ^MenuStyle) {
	st := ui.Storage(PanelId, menu_panel_state)
	depth := menu_ctx.Depth

	// Handle Up/Down/Left keyboard navigation on the deepest active menu panel.
	if !menu_ctx.JustOpened && menu_ctx.OpenSubs[depth] == 0 && st.ItemCount > 0 {
		step := 1 if ui.KeyPressed(.Down, Repeat = true) else -1 if ui.KeyPressed(.Up, Repeat = true) else 0
		if step != 0 {
			focused := ui.FocusedId()
			idx := -1
			for id, i in st.Items[:st.ItemCount] {
				if id == focused {
					idx = i
					break
				}
			}
			next := 0 if (idx < 0 && step > 0) else (st.ItemCount - 1 if idx < 0 else (idx + step + st.ItemCount) % st.ItemCount)
			ui.RequestFocus(st.Items[next], ShowRing = true)
		} else if depth > 0 && ui.KeyPressed(.Left) {
			menu_ctx.OpenSubs[depth - 1] = 0
			clear_subs_from(depth)
			if OwnerRow != 0 do ui.RequestFocus(OwnerRow, ShowRing = true)
		}
	}

	menu_ctx.Level[depth] = {
		PanelId  = PanelId,
		OwnerRow = OwnerRow,
		Style    = Style,
	}
	menu_ctx.Depth += 1
}

@(private="file")
pop_menu_level :: proc() {
	if menu_ctx.Depth <= 0 do return
	menu_ctx.Depth -= 1
	lvl := &menu_ctx.Level[menu_ctx.Depth]
	st := ui.Storage(lvl.PanelId, menu_panel_state)
	st.ItemCount = lvl.ItemCount
	copy(st.Items[:lvl.ItemCount], lvl.Items[:lvl.ItemCount])
}

// open_submenu renders a nested `MenuButton` as a menu row with a right chevron and opens its
// child panel beside the row on hover, activation, or Right arrow.
@(private="file")
open_submenu :: proc(
	Label:  string,
	Icon:   ui.Icon,
	Config: MenuButtonConfig,
	Style:  ^MenuStyle,
	loc := #caller_location,
) -> bool {
	row_id, activated := menu_item_row(Label, Icon, "", Config.Disabled, !Config.NoChevron, Style, loc)
	if menu_ctx.Depth >= MAX_MENU_DEPTH do return false

	lvl := menu_ctx.Depth - 1
	hovered := !Config.Disabled && ui.Hovered(row_id)
	key_open := !Config.Disabled && ui.Focused(row_id) && ui.KeyPressed(.Right)
	if hovered || activated || key_open {
		if menu_ctx.OpenSubs[lvl] != row_id {
			menu_ctx.OpenSubs[lvl] = row_id
			clear_subs_from(lvl + 1)
			if key_open || (activated && !ui.Clicked(row_id)) {
				menu_ctx.FocusFirstDepth = menu_ctx.Depth
				menu_ctx.JustOpened = true
			}
		}
	}

	if Config.Disabled || menu_ctx.OpenSubs[lvl] != row_id do return false

	rect := ui.ElementRect(row_id)
	offset := ui.Vec2{rect.x + rect.w + Style.SubGap, rect.y - Style.PanelPad.Top}
	min_w := Config.MinWidth.? or_else Style.MinWidth
	ui.PushId(u32(row_id))
	panel_id := ui.OpenFloating(
		ui.AnchorKind.Root,
		offset,
		{},
		{Width = {Kind = .Fit, Min = min_w}, Height = ui.Fit(), Pad = Style.PanelPad, Gap = 2, Hit = .Stop},
		Style.Panel,
		.Column,
		loc,
	)

	t := ui.Animate(f32(1), 0.12, .OutCubic, From = f32(0), Element = panel_id, Seed = u32(row_id))
	if t < 0.9999 {
		scale := 0.96 + 0.04 * t
		ui.SetTransform(panel_id, Offset = {(1 - t) * -6, 0}, Scale = {scale, scale}, Origin = {0, 0}, Opacity = t)
	}

	push_menu_level(panel_id, row_id, Style)
	return true
}

@(private="file")
open_menu_popup :: proc(
	Trigger:   ui.ElementId,
	Activated: bool,
	Hovered:   bool,
	KeyOpen:   bool,
	Config:    MenuButtonConfig,
	Style:     ^MenuStyle,
	loc := #caller_location,
) -> bool {
	if Trigger == 0 do return false

	if menu_ctx.OpenTrigger != 0 && !ui.IsPopupVisible(menu_ctx.OpenTrigger) {
		menu_ctx.OpenTrigger = 0
	}

	// Hovering another top-level menu button while one is already open switches menus automatically.
	hover_switch := menu_ctx.Depth == 0 && Hovered && ui.MouseDelta() != {} &&
		menu_ctx.OpenTrigger != 0 && menu_ctx.OpenTrigger != Trigger && ui.IsPopupVisible(menu_ctx.OpenTrigger)
	if hover_switch {
		ui.HidePopup(menu_ctx.OpenTrigger)
		ui.ShowPopup(Trigger)
		menu_ctx.OpenTrigger = Trigger
		menu_ctx.FocusFirstDepth = -1
		menu_ctx.JustOpened = false
		clear_subs_from(0)
	} else if Activated {
		if ui.IsPopupVisible(Trigger) {
			ui.HidePopup(Trigger)
			if menu_ctx.OpenTrigger == Trigger do menu_ctx.OpenTrigger = 0
			menu_ctx.FocusFirstDepth = -1
			clear_subs_from(0)
		} else {
			if menu_ctx.Depth == 0 && menu_ctx.OpenTrigger != 0 && ui.IsPopupVisible(menu_ctx.OpenTrigger) {
				ui.HidePopup(menu_ctx.OpenTrigger)
			}
			ui.ShowPopup(Trigger)
			if menu_ctx.Depth == 0 do menu_ctx.OpenTrigger = Trigger
			menu_ctx.FocusFirstDepth = 0 if KeyOpen else -1
			menu_ctx.JustOpened = KeyOpen
			clear_subs_from(0)
		}
	}

	if !ui.IsPopupVisible(Trigger) do return false

	rect := ui.ElementRect(Trigger)
	gap := Style.PanelGap
	offset, pivot: ui.Vec2
	#partial switch Config.Placement {
	case .Bottom: offset, pivot = {rect.x, rect.y + rect.h + gap}, {0, 0}
	case .Top:    offset, pivot = {rect.x, rect.y - gap},          {0, 1}
	case .Right:  offset, pivot = {rect.x + rect.w + gap, rect.y}, {0, 0}
	case .Left:   offset, pivot = {rect.x - gap, rect.y},          {1, 0}
	}

	min_w := Config.MinWidth.? or_else max(Style.MinWidth, rect.w)
	ui.PushId(u32(Trigger))
	if !ui.OpenPopup(
		Trigger,
		ui.AnchorKind.Root,
		offset,
		pivot,
		{Width = {Kind = .Fit, Min = min_w}, Height = ui.Fit(), Pad = Style.PanelPad, Gap = 2, Hit = .Stop},
		Style.Panel,
		.Column,
		loc,
	) {
		ui.PopId()
		return false
	}

	panel_id := ui.LastId()
	menu_ctx.Trigger = Trigger
	menu_ctx.Depth = 0
	push_menu_level(panel_id, 0, Style)
	return true
}

@(private="file")
close_menu :: proc(Open: bool) {
	if !Open do return
	pop_menu_level()
	if menu_ctx.Depth == 0 {
		menu_ctx.Trigger = 0
		menu_ctx.FocusFirstDepth = -1
		menu_ctx.JustOpened = false
	}
	ui.CloseNode()
	ui.PopId()
}

// menu_item_row renders one menu entry row (optional icon, label, optional shortcut or submenu
// chevron) and reports its element id and whether it was activated.
@(private="file")
menu_item_row :: proc(
	Label:     string,
	Icon:      ui.Icon,
	Shortcut:  string,
	Disabled:  bool,
	IsSubMenu: bool,
	Style:     ^MenuStyle,
	loc := #caller_location,
) -> (row_id: ui.ElementId, activated: bool) {
	depth := menu_ctx.Depth - 1

	if widget_box({Width = {Kind = .Fit, Grow = 1}, Height = ui.Fit(), Pad = Style.ItemPad, Gap = Style.ItemGap, Align = .Center}, Disabled, loc = loc) {
		row_id = ui.LastId()
		if !Disabled && depth >= 0 {
			lvl := &menu_ctx.Level[depth]
			if lvl.ItemCount < MAX_MENU_ITEMS {
				lvl.Items[lvl.ItemCount] = row_id
				lvl.ItemCount += 1
			}
			if menu_ctx.FocusFirstDepth == depth {
				ui.RequestFocus(row_id, ShowRing = true)
				menu_ctx.FocusFirstDepth = -1
			}
		}

		state := widget_state(row_id, Disabled)
		if IsSubMenu && depth >= 0 && menu_ctx.OpenSubs[depth] == row_id && state == .Default {
			state = .Hovered
		}
		ui.SetStyle(row_id, ui.Animate(Style.Item[state], ANIM_FAST, Element = row_id))
		widget_cursor(row_id, Disabled)

		if Icon != .Unknown {
			slot := Style.IconSlot
			ui.Glyph(Icon, {Width = ui.Fixed(slot), Height = ui.Fixed(slot), Hit = .Ignore}, {
				Color         = ui.Animate(Style.Icon[state], ANIM_FAST, Element = row_id),
				Size          = Style.FontSize,
				TextAlign     = .Center,
				VerticalAlign = .Center,
			})
		}

		ui.Label(Label, {Width = {Kind = .Fit, Grow = 1}, Hit = .Ignore}, {
			Color = ui.Animate(Style.Text[state], ANIM_FAST, Element = row_id),
			Font  = Style.Font,
			Size  = Style.FontSize,
		})

		if IsSubMenu {
			ui.Glyph(.ChevronRight, {Width = ui.Fixed(14), Height = ui.Fixed(14), Hit = .Ignore}, {
				Color         = ui.Animate(Style.Icon[state], ANIM_FAST, Element = row_id),
				Size          = 14,
				TextAlign     = .Center,
				VerticalAlign = .Center,
			})
		} else if len(Shortcut) > 0 {
			ui.Label(Shortcut, {Pad = {Left = 16}, Hit = .Ignore}, {
				Color = ui.Animate(Style.Shortcut[state], ANIM_FAST, Element = row_id),
				Font  = Style.Font,
				Size  = max(Style.FontSize - 2, 10),
			})
		}

		if !Disabled {
			activated = ui.Clicked(row_id) || (!menu_ctx.JustOpened && ui.Focused(row_id) && (ui.KeyPressed(.Enter) || ui.KeyPressed(.Space)))
		}
	}
	return
}
