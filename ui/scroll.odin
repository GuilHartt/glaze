package ui

// ScrollAxis is one axis a box can scroll along.
ScrollAxis :: enum u8 { Horizontal, Vertical }

// ScrollMode is how one axis scrolls and where its bar lives: `Hidden` has none, and `Overlay`
// floats one that appears on hover, while `Auto`, `Reserve` and `Always` take a strip for it.
ScrollMode :: enum u8 {
	Disabled,
	Hidden,
	Overlay,
	Auto,
	Reserve,
	Always,
}

// Scroll is how each axis of a box scrolls. An axis that scrolls is clipped and its content
// can move inside the box; the mode decides whether a bar is drawn and where it takes space.
Scroll :: struct {
	Horizontal, Vertical: ScrollMode,
}

// ScrollOffset returns the scroll offset stored for `Element`, in pixels. When `Element` is 0 it
// targets the last element declared.
ScrollOffset :: proc(Element: ElementId = 0) -> Vec2 {
	return Storage(target_id(Element), Vec2, Persist = true)^
}

// SetScroll stores the scroll offset for `Element`, in pixels. When `Element` is 0 it targets the last
// element declared.
SetScroll :: proc(Offset: Vec2, Element: ElementId = 0) {
	target := target_id(Element)
	store := Storage(target, Vec2, Persist = true)
	if store^ != Offset do scroll_touch(target)
	store^ = Offset
}

// scroll_touch records that `Element` scrolled, which an overlay bar reads to show for a moment.
@(private)
scroll_touch :: proc(Element: ElementId) {
	Storage(Element, f32)^ = time.Total
}

// SetScrollbarStyle replaces the style every bar is drawn and sized with. Without a style it goes
// back to the default.
SetScrollbarStyle :: proc(Style: ScrollbarStyle = DEFAULT_SCROLLBAR) {
	if Style.Thickness <= 0 || Style.Gap < 0 {
		report("ui: scroll bar thickness must be positive, and the gap cannot be negative")
		return
	}
	scrollbar_style = Style
}

// CurrentScrollbarStyle returns the style the bars are drawn and sized with.
CurrentScrollbarStyle :: proc() -> ScrollbarStyle {
	return scrollbar_style
}

// bar_slot returns the index of `Style` in the frame's table, adding it when it is new. A bar style is
// shared by a whole band of the tree, so the table has a handful of entries and the node carries an
// index instead of the style itself.
@(private)
bar_slot :: proc(Style: ScrollbarStyle) -> u32 {
	for value, i in state.bars {
		if value == Style do return u32(i)
	}
	append(&state.bars, Style)
	return u32(len(state.bars) - 1)
}

// EnsureVisible scrolls the scrolling ancestors of `Element` so its rect sits inside them, whole. It finds
// the element's rect by id in the last finished layout and moves each scrolling ancestor that holds it, so
// the offset it sets is what the next layout applies. A caller declares the frame and the element is in view
// in the one that follows. An `Element` of 0 targets the last element declared.
EnsureVisible :: proc(Element: ElementId = 0) {
	target := target_id(Element)
	if target == 0 do return

	rect, found := published_rect(target)
	if !found do return

	i := node_of(target)
	if i == NO_NODE do return

	for parent := state.nodes[i].parent; parent != NO_NODE; parent = state.nodes[parent].parent {
		n := &state.nodes[parent]
		p, ok := published_placement(n.id)
		if !ok do continue

		if scrolls(n, .Horizontal) || scrolls(n, .Vertical) {
			inner := inner_rect(n, p.rect, p.strips)
			offset := ScrollOffset(n.id)
			next := offset

			if scrolls(n, .Vertical) {
				next.y = align_offset(rect.y, rect.h, inner.y, inner.h, offset.y)
			}
			if scrolls(n, .Horizontal) {
				next.x = align_offset(rect.x, rect.w, inner.x, inner.w, offset.x)
			}

			if next != offset do SetScroll(next, n.id)
			rect.x -= next.x - offset.x
			rect.y -= next.y - offset.y
		}
	}
}

// align_offset returns the scroll offset that brings an element spanning `Pos` and `Size` inside the window
// that starts at `Start` with `Span`, from the current `Offset`. A tab wider than its window lands on its
// leading edge, since it cannot fit whole. The layout clamps the result against the content it measured.
@(private="file")
align_offset :: #force_inline proc "contextless" (Pos, Size, Start, Span, Offset: f32) -> f32 {
	if Pos < Start do return Offset - (Start - Pos)
	if Pos + Size > Start + Span do return Offset + (Pos + Size - Start - Span)
	return Offset
}

// scroll_mode returns how `Axis` scrolls.
@(private)
scroll_mode :: #force_inline proc "contextless" (n: ^Node, Axis: ScrollAxis) -> ScrollMode {
	return n.config.Scroll.Vertical if Axis == .Vertical else n.config.Scroll.Horizontal
}

