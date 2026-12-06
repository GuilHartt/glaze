package widgets

import "core:unicode/utf8"
import ui "../ui"

// TextEdit draws the UTF-8 buffer `Text` as a multi-line editor, reporting a change and a submit.
// The text wraps, or scrolls horizontally when `Wrap` is off, through the layout system, which owns
// the offset and the bars. Enter opens a new line, Ctrl+Enter submits, and Escape reverts.
TextEdit :: proc(
	Text:   ^[dynamic]u8,
	Config: TextEditConfig = {},
	Style:  ^TextStyle = nil,
	loc := #caller_location,
) -> (changed, submitted: bool) {
	// The bar sits this far from the box edge, since the layout adds its strip on top of the pad.
	BAR_EDGE :: f32(4)

	// A box with no Height takes this many rows.
	DEFAULT_ROWS :: 4

	style := Style if Style != nil else &theme.Text
	lh := line_height(style.Font, style.FontSize)
	wrap := ui.WrapMode.Word if Config.Wrap else .None
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(field_height(style, DEFAULT_ROWS))

	if widget_box({
		Width  = width,
		Height = height,
		Pad    = {Left = style.Pad.Left, Right = BAR_EDGE, Top = style.Pad.Top, Bottom = style.Pad.Bottom},
		Scroll = Config.Scroll.? or_else ui.Scroll{Vertical = .Reserve, Horizontal = .Auto},
	}, Config.Disabled, .Column, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled, Activated = false)
		edit := ui.Storage(element, text_state, destroy_text_state)
		focused := !Config.Disabled && ui.Focused(element)

		box_target := style.Box[state]
		if focused do box_target.BorderColor = ui.Blend(box_target.BorderColor, theme.Color[.Focus], 0.55)
		ui.SetStyle(element, ui.Animate(box_target, ANIM_FAST, Element = element))
		widget_cursor(element, Config.Disabled, .IBeam)
		if focused do ui.ClaimTab(element)

		if Config.MaxChars > 0 && utf8.rune_count(Text^[:]) > Config.MaxChars {
			resize(Text, len(rune_prefix(string(Text^[:]), Config.MaxChars)))
		}
		edit.Caret = clamp(edit.Caret, 0, len(Text))
		edit.Anchor = clamp(edit.Anchor, 0, len(Text))

		// The view the layout gave the text last frame, already inside the padding, the border and
		// the strips of the bars that scroll.
		view := ui.ContentRect(element)
		block, lines := text_edit_lines(Text^[:], edit, view.w, style.Font, style.FontSize, wrap)

		if focused {
			ui.CaptureTextInput()
			first := !edit.Active
			if first {
				clear(&edit.Original)
				append(&edit.Original, ..Text^[:])
				edit.Active = true
			}

			edit.Blink += ui.DeltaTime()
			if edit.Blink >= 1 do edit.Blink -= 1

			caret_before, anchor_before := edit.Caret, edit.Anchor
			changed, submitted = text_keys(Text, edit, {Lines = lines, View = view, Font = style.Font, Size = style.FontSize}, {
				MaxChars = Config.MaxChars, Filter = Config.Filter, ReadOnly = Config.ReadOnly,
				First = first, Multiline = true,
			})
			if changed do block, lines = text_edit_lines(Text^[:], edit, view.w, style.Font, style.FontSize, wrap)

			// A press that lands on a bar strip belongs to the layout, not to the caret.
			if ui.MousePressed(.Left) do edit.Selecting = ui.Pressed(element) && over_text(view, ui.MousePos(), !Config.Wrap)
			if ui.Pressed(element) && edit.Selecting {
				offset := ui.ScrollOffset(element)
				if ui.MouseDown(.Left) && !ui.MousePressed(.Left) do offset = autoscroll(element, offset, view, block)

				// The drag maps inside the view, so the caret stays on the edge line while the
				// view scrolls under the pointer.
				local := ui.MousePos() - ui.Vec2{view.x, view.y}
				local.x = clamp(local.x, 0, max(view.w - 1, 0))
				local.y = clamp(local.y, 0, max(view.h - 1, 0))

				at := offset_at(string(Text^[:]), lines, local + offset, style.Font, style.FontSize, lh)
				move_caret(edit, at, !ui.MousePressed(.Left) || ui.ModifierDown(.Shift))
				edit.Blink = 0
			}

			if ui.DoubleClicked(element) && edit.Selecting {
				edit.Anchor, edit.Caret = word_span(Text^[:], edit.Caret)
				edit.Blink = 0
			}

			// The view follows the caret only when the caret moved, so the wheel can take it away,
			// and never while the pointer owns the caret, or the pointer would map further down on
			// every frame.
			dragging := edit.Selecting && ui.MouseDown(.Left)
			moved := changed || edit.Caret != caret_before || edit.Anchor != anchor_before
			if !dragging && (moved || first) {
				caret := caret_point(string(Text^[:]), lines, edit.Caret, style.Font, style.FontSize, lh)
				scroll_to_caret(element, caret, {1, lh}, {view.w, view.h})
			}
		} else {
			edit.Blink = 0
			edit.Active = false
			edit.Selecting = false
		}

		visual := TextEditVisual{
			Lines            = lines,
			Text             = string(Text^[:]),
			Caret            = edit.Caret,
			Anchor           = edit.Anchor,
			View             = view,
			Font             = style.Font,
			Size             = style.FontSize,
			Color            = ui.Animate(style.Text[state], ANIM_FAST, Element = element),
			CaretColor       = style.Caret,
			SelectColor      = style.Selection,
			Placeholder      = Config.Placeholder,
			PlaceholderColor = style.Placeholder,
			CaretAlpha       = caret_alpha(edit.Blink) if focused else 0,
			Focused          = focused,
		}

		ui.Custom(draw_text_edit, {Width = ui.Fixed(content_width(block.x, view.w)), Height = ui.Fixed(block.y), Hit = .Ignore}, {}, visual)
		return changed, submitted
	}
	return false, false
}

