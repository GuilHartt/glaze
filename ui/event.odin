package ui

// HitMode is how an element answers the pointer. `Ignore` hides it and its subtree, `Pass`
// observes but never owns, `Stop` owns the whole box, and `Auto` owns when no `Stop` is above.
HitMode :: enum u8 {
	Auto,
	Stop,
	Pass,
	Ignore,
}

// target_id resolves the target of an interaction query: `id` when given, or the last element
// declared, leaf or container, when 0.
@(private)
target_id :: #force_inline proc(id: ElementId) -> ElementId {
	if id != 0 do return id
	return LastId()
}

// Hovered reports whether `Element` is under the pointer, either itself or through one of its
// children, as it was drawn last frame. An `Element` of 0 targets the last element declared.
Hovered :: proc(Element: ElementId = 0) -> bool {
	Target := target_id(Element)
	for id in state.hover_ids {
		if id == Target do return true
	}
	return false
}

// HoveredId returns the element that owns the hover: the nearest `Stop` or non-`Pass` in the
// chain, or 0 when only pass-through surfaces are under the pointer. Unlike `Hovered`, it
// needs no id.
HoveredId :: proc() -> ElementId {
	return state.hover_owner
}

// Pressed reports whether `Element` took `Button` and has not been released, even when the pointer
// has moved away. A press the scroll bar took answers none, so dragging a bar never reads as a press
// on the content of the box it belongs to. An `Element` of 0 targets the last element declared.
Pressed :: proc(Element: ElementId = 0, Button: MouseButton = .Left) -> bool {
	if state.drag.id != 0 && Button == .Left do return false
	return state.press_ids[Button] != 0 && target_id(Element) == state.press_ids[Button]
}

// PressedId returns the element that owns `Button`'s press, or 0 when none does. Unlike
// `Pressed`, it needs no id.
PressedId :: proc(Button: MouseButton = .Left) -> ElementId {
	return state.press_ids[Button]
}

// press_owner returns the element that owns a held press, or 0 when every button is free.
@(private)
press_owner :: proc() -> ElementId {
	for b in MouseButton do if state.press_ids[b] != 0 do return state.press_ids[b]
	return 0
}

// Clicked reports whether `Element` was pressed and released in the same place this frame with
// `Button`. A click the scroll bar took answers none, matching `Pressed`. An `Element` of 0 targets
// the last element declared.
Clicked :: proc(Element: ElementId = 0, Button: MouseButton = .Left) -> bool {
	if state.drag.id != 0 && Button == .Left do return false
	return state.click_ids[Button] != 0 && target_id(Element) == state.click_ids[Button]
}

// ClickedId returns the element `Button` clicked this frame, or 0 when no click landed. Unlike
// `Clicked`, it needs no id.
ClickedId :: proc(Button: MouseButton = .Left) -> ElementId {
	return state.click_ids[Button]
}

// DoubleClicked reports whether `Element` took two clicks in a row with `Button` this frame. An
// `Element` of 0 targets the last element declared.
DoubleClicked :: proc(Element: ElementId = 0, Button: MouseButton = .Left) -> bool {
	return ClickCount(Element, Button) == 2
}

// ClickCount reports how many clicks in a row `Element` took this frame, or 0 when no click landed
// there. An `Element` of 0 targets the last element declared.
ClickCount :: proc(Element: ElementId = 0, Button: MouseButton = .Left) -> int {
	if state.click_ids[Button] == 0 || state.click_ids[Button] != target_id(Element) do return 0
	return int(state.clicks[Button].count)
}

// Focused reports whether `Element` owns the keyboard focus. An `Element` of 0 targets the last element
// declared.
Focused :: proc(Element: ElementId = 0) -> bool {
	return state.focus_id != 0 && target_id(Element) == state.focus_id
}

// FocusedId returns the element that owns the keyboard focus, or 0 when none does. Unlike
// `Focused`, it needs no id.
FocusedId :: proc() -> ElementId {
	return state.focus_id
}

// RequestFocus moves the keyboard focus to `Element`. An `Element` of 0 targets the last element
// declared, matching the interaction queries. Pass `ShowRing = true` when moving focus in response
// to keyboard navigation so the focus ring appears in `FocusMode.Keyboard`.
RequestFocus :: proc(Element: ElementId = 0, ShowRing := false) {
	state.focus_id = target_id(Element)
	if ShowRing && state.focus_id != 0 do state.focus_visible = true
}

// FocusVisible reports whether the focus ring is visible for the currently focused element.
FocusVisible :: proc() -> bool {
	if state.focus_id == 0 do return false
	switch focus_style.Mode {
	case .Keyboard: return state.focus_visible
	case .Always:   return true
	case .Never:    return false
	}
	return false
}

