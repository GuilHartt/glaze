package widgets

import "base:intrinsics"
import "core:fmt"
import "core:math"
import "core:strconv"
import ui "../ui"

// NumberConfig is what a number field takes: the box and answering of a widget, the step one pixel of
// drag moves the value by, how many decimals a float shows (two when left out, none at zero), the
// bounds it keeps, and the text drawn before and after the value.
NumberConfig :: struct($T: typeid) where intrinsics.type_is_ordered_numeric(T) {
	using widget: WidgetConfig,
	Step:         T,
	Decimals:     Maybe(u8),
	Min, Max:     Maybe(T),
	Prefix:       string,
	Suffix:       string,
}

// NumberInput draws `Value` in a text field, edits it by typing and dragging, and reports whether it
// changed. A click selects the value, Enter commits it and Escape reverts it.
NumberInput :: proc{ number_input, number_input_default }

@(private="file")
number_input_default :: proc(
	Value: ^$T,
	Style: ^TextStyle = nil,
	loc := #caller_location,
) -> bool where intrinsics.type_is_ordered_numeric(T) {
	return number_input(Value, NumberConfig(T){}, Style, loc)
}

@(private="file")
number_input :: proc(
	Value:  ^$T,
	Config: NumberConfig(T),
	Style:  ^TextStyle = nil,
	loc := #caller_location,
) -> bool where intrinsics.type_is_ordered_numeric(T) {
	style := Style if Style != nil else &theme.Text
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(field_height(style, 1))
	focusable := Config.Focusable.? or_else true

	changed := false
	if widget_box({Width = width, Height = height, Pad = style.Pad, Align = .Center}, Config.Disabled, Focusable = focusable, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled, Activated = false)
		field := ui.Storage(element, number_state, destroy_number_state)
		focused := !Config.Disabled && ui.Focused(element)

		box_target := style.Box[state]
		if focused do box_target.BorderColor = ui.Blend(box_target.BorderColor, theme.Color[.Focus], 0.55)
		ui.SetStyle(element, ui.Animate(box_target, ANIM_FAST, Element = element))

		LABEL_GAP :: 4
		prefix_color := style.Prefix if (!Config.Disabled && style.Prefix.a > 0) else style.Text[state]
		suffix_color := style.Suffix if (!Config.Disabled && style.Suffix.a > 0) else style.Text[state]
		if Config.Prefix != "" {
			ui.Label(Config.Prefix, {Pad = {Right = LABEL_GAP}, Hit = .Ignore}, {Color = prefix_color, Size = style.FontSize, Font = style.Font})
		}

		// The value scrolls under a fixed prefix and suffix, so the text keeps its own box.
		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Scroll = {Horizontal = .Hidden}, Hit = .Ignore}, loc = loc) {
			text_element := ui.LastId()
			view := ui.ContentRect(text_element)

			// Out of the edit the field is a drag: a press starts it and a release without a drag enters the
			// edit. The cursor never changes on the press, so clicking repeatedly does not make it blink.
			if !Config.Disabled && !field.Editing {
				if ui.MousePressed(.Left) && ui.Pressed(element) {
					field.Dragged = false
					field.Drag = 0
				}

				if ui.Dragging(element) {
					if !field.Dragged {
						field.Dragged = true
						ui.ClearFocus()
						focused = false
					}
					if drag_number(field, Value, Config) do changed = true
				} else if ui.Clicked(element) && !field.Dragged {
					begin_edit(field)
					field.Edit.Anchor, field.Edit.Caret = 0, len(field.Text)
					field.Edit.Blink = 0
				}
			}

			// Tab and RequestFocus enter the edit the same way a click does.
			if focused && !field.Was_Focused && !ui.MouseDown(.Left) {
				begin_edit(field)
				field.Edit.Anchor, field.Edit.Caret = 0, len(field.Text)
				field.Edit.Blink = 0
			}
			field.Was_Focused = focused

			widget_cursor(element, Config.Disabled, .IBeam if field.Editing else .ResizeEW)

			if !focused {
				field.Editing = false
				field.Edit.Active = false
				field.Edit.Selecting = false
				write_number(field, Value^, Config.Decimals)
			} else if field.Editing {
				ui.CaptureTextInput()
				field.Edit.Caret = clamp(field.Edit.Caret, 0, len(field.Text))
				field.Edit.Anchor = clamp(field.Edit.Anchor, 0, len(field.Text))

				field.Edit.Blink += ui.DeltaTime()
				if field.Edit.Blink >= 1 do field.Edit.Blink -= 1

				wrote, submitted := text_keys(&field.Text, &field.Edit, {}, {
					Filter = number_filter(T),
				})
				if wrote {
					if parsed, ok := read_number(string(field.Text[:]), Value^, Config); ok && parsed != Value^ {
						Value^ = parsed
						changed = true
					}
				}
				if submitted {
					if parsed, ok := read_number(string(field.Text[:]), Value^, Config); ok && parsed != Value^ {
						Value^ = parsed
						changed = true
					}
					write_number(field, Value^, Config.Decimals)
					field.Edit.Caret, field.Edit.Anchor = len(field.Text), len(field.Text)
				}

				// Editing behaves like a text field, but a press keeps the selection until the pointer
				// moves or the button comes up, so the second click of a double click never collapses it.
				if ui.MousePressed(.Left) && ui.Pressed(element) {
					field.Edit.Selecting = true
					field.Select_At = caret_index(text_element, string(field.Text[:]), style)
					field.Select_Pos = ui.MousePos()
					field.Select_Moved = false
					field.Edit.Blink = 0
				}

				if field.Edit.Selecting && ui.Pressed(element) {
					moved := ui.MousePos() - field.Select_Pos
					if !field.Select_Moved && (abs(moved.x) > 2 || abs(moved.y) > 2) {
						field.Select_Moved = true
						field.Edit.Anchor = field.Select_At
					}
					if field.Select_Moved {
						field.Edit.Caret = caret_index(text_element, string(field.Text[:]), style)
						field.Edit.Blink = 0
					}
				}

				if field.Edit.Selecting && !ui.MouseDown(.Left) {
					// A number is one word, so a double click takes the whole value.
					if ui.DoubleClicked(element) {
						field.Edit.Anchor, field.Edit.Caret = 0, len(field.Text)
					} else if !field.Select_Moved {
						move_caret(&field.Edit, field.Select_At, ui.ModifierDown(.Shift))
					}
					field.Edit.Selecting = false
					field.Select_Moved = false
					field.Edit.Blink = 0
				}

				// Enter and Escape drop the focus, which ends the edit.
				if !ui.Focused(element) do field.Editing = false
			}

			if field.Editing && focused {
				caret := clamp(field.Edit.Caret, 0, len(field.Text))
				caret_x := ui.MeasureText(string(field.Text[:caret]), style.Font, style.FontSize).x
				scroll_to_caret(text_element, {caret_x, 0}, {1, 0}, {view.w, 0})
			}

			text := string(field.Text[:])
			block := ui.MeasureText(text, style.Font, style.FontSize).x
			ui.Custom(draw_text_input, {
				Width  = ui.Fixed(content_width(block, view.w)),
				Height = ui.Fill(),
				Hit    = .Ignore,
			}, {}, TextInputVisual{
				Text        = text,
				Caret       = field.Edit.Caret,
				Anchor      = field.Edit.Anchor if field.Editing else field.Edit.Caret,
				Font        = style.Font,
				Size        = style.FontSize,
				Color       = ui.Animate(style.Text[state], ANIM_FAST, Element = element),
				CaretColor  = style.Caret,
				SelectColor = style.Selection,
				CaretAlpha  = caret_alpha(field.Edit.Blink) if (field.Editing && focused) else 0,
				Focused     = field.Editing && focused,
			})
		}

		if Config.Suffix != "" {
			ui.Label(Config.Suffix, {Pad = {Left = LABEL_GAP}, Hit = .Ignore}, {Color = suffix_color, Size = style.FontSize, Font = style.Font})
		}
	}
	return changed
}