// DEFAULT_SCROLLBAR is how a bar is drawn and sized until the host sets its own.
@(private="file")
DEFAULT_SCROLLBAR :: ScrollbarStyle {
	Track        = {255, 255, 255, 30},
	Thumb        = {255, 255, 255, 90},
	ThumbHovered = {255, 255, 255, 130},
	Corners      = {3, 3, 3, 3},
	Thickness    = 6,
	Gap          = 4,
}

// scrollbar_style is what every bar is drawn and sized with.
@(private)
scrollbar_style: ScrollbarStyle = DEFAULT_SCROLLBAR

// scrolls reports whether `Axis` moves at all, which every mode but Disabled does.
@(private)
scrolls :: #force_inline proc "contextless" (n: ^Node, Axis: ScrollAxis) -> bool {
	return scroll_mode(n, Axis) != .Disabled
}

// scroll_limit returns how far node `n` can scroll inside `inner` on each axis, and zero on an
// axis that does not scroll.
@(private)
scroll_limit :: proc(n: ^Node, inner: Rect) -> Vec2 {
	limit := Vec2{
		max(n.content_size.x - inner.w, 0),
		max(n.content_size.y - inner.h, 0),
	}
	if !scrolls(n, .Horizontal) do limit.x = 0
	if !scrolls(n, .Vertical)   do limit.y = 0
	return limit
}

// shows_bar reports whether the bar of `Axis` is drawn. Auto and Reserve measure the content
// against the box the node was given, which the arrangement has already set.
@(private)
shows_bar :: proc(n: ^Node, Axis: ScrollAxis, content: Vec2) -> bool {
	p := n.config.Pad
	b := n.style.BorderWidth

	#partial switch scroll_mode(n, Axis) {
	case .Always:
		return true
	case .Auto, .Overlay, .Reserve: {
		overflows := content.y > max(n.rect.h - p.Top - p.Bottom - b.Top - b.Bottom, 0)
		if Axis == .Horizontal {
			overflows = content.x > max(n.rect.w - p.Left - p.Right - b.Left - b.Right, 0)
		}
		if !overflows do return false
		if scroll_mode(n, Axis) != .Overlay do return true

		// Hover covers the wheel, since it only reaches a box the pointer is over, and the drag keeps
		// the bar when the pointer leaves. A move with no pointer on the box still shows it a moment.
		OVERLAY_SHOW :: f32(1.2)
		last := Storage(n.id, f32)^
		return RectContains(n.rect, MousePos()) ||
			state.drag.id == n.id ||
			(last > 0 && time.Total - last < OVERLAY_SHOW)
	}
	}
	return false
}

// bars returns the axes whose bar is drawn this frame, whether or not it takes a strip.
@(private)
bars :: proc(n: ^Node, content: Vec2) -> bit_set[ScrollAxis] {
	out: bit_set[ScrollAxis]
	if shows_bar(n, .Vertical, content) do out += {.Vertical}
	if shows_bar(n, .Horizontal, content) do out += {.Horizontal}
	return out
}

// overlay reports whether `Axis` floats its bar over the content instead of taking a strip.
@(private)
overlay :: #force_inline proc "contextless" (n: ^Node, Axis: ScrollAxis) -> bool {
	return scroll_mode(n, Axis) == .Overlay
}

// strips returns the axes whose strip is taken from the content. Reserve keeps it even while
// the bar is hidden, and Overlay never takes it.
@(private)
strips :: proc(n: ^Node, content: Vec2) -> bit_set[ScrollAxis] {
	out: bit_set[ScrollAxis]

	if scroll_mode(n, .Vertical) == .Reserve {
		out += {.Vertical}
	} else if !overlay(n, .Vertical) && shows_bar(n, .Vertical, content) {
		out += {.Vertical}
	}
	if scroll_mode(n, .Horizontal) == .Reserve {
		out += {.Horizontal}
	} else if !overlay(n, .Horizontal) && shows_bar(n, .Horizontal, content) {
		out += {.Horizontal}
	}
	return out
}

// strip_reserved reports whether the strip of `Axis` is out of the content for this frame.
// Only Auto reads the answer the arrangement stored in the frame that just ended.
@(private)
strip_reserved :: proc(n: ^Node, Axis: ScrollAxis) -> bool {
	#partial switch scroll_mode(n, Axis) {
	case .Always, .Reserve:
		return true
	case .Auto:
		return Axis in Storage(n.id, bit_set[ScrollAxis])^
	}
	return false
}

// ScrollDrag remembers a thumb held by the pointer, so the drag survives the pointer leaving
// the thumb and the wheel stands down until the release.
@(private)
ScrollDrag :: struct {
	id:   ElementId,
	axis: ScrollAxis,
	grab: f32,
}

// Scrollbar is the geometry of one axis of a scroll bar: the track the thumb travels inside,
// the thumb itself, and the two lengths that turn a pointer position into an offset.
@(private)
Scrollbar :: struct {
	track:  Rect,
	thumb:  Rect,
	span:   f32,
	window: f32,
}