// ClearFocus drops the keyboard focus, so no element owns it.
ClearFocus :: proc() {
	state.focus_id = 0
	state.focus_visible = false
}

// ClaimTab makes `Element` keep a plain Tab as input instead of letting it move the focus, until the
// next frame. Shift+Tab and Ctrl+Tab still walk, so the claim never traps the focus. An `Element` of
// 0 targets the last element declared.
ClaimTab :: proc(Element: ElementId = 0) {
	state.tab_claim = target_id(Element)
}

// Capture tracks per-frame input ownership claims raised by widgets or custom controls.
@(private)
Capture :: struct {
	mouse:    bool,
	keyboard: bool,
	text:     bool,
}

// CaptureMouse marks pointer input as owned by the UI for the current frame.
CaptureMouse :: proc() {
	state.cur_capture.mouse = true
}

// CaptureKeyboard marks keyboard input as owned by the UI for the current frame.
CaptureKeyboard :: proc() {
	state.cur_capture.keyboard = true
}

// CaptureTextInput marks text and keyboard input as owned by the UI for the current frame.
// Text-editing widgets call this while focused so hosts can block hotkeys and enable IME.
CaptureTextInput :: proc() {
	state.cur_capture.text = true
	state.cur_capture.keyboard = true
}

// WantCaptureMouse reports whether the UI owns pointer input (hovering a UI surface, holding or
// releasing a UI press, dragging a scrollbar or payload, an open/dismissed popup, or an explicit
// `CaptureMouse`). Games and editors should ignore mouse input over the world while true.
WantCaptureMouse :: proc() -> bool {
	if state.cur_capture.mouse || (state.in_frame && state.prev_capture.mouse) do return true
	return state.hover_owner != 0 || press_owner() != 0 || state.press_released ||
		state.drag.id != 0 || state.drag_drop.active ||
		len(state.popups) > 0 || state.popup_dismissed_mouse
}

// WantCaptureKeyboard reports whether the UI owns keyboard input (an active text field, keyboard
// focus navigation, an open/dismissed popup, or an explicit `CaptureKeyboard`). Games and editors
// should ignore movement keys and hotkeys while true.
WantCaptureKeyboard :: proc() -> bool {
	if state.cur_capture.keyboard || (state.in_frame && state.prev_capture.keyboard) do return true
	return state.focus_visible || len(state.popups) > 0 || state.popup_dismissed_key
}

// WantTextInput reports whether a focused text-editing widget is currently consuming typed input,
// for suppressing character hotkeys or toggling platform IME / on-screen keyboards.
WantTextInput :: proc() -> bool {
	return state.cur_capture.text || (state.in_frame && state.prev_capture.text)
}

// Activated reports whether `Element` was clicked or, while focused, activated by Enter or Space.
// It is the one test a button needs. An `Element` of 0 targets the last element declared.
Activated :: proc(Element: ElementId = 0, Button: MouseButton = .Left) -> bool {
	if Clicked(Element, Button) do return true
	return Focused(Element) && (KeyPressed(.Enter) || KeyPressed(.Space))
}

// pointer_on reports whether the pointer is over `N`: inside its rect and inside the clip it
// was drawn with.
@(private)
pointer_on :: #force_inline proc "contextless" (N: ^Node, Pos: Vec2) -> bool {
	return RectContains(N.rect, Pos) && RectContains(N.clip, Pos)
}

// topmost_in returns the last node in `Lo`..`Hi` under `Pos`, skipping `Ignore` subtrees and
// nested floating layers, or NO_NODE when nothing there contains the pointer.
@(private)
topmost_in :: proc(Lo, Hi: u32, Pos: Vec2) -> u32 #no_bounds_check {
	skip := Lo
	target := NO_NODE
	for i := Lo; i < Hi; i += 1 {
		if i < skip do continue
		n := &state.nodes[i]
		if n.floating || n.config.Hit == .Ignore {
			skip = n.subtree_end
			continue
		}
		if pointer_on(n, Pos) do target = i
	}
	return target
}

// hit_target returns the topmost node under `Pos`. A floating layer that contains the pointer
// is tested first, in reverse declaration order, and the flow tree is the fallback.
@(private)
hit_target :: proc(Pos: Vec2) -> u32 #no_bounds_check {
	#reverse for &f in state.floats {
		n := &state.nodes[f.node]
		if n.config.Hit == .Ignore do continue
		if !pointer_on(n, Pos) do continue
		if target := topmost_in(f.node + 1, n.subtree_end, Pos); target != NO_NODE {
			return target
		}
		return f.node
	}
	return topmost_in(0, u32(len(state.nodes)), Pos)
}