// TextEditVisual is everything the paint callback needs, copied into the frame so it can hold a
// view of the lines and of the text.
@(private="file")
TextEditVisual :: struct {
	Lines:            []ui.Line,
	Text:             string,
	Caret:            int,
	Anchor:           int,
	View:             ui.Rect,
	Font:             ui.Font,
	Size:             f32,
	Color:            ui.Color,
	CaretColor:       ui.Color,
	SelectColor:      ui.Color,
	Placeholder:      string,
	PlaceholderColor: ui.Color,
	CaretAlpha:       f32,
	Focused:          bool,
}

// text_edit_lines returns the lines `Text` wraps into at `Width` in `Mode`, rebuilding the cache in
// `State` only when the text or the geometry changed.
@(private="file")
text_edit_lines :: proc(Text: []u8, State: ^text_state, Width: f32, Font: ui.Font, Size: f32, Mode: ui.WrapMode) -> (block: ui.Vec2, lines: []ui.Line) {
	if State.Width != Width || State.Font != Font || State.Size != Size || State.Wrap != Mode ||
	   string(State.Source[:]) != string(Text) {
		clear(&State.Source)
		append(&State.Source, ..Text)
		State.Width, State.Font, State.Size, State.Wrap = Width, Font, Size, Mode

		wrapped := ui.WrapText(string(Text), Font, Size, Mode, Width)
		if len(wrapped) == 0 do wrapped = empty_lines[:]

		clear(&State.Lines)
		append(&State.Lines, ..wrapped)
		State.Block = content_size(State.Lines[:], line_height(Font, Size))
	}
	return State.Block, State.Lines[:]
}

// content_size returns the size the block of `Lines` takes, in layout units.
@(private="file")
content_size :: proc(Lines: []ui.Line, LineHeight: f32) -> ui.Vec2 {
	width: f32
	for line in Lines do width = max(width, line.Width)
	return {width, f32(len(Lines)) * LineHeight}
}

// over_text reports whether `Pos` can move the caret: anywhere in the box, away from the bar
// strips, so a press that starts a bar drag leaves the caret alone. `Horizontal` says whether the
// bottom strip is there to skip.
@(private="file")
over_text :: proc(View: ui.Rect, Pos: ui.Vec2, Horizontal: bool) -> bool {
	if View.w <= 0 || View.h <= 0 do return false
	return Pos.x < View.x + View.w && (!Horizontal || Pos.y < View.y + View.h)
}

// draw_text_edit paints the visible lines, the selection, the caret and the placeholder.
@(private="file")
draw_text_edit :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	visual := (^TextEditVisual)(User)
	lh := line_height(visual.Font, visual.Size)
	if lh <= 0 do return

	first, last := 0, len(visual.Lines)
	if visual.View.h > 0 {
		first = clamp(int((visual.View.y - Rect.y) / lh), 0, len(visual.Lines))
		last = clamp(int((visual.View.y + visual.View.h - Rect.y) / lh) + 1, first, len(visual.Lines))
	}

	if len(visual.Text) == 0 {
		if len(visual.Placeholder) > 0 {
			ui.AddText({Rect.x, Rect.y}, visual.Placeholder, visual.PlaceholderColor, visual.Font, visual.Size)
		}
	} else {
		start := clamp(min(visual.Anchor, visual.Caret), 0, len(visual.Text))
		end := clamp(max(visual.Anchor, visual.Caret), 0, len(visual.Text))

		if start != end {
			// The selection is a solid block, so its lines must not feather into each other.
			ui.PushAntialias(false)
			for i in first ..< last {
				line := visual.Lines[i]
				from := max(int(line.Start), start)
				to := min(int(line.End), end)
				if from >= to do continue

				x0 := Rect.x + ui.MeasureText(visual.Text[int(line.Start):from], visual.Font, visual.Size).x
				x1 := Rect.x + ui.MeasureText(visual.Text[int(line.Start):to], visual.Font, visual.Size).x
				ui.AddRectFilled({x0, Rect.y + f32(i) * lh, x1 - x0, lh}, visual.SelectColor)
			}
			ui.PopAntialias()
		}

		for i in first ..< last {
			line := visual.Lines[i]
			ui.AddText({Rect.x, Rect.y + f32(i) * lh}, visual.Text[line.Start:line.End], visual.Color, visual.Font, visual.Size)
		}
	}

	if visual.Focused && visual.CaretAlpha > 0.01 {
		caret := caret_point(visual.Text, visual.Lines, visual.Caret, visual.Font, visual.Size, lh)
		col := visual.CaretColor
		col.a = u8(f32(col.a) * clamp(visual.CaretAlpha, 0, 1) + 0.5)
		ui.PushAntialias(false)
		ui.AddRectFilled({Rect.x + caret.x, Rect.y + caret.y, 1, lh}, col)
		ui.PopAntialias()
	}
}