// number_state is what a number field keeps between frames: the text the user edits, the caret and
// the selection, the fraction of a drag an integer has not stepped yet, and the press that is extending
// the selection. `Editing` is the text mode; a scrub only starts when it is off.
@(private="file")
number_state :: struct {
	Edit:         text_state,
	Text:         [dynamic]u8,
	Drag:         f64,
	Select_At:    int,
	Select_Pos:   ui.Vec2,
	Select_Moved: bool,
	Editing:      bool,
	Dragged:      bool,
	Was_Focused:  bool,
}

// begin_edit starts an edit session, keeping the text Escape reverts to.
@(private="file")
begin_edit :: proc(State: ^number_state) {
	clear(&State.Edit.Original)
	append(&State.Edit.Original, ..State.Text[:])
	State.Editing = true
	State.Edit.Active = true
}

// destroy_number_state frees the text a number field keeps.
@(private="file")
destroy_number_state :: proc(Value: rawptr) {
	State := (^number_state)(Value)
	delete(State.Text)
	destroy_text_state(&State.Edit)
}

// caret_index returns the byte offset the pointer sits nearest in `Text`, with the view scrolled.
@(private="file")
caret_index :: proc(Element: ui.ElementId, Text: string, Style: ^TextStyle) -> int {
	view := ui.ContentRect(Element)
	x := ui.MousePos().x - view.x + ui.ScrollOffset(Element).x
	return index_at_x(Text, x, Style.Font, Style.FontSize)
}