// resolve_hover fills `state.hover_ids` with the target and its ancestors, topmost first, and
// returns the owner: the nearest `Stop` on that chain, or the nearest node that is not `Pass`.
// A floating layer roots its own chain, so the flow it was declared in stays out.
@(private)
resolve_hover :: proc(Target: u32) -> ElementId #no_bounds_check {
	clear(&state.hover_ids)
	if Target == NO_NODE do return 0

	stop, weak: ElementId
	i := Target
	for {
		n := &state.nodes[i]
		append(&state.hover_ids, n.id)
		if stop == 0 && n.config.Hit == .Stop do stop = n.id
		if weak == 0 && n.config.Hit != .Pass do weak = n.id
		if n.floating do break

		i = state.prev[i].parent
		if i == NO_NODE do break
	}

	return stop if stop != 0 else weak
}

// set_hover points the chain at one element, which is what the scroll bar does when it takes
// the pointer from the content underneath.
@(private)
set_hover :: proc(i: u32) #no_bounds_check {
	clear(&state.hover_ids)
	append(&state.hover_ids, state.nodes[i].id)
	state.hover_owner = state.nodes[i].id
}

// Click is the last click of one button: the element it hit, when, where, and how many in a
// row landed there.
@(private)
Click :: struct {
	id:    ElementId,
	count: u8,
	pos:   Vec2,
	time:  f32,
}

// record_click updates the click track of `Button` with a click on `Element`, counting a sequence
// when two clicks land close in time and place.
@(private)
record_click :: proc(Button: MouseButton, Element: ElementId) {
	// Two clicks on the same element within this time and distance are one sequence.
	TIME :: 0.30
	SLOP :: 6

	click := &state.clicks[Button]
	pos := MousePos()
	delta := pos - click.pos
	dist := delta.x * delta.x + delta.y * delta.y
	if click.id == Element && time.Total - click.time <= TIME && dist <= SLOP * SLOP {
		click.count += 1
	} else {
		click.count = 1
	}

	click.id = Element
	click.time = time.Total
	click.pos = pos
}

// event_begin turns the pointer and the button edges into the hover chain and the press
// owner of each button. The chain is the element under the pointer and its ancestors, so a
// container knows the pointer is inside it; the owner answers for a press.
@(private)
event_begin :: proc() #no_bounds_check {
	pos := MousePos()
	owner := resolve_hover(hit_target(pos))
	state.hover_owner = owner

	for button in MouseButton {
		if MousePressed(button) {
			state.press_ids[button] = owner
			state.press_pos[button] = pos
		}

		state.click_ids[button] = 0
		if MouseReleased(button) {
			pressed := state.press_ids[button]
			if pressed != 0 {
				state.press_released = true
				if pressed == owner {
					state.click_ids[button] = pressed
					record_click(button, pressed)
				}
			}
			state.press_ids[button] = 0
		}
	}

	popup_outside()
}

// next_focus returns the next focusable element after `Current` in declaration order, or 0
// when none exists. `Back` walks the order backwards, and the walk wraps around.
@(private)
next_focus :: proc(Current: ElementId, Back: bool, Lo, Hi: u32) -> ElementId {
	if Lo >= Hi do return 0
	lo, hi := int(Lo), int(Hi)

	start := hi - 1 if Back else lo
	for &n, i in state.nodes[lo:hi] {
		if n.id == Current {
			start = lo + i - 1 if Back else lo + i + 1
			break
		}
	}

	step := -1 if Back else 1
	for _ in 0 ..< hi - lo {
		if start < lo do start = hi - 1
		if start >= hi do start = lo
		if state.nodes[start].config.Focusable do return state.nodes[start].id
		start += step
	}

	return 0
}

// DEFAULT_FOCUS is how the ring paints until the host sets its own.
@(private="file")
DEFAULT_FOCUS :: FocusStyle{Color = {255, 255, 255, 90}, Width = 1, Gap = 1}

// focus_style is how the ring around the focused element paints.
@(private)
focus_style: FocusStyle = DEFAULT_FOCUS

// SetFocusStyle replaces the ring around the focused element. Without a style it goes back to the
// default one.
SetFocusStyle :: proc(Style: FocusStyle = DEFAULT_FOCUS) {
	if Style.Width < 0 || Style.Gap < 0 {
		report("ui: focus ring width and gap cannot be negative")
		return
	}
	focus_style = Style
}

// CurrentFocusStyle returns the ring around the focused element.
CurrentFocusStyle :: proc() -> FocusStyle {
	return focus_style
}

