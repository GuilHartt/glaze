package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	Accent:    ui.Color,
	Highlight: ui.Color,
	Muted:     ui.Color,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(640, 460, "Glaze color picker")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		Accent    = ui.Hex(0x3B82F6),
		Highlight = ui.Hex(0xEAB308),
		Muted     = ui.Hex(0x64748B),
	}

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 24}) {
			fields(&state)
			inline(&state)
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}

fields :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}

	if ui.Column({Width = ui.Fixed(240), Height = ui.Fill(), Gap = 16}) {
		if ui.Column({Width = ui.Fill(), Gap = 6}) {
			ui.Label("Color field", {Hit = .Ignore}, heading)
			widgets.ColorField(&S.Accent, Config = {Width = ui.Fill()})
		}
		if ui.Column({Width = ui.Fill(), Gap = 6}) {
			ui.Label("Compact popup", {Hit = .Ignore}, heading)
			widgets.ColorField(&S.Highlight, {.Field, .Hue, .Hex}, {Width = ui.Fill()})
		}
		if ui.Column({Width = ui.Fill(), Gap = 6}) {
			ui.Label("Disabled", {Hit = .Ignore}, heading)
			widgets.ColorField(&S.Muted, Config = {Width = ui.Fill(), Disabled = true})
		}
	}
}

inline :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 6}) {
		ui.Label("Inline picker", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})
		widgets.ColorPicker(&S.Accent, {.Field, .Hue, .Alpha, .RGBA, .Hex, .Chip}, {Width = ui.Fill()})
	}
}
