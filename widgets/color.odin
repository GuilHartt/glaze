package widgets

import "core:math"
import ui "../ui"

// SwatchStyle is how a color chip paints: its corners, the edge that keeps a pale color readable on a pale
// surface, and the cell of the checkerboard that shows through a translucent one.
SwatchStyle :: struct {
	Corners: ui.CornerRadius,
	Edge:    ui.Color,
	Cell:    f32,
}

// ColorFieldStyle is what the compact color row paints: the shared text style, the box each state paints,
// the size of the chip beside the hex value, the gap between them, and the popup panel width and shadow.
ColorFieldStyle :: struct {
	using common: WidgetStyle,
	Box:          [WidgetState]ui.BoxStyle,
	Chip:         f32,
	Gap:          f32,
	PanelWidth:   f32,
	PanelShadow:  ui.Shadow,
}

// ColorPickerStyle is what the full picker paints: its thumb, the thickness of that thumb, the height
// of each part it can show, the checkerboard of the alpha bar, the corners of the saturation square, and
// the compact field the channel rows use.
ColorPickerStyle :: struct {
	Thumb:         ui.Color,
	ThumbEdge:     f32,
	ThumbSize:     f32,
	FieldHeight:   f32,
	BarHeight:     f32,
	HexHeight:     f32,
	ChipHeight:    f32,
	ChannelHeight: f32,
	ChannelGap:    f32,
	Cell:          f32,
	Corners:       ui.CornerRadius,
	Gap:           f32,
	Channel:       TextStyle,
}

// ColorPart names one control a picker can show, so a caller narrows it to what its panel has room for
// instead of taking the whole thing.
ColorPart :: enum u8 {
	Field, // the saturation and value square
	Hue,   // the hue bar
	Alpha, // the alpha bar
	RGBA,  // the red, green, blue and alpha fields
	HSV,   // the hue, saturation and value fields
	Hex,   // the hex field
	Chip,  // the swatch of the result
}

// ColorParts is the set of controls a picker shows.
ColorParts :: bit_set[ColorPart]

// Swatch paints `Value` as a chip over a checkerboard, so a translucent color reads, and reports a click.
// It fills the box it is given, which is how a caller sizes it inside a row.
Swatch :: proc(Value: ui.Color, Config: ui.ElementConfig = {}, Style: ^SwatchStyle = nil, loc := #caller_location) -> bool {
	style := Style if Style != nil else &theme.Swatch
	node := ui.Custom(draw_swatch, Config, {}, SwatchVisual{Value, style.Corners, style.Edge, style.Cell}, loc = loc)
	widget_cursor(node, false)
	return ui.Clicked(node)
}

// ColorField shows `Value` as a chip and its hex value in one row, and opens the picker under it on a
// click or on Enter. It reports whether the picker changed the color, and closes the picker on a press
// outside it, the way a popup does.
ColorField :: proc(
	Value:  ^ui.Color,
	Parts:  ColorParts = {.Field, .Hue, .Alpha, .RGBA, .HSV, .Hex, .Chip},
	Config: WidgetConfig = {},
	Style:  ^ColorFieldStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.ColorField
	width := Config.Width.? or_else ui.Sizing{}
	height := Config.Height.? or_else ui.Fixed(
		max(style.Chip, line_height(style.Font, style.FontSize)) + style.Pad.Top + style.Pad.Bottom,
	)

	changed := false
	if widget_box({Width = width, Height = height, Pad = style.Pad, Gap = style.Gap, Align = .Center}, Config.Disabled, loc = loc) {
		element := ui.LastId()
		state := widget_state(element, Config.Disabled)
		ui.SetStyle(element, ui.Animate(style.Box[state], ANIM_FAST, Element = element))
		scale := ui.Spring(f32(0.985) if state == .Pressed else f32(1), Stiffness = 520, Damping = 30, Element = element)
		ui.SetTransform(element, Scale = {scale, scale})
		widget_cursor(element, Config.Disabled)

		field := color_state_of(element, Value^)
		write_hex(field.Label[:], Value^)
		Swatch(Value^, {Width = ui.Fixed(style.Chip), Height = ui.Fixed(style.Chip), Hit = .Ignore})
		ui.Label(string(field.Label[:]), {Width = ui.Fill(), Hit = .Ignore}, {Color = ui.Animate(style.Text[state], ANIM_FAST, Element = element), Size = style.FontSize, Font = style.Font})

		if Config.Disabled {
			if ui.IsPopupVisible(element) do ui.HidePopup(element)
		} else {
			if ui.Activated(element) {
				if ui.IsPopupVisible(element) do ui.HidePopup(element)
				else do ui.ShowPopup(element)
			}
			changed = color_popup(Value, field, element, style, Parts)
		}
	}
	return changed
}

