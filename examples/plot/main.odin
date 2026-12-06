package main

import "core:time"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import plot "../../plot"
import ui "../../ui"

HISTORY :: 360
WINDOW  :: f64(5.0)

xs:        [HISTORY]f64
frame_ms:  [HISTORY]f64
render_ms: [HISTORY]f64
ui_ms:     [HISTORY]f64
samples:   int

bar_x := [?]f32{1, 2, 3, 4, 5, 6, 7, 8}
bar_y := [?]f32{14, 22, 18, 31, 27, 38, 34, 42}
scatter_y := [?]f32{16, 20, 23, 29, 32, 36, 39, 44}

memory_slices := [?]plot.PieSlice{
	{Label = "Textures", Value = 42},
	{Label = "Meshes",   Value = 28},
	{Label = "Audio",    Value = 18},
	{Label = "Scripts",  Value = 12},
}

stat_axes := [?]string{"STR", "DEX", "INT", "VIT", "AGI", "LUK"}
knight_stats := [?]f32{88, 56, 28, 92, 48, 42}
mage_stats   := [?]f32{24, 62, 96, 44, 72, 68}

push_sample :: proc(t, frame, render, ui_time: f64) {
	if samples == HISTORY {
		copy(xs[:HISTORY - 1], xs[1:])
		copy(frame_ms[:HISTORY - 1], frame_ms[1:])
		copy(render_ms[:HISTORY - 1], render_ms[1:])
		copy(ui_ms[:HISTORY - 1], ui_ms[1:])
		samples -= 1
	}
	xs[samples] = t
	frame_ms[samples] = frame
	render_ms[samples] = render
	ui_ms[samples] = ui_time
	samples += 1
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(980, 640, "Glaze plot")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	last_ui_ms: f64
	last_render_ms: f64
	start_tick := time.tick_now()

	for !rl.WindowShouldClose() {
		ui_tick := time.tick_now()
		backend.Update()

		now := time.duration_seconds(time.tick_since(start_tick))
		if dt := f64(rl.GetFrameTime()) * 1000.0; dt > 0 {
			push_sample(now, dt, last_render_ms, last_ui_ms)
		}

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16), Gap = 16}) {
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 16}) {
				x_max := max(now, WINDOW)
				x_min := x_max - WINDOW
				if plot.Plot("Frame time (live)", {
					Width  = ui.Fill(),
					Height = ui.Fill(),
					Flags  = {.Crosshairs},
					Legend = .TopLeft,
					X      = {Label = "Seconds", Min = x_min, Max = x_max, Flags = {.LockMin, .LockMax}},
					Y      = {Label = "ms", Min = 0, Max = 24, Flags = {.LockMin}},
				}) {
					if samples > 0 {
						plot.Shaded("Frame", xs[:samples], frame_ms[:samples])
						plot.Line("Frame", xs[:samples], frame_ms[:samples])
						plot.Line("Render", xs[:samples], render_ms[:samples])
						plot.Line("UI", xs[:samples], ui_ms[:samples])
					}
					plot.HLine("60 FPS", 16.67, {Color = ui.Hex(0xF43F5E), Thickness = 1.5})
				}

				if plot.Plot("Throughput", {
					Width  = ui.Fill(),
					Height = ui.Fill(),
					Legend = .TopLeft,
					X      = {Label = "Sprint"},
					Y      = {Label = "Tasks"},
				}) {
					plot.Bars("Completed", bar_x[:], bar_y[:], 0.55)
					plot.Line("Target", bar_x[:], scatter_y[:], {Marker = .Circle, MarkerSize = 4})
				}
			}

			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 16}) {
				plot.Pie("Memory usage", memory_slices[:], {
					Width  = ui.Fill(),
					Height = ui.Fill(),
					Donut  = 0.56,
				})

				if plot.Radar("Attributes", stat_axes[:], {
					Width  = ui.Fill(),
					Height = ui.Fill(),
					Max    = 100,
					Rings  = 4,
				}) {
					plot.Polygon("Knight", knight_stats[:])
					plot.Polygon("Mage", mage_stats[:])
				}
			}
		}
		ui.End()
		last_ui_ms = time.duration_milliseconds(time.tick_since(ui_tick))

		render_tick := time.tick_now()
		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{12, 12, 12, 255})
		backend.Render()
		last_render_ms = time.duration_milliseconds(time.tick_since(render_tick))
		rl.EndDrawing()
	}
}
