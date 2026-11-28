package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

dark: bool = true
wifi: bool

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(420, 300, "Glaze switch")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(20), Gap = 12, Justify = .Center, Align = .Center}) {
			widgets.Switch("Dark mode", &dark, {Width = ui.Fixed(180)})
			widgets.Switch("Wi-Fi", &wifi, {Width = ui.Fixed(180)})
			widgets.Switch("Disabled", &dark, {Width = ui.Fixed(180), Disabled = true})
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.BLACK)
		backend.Render()
		rl.EndDrawing()
	}
}