// ColorPicker draws the whole picker inline, with the controls in `Parts`, and reports whether the pointer
// changed the color. It is the `ColorField` panel without the popup: for a screen that is only about
// picking a color.
ColorPicker :: proc(
	Value:  ^ui.Color,
	Parts:  ColorParts = {.Field, .Hue, .Alpha, .RGBA, .HSV, .Hex, .Chip},
	Config: WidgetConfig = {},
	Style:  ^ColorPickerStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.ColorPicker
	width := Config.Width.? or_else ui.Fill()
	height := Config.Height.? or_else ui.Fixed(picker_height(style, Parts))

	if widget_box({Width = width, Height = height, Gap = style.Gap}, Config.Disabled, .Column, loc = loc) {
		element := ui.LastId()
		return color_controls(Value, color_state_of(element, Value^), Parts, style, Config.Disabled)
	}
	return false
}

// color_popup is the picker the compact field opens: a floating panel under the field sized to
// `Style.PanelWidth` (falling back to the field's width when zero).
@(private="file")
color_popup :: proc(Value: ^ui.Color, State: ^color_state, Element: ui.ElementId, Style: ^ColorFieldStyle, Parts: ColorParts) -> bool {
	style := &theme.ColorPicker
	rect := ui.ElementRect(Element)

	panel := Style.Box[.Default]
	panel.Shadow = Style.PanelShadow
	panel_w := Style.PanelWidth if Style.PanelWidth > 0 else rect.w
	changed := false
	if ui.Popup(Element, ui.AnchorKind.Parent, {0, rect.h + Style.Gap}, {}, {Width = ui.Fixed(panel_w), Pad = ui.Edge(Style.Pad.Left), Hit = .Pass}, panel) {
		if ui.Column({Width = ui.Fill(), Gap = style.Gap}) {
			changed = color_controls(Value, State, Parts, style, false)
		}
	}
	return changed
}

// color_controls is the picker body both the popup and the inline picker draw: the square, the bars, the
// channel rows, the hex field and the chip, in that order, skipping the ones not in `Parts`.
@(private="file")
color_controls :: proc(Value: ^ui.Color, State: ^color_state, Parts: ColorParts, Style: ^ColorPickerStyle, Disabled: bool) -> bool {
	changed := false
	alpha := Value.a

	moved := false
	if .Field in Parts do moved = color_field(State, Style, Disabled)
	if .Hue in Parts && color_rail(State, &alpha, .Hue, Style, Disabled) do moved = true
	if .Alpha in Parts && color_rail(State, &alpha, .Alpha, Style, Disabled) do moved = true
	if moved {
		Value^ = ui.Hsv(State.H, State.S, State.V, alpha)
		if .Hex in Parts do set_hex(State, Value^)
		changed = true
	}

	if .RGBA in Parts && color_rgba(Value, State, Style, Disabled) do changed = true
	if .HSV in Parts && color_hsv(Value, State, Style, Disabled) do changed = true
	if .Hex in Parts && color_hex(Value, State, Style, Disabled) do changed = true
	if .Chip in Parts do Swatch(Value^, {Width = ui.Fill(), Height = ui.Fixed(Style.ChipHeight), Hit = .Ignore})

	return changed
}

// picker_height is the height the chosen parts add up to.
@(private="file")
picker_height :: proc(Style: ^ColorPickerStyle, Parts: ColorParts) -> f32 {
	heights := [ColorPart]f32{
		.Field = Style.FieldHeight,
		.Hue   = Style.BarHeight,
		.Alpha = Style.BarHeight,
		.RGBA  = Style.ChannelHeight,
		.HSV   = Style.ChannelHeight,
		.Hex   = Style.HexHeight,
		.Chip  = Style.ChipHeight,
	}

	height: f32
	count := 0
	for part in Parts {
		height += heights[part]
		count += 1
	}
	return height + Style.Gap * f32(max(count - 1, 0))
}

