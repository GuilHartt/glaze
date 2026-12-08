package ui

import "base:runtime"
import "core:fmt"

// ElementId is the stable key an element is declared under. In the queries, 0 targets the last
// element declared.
ElementId :: distinct u32

// ElementConfig is how an element is sized and painted into its box, and how it answers the
// pointer and the keyboard. `Hit` decides whether the element is seen, observes or owns the
// press; `Focusable` lets Tab and a click give it the focus.
ElementConfig :: struct {
	Width:     Sizing,
	Height:    Sizing,
	Pad:       Edges,
	Clip:      bool,
	Hit:       HitMode,
	Focusable: bool,
}

// ContainerConfig is how a container places its children: the element config it shares with
// every leaf, plus the gap between children, their alignment and the scrolling.
ContainerConfig :: struct {
	using base: ElementConfig,
	Gap:        f32,
	Justify:    Justify,
	Align:      Align,
	Scroll:     Scroll,
}

// NO_NODE marks a scope that carries no node, which is what PushId opens.
@(private) NO_NODE :: max(u32)

// Scope is one level of the id stack: the seed new ids derive from and the node it belongs to,
// which is NO_NODE for a PushId.
@(private)
Scope :: struct {
	id:   ElementId,
	node: u32,
}

// ErrorProc receives a message when the library detects a misuse it can recover from, such as
// an unbalanced PushId or a duplicate element id.
ErrorProc :: #type proc(Message: string, User: rawptr)

@(private="file")
error_proc: ErrorProc

@(private="file")
error_user: rawptr

// BindError installs the callback that receives those messages. A build with asserts keeps the
// debugger trap, and a build without them writes to stderr when no callback is bound.
BindError :: proc(Fn: ErrorProc, User: rawptr = nil) {
	error_proc = Fn
	error_user = User
}

// report sends one misuse message to the callback. A build with asserts traps, so the mistake
// is not lost in a log nobody reads; a build without them only reports.
@(private)
report :: proc(Message: string) {
	if error_proc != nil {
		error_proc(Message, error_user)
	}

	when ODIN_DISABLE_ASSERT {
		if error_proc == nil do report_stderr(Message)
	} else {
		assert(false, string(Message))
	}
}

// report_stderr writes a misuse message to stderr when no callback is bound.
@(private="file")
report_stderr :: proc(Message: string) {
	fmt.eprintln("ui:", Message)
}

// Screen holds the framebuffer and the scales a frame maps through: `framebuffer`
// is in physical pixels, `dpi` is the platform scale, and `ui` is the app zoom.
@(private)
Screen :: struct {
	framebuffer: Vec2,
	dpi:         f32,
	ui:          f32,
}

@(private)
State :: struct {
	// Frame & viewport
	screen:                Screen,
	frame:                 u32,
	in_frame:              bool,
	animating:             bool,
	cursor:                CursorIcon,

	// Pointer, clicks & capture
	clicks:                [MouseButton]Click,
	hover_ids:             [dynamic]ElementId,
	hover_owner:           ElementId,
	press_ids:             [MouseButton]ElementId,
	press_pos:             [MouseButton]Vec2,
	click_ids:             [MouseButton]ElementId,
	press_released:        bool,
	cur_capture:           Capture,
	prev_capture:          Capture,

	// Focus, scrolling & drag-and-drop
	focus_id:              ElementId,
	focus_visible:         bool,
	tab_claim:             ElementId,
	drag:                  ScrollDrag,
	drag_drop:             DragDrop,

	// Popups & persistent storage
	popups:                [dynamic]PopupEntry,
	popup_dismissed_mouse: bool,
	popup_dismissed_key:   bool,
	storage:               StorageTable,

	// Published previous-frame layout (O(1) lookup via prev_index)
	prev:                  [dynamic]Placement,
	prev_index:            map[ElementId]u32,

	// Current-frame tree, sparse payloads & layout scratch
	nodes:                 [dynamic]Node,
	node_index:            map[ElementId]u32,
	scopes:                [dynamic]Scope,
	last_id:               ElementId,
	floats:                [dynamic]Float,
	transforms:            [dynamic]NodeTransform,
	texts:                 [dynamic]TextContent,
	images:                [dynamic]ImageContent,
	customs:               [dynamic]CustomContent,
	flexes:                [dynamic]Flex,
	bars:                  [dynamic]ScrollbarStyle,
	user_data:             [dynamic]u8,
}

