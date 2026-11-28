package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

FRUITS :: []string{"Apple", "Banana", "Cherry", "Dragon fruit"}
SIZES :: []string{"Small", "Medium", "Large"}

fruit: int
size: int = 1

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(460, 320, "Glaze drop down")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 12, Justify = .Center, Align = .Center}) {
			widgets.DropDown(&fruit, FRUITS, {Width = ui.Fixed(220)})
			widgets.DropDown(&size, SIZES, {Width = ui.Fixed(220)})
			widgets.DropDown(&size, SIZES, {Width = ui.Fixed(220), Disabled = true})
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.BLACK)
		backend.Render()
		rl.EndDrawing()
	}
}