// color_state is what the picker keeps between frames. Hue and saturation are lost when a color goes grey
// or black, so they live here and are only read back from the color when something else changed it. `Hex`
// is the buffer of the hex field, which an edit types into, and `Label` is the text the compact field shows.
@(private="file")
color_state :: struct {
	H, S, V: f32,
	Hex:     [dynamic]u8,
	Label:   [7]u8,
}

// color_state_of returns the picker state for `Element`, resynced from `Value`. A color that no longer
// matches what the picker had means something else wrote it, so the components are read back.
@(private="file")
color_state_of :: proc(Element: ui.ElementId, Value: ui.Color) -> ^color_state {
	state := ui.Storage(Element, color_state, destroy_color_state)

	if len(state.Hex) == 0 || ui.Hsv(state.H, state.S, state.V, Value.a) != Value {
		state.H, state.S, state.V = hsv_of(Value)
		set_hex(state, Value)
	}
	return state
}

// set_hex rewrites the hex buffer of `State` to show `Value`.
@(private="file")
set_hex :: proc(State: ^color_state, Value: ui.Color) {
	resize(&State.Hex, 7)
	write_hex(State.Hex[:], Value)
}

// destroy_color_state frees the hex buffer a picker keeps.
@(private="file")
destroy_color_state :: proc(Value: rawptr) {
	state := (^color_state)(Value)
	delete(state.Hex)
}

// hsv_of returns the hue, saturation and value of `Value`.
@(private="file")
hsv_of :: proc(Value: ui.Color) -> (H, S, V: f32) {
	r, g, b := f32(Value.r) / 255, f32(Value.g) / 255, f32(Value.b) / 255
	high := max(r, g, b)
	low := min(r, g, b)
	delta := high - low

	V = high
	if high > 0 do S = delta / high
	if delta == 0 do return

	switch {
	case high == r: H = 60 * math.mod((g - b) / delta, 6)
	case high == g: H = 60 * ((b - r) / delta + 2)
	case:           H = 60 * ((r - g) / delta + 4)
	}
	if H < 0 do H += 360
	return
}

// write_hex writes `Value` into `Dst` as `#RRGGBB`, which must hold seven bytes.
@(private="file")
write_hex :: proc(Dst: []u8, Value: ui.Color) {
	hex := "0123456789ABCDEF"
	Dst[0] = '#'
	Dst[1] = hex[int(Value.r >> 4)]
	Dst[2] = hex[int(Value.r & 0xF)]
	Dst[3] = hex[int(Value.g >> 4)]
	Dst[4] = hex[int(Value.g & 0xF)]
	Dst[5] = hex[int(Value.b >> 4)]
	Dst[6] = hex[int(Value.b & 0xF)]
}

// hex_parse reads a `#RRGGBB` text into `Value`, keeping its alpha, and reports whether it parsed. A text
// that is not a full color leaves the value alone, so typing halfway through does not reset it.
@(private="file")
hex_parse :: proc(Text: string, Value: ui.Color) -> (ui.Color, bool) {
	digits: [6]u8
	n := 0
	for c in Text {
		if n == 6 do break
		digit: u8
		switch {
		case c >= '0' && c <= '9': digit = u8(c - '0')
		case c >= 'a' && c <= 'f': digit = u8(c - 'a') + 10
		case c >= 'A' && c <= 'F': digit = u8(c - 'A') + 10
		case:                      continue
		}
		digits[n] = digit
		n += 1
	}
	if n < 6 do return Value, false

	return {
		digits[0] * 16 + digits[1],
		digits[2] * 16 + digits[3],
		digits[4] * 16 + digits[5],
		Value.a,
	}, true
}

// ColorRail is which of the two rails a pointer drag edits.
@(private="file")
ColorRail :: enum u8 {
	Hue, Alpha,
}

