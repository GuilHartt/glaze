package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

LOREM :: "Lorem ipsum dolor sit amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.\n\nUt enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat.\n\nDuis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum.\n\nSed ut perspiciatis unde omnis iste natus error sit voluptatem accusantium doloremque laudantium, totam rem aperiam.\n\nNemo enim ipsam voluptatem quia voluptas sit aspernatur aut odit aut fugit, sed quia consequuntur magni dolores."

State :: struct {
	Name:    [dynamic]u8,
	Price:   [dynamic]u8,
	Code:    [dynamic]u8,
	Secret:  [dynamic]u8,
	Contact: [dynamic]u8,
	Body:    [dynamic]u8,
	Locked:  [dynamic]u8,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(900, 620, "Glaze text input")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state: State
	defer delete(state.Name)
	defer delete(state.Price)
	defer delete(state.Code)
	defer delete(state.Secret)
	defer delete(state.Contact)
	defer delete(state.Body)
	defer delete(state.Locked)

	append(&state.Code, "GLZ-0042")
	append(&state.Contact, "you@example.com")
	append(&state.Body, LOREM)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 24, Align = .Stretch}) {
			if ui.Column({Width = ui.Fixed(400), Gap = 8}) {
				heading("Text input")
				ui.Label(
					"One line fields. Click to focus, type, select with Shift and the arrows, Enter submits and Escape reverts.",
					{Width = ui.Fill(), Hit = .Ignore},
					{Size = 14, Color = muted(), Wrap = .Word},
				)

				band(1, "Plain", "Decimal filter")
				if ui.Row({Width = ui.Fill(), Gap = 16}) {
					field(1, &state.Name, {Placeholder = "Name"})
					field(2, &state.Price, {Filter = widgets.FilterDecimal, Placeholder = "0.00"})
				}

				band(2, "Uppercase, 8 chars", "Mask")
				if ui.Row({Width = ui.Fill(), Gap = 16}) {
					field(3, &state.Code, {Filter = widgets.FilterUppercase, MaxChars = 8, Placeholder = "CODE"})
					field(4, &state.Secret, {Mask = '*', Placeholder = "Password"})
				}

				band(3, "Read only", "Disabled")
				if ui.Row({Width = ui.Fill(), Gap = 16}) {
					field(5, &state.Contact, {ReadOnly = true})
					field(6, &state.Locked, {Placeholder = "takes no input", Disabled = true})
				}
			}

			if ui.Column({Width = ui.Fill(), Gap = 8}) {
				heading("Text edit")
				ui.Label(
					"Multi-line, wrapping and scrolling through the layout. The caret follows the scroll, and Tab types a tab.",
					{Width = ui.Fill(), Hit = .Ignore},
					{Size = 14, Color = muted(), Wrap = .Word},
				)
				widgets.TextEdit(&state.Body, {Width = ui.Fill(), Height = ui.Fill(), Wrap = true, Scroll = {Vertical = .Overlay}})
			}
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}

field :: proc(Seed: u32, Text: ^[dynamic]u8, Config: widgets.TextInputConfig) {
	ui.PushId(Seed)
	widgets.TextInput(Text, Config)
	ui.PopId()
}

band :: proc(Seed: u32, Left, Right: string) {
	ui.PushId(Seed)
	if ui.Row({Width = ui.Fill(), Gap = 16}) {
		ui.PushId(1)
		ui.Label(Left, {Width = ui.Fill(), Pad = ui.Edge(0, 12), Hit = .Ignore}, {Size = 15, Color = theme_text(), VerticalAlign = .Bottom})
		ui.PopId()
		ui.PushId(2)
		ui.Label(Right, {Width = ui.Fill(), Pad = ui.Edge(0, 12), Hit = .Ignore}, {Size = 15, Color = theme_text(), VerticalAlign = .Bottom})
		ui.PopId()
	}
	ui.PopId()
}

heading :: proc(Text: string) {
	ui.PushId(id_of(Text))
	ui.Label(Text, {Width = ui.Fill(), Hit = .Ignore}, {Size = 20, Color = accent()})
	ui.PopId()
}

muted :: proc() -> ui.Color {
	return widgets.CurrentTheme().Color[.Muted]
}

theme_text :: proc() -> ui.Color {
	return widgets.CurrentTheme().Color[.Text]
}

accent :: proc() -> ui.Color {
	return widgets.CurrentTheme().Color[.Accent]
}

id_of :: proc(Text: string) -> u32 {
	sum := u32(0x811C9DC5)
	for c in Text do sum = (sum ~ u32(c)) * 0x01000193
	return sum
}
