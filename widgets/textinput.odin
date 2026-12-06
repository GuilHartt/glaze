package widgets

import "core:unicode/utf8"
import ui "../ui"

// TextInput draws the UTF-8 buffer `Text` as a single-line field, reporting a change and a submit.
// Enter submits and blurs, Escape reverts, and `Mask` draws a rune per rune.
TextInput :: proc(
	Text:   ^[dynamic]u8,
	Config: TextInputConfig = {},
	Style:  ^TextStyle = nil,
	loc := #caller_location,
) -> (changed, submitted: bool) {
	style := Style if Style != nil else &theme.Text
	lh := line_height(style.Font, style.FontSize)
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(field_height(style, 1))

	if widget_box({Width = width, Height = height, Pad = style.Pad, Scroll = {Horizontal = .Hidden}}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled, Activated = false)
		edit := ui.Storage(element, text_state, destroy_text_state)
		focused := !Config.Disabled && ui.Focused(element)

		box_target := style.Box[state]
		if focused do box_target.BorderColor = ui.Blend(box_target.BorderColor, theme.Color[.Focus], 0.55)
		ui.SetStyle(element, ui.Animate(box_target, ANIM_FAST, Element = element))
		widget_cursor(element, Config.Disabled, .IBeam)

		if Config.MaxChars > 0 && utf8.rune_count(Text^[:]) > Config.MaxChars {
			resize(Text, len(rune_prefix(string(Text^[:]), Config.MaxChars)))
		}
		edit.Caret = clamp(edit.Caret, 0, len(Text))
		edit.Anchor = clamp(edit.Anchor, 0, len(Text))

		display, mask_size := mask_display(Text^[:], Config.Mask, edit)
		lines := text_lines(display, style.Font, style.FontSize)
		block := ui.Vec2{lines[0].Width, 0}
		view := ui.ContentRect(element)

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
			changed, submitted = text_keys(Text, edit, {}, {
				MaxChars = Config.MaxChars, Filter = Config.Filter, ReadOnly = Config.ReadOnly, Mask = Config.Mask,
			})
			if changed {
				display, mask_size = mask_display(Text^[:], Config.Mask, edit)
				lines = text_lines(display, style.Font, style.FontSize)
				block.x = lines[0].Width
			}

			offset := ui.ScrollOffset(element)
			if ui.MousePressed(.Left) do edit.Selecting = ui.Pressed(element)
			if ui.Pressed(element) && edit.Selecting && view.w > 0 && view.h > 0 {
				if ui.MouseDown(.Left) && !ui.MousePressed(.Left) do offset = autoscroll(element, offset, view, block)
				at := offset_at(display, lines, ui.MousePos() - ui.Vec2{view.x, view.y} + offset, style.Font, style.FontSize, lh)
				if mask_size > 0 do at = len(rune_prefix(string(Text^[:]), at / mask_size))
				move_caret(edit, at, !ui.MousePressed(.Left) || ui.ModifierDown(.Shift))
				edit.Blink = 0
			}

			if ui.DoubleClicked(element) {
				edit.Anchor, edit.Caret = word_span(Text^[:], edit.Caret)
				edit.Blink = 0
			}

			// The view follows the caret only when the caret moved, so the wheel can take it away,
			// and never while the pointer owns the caret, or the pointer would map further away on
			// every frame.
			dragging := edit.Selecting && ui.MouseDown(.Left)
			moved := changed || edit.Caret != caret_before || edit.Anchor != anchor_before
			if !dragging && (moved || first) {
				caret := ui.MeasureText(display[:display_at(Text^[:], edit.Caret, mask_size)], style.Font, style.FontSize).x
				scroll_to_caret(element, {caret, 0}, {1, 0}, {view.w, 0})
			}
		} else {
			edit.Blink = 0
			edit.Active = false
			edit.Selecting = false
		}

		visual := TextInputVisual{
			Text             = display,
			Caret            = display_at(Text^[:], edit.Caret, mask_size),
			Anchor           = display_at(Text^[:], edit.Anchor, mask_size),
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

		ui.Custom(draw_text_input, {Width = ui.Fixed(content_width(block.x, view.w)), Height = ui.Fill(), Hit = .Ignore}, {}, visual)
		return changed, submitted
	}
	return false, false
}

// TextInputVisual is everything the paint callback needs, copied into the frame so it can hold a
// view of the text.
@(private)
TextInputVisual :: struct {
	Text:             string,
	Caret:            int,
	Anchor:           int,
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

// text_lines breaks `Text` at its newlines, measuring each line with `Font` at `Size`.
@(private="file")
text_lines :: proc(Text: string, Font: ui.Font, Size: f32) -> []ui.Line {
	lines := ui.WrapText(Text, Font, Size, .None, 0)
	if len(lines) == 0 do return empty_lines[:]
	return lines
}

// mask_display returns `Text` as it is drawn: itself, or one `Mask` rune per rune of it, with the
// size of one mask rune. The masked text is kept in `State`, so it outlives the call.
@(private="file")
mask_display :: proc(Text: []u8, Mask: rune, State: ^text_state) -> (string, int) {
	if Mask == 0 do return string(Text), 0

	bytes, size := utf8.encode_rune(Mask)
	clear(&State.Display)
	for _ in string(Text) do append(&State.Display, ..bytes[:size])
	return string(State.Display[:]), size
}

// display_at maps a text offset to its offset in the masked text.
@(private="file")
display_at :: proc(Text: []u8, At, MaskSize: int) -> int {
	if MaskSize == 0 do return At
	return utf8.rune_count(Text[:clamp(At, 0, len(Text))]) * MaskSize
}

// draw_text_input paints the line, the selection, the caret and the placeholder inside the box.
@(private)
draw_text_input :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	visual := (^TextInputVisual)(User)
	height := line_height(visual.Font, visual.Size)
	top := Rect.y + max((Rect.h - height) / 2, 0)

	start := clamp(min(visual.Anchor, visual.Caret), 0, len(visual.Text))
	end := clamp(max(visual.Anchor, visual.Caret), 0, len(visual.Text))
	if start != end {
		x0 := Rect.x + ui.MeasureText(visual.Text[:start], visual.Font, visual.Size).x
		x1 := Rect.x + ui.MeasureText(visual.Text[:end], visual.Font, visual.Size).x
		ui.AddRectFilled({x0, top, x1 - x0, height}, visual.SelectColor)
	}

	run, tint := visual.Text, visual.Color
	if len(run) == 0 {
		run, tint = visual.Placeholder, visual.PlaceholderColor
	}
	ui.AddText({Rect.x, top}, run, tint, visual.Font, visual.Size)

	if visual.Focused && visual.CaretAlpha > 0.01 {
		caret := Rect.x + ui.MeasureText(visual.Text[:clamp(visual.Caret, 0, len(visual.Text))], visual.Font, visual.Size).x
		col := visual.CaretColor
		col.a = u8(f32(col.a) * clamp(visual.CaretAlpha, 0, 1) + 0.5)
		ui.PushAntialias(false)
		ui.AddRectFilled({caret, top, 1, height}, col)
		ui.PopAntialias()
	}
}
