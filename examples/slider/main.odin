package main

import "core:fmt"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	Volume:  f32,
	Quality: i32,
	Locked:  f32,
	Speed:   f32,
	Gravity: f32,
	Low:     f32,
	Mid:     f32,
	High:    f32,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(680, 360, "Glaze sliders & numbers")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		Volume  = 0.65,
		Quality = 3,
		Locked  = 0.35,
		Speed   = 12.5,
		Gravity = -9.81,
		Low     = 0.72,
		Mid     = 0.48,
		High    = 0.85,
	}

	cyan := widgets.CurrentSliderStyle()
	cyan.Fill[.Default] = ui.Hex(0x22D3EE)
	cyan.Fill[.Hovered] = ui.Hex(0x22D3EE)

	emerald := widgets.CurrentSliderStyle()
	emerald.Fill[.Default] = ui.Hex(0x34D399)
	emerald.Fill[.Hovered] = ui.Hex(0x34D399)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		theme := widgets.CurrentTheme()
		heading := ui.LabelStyle{Size = 15, Color = theme.Color[.Text]}
		muted := ui.LabelStyle{Size = 13, Color = theme.Color[.Muted]}
		readout := ui.LabelStyle{Size = 13, Color = theme.Color[.Text], TextAlign = .Right}
		card := ui.BoxStyle{
			Background   = theme.Color[.Surface],
			BorderColor  = theme.Color[.BorderColor],
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(theme.Metric[.Radius]),
		}

		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(20), Gap = 16}) {
			if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(18), Gap = 14}, card) {
				ui.Label("Horizontal sliders", {Hit = .Ignore}, heading)

				if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
					ui.Label("Volume", {Width = ui.Fixed(64), Hit = .Ignore}, muted)
					widgets.HSlider(&state.Volume, 0, 1, {Step = 0.05, Width = ui.Fill()})
					ui.Label(fmt.tprintf("%.0f%%", state.Volume * 100), {Width = ui.Fixed(44), Hit = .Ignore}, readout)
				}
				if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
					ui.Label("Quality", {Width = ui.Fixed(64), Hit = .Ignore}, muted)
					widgets.HSlider(&state.Quality, 0, 4, {Width = ui.Fill()}, &cyan)
					ui.Label(fmt.tprintf("%d / 4", state.Quality), {Width = ui.Fixed(44), Hit = .Ignore}, readout)
				}
				if ui.Row({Width = ui.Fill(), Gap = 10, Align = .Center}) {
					ui.Label("Locked", {Width = ui.Fixed(64), Hit = .Ignore}, muted)
					widgets.HSlider(&state.Locked, 0, 1, {Width = ui.Fill(), Disabled = true})
					ui.Label(fmt.tprintf("%.0f%%", state.Locked * 100), {Width = ui.Fixed(44), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Disabled], TextAlign = .Right})
				}

				widgets.HSeparator()
				ui.Label("Number scrubbers", {Hit = .Ignore}, heading)
				if ui.Row({Width = ui.Fill(), Gap = 12}) {
					widgets.NumberInput(&state.Speed, {Width = ui.Fill(), Step = 0.5, Min = 0, Max = 100, Prefix = "Speed", Suffix = "m/s"})
					widgets.NumberInput(&state.Gravity, {Width = ui.Fill(), Step = 0.1, Min = -30, Max = 30, Prefix = "G", Suffix = "m/s²"})
				}
			}

			if ui.Column({Width = ui.Fixed(220), Height = ui.Fill(), Pad = ui.Edge(18), Gap = 14, Align = .Center}, card) {
				ui.Label("Vertical mixers", {Width = ui.Fill(), Hit = .Ignore}, heading)
				if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Justify = .SpaceBetween, Align = .Stretch}) {
					mixer_band(1, "Low", &state.Low, nil)
					mixer_band(2, "Mid", &state.Mid, &cyan)
					mixer_band(3, "High", &state.High, &emerald)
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

mixer_band :: proc(Seed: u32, Label: string, Value: ^f32, Style: ^widgets.SliderStyle) {
	theme := widgets.CurrentTheme()
	ui.PushId(Seed)
	if ui.Column({Width = ui.Fixed(48), Height = ui.Fill(), Gap = 8, Align = .Center}) {
		ui.Label(Label, {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted], TextAlign = .Center})
		widgets.VSlider(Value, 0, 1, {Height = ui.Fill()}, Style)
		ui.Label(fmt.tprintf("%.0f%%", Value^ * 100), {Hit = .Ignore}, {Size = 12, Color = theme.Color[.Text], TextAlign = .Center})
	}
	ui.PopId()
}
