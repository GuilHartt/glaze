package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

Mode :: enum { Dark, Light, System }

FRUITS :: []string{"Apple", "Banana", "Cherry", "Dragon fruit"}
SIZES  :: []string{"Small", "Medium", "Large"}

State :: struct {
	Checked:   bool,
	Unchecked: bool,
	Locked:    bool,
	Mode:      Mode,
	DarkMode:  bool,
	Wifi:      bool,
	Fruit:     int,
	Size:      int,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(620, 390, "Glaze selection")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		Checked  = true,
		Locked   = true,
		Mode     = .Dark,
		DarkMode = true,
		Size     = 1,
	}

	cb := widgets.CurrentCheckboxStyle()
	cb.FontSize = 14
	cb.Pad = ui.Edge(0, 6)

	rb := widgets.CurrentRadioStyle()
	rb.FontSize = 14
	rb.Pad = ui.Edge(0, 6)

	sw := widgets.CurrentSwitchStyle()
	sw.FontSize = 14
	sw.Pad = ui.Edge(0, 4)

	dd := widgets.CurrentDropDownStyle()
	dd.FontSize = 14
	dd.Pad = ui.Edge(10, 5)
	dd.Box[.Default].Background = ui.Hex(0x232323)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		theme := widgets.CurrentTheme()
		section_lbl := ui.LabelStyle{Size = 14, Color = ui.Hex(0xC8C8C8)}
		row_lbl := ui.LabelStyle{Size = 14, Color = theme.Color[.Muted]}
		group := ui.BoxStyle{
			Background   = theme.Color[.Surface],
			BorderColor  = theme.Color[.BorderColor],
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(10),
		}
		group_cfg := ui.ContainerConfig{Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16, 12), Gap = 6, Justify = .Center}

		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 20}) {
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 20}) {
				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 8}) {
					ui.Label("Checkbox", {Pad = {Left = 4}, Hit = .Ignore}, section_lbl)
					if ui.Column(group_cfg, group) {
						widgets.Checkbox("Checked", &state.Checked, {Width = ui.Fill()}, &cb)
						widgets.Checkbox("Unchecked", &state.Unchecked, {Width = ui.Fill()}, &cb)
						widgets.Checkbox("Disabled", &state.Locked, {Width = ui.Fill(), Disabled = true}, &cb)
					}
				}

				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 8}) {
					ui.Label("Switch", {Pad = {Left = 4}, Hit = .Ignore}, section_lbl)
					if ui.Column(group_cfg, group) {
						widgets.Switch("Dark mode", &state.DarkMode, {Width = ui.Fill()}, &sw)
						widgets.Switch("Wi-Fi", &state.Wifi, {Width = ui.Fill()}, &sw)
						widgets.Switch("Disabled", &state.DarkMode, {Width = ui.Fill(), Disabled = true}, &sw)
					}
				}
			}

			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 20}) {
				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 8}) {
					ui.Label("Radio button", {Pad = {Left = 4}, Hit = .Ignore}, section_lbl)
					if ui.Column(group_cfg, group) {
						widgets.RadioButton("Dark", &state.Mode, .Dark, {Width = ui.Fill()}, &rb)
						widgets.RadioButton("Light", &state.Mode, .Light, {Width = ui.Fill()}, &rb)
						widgets.RadioButton("System", &state.Mode, .System, {Width = ui.Fill()}, &rb)
					}
				}

				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 8}) {
					ui.Label("Drop down", {Pad = {Left = 4}, Hit = .Ignore}, section_lbl)
					if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16, 12), Gap = 8, Justify = .Center}, group) {
						if ui.Row({Width = ui.Fill(), Align = .Center, Gap = 10}) {
							ui.Label("Fruit", {Width = ui.Fixed(54), Hit = .Ignore}, row_lbl)
							widgets.DropDown(&state.Fruit, FRUITS, {Width = ui.Fill()}, &dd)
						}
						if ui.Row({Width = ui.Fill(), Align = .Center, Gap = 10}) {
							ui.Label("Size", {Width = ui.Fixed(54), Hit = .Ignore}, row_lbl)
							widgets.DropDown(&state.Size, SIZES, {Width = ui.Fill()}, &dd)
						}
						if ui.Row({Width = ui.Fill(), Align = .Center, Gap = 10}) {
							ui.Label("Locked", {Width = ui.Fixed(54), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Disabled]})
							widgets.DropDown(&state.Size, SIZES, {Width = ui.Fill(), Disabled = true}, &dd)
						}
					}
				}
			}
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}