// number_filter returns the filter a field of `T` accepts while typing.
@(private="file")
number_filter :: proc($T: typeid) -> CharFilter {
	when intrinsics.type_is_float(T) {
		return FilterDecimal
	}
	when intrinsics.type_is_unsigned(T) {
		return FilterDigits
	}
	return filter_signed
}

// filter_signed keeps the digits and the two signs a signed number needs.
@(private="file")
filter_signed :: proc(Rune: rune) -> (rune, bool) {
	return Rune, Rune >= '0' && Rune <= '9' || Rune == '-' || Rune == '+'
}

// write_number writes `Value` into the text buffer, as an integer or with `Decimals` decimals. A float
// stays in plain decimal, since an exponent is neither readable nor something the filter can type.
@(private="file")
write_number :: proc(State: ^number_state, Value: $T, Decimals: Maybe(u8)) where intrinsics.type_is_ordered_numeric(T) {
	buf: [576]u8
	text: string
	when intrinsics.type_is_integer(T) {
		text = fmt.bprintf(buf[:], "%d", Value)
	} else {
		decimals := 2
		if digits, ok := Decimals.?; ok do decimals = int(digits)
		// The index picks the precision from the second argument, which is how Odin's fmt takes a
		// precision only known at run time.
		text = fmt.bprintf(buf[:], "%.*[1][0]f", Value, decimals)
	}
	resize(&State.Text, len(text))
	copy(State.Text[:], text)
}

// read_number reads `Text` into `T`, keeping `Current` when it does not parse. A value outside the
// configured bounds is clamped, and an integer that still does not fit its type is rejected.
@(private="file")
read_number :: proc(Text: string, Current: $T, Config: NumberConfig(T)) -> (T, bool) where intrinsics.type_is_ordered_numeric(T) {
	lo, has_lo := Config.Min.?
	hi, has_hi := Config.Max.?

	when intrinsics.type_is_integer(T) {
		when intrinsics.type_is_unsigned(T) {
			raw, ok := strconv.parse_uint(Text, 10)
			if !ok do return Current, false
			next, clamped := f64(raw), false
			if has_lo && next < f64(lo) {
				next, clamped = f64(lo), true
			}
			if has_hi && next > f64(hi) {
				next, clamped = f64(hi), true
			}
			if !clamped && uint(T(raw)) != raw do return Current, false
			return T(next), true
		} else {
			raw, ok := strconv.parse_int(Text, 10)
			if !ok do return Current, false
			next, clamped := f64(raw), false
			if has_lo && next < f64(lo) {
				next, clamped = f64(lo), true
			}
			if has_hi && next > f64(hi) {
				next, clamped = f64(hi), true
			}
			if !clamped && i64(T(raw)) != i64(raw) do return Current, false
			return T(next), true
		}
	} else {
		raw, ok := strconv.parse_f64(Text)
		if !ok do return Current, false
		if has_lo do raw = max(raw, f64(lo))
		if has_hi do raw = min(raw, f64(hi))
		return T(raw), true
	}
}

// drag_number steps `Value` by the pointer movement, holding the fraction an integer has not reached
// yet so a slow drag still steps it, and keeping the configured bounds.
@(private="file")
drag_number :: proc(State: ^number_state, Value: ^$T, Config: NumberConfig(T)) -> bool where intrinsics.type_is_ordered_numeric(T) {
	step := f64(Config.Step)
	if step == 0 {
		when intrinsics.type_is_integer(T) {
			step = 1
		} else {
			step = 0.01
		}
	}
	if ui.ModifierDown(.Shift) do step *= 10

	lo, has_lo := Config.Min.?
	hi, has_hi := Config.Max.?
	before := Value^

	when intrinsics.type_is_integer(T) {
		State.Drag += f64(ui.MouseDelta().x) * step
		whole := math.trunc(State.Drag)
		State.Drag -= whole
		next := f64(Value^) + whole
		if has_lo do next = max(next, f64(lo))
		if has_hi do next = min(next, f64(hi))
		when intrinsics.type_is_unsigned(T) do next = max(next, 0)
		Value^ = T(next)
	} else {
		next := f64(Value^) + f64(ui.MouseDelta().x) * step
		if has_lo do next = max(next, f64(lo))
		if has_hi do next = min(next, f64(hi))
		Value^ = T(next)
	}
	return Value^ != before
}
