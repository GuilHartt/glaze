package ui

// PopupFlag is one behavior an open popup can have.
PopupFlag :: enum u8 {
	TrapFocus,
	CloseOnOutside,
	CloseOnEscape,
	RestoreFocus,
}

// PopupFlags is the set of behaviors an open popup has.
PopupFlags :: bit_set[PopupFlag]

// PopupEntry is one open popup: the element that opened it, its behaviors, the focus to give back and
// the node it drew last frame.
@(private)
PopupEntry :: struct {
	id:    ElementId,
	flags: PopupFlags,
	focus: ElementId,
	node:  ElementId,
}

// ShowPopup shows the popup for `Element`, which is the element that triggers it. Showing one that is
// already visible only updates its behaviors. An `Element` of 0 targets the last element declared.
ShowPopup :: proc(Element: ElementId = 0, Flags: PopupFlags = {.TrapFocus, .CloseOnOutside, .CloseOnEscape, .RestoreFocus}) {
	id := target_id(Element)
	if id == 0 do return
	if p := popup_find(id); p != nil {
		p.flags = Flags
		return
	}
	append(&state.popups, PopupEntry{
		id = id,
		flags = Flags,
		focus = state.focus_id if state.focus_id != 0 else id,
	})
	if .TrapFocus in Flags do state.focus_id = 0
}

// HidePopup hides the popup for `Element` and gives the focus back to the element that opened it.
// An `Element` of 0 hides the topmost visible popup.
HidePopup :: proc(Element: ElementId = 0) {
	if Element == 0 {
		if top := popup_top(); top != nil do popup_close(top.id, true)
		return
	}
	popup_close(Element, true)
}

// IsPopupVisible reports whether the popup for `Element` is currently visible. An `Element` of 0
// targets the last element declared.
IsPopupVisible :: proc(Element: ElementId = 0) -> bool {
	return popup_find(target_id(Element)) != nil
}

// Popup opens the floating node of the visible popup for `Element`, as `if Popup(...) { ... }`,
// anchored like `Floating`, and closes it at the end of the block. An `Element` of 0 targets the last
// element declared. A widget that owns the popup itself opens it with `OpenPopup`, and carries the
// deferral its own way.
@(require_results, deferred_out = popup_end)
Popup :: proc(
	Element:   ElementId = 0,
	Anchor:    Anchor = AnchorKind.Parent,
	Offset:    Vec2 = {},
	Pivot:     Vec2 = {},
	Config:    ContainerConfig = {},
	Style:     BoxStyle = {},
	Direction: Direction = .Column,
	loc := #caller_location,
) -> bool {
	return OpenPopup(Element, Anchor, Offset, Pivot, Config, Style, Direction, loc)
}

// OpenPopup opens the floating node of the visible popup for `Element` without closing it, and
// reports whether it opened. It is what a widget uses to build its own popup, pairing it with
// `CloseNode` when it returns true. An `Element` of 0 targets the last element declared.
OpenPopup :: proc(
	Element:   ElementId = 0,
	Anchor:    Anchor = AnchorKind.Parent,
	Offset:    Vec2 = {},
	Pivot:     Vec2 = {},
	Config:    ContainerConfig = {},
	Style:     BoxStyle = {},
	Direction: Direction = .Column,
	loc := #caller_location,
) -> bool {
	p := popup_find(target_id(Element))
	if p == nil do return false
	p.node = OpenFloating(Anchor, Offset, Pivot, Config, Style, Direction, loc)
	pop := Spring(f32(1), Stiffness = 400, Damping = 26, From = f32(0), Element = p.node)
	alpha := Animate(f32(1), 0.15, .OutQuad, From = f32(0), Element = p.node)
	if abs(1 - pop) > 1e-4 || alpha < 0.9999 {
		scale := 0.90 + 0.10 * pop
		SetTransform(p.node, Offset = {0, (1 - pop) * -10}, Scale = {scale, scale}, Origin = {0.5, 0}, Opacity = alpha)
	}
	return true
}

// popup_end closes the node `Popup` opened, skipping the close when the popup was not open.
@(private)
popup_end :: proc(Open: bool) {
	if Open do CloseNode()
}

// popup_find returns the open popup for `Id`, or nil.
@(private)
popup_find :: proc(Id: ElementId) -> ^PopupEntry {
	for &p in state.popups {
		if p.id == Id do return &p
	}
	return nil
}

// popup_top returns the last popup opened, which is the one on top, or nil.
@(private)
popup_top :: proc() -> ^PopupEntry {
	if len(state.popups) == 0 do return nil
	return &state.popups[len(state.popups)-1]
}

// popup_close removes `Id` and, when asked, gives the focus back to the element that opened it.
@(private)
popup_close :: proc(Id: ElementId, Restore: bool) {
	for &p, i in state.popups {
		if p.id != Id do continue
		if Restore && .RestoreFocus in p.flags && p.focus != 0 && node_of(p.focus) != NO_NODE {
			state.focus_id = p.focus
		} else if state.focus_id != 0 {
			if n := node_of(p.node); n != NO_NODE {
				if j := node_of(state.focus_id); j != NO_NODE && j >= n && j < state.nodes[n].subtree_end {
					state.focus_id = 0
				}
			}
		}
		ordered_remove(&state.popups, i)
		return
	}
}

// popup_focus_range returns the node range the top popup confines the focus to, and whether it traps
// it. Without a trapped popup it is the whole tree.
@(private)
popup_focus_range :: proc() -> (Lo, Hi: u32, Trapped: bool) {
	Lo, Hi = 0, u32(len(state.nodes))
	top := popup_top()
	if top == nil || .TrapFocus not_in top.flags do return
	if i := node_of(top.node); i != NO_NODE {
		return i, state.nodes[i].subtree_end, true
	}
	return
}

// popup_contains reports whether `Id` is inside the top popup.
@(private)
popup_contains :: proc(Id: ElementId) -> bool {
	if Id == 0 do return false
	top := popup_top()
	if top == nil do return false
	i := node_of(top.node)
	if i == NO_NODE do return false
	j := node_of(Id)
	return j != NO_NODE && j >= i && j < state.nodes[i].subtree_end
}

// popup_hit reports whether `Pos` lies on the top popup.
@(private)
popup_hit :: proc(Pos: Vec2) -> bool {
	top := popup_top()
	if top == nil do return false
	i := node_of(top.node)
	return i != NO_NODE && pointer_on(&state.nodes[i], Pos)
}

// popup_outside closes the top popup when a left press lands outside it, unless it lands on the
// element that opened the popup.
@(private)
popup_outside :: proc() {
	if !MousePressed(.Left) do return
	top := popup_top()
	if top == nil || .CloseOnOutside not_in top.flags do return
	if state.press_ids[.Left] == top.id do return
	if popup_contains(state.press_ids[.Left]) || popup_hit(MousePos()) do return
	popup_close(top.id, false)
	state.popup_dismissed_mouse = true
}

// popup_escape closes the top popup on Escape.
@(private)
popup_escape :: proc() {
	if !KeyPressed(.Escape) do return
	top := popup_top()
	if top != nil && .CloseOnEscape in top.flags {
		popup_close(top.id, true)
		state.popup_dismissed_key = true
	}
}