package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

accent: ui.Color = ui.Hex(0x3B82F6)
highlight: ui.Color = ui.Hex(0xEAB308)
muted: ui.Color = ui.Hex(0x64748B)

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(640, 460, "Glaze color picker")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 24}) {
			fields()
			inline()
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.BLACK)
		backend.Render()
		rl.EndDrawing()
	}
}

// fields shows the compact color row that opens the picker in a popup: the full control set, a
// narrowed one, and a disabled field that takes no press.
fields :: proc() {
	theme := widgets.CurrentTheme()
	muted_text := ui.LabelStyle{Size = 13, Color = theme.Color[.Muted]}

	if ui.Column({Width = ui.Fixed(240), Height = ui.Fill(), Gap = 16}) {
		if ui.Column({Width = ui.Fill(), Gap = 6}) {
			ui.Label("Color field", {Hit = .Ignore}, muted_text)
			widgets.ColorField(&accent, Config = {Width = ui.Fill()})
		}
		if ui.Column({Width = ui.Fill(), Gap = 6}) {
			ui.Label("Compact popup", {Hit = .Ignore}, muted_text)
			widgets.ColorField(&highlight, {.Field, .Hue, .Hex}, {Width = ui.Fill()})
		}
		if ui.Column({Width = ui.Fill(), Gap = 6}) {
			ui.Label("Disabled", {Hit = .Ignore}, muted_text)
			widgets.ColorField(&muted, Config = {Width = ui.Fill(), Disabled = true})
		}
	}
}

// inline draws the picker straight into the panel, sharing `accent` with the first field so editing
// either keeps the other in sync.
inline :: proc() {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 6}) {
		ui.Label("Inline picker", {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
		widgets.ColorPicker(&accent, {.Field, .Hue, .Alpha, .RGBA, .Hex, .Chip}, {Width = ui.Fill()})
	}
}