@(private)
state: State = {screen = {dpi = 1, ui = 1}}

// effective_scale returns the framebuffer pixels per layout unit.
@(private)
effective_scale :: #force_inline proc "contextless" () -> f32 {
	return state.screen.dpi * state.screen.ui
}

// viewport_size returns the surface the UI lays out into, in layout units.
@(private)
viewport_size :: #force_inline proc "contextless" () -> Vec2 {
	return state.screen.framebuffer / effective_scale()
}

// AddFramebufferSize feeds the size of the framebuffer, in physical pixels. Call it
// once per frame, before Begin.
AddFramebufferSize :: proc(Size: Vec2) {
	state.screen.framebuffer = Size
}

// AddDpiScale feeds the platform scale, in physical pixels per screen pixel. Call it
// once per frame, before Begin.
AddDpiScale :: proc(Scale: f32) {
	if Scale <= 0 {
		report("ui: DPI scale must be positive")
		return
	}
	state.screen.dpi = Scale
}

// SetUiScale sets the zoom of the whole UI, where 1 is the platform size.
SetUiScale :: proc(Scale: f32) {
	if Scale <= 0 {
		report("ui: UI scale must be positive")
		return
	}
	state.screen.ui = Scale
}

// ViewportSize returns the surface the UI is laid out into, in layout units.
ViewportSize :: proc() -> Vec2 {
	return viewport_size()
}

// FrameCount returns how many frames have started since the program launched.
FrameCount :: proc() -> u32 {
	return state.frame
}

// Begin starts a new frame: it feeds the input, clears the node array and opens an implicit
// root node sized to the viewport. Must be paired with End.
Begin :: proc() {
	state.frame += 1
	state.animating = false
	state.prev_capture = state.cur_capture
	state.cur_capture = {}
	state.in_frame = true
	state.press_released = false
	state.popup_dismissed_mouse = false
	state.popup_dismissed_key = false
	event_begin()
	scrollbar_update()
	focus_begin()
	scroll_update()
	clear(&state.nodes)
	clear(&state.node_index)
	clear(&state.scopes)
	state.last_id = 0
	clear(&state.floats)
	clear(&state.transforms)
	clear(&state.texts)
	clear(&state.images)
	clear(&state.customs)
	clear(&state.bars)
	clear(&state.user_data)
	label_purge()
	storage_purge()
	if press_owner() == 0 do state.cursor = .Arrow
	append(&state.scopes, Scope{id = ROOT_SEED, node = NO_NODE})
	size := viewport_size()
	OpenNode({Width = Fixed(size.x), Height = Fixed(size.y), Hit = .Pass}, {}, .Column)
}

// End finishes the frame: closes the implicit root, lays the tree out and builds the draw
// list. Each node keeps the rect and the clip it was drawn with, so widgets declared in this
// frame can query the geometry of it. Must be paired with Begin.
End :: proc() {
	if len(state.scopes) != 2 || state.scopes[1].node == NO_NODE {
		report("ui: unbalanced OpenNode/CloseNode, or an open PushId, at End")
	}
	CloseNode()
	draw_begin_frame()
	layout()
	draw_build()
	drag_drop_end()
	popup_escape()
	if state.drag.id != 0 && MouseReleased(.Left) do state.press_released = true
	input_end_frame()
	if !MouseDown(.Left) && !MouseReleased(.Left) do state.drag = {}
	state.in_frame = false
}

