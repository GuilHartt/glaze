package main

import "core:time"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import plot "../../plot"
import ui "../../ui"

HISTORY :: 360
WINDOW  :: f64(5.0)

Profiler :: struct {
	Xs:       [HISTORY]f64,
	FrameMs:  [HISTORY]f64,
	RenderMs: [HISTORY]f64,
	UiMs:     [HISTORY]f64,
	Samples:  int,
}

push_sample :: proc(P: ^Profiler, T, Frame, Render, UiTime: f64) {
	if P.Samples == HISTORY {
		copy(P.Xs[:HISTORY - 1], P.Xs[1:])
		copy(P.FrameMs[:HISTORY - 1], P.FrameMs[1:])
		copy(P.RenderMs[:HISTORY - 1], P.RenderMs[1:])
		copy(P.UiMs[:HISTORY - 1], P.UiMs[1:])
		P.Samples -= 1
	}
	P.Xs[P.Samples] = T
	P.FrameMs[P.Samples] = Frame
	P.RenderMs[P.Samples] = Render
	P.UiMs[P.Samples] = UiTime
	P.Samples += 1
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(980, 640, "Glaze plot")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	prof: Profiler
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
	mage_stats := [?]f32{24, 62, 96, 44, 72, 68}

	last_ui_ms, last_render_ms: f64
	start_tick := time.tick_now()

	for !rl.WindowShouldClose() {
		ui_tick := time.tick_now()
		backend.Update()

		now := time.duration_seconds(time.tick_since(start_tick))
		if dt := f64(rl.GetFrameTime()) * 1000.0; dt > 0 {
			push_sample(&prof, now, dt, last_render_ms, last_ui_ms)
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
					if prof.Samples > 0 {
						plot.Shaded("Frame", prof.Xs[:prof.Samples], prof.FrameMs[:prof.Samples])
						plot.Line("Frame", prof.Xs[:prof.Samples], prof.FrameMs[:prof.Samples])
						plot.Line("Render", prof.Xs[:prof.Samples], prof.RenderMs[:prof.Samples])
						plot.Line("UI", prof.Xs[:prof.Samples], prof.UiMs[:prof.Samples])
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
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		last_render_ms = time.duration_milliseconds(time.tick_since(render_tick))
		rl.EndDrawing()
	}
}
