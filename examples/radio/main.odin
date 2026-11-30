package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

Mode :: enum {
	Dark,
	Light,
	System,
}

mode: Mode = .Dark
theme: Mode = .Light

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(460, 360, "Glaze radio")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	style := widgets.CurrentRadioStyle()
	style.Metric = 28
	style.FontSize = 20
	style.Pad = ui.Edge(14, 10)
	style.Gap = 12

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 12, Justify = .Center, Align = .Center}) {
			widgets.RadioButton("Dark", &mode, .Dark, {Width = ui.Fixed(220)}, &style)
			widgets.RadioButton("Light", &mode, .Light, {Width = ui.Fixed(220)}, &style)
			widgets.RadioButton("System", &mode, .System, {Width = ui.Fixed(220)}, &style)
			widgets.RadioButton("Disabled", &theme, .Light, {Width = ui.Fixed(220), Disabled = true}, &style)
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.BLACK)
		backend.Render()
		rl.EndDrawing()
	}
}