// OpenNode opens a new node and makes it the parent of everything declared until the matching
// CloseNode, with an id derived from its parent and the call site. A loop that declares the same call
// site many times under one parent must push an id per iteration, which is what `PushId` is for. It is
// the primitive a widget builds on: the widget opens the node and carries `deferred_none = CloseNode`
// itself, so the scope it hands the caller is the block around the widget's own call. Prefer
// Row/Column/Floating for the common cases.
OpenNode :: proc(Config: ContainerConfig = {}, Style: BoxStyle = {}, Direction: Direction = .Row, loc := #caller_location) -> ElementId {
	parent := &state.scopes[len(state.scopes)-1]
	parent_node := current_parent()
	node_id := id_mix(parent.id, site_id(loc))

	// A node inherits the bar style of the one it is declared in, so an override covers a whole subtree
	// and a node that sets nothing of its own keeps the parent's or the global one.
	bar := bar_slot(scrollbar_style)
	if parent_node != NO_NODE do bar = state.nodes[parent_node].bar

	idx := u32(len(state.nodes))
	when ODIN_DEBUG {
		if prev_idx, dup := state.node_index[node_id]; dup {
			report(fmt.tprintf("ui: duplicate element id at node %v and node %v", prev_idx, idx))
		}
	}
	state.node_index[node_id] = idx
	append(&state.nodes, Node{
		id        = node_id,
		parent    = parent_node,
		bar       = bar,
		direction = Direction,
		config    = Config,
		style     = Style,
	})
	append(&state.scopes, Scope{id = node_id, node = idx})
	state.last_id = node_id
	return node_id
}

// CloseNode pops the current node, finalizing its subtree. Calls must nest in strict LIFO order.
CloseNode :: proc() #no_bounds_check {
	if len(state.scopes) <= 1 {
		report("ui: CloseNode without a matching OpenNode")
		return
	}
	scope := pop(&state.scopes)
	if scope.node == NO_NODE {
		report("ui: CloseNode called while a PushId is open")
		return
	}
	state.nodes[scope.node].subtree_end = u32(len(state.nodes))
	state.last_id = state.nodes[scope.node].id
}

// LastId returns the id of the last element opened or closed: inside a container's block it is
// that container, and immediately after a composite widget returns it is that widget's root node.
LastId :: proc() -> ElementId #no_bounds_check {
	return state.last_id
}

// SetLastId overrides the id returned by `LastId()`, letting composite widgets point follow-up
// queries (`Clicked`, `Hovered`, `Tooltip`) at their interactive header instead of an outer wrapper.
SetLastId :: proc(Element: ElementId) #no_bounds_check {
	if Element != 0 do state.last_id = Element
}

// SetStyle replaces the style of the element `Element`, which must have been declared this frame.
// Widgets use it to pick the visual of an interaction state after opening the element.
SetStyle :: proc(Element: ElementId, Style: BoxStyle) {
	if i := node_of(Element); i != NO_NODE {
		state.nodes[i].style = Style
	} else {
		report("ui: SetStyle without a matching element")
	}
}

// SetScrollbar overrides `Style` for one element. It reaches that element and every descendant that has
// no override of its own, so a band of chrome can carry a thin bar while the rest of the frame keeps the
// global one. The bar of an element is sized and drawn from the style it ends up with.
SetScrollbar :: proc(Element: ElementId, Style: ScrollbarStyle) {
	if i := node_of(Element); i != NO_NODE {
		state.nodes[i].bar = bar_slot(Style)
	} else {
		report("ui: SetScrollbar without a matching element")
	}
}