// picker_drag returns the rect of a picker control and whether the pointer is holding it.
@(private="file")
picker_drag :: proc(Element: ui.ElementId, Enabled: bool) -> (ui.Rect, bool) {
	rect := ui.ElementRect(Element)
	return rect, Enabled && rect.w > 0 && rect.h > 0 && ui.Pressed(Element)
}

// color_field is the saturation square for the current hue: the pointer sets saturation across and value
// down, the way every picker draws it.
@(private="file")
color_field :: proc(State: ^color_state, Style: ^ColorPickerStyle, Disabled: bool, loc := #caller_location) -> bool {
	if widget_box({Width = ui.Fill(), Height = ui.Fixed(Style.FieldHeight)}, Disabled, Focusable = false, loc = loc) {
		box := ui.LastId()
		widget_cursor(box, Disabled)

		rect, dragged := picker_drag(box, !Disabled)
		if dragged {
			pos := ui.MousePos()
			State.S = clamp((pos.x - rect.x) / rect.w, 0, 1)
			State.V = clamp(1 - (pos.y - rect.y) / rect.h, 0, 1)
		}

		ui.Custom(draw_color_field, {Width = ui.Fill(), Height = ui.Fill(), Hit = .Ignore}, {}, FieldVisual{
			Hue     = State.H,
			S       = State.S,
			V       = State.V,
			Edge    = Style.ThumbEdge,
			Size    = Style.ThumbSize,
			Thumb   = Style.Thumb,
			Corners = Style.Corners,
		})
		return dragged
	}
	return false
}

// color_rail is one rail with a thumb: the hue across, or the alpha across.
@(private="file")
color_rail :: proc(State: ^color_state, Alpha: ^u8, Rail: ColorRail, Style: ^ColorPickerStyle, Disabled: bool, loc := #caller_location) -> bool {
	if widget_box({Width = ui.Fill(), Height = ui.Fixed(Style.BarHeight)}, Disabled, Focusable = false, loc = loc) {
		box := ui.LastId()
		widget_cursor(box, Disabled)

		rect, dragged := picker_drag(box, !Disabled)
		if dragged {
			t := clamp((ui.MousePos().x - rect.x) / rect.w, 0, 1)
			switch Rail {
			case .Hue:   State.H = t * 360
			case .Alpha: Alpha^ = u8(t * 255 + 0.5)
			}
		}

		ui.Custom(draw_color_rail, {Width = ui.Fill(), Height = ui.Fill(), Hit = .Ignore}, {}, RailVisual{
			Rail  = Rail,
			Hue   = State.H,
			S     = State.S,
			V     = State.V,
			A     = f32(Alpha^) / 255,
			Edge  = Style.ThumbEdge,
			Thumb = Style.Thumb,
			Cell  = Style.Cell,
		})
		return dragged
	}
	return false
}

// color_rgba is the row of red, green, blue and alpha fields, in texture order.
@(private="file")
color_rgba :: proc(Value: ^ui.Color, State: ^color_state, Style: ^ColorPickerStyle, Disabled: bool, loc := #caller_location) -> bool {
	changed := false
	r, g, b, a := Value.r, Value.g, Value.b, Value.a

	if ui.Row({Width = ui.Fill(), Gap = Style.ChannelGap}, {}, loc = loc) {
		config := NumberConfig(u8){
			Width = ui.Fill(), Height = ui.Fixed(Style.ChannelHeight),
			Min = 0, Max = 255, Step = 1, Disabled = Disabled,
		}

		config.Prefix = "R"
		if NumberInput(&r, config, &Style.Channel) do changed = true
		config.Prefix = "G"
		if NumberInput(&g, config, &Style.Channel) do changed = true
		config.Prefix = "B"
		if NumberInput(&b, config, &Style.Channel) do changed = true
		config.Prefix = "A"
		if NumberInput(&a, config, &Style.Channel) do changed = true

		if changed {
			Value^ = {r, g, b, a}
			State.H, State.S, State.V = hsv_of(Value^)
			set_hex(State, Value^)
		}
	}
	return changed
}