// scrollbar computes the bar of node `i` on `Axis`, or reports that the axis has no bar. When the
// content fits, a bar that only shows while the content overflows stays hidden.
@(private)
scrollbar :: proc(i: u32, Axis: ScrollAxis) -> (bar: Scrollbar, ok: bool) #no_bounds_check {
	n := &state.nodes[i]
	content := n.content_size
	if !shows_bar(n, Axis, content) do return

	vertical := Axis == .Vertical
	style := bar_style(n)
	thickness := style.Thickness
	gap := style.Gap

	// The view the bar travels along. An overlay bar floats inside the box, keeping the gap it keeps from
	// the content on every side, so a short box does not read the bar as one more line along its border.
	// A strip bar sits just past the content, in the room the layout already took for it.
	view := inner_rect(n, n.rect, n.strips)
	floats := overlay(n, Axis)
	bar.span = content.y if vertical else content.x
	bar.window = view.h if vertical else view.w
	if floats {
		if vertical {
			view = {view.x, view.y + gap, view.w, max(view.h - gap * 2, 0)}
		} else {
			view = {view.x + gap, view.y, max(view.w - gap * 2, 0), view.h}
		}
		bar.window = view.h if vertical else view.w
	}
	if bar.span <= 0 || bar.window <= 0 do return

	length := min(max(bar.window * bar.window / bar.span, thickness * 2), bar.window)
	start := f32(0)
	if bar.span > bar.window {
		offset := ScrollOffset(n.id)
		reach := bar.span - bar.window
		start = clamp((bar.window - length) * (offset.y if vertical else offset.x) / reach, 0, bar.window - length)
	}

	if vertical {
		at := view.x + view.w + gap
		if floats do at = view.x + view.w - thickness
		bar.track = {at, view.y, thickness, view.h}
		bar.thumb = {at, view.y + start, thickness, length}
	} else {
		at := view.y + view.h + gap
		if floats do at = view.y + view.h - thickness
		bar.track = {view.x, at, view.w, thickness}
		bar.thumb = {view.x + start, at, length, thickness}
	}
	return bar, true
}

// scrollbar_update turns a press on a thumb into a drag and moves the offset while the button stays
// down. The bar is not a node, so a press on it would otherwise land on the container the content sits
// in and read as a press on that content; `state.drag` records the grab, and `Pressed` and `Clicked`
// answer none for the content while it holds. The grab offset is kept, so the thumb does not jump to
// the pointer.
@(private)
scrollbar_update :: proc() {
	pos := MousePos()

	if MousePressed(.Left) {
		state.drag = {}
		#reverse for &n, i in state.nodes {
			if bars(&n, n.content_size) == {} do continue
			if !Hovered(n.id) do continue

			for axis in ScrollAxis {
				bar, ok := scrollbar(u32(i), axis)
				if !ok || !RectContains(bar.thumb, pos) do continue

				state.drag = {
					id   = n.id,
					axis = axis,
					grab = (pos.y - bar.thumb.y) if axis == .Vertical else (pos.x - bar.thumb.x),
				}
				set_hover(u32(i))
				state.press_ids[.Left] = n.id
				return
			}
		}
		return
	}

	if state.drag.id == 0 do return

	// The grab outlives the frame the button went up in, so the content of the box still reads as
	// untouched that frame. `End` drops it once the frame is done.
	if MouseReleased(.Left) do return

	i := node_of(state.drag.id)
	if i == NO_NODE do return
	set_hover(i)

	bar, ok := scrollbar(i, state.drag.axis)
	if !ok do return

	vertical := state.drag.axis == .Vertical
	travel := (bar.track.h - bar.thumb.h) if vertical else (bar.track.w - bar.thumb.w)
	reach := bar.span - bar.window
	if travel <= 0 || reach <= 0 do return

	at := clamp(
		(pos.y - bar.track.y - state.drag.grab) if vertical else (pos.x - bar.track.x - state.drag.grab),
		0,
		travel,
	)

	offset := ScrollOffset(state.drag.id)
	if vertical {
		offset.y = at / travel * reach
	} else {
		offset.x = at / travel * reach
	}
	SetScroll(offset, state.drag.id)
}

// scroll_update turns the wheel into scroll for the containers under the pointer, from the
// deepest up, until the delta is used up. Only nodes in the hover chain take it, so a container
// under a floating layer does not scroll, and a list at its end hands the rest to its parent.
@(private)
scroll_update :: proc() {
	wheel := MouseWheel()
	if wheel == 0 || state.drag.id != 0 do return

	// One wheel notch scrolls this many pixels.
	STEP :: 40

	remaining := wheel * STEP
	pos := MousePos()
	#reverse for &n in state.nodes {
		if remaining == 0 do break
		if !scrolls(&n, .Vertical) && !scrolls(&n, .Horizontal) do continue
		if !Hovered(n.id) do continue
		if !pointer_on(&n, pos) do continue

		offset := ScrollOffset(n.id)
		limit := scroll_limit(&n, inner_rect(&n, n.rect, n.strips))
		next := offset
		if scrolls(&n, .Vertical) {
			next.y = clamp(offset.y - remaining.y, 0, limit.y)
		}
		if scrolls(&n, .Horizontal) {
			next.x = clamp(offset.x - remaining.x, 0, limit.x)
		}
		if next == offset do continue

		remaining -= offset - next
		SetScroll(next, n.id)
	}
}