// SetTextStyle replaces the text of the leaf `Element`, which must have been declared this frame and
// hold text. `Style` carries the same fields a label is declared with, so a text leaf is restyled after
// the fact the way `SetStyle` restyles any box.
SetTextStyle :: proc(Element: ElementId, Style: LabelStyle) {
	i := node_of(Element)
	if i == NO_NODE {
		report("ui: SetTextStyle without a matching element")
		return
	}

	n := &state.nodes[i]
	if n.content_kind != .Text {
		report("ui: SetTextStyle on an element that does not hold text")
		return
	}

	content := &state.texts[n.content_idx]

	content.color = Style.Color.? or_else {255, 255, 255, 255}
	content.size = Style.Size.? or_else 16
	content.font = Style.Font
	content.wrap = Style.Wrap
	content.max_lines = Style.MaxLines
	content.ellipsis = Style.Ellipsis
	content.align = Style.TextAlign
	content.valign = Style.VerticalAlign
}

// ElementRect returns the rect the element was laid out with in the last finished layout: the
// previous frame while a frame is being declared, and the frame just finished after End. An
// `Element` of 0 targets the last element declared.
ElementRect :: proc(Element: ElementId = 0) -> Rect {
	rect, _ := published_rect(target_id(Element))
	return rect
}

// FirstChild returns the first direct non-floating child of `Element` in the current frame, or 0.
// An `Element` of 0 targets the last element declared.
FirstChild :: proc(Element: ElementId = 0) -> ElementId {
	i := node_of(target_id(Element))
	if i == NO_NODE do return 0
	end := state.nodes[i].subtree_end
	if end == 0 do end = u32(len(state.nodes))
	if end <= i + 1 || int(end) > len(state.nodes) do return 0
	for c := i + 1; c < end; c = next_sibling(c) {
		if !state.nodes[c].floating do return state.nodes[c].id
	}
	return 0
}

// NextSibling returns the next non-floating sibling after `Element` in the current frame, or 0.
// An `Element` of 0 targets the last element declared.
NextSibling :: proc(Element: ElementId = 0) -> ElementId {
	i := node_of(target_id(Element))
	if i == NO_NODE || i == 0 do return 0
	parent_idx := state.nodes[i].parent
	end := u32(len(state.nodes))
	if parent_idx != NO_NODE && state.nodes[parent_idx].subtree_end != 0 {
		end = state.nodes[parent_idx].subtree_end
	}
	for c := next_sibling(i); c < end; c = next_sibling(c) {
		if !state.nodes[c].floating do return state.nodes[c].id
	}
	return 0
}

// published_placement returns the placement the last finished layout gave `Element`, in O(1).
@(private)
published_placement :: proc(Element: ElementId) -> (p: Placement, ok: bool) {
	if idx, found := state.prev_index[Element]; found {
		return state.prev[idx], true
	}
	return {}, false
}

// published_rect returns the rect the last finished layout gave `Element`, and whether it was found.
@(private)
published_rect :: proc(Element: ElementId) -> (rect: Rect, ok: bool) {
	p, found := published_placement(Element)
	return p.rect, found
}

// ContentSize returns the size the content of an element took, as the last finished layout measured it: the
// text, the children, or the image. It has no position and no padding. An `Element` of 0 targets the last
// element declared.
ContentSize :: proc(Element: ElementId = 0) -> Vec2 {
	p, _ := published_placement(target_id(Element))
	return p.content
}

// ContentExtent returns how far the content of `Element` reached past its box on each axis, as the last
// finished layout measured it. Zero means it fit. An `Element` of 0 targets the last element declared.
ContentExtent :: proc(Element: ElementId = 0) -> Vec2 {
	target := target_id(Element)
	p, found := published_placement(target)
	if !found do return {}

	box := p.rect
	if i := node_of(target); i != NO_NODE {
		box = inner_rect(&state.nodes[i], p.rect, p.strips)
	}
	over := p.content - Vec2{box.w, box.h}

	// Half a pixel of slack, the same the clip uses, so a rounding error does not read as an overflow.
	return {
		over.x if over.x > 0.5 else 0,
		over.y if over.y > 0.5 else 0,
	}
}