// color_hsv is the row of hue, saturation and value fields. Saturation and value are shown as
// percentages, which is how a channel reads at a glance.
@(private="file")
color_hsv :: proc(Value: ^ui.Color, State: ^color_state, Style: ^ColorPickerStyle, Disabled: bool, loc := #caller_location) -> bool {
	h := u16(clamp(State.H, 0, 360))
	s := u8(clamp(State.S * 100 + 0.5, 0, 100))
	v := u8(clamp(State.V * 100 + 0.5, 0, 100))

	if ui.Row({Width = ui.Fill(), Gap = Style.ChannelGap}, {}, loc = loc) {
		hue := NumberConfig(u16){
			Width = ui.Fill(), Height = ui.Fixed(Style.ChannelHeight),
			Min = 0, Max = 360, Step = 1, Disabled = Disabled,
			Prefix = "H", Suffix = "°",
		}
		hue_changed := NumberInput(&h, hue, &Style.Channel)

		percent := NumberConfig(u8){
			Width = ui.Fill(), Height = ui.Fixed(Style.ChannelHeight),
			Min = 0, Max = 100, Step = 1, Disabled = Disabled,
			Suffix = "%",
		}
		percent.Prefix = "S"
		sat_changed := NumberInput(&s, percent, &Style.Channel)
		percent.Prefix = "V"
		val_changed := NumberInput(&v, percent, &Style.Channel)

		changed := hue_changed || sat_changed || val_changed
		if changed {
			// Only the field that changed is written back, so editing the hue never rounds the saturation
			// or the value the rails hold.
			if hue_changed do State.H = f32(h)
			if sat_changed do State.S = f32(s) / 100
			if val_changed do State.V = f32(v) / 100
			Value^ = ui.Hsv(State.H, State.S, State.V, Value.a)
			set_hex(State, Value^)
		}
		return changed
	}
	return false
}

// color_hex is the text field of the hex value: typing a full color sets it, and the field follows the
// color when the rails move it. It is a plain `TextInput`, which already carries its own box.
@(private="file")
color_hex :: proc(Value: ^ui.Color, State: ^color_state, Style: ^ColorPickerStyle, Disabled: bool, loc := #caller_location) -> bool {
	wrote, submitted := TextInput(&State.Hex, {
		Width = ui.Fill(), Height = ui.Fixed(Style.HexHeight), MaxChars = 7, Disabled = Disabled,
	}, &Style.Channel, loc = loc)

	parsed, ok := hex_parse(string(State.Hex[:]), Value^)
	if ok && (wrote || submitted) {
		changed := parsed != Value^
		Value^ = parsed
		if submitted do set_hex(State, Value^)
		return changed
	}

	// A submit that is not a full color puts the color back, so the field never keeps dirty text.
	if submitted do set_hex(State, Value^)
	return false
}

// SwatchVisual is what a chip paints: its color, corners, edge and checker cell.
@(private="file")
SwatchVisual :: struct {
	Value:   ui.Color,
	Corners: ui.CornerRadius,
	Edge:    ui.Color,
	Cell:    f32,
}

// FieldVisual is what the saturation square paints, resolved where the picker was declared.
@(private="file")
FieldVisual :: struct {
	Hue:     f32,
	S, V:    f32,
	Edge:    f32,
	Size:    f32,
	Thumb:   ui.Color,
	Corners: ui.CornerRadius,
}

// RailVisual is what a rail paints: which rail it is, the color it reads, and its thumb.
@(private="file")
RailVisual :: struct {
	Rail:  ColorRail,
	Hue:   f32,
	S, V:  f32,
	A:     f32,
	Edge:  f32,
	Thumb: ui.Color,
	Cell:  f32,
}

// draw_swatch paints the chip over its checkerboard, with the edge that keeps a pale color readable.
@(private="file")
draw_swatch :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	view := (^SwatchVisual)(User)
	if view.Value.a < 255 do draw_checker(Rect, view.Cell)
	ui.AddRectFilled(Rect, view.Value, view.Corners)
	if view.Edge.a > 0 do ui.AddRectStroke(Rect, view.Edge, 1, view.Corners)
}