// focus_target returns the nearest focusable ancestor of node `i`, itself included, so a press on a
// row inside a focusable group focuses the group. It answers 0 when the chain holds nothing that
// takes the focus.
@(private="file")
focus_target :: proc(Index: u32) -> ElementId #no_bounds_check {
	i := Index
	for i != NO_NODE {
		if int(i) >= len(state.prev) do return 0
		if state.nodes[i].config.Focusable do return state.nodes[i].id
		i = state.prev[i].parent
	}
	return 0
}

// focus_begin takes the focus for a left press on a focusable element or inside one, clears it on a
// press anywhere else, and moves it with Tab. Shift+Tab walks back, a plain Tab walks unless the
// focused element claimed it, and Ctrl+Tab is the escape of a claiming element, so every other
// element leaves Ctrl+Tab to its widget.
@(private)
focus_begin :: proc() {
	Lo, Hi, Trapped := popup_focus_range()
	if Trapped && state.focus_id != 0 && !popup_contains(state.focus_id) {
		state.focus_id = 0
	}
	if MousePressed(.Left) {
		state.focus_visible = false
		if !Trapped {
			state.focus_id = focus_target(node_of(state.press_ids[.Left]))
		} else if popup_contains(state.press_ids[.Left]) || popup_hit(MousePos()) {
			target := focus_target(node_of(state.press_ids[.Left]))
			state.focus_id = target if popup_contains(target) else 0
		}
	}

	if !KeyPressed(.Tab) do return

	claimed := state.focus_id != 0 && state.tab_claim == state.focus_id
	ctrl, shift := ModifierDown(.Ctrl), ModifierDown(.Shift)
	if shift {
		if ctrl do return
	} else if claimed != ctrl {
		return
	}
	state.focus_id = next_focus(state.focus_id, shift, Lo, Hi)
	state.focus_visible = state.focus_id != 0
}

// PAYLOAD_MAX is the largest drag payload that travels inline, in bytes. Larger data goes by a
// handle in the payload.
@(private)
PAYLOAD_MAX :: 256

// DRAG_THRESHOLD is how far the pointer moves before a press becomes a drag, in layout units.
@(private)
DRAG_THRESHOLD :: 6

// DragDrop is the item being carried between a source and a target, with the payload the source
// set.
@(private)
DragDrop :: struct {
	source:    ElementId,
	button:    MouseButton,
	type:      typeid,
	data:      [PAYLOAD_MAX]u8,
	size:      int,
	active:    bool,
	delivered: bool,
}

// Dragging reports whether `Element` is the active drag source with `Button`: the press started there
// and the pointer moved past the threshold. 0 is the last element declared.
Dragging :: proc(Element: ElementId = 0, Button: MouseButton = .Left) -> bool {
	source := target_id(Element)
	dd := &state.drag_drop

	if !dd.active {
		if state.press_ids[Button] != source do return false
		pos := MousePos()
		delta := pos - state.press_pos[Button]
		if delta.x * delta.x + delta.y * delta.y <= DRAG_THRESHOLD * DRAG_THRESHOLD do return false
		dd^ = {source = source, button = Button, active = true}
	}

	return dd.source == source && dd.button == Button && !MouseReleased(Button)
}

// SetDragDropPayload copies `Data` into the drag. Its type is `T`, which the target asks for.
SetDragDropPayload :: proc(Data: ^$T) {
	dd := &state.drag_drop
	if !dd.active do return
	if Data == nil {
		report("ui: drag drop payload without data")
		return
	}
	if size_of(T) > PAYLOAD_MAX {
		report("ui: drag drop payload larger than PAYLOAD_MAX")
		return
	}
	copy(dd.data[:], ([^]u8)(Data)[:size_of(T)])
	dd.type = typeid_of(T)
	dd.size = size_of(T)
}

// DragTarget reports whether a drag of `T` is over `Element`, so a widget can highlight the drop
// area. 0 is the last element declared.
DragTarget :: proc(T: typeid, Element: ElementId = 0) -> bool {
	dd := &state.drag_drop
	return dd.active && dd.type == T && Hovered(target_id(Element))
}

// AcceptDragDropPayload returns the payload once a drag of `T` is released over `Element`, and marks
// it delivered, so only one target takes it. 0 is the last element declared.
AcceptDragDropPayload :: proc($T: typeid, Element: ElementId = 0) -> (Data: ^T, ok: bool) {
	dd := &state.drag_drop
	if !dd.active || dd.delivered do return
	if !MouseReleased(dd.button) do return
	if !Hovered(target_id(Element)) do return
	if dd.type != typeid_of(T) do return
	dd.delivered = true
	return (^T)(&dd.data[0]), true
}

// drag_drop_end clears the drag once the button is up, after the targets had their frame.
@(private)
drag_drop_end :: proc() {
	if state.drag_drop.active && !MouseDown(state.drag_drop.button) {
		state.drag_drop = {}
	}
}