// ContentRect returns the rect the children of `Element` are placed in: its rect inside the padding, the
// border and the scroll strips, as the last finished layout placed it. An `Element` of 0 targets the last
// element declared.
ContentRect :: proc(Element: ElementId = 0) -> Rect {
	target := target_id(Element)

	prev, found := published_placement(target)
	if !found do return {}

	i := node_of(target)
	if i == NO_NODE do return prev.rect

	return inner_rect(&state.nodes[i], prev.rect, prev.strips)
}

// MakeId derives a stable ElementId from the current scope and call site (plus an optional `Seed`)
// without adding a node to the layout tree. Useful for triggerless popups, `Storage`, or animations
// evaluated before opening a container.
MakeId :: proc(Seed: u32 = 0, loc := #caller_location) -> ElementId {
	parent := &state.scopes[len(state.scopes)-1]
	id := id_mix(parent.id, site_id(loc))
	if Seed != 0 do id = id_mix(id, Seed)
	return id
}

// PushId opens a new id scope, so the elements inside derive their ids from a fresh seed instead of
// the enclosing element. Accepts a `u32` or `int` seed (0 or omitted uses the call site), a `string`,
// or an `ElementId`. PopId closes it.
PushId :: proc{
	push_id_u32,
	push_id_int,
	push_id_string,
	push_id_element,
}

@(private="file")
push_id_u32 :: proc(Seed: u32 = 0, loc := #caller_location) {
	parent := &state.scopes[len(state.scopes)-1]
	seed := Seed if Seed != 0 else site_id(loc)
	append(&state.scopes, Scope{id = id_mix(parent.id, seed), node = NO_NODE})
}

@(private="file")
push_id_int :: proc(Seed: int, loc := #caller_location) {
	v := u64(Seed)
	h := u32(v) ~ (u32(v >> 32) * 0x9E3779B1)
	push_id_u32(h, loc)
}

@(private="file")
push_id_string :: proc(Seed: string, loc := #caller_location) {
	push_id_u32(str_hash(Seed), loc)
}

@(private="file")
push_id_element :: proc(Seed: ElementId, loc := #caller_location) {
	push_id_u32(u32(Seed), loc)
}

// PopId closes the scope opened by PushId.
PopId :: proc() {
	if len(state.scopes) <= 1 || state.scopes[len(state.scopes) - 1].node != NO_NODE {
		report("ui: PopId without a matching PushId")
		return
	}
	pop(&state.scopes)
}

// Row opens a node that lays its children out left to right, as `if Row(...) { ... }`. The
// node closes at the end of the block.
@(require_results, deferred_none = CloseNode)
Row :: proc(Config: ContainerConfig = {}, Style: BoxStyle = {}, loc := #caller_location) -> bool {
	OpenNode(Config, Style, .Row, loc)
	return true
}

// Column opens a node that lays its children out top to bottom, as `if Column(...) { ... }`.
// The node closes at the end of the block.
@(require_results, deferred_none = CloseNode)
Column :: proc(Config: ContainerConfig = {}, Style: BoxStyle = {}, loc := #caller_location) -> bool {
	OpenNode(Config, Style, .Column, loc)
	return true
}

// RowReverse opens a horizontal container that lays its children out in reverse declaration order.
@(require_results, deferred_none = CloseNode)
RowReverse :: proc(Config: ContainerConfig = {}, Style: BoxStyle = {}, loc := #caller_location) -> bool {
	OpenNode(Config, Style, .RowReverse, loc)
	return true
}

// ColumnReverse opens a vertical container that lays its children out in reverse declaration order.
@(require_results, deferred_none = CloseNode)
ColumnReverse :: proc(Config: ContainerConfig = {}, Style: BoxStyle = {}, loc := #caller_location) -> bool {
	OpenNode(Config, Style, .ColumnReverse, loc)
	return true
}

// AnchorKind is an anchor that carries no element id: the element the floating node was
// declared in, the viewport, or the pointer.
AnchorKind :: enum u8 {
	Parent,
	Root,
	Pointer,
}

// Anchor is what a floating node is placed against: an element id, or an `AnchorKind` for the
// element it was declared in, the viewport, or the pointer. Id 0, the zero value, is the viewport.
Anchor :: union #no_nil {
	ElementId,
	AnchorKind,
}