// draw_color_field paints the saturation square: white to the pure hue across, then black down over it,
// which is the standard HSV square. The ring marks where the value sits.
@(private="file")
draw_color_field :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	view := (^FieldVisual)(User)
	hue := ui.Hsv(view.Hue, 1, 1)
	white := ui.Color{255, 255, 255, 255}
	clear := ui.Color{0, 0, 0, 0}
	black := ui.Color{0, 0, 0, 255}

	// One antialiased pass supplies the exact HSV edge and rounded-corner fringe, then the two
	// non-antialiased passes fill the true bilinear interior without bleeding bright fringe pixels
	// past the dark bottom edges.
	ui.AddRectGradient(Rect, {white, hue, black, black}, view.Corners)
	ui.PushAntialias(false)
	ui.AddRectGradient(Rect, {white, hue, hue, white}, view.Corners)
	ui.AddRectGradient(Rect, {clear, clear, black, black}, view.Corners)
	ui.PopAntialias()

	center := ui.Vec2{Rect.x + Rect.w * view.S, Rect.y + Rect.h * (1 - view.V)}
	ui.AddCircleStroke(center, view.Size / 2, {0, 0, 0, 200}, view.Edge)
	ui.AddCircleStroke(center, view.Size / 2 - view.Edge, view.Thumb, view.Edge)
}

// draw_color_rail paints one rail. The hue rail is the wheel itself; the alpha rail is the color ramping
// from clear to solid over a checkerboard, so the transparency is readable.
@(private="file")
draw_color_rail :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	view := (^RailVisual)(User)

	switch view.Rail {
	case .Hue:   draw_hue_rail(Rect)
	case .Alpha: {
		draw_checker(Rect, view.Cell)
		tone := ui.Hsv(view.Hue, view.S, view.V)
		clear := ui.Color{tone.r, tone.g, tone.b, 0}
		solid := ui.Color{tone.r, tone.g, tone.b, 255}
		ui.AddRectGradient(Rect, {clear, solid, solid, clear})
	}
	}

	// The thumb is a rounded bar sitting over the value, inset so it never hangs off either end.
	t := (view.Hue / 360) if view.Rail == .Hue else view.A
	x := clamp(Rect.x + (Rect.w - view.Edge * 2) * t, Rect.x, Rect.x + Rect.w - view.Edge * 2)
	ui.AddRectFilled({x, Rect.y - 1, view.Edge * 2, Rect.h + 2}, view.Thumb, ui.Corners(view.Edge))
}

// draw_hue_rail paints the hue bar across `Rect`. A bilinear gradient holds only one ramp, so the wheel
// is six of them, one per primary. Within a sector the hue ramps straight in RGB, so the colors match
// the ideal ramp exactly; turning the fringe off keeps the shared edges from blending into a seam.
@(private="file")
draw_hue_rail :: proc(Rect: ui.Rect) {
	SECTORS :: 6
	ui.PushAntialias(false)
	for i in 0 ..< SECTORS {
		x0 := Rect.x + Rect.w * f32(i) / SECTORS
		x1 := Rect.x + Rect.w * f32(i + 1) / SECTORS
		from := ui.Hsv(f32(i) / SECTORS * 360, 1, 1)
		to := ui.Hsv(f32(i + 1) / SECTORS * 360, 1, 1)
		ui.AddRectGradient({x0, Rect.y, x1 - x0, Rect.h}, {from, to, to, from})
	}
	ui.PopAntialias()
}

// draw_checker paints the checkerboard that shows through a translucent color.
@(private="file")
draw_checker :: proc(Rect: ui.Rect, Cell: f32) {
	if Cell <= 0 do return

	light := ui.Color{90, 90, 90, 255}
	dark := ui.Color{60, 60, 60, 255}

	// The cells are axis aligned and tile exactly, so without the edge fringe they neither blend with
	// each other nor pay for a ring of vertices.
	ui.PushAntialias(false)
	ui.AddRectFilled(Rect, dark)

	rows := int(Rect.h / Cell) + 1
	cols := int(Rect.w / Cell) + 1
	for row in 0 ..< rows {
		for col in 0 ..< cols {
			if (row + col) % 2 != 0 do continue
			x := Rect.x + f32(col) * Cell
			y := Rect.y + f32(row) * Cell
			ui.AddRectFilled({x, y, min(Cell, Rect.x + Rect.w - x), min(Cell, Rect.y + Rect.h - y)}, light)
		}
	}
	ui.PopAntialias()
}