// Float is one element out of the flow: the node it opened, the node it was declared in, and
// where it is placed.
@(private)
Float :: struct {
	node:   u32,
	parent: u32,
	anchor: Anchor,
	offset: Vec2,
	pivot:  Vec2,
}

// current_parent returns the node the next element is declared in, skipping PushId scopes.
@(private="file")
current_parent :: proc() -> u32 {
	#reverse for scope in state.scopes {
		if scope.node != NO_NODE do return scope.node
	}
	return NO_NODE
}

// Floating opens a node out of the flow at `Offset` from `Anchor`, painted and hit above the
// tree. `Pivot` picks the point of the float that lands on the anchor, and the rect is clamped
// to the viewport. The block is its scope, and `LastId` is its id. A widget that owns the float
// itself opens it with `OpenFloating`, and carries the deferral its own way.
@(require_results, deferred_none = CloseNode)
Floating :: proc(
	Anchor:    Anchor = AnchorKind.Parent,
	Offset:    Vec2 = {},
	Pivot:     Vec2 = {},
	Config:    ContainerConfig = {},
	Style:     BoxStyle = {},
	Direction: Direction = .Column,
	loc := #caller_location,
) -> bool #no_bounds_check {
	OpenFloating(Anchor, Offset, Pivot, Config, Style, Direction, loc)
	return true
}

// OpenFloating opens a node out of the flow at `Offset` from `Anchor` and returns its id, without
// closing it. It is what a widget uses to build its own float, pairing it with `CloseNode`.
OpenFloating :: proc(
	Anchor:    Anchor = AnchorKind.Parent,
	Offset:    Vec2 = {},
	Pivot:     Vec2 = {},
	Config:    ContainerConfig = {},
	Style:     BoxStyle = {},
	Direction: Direction = .Column,
	loc := #caller_location,
) -> ElementId #no_bounds_check {
	parent := current_parent()
	id := OpenNode(Config, Style, Direction, loc)
	float_node(parent, Anchor, Offset, Pivot)
	return id
}

// float_node records the last node as a float declared in `parent`.
@(private="file")
float_node :: proc(parent: u32, Anchor: Anchor, Offset: Vec2, Pivot: Vec2) #no_bounds_check {
	state.nodes[len(state.nodes) - 1].floating = true
	append(&state.floats, Float{
		node   = u32(len(state.nodes) - 1),
		parent = parent,
		anchor = Anchor,
		offset = Offset,
		pivot  = Pivot,
	})
}

// Label adds a text leaf and returns its id, so it can be the target of Hovered/Clicked. `Config`
// is the box, and `Style` paints it and the text inside.
Label :: proc(Text: string, Config: ElementConfig = {}, Style: LabelStyle = {}, loc := #caller_location) -> ElementId #no_bounds_check {
	node_id := OpenNode({base = Config}, Style.Box, loc = loc)
	n := &state.nodes[len(state.nodes)-1]
	n.content_kind = .Text
	n.content_idx = u32(len(state.texts))
	append(&state.texts, TextContent{
		text      = Text,
		font      = Style.Font,
		color     = Style.Color.? or_else {255, 255, 255, 255},
		size      = Style.Size.? or_else 16,
		wrap      = Style.Wrap,
		max_lines = Style.MaxLines,
		ellipsis  = Style.Ellipsis,
		align     = Style.TextAlign,
		valign    = Style.VerticalAlign,
	})
	CloseNode()
	return node_id
}

// Image adds an image leaf and returns its id. `Config` is the box, defaulting to the texture
// size, and `Style` paints the box and the texture.
Image :: proc(Handle: Texture, Config: ElementConfig = {}, Style: ImageStyle = {}, loc := #caller_location) -> ElementId #no_bounds_check {
	node_id := OpenNode({base = Config}, Style.Box, loc = loc)
	n := &state.nodes[len(state.nodes)-1]
	n.content_kind = .Image
	n.content_idx = u32(len(state.images))
	append(&state.images, ImageContent{
		handle = Handle,
		tint   = Style.Tint.? or_else {255, 255, 255, 255},
		fit    = Style.Fit,
	})
	CloseNode()
	return node_id
}

// Glyph adds an icon leaf and returns its id, so an icon is a node with its own rect and its own
// hover and click. It is the Label of the icon set: `Config` is the box, `Style` paints it and the
// glyph inside.
Glyph :: proc(Value: Icon, Config: ElementConfig = {}, Style: GlyphStyle = {}, loc := #caller_location) -> ElementId #no_bounds_check {
	label := LabelStyle{
		Box          = Style.Box,
		Color        = Style.Color,
		Size         = Style.Size,
		TextAlign    = Style.TextAlign,
		VerticalAlign = Style.VerticalAlign,
	}
	return Label(IconText(Value), Config, label, loc = loc)
}

// Custom adds a leaf whose look is `Fn` and returns its id, so it needs no Row or Column around
// it. `Config` is the box, defaulting to fill the parent. `User` is a value copied into the frame
// buffer, which the callback reads at draw time, so it may be a local of the declaring call.
Custom :: proc(
	Fn:     CustomProc,
	Config: ElementConfig = {Width = {Kind = .Fixed, Grow = 1}, Height = {Kind = .Fixed, Grow = 1}},
	Style:  BoxStyle = {},
	User:   any = nil,
	loc := #caller_location,
) -> ElementId #no_bounds_check {
	// The buffer is a byte stream, so every value starts on the boundary the allocator already
	// guarantees for the buffer itself.
	ALIGN :: 16

	node_id := OpenNode({base = Config}, Style, loc = loc)
	content := CustomContent{Fn = Fn}

	if User != nil {
		if size := int(runtime.type_info_base(type_info_of(User.id)).size); size > 0 {
			if rem := len(state.user_data) % ALIGN; rem != 0 {
				resize(&state.user_data, len(state.user_data) + ALIGN - rem)
			}
			content.Offset = u32(len(state.user_data))
			content.Size = u32(size)
			append(&state.user_data, ..([^]u8)(User.data)[:size])
		}
	}

	n := &state.nodes[len(state.nodes) - 1]
	n.content_kind = .Custom
	n.content_idx = u32(len(state.customs))
	append(&state.customs, content)
	CloseNode()
	return node_id
}

// The root of every frame's id tree; ids derive from it down the hierarchy.
@(private="file")
ROOT_SEED :: ElementId(0x9e3779b9)

// site_id folds a call site into the id space: the file, the line and the column. The file enters
// by the address of its path, so two files that share a line still differ.
@(private)
site_id :: #force_inline proc "contextless" (loc: runtime.Source_Code_Location) -> u32 {
	h := u32(uintptr(raw_data(loc.file_path))) ~ u32(loc.line) * 0x9E3779B1 ~ u32(loc.column) * 0x85EBCA77
	if h == 0 do h = 1
	return h
}

// str_hash folds a string key into a non-zero 32-bit FNV-1a hash.
@(private="file")
str_hash :: #force_inline proc "contextless" (Key: string) -> u32 {
	h := u32(0x811C9DC5)
	for b in transmute([]u8)Key {
		h = (h ~ u32(b)) * 0x01000193
	}
	if h == 0 do h = 1
	return h
}

// id_mix folds `n` into `seed` to derive a child's id. It is a 32-bit avalanche hash, so
// neighbouring positions land far apart, and never returns 0 (0 means the last element).
@(private)
id_mix :: #force_inline proc(seed: ElementId, n: u32) -> ElementId {
	h := u32(seed) ~ n
	h ~= h >> 16
	h *= 0x7feb352d
	h ~= h >> 15
	h *= 0x846ca68b
	h ~= h >> 16
	if h == 0 do h = 1
	return ElementId(h)
}
