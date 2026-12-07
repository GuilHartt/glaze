package main

import "core:fmt"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ext "../../extensions"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	Preset:   int,
	Blend:    int,
	SnapGrid: bool,
	Stops:    [dynamic]ext.GradientStop,
}

LutPreview :: struct {
	Colors: [16]ui.Color,
}

PRESET_LABELS := [?]string{"Sunset", "Heat", "Ocean", "Viridis", "Rainbow", "Grayscale", "Alpha Fade"}
PRESET_VALUES := [?]ext.GradientPreset{.Sunset, .Heat, .Ocean, .Viridis, .Rainbow, .Grayscale, .AlphaFade}
BLEND_LABELS := [?]string{"Linear", "Constant"}

draw_lut_preview :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	p := (^LutPreview)(User)
	if Rect.w <= 2 || Rect.h <= 2 do return

	n := len(p.Colors)
	gap := f32(4)
	sw := (Rect.w - gap * f32(n - 1)) / f32(n)
	if sw <= 1 do return

	for c, i in p.Colors {
		r := ui.Rect{Rect.x + f32(i) * (sw + gap), Rect.y, sw, Rect.h}
		if c.a < 255 {
			ui.AddRectFilled(r, ui.Hex(0x1C1C1C), ui.Corners(3))
		}
		ui.AddRectFilled(r, c, ui.Corners(3))
		ui.AddRectStroke(r, ui.Hex(0x2B2B2B), 1, ui.Corners(3))
	}
}

keycap_hint :: proc(Key, Action: string, loc := #caller_location) {
	if ui.Row({Align = .Center, Gap = 6}, loc = loc) {
		if ui.Row({Pad = ui.Edge(7, 2)}, {
			Background   = ui.Hex(0x1C1C1C),
			BorderColor  = ui.Hex(0x303030),
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(4),
		}) {
			ui.Label(Key, Style = {Color = ui.Hex(0xD4D4D4), Size = 12})
		}
		ui.Label(Action, Style = {Color = ui.Hex(0x8E8E8E), Size = 12})
	}
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(860, 560, "Glaze gradient editor")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	st := State{}
	ext.ApplyGradientPreset(&st.Stops, .Sunset)
	defer delete(st.Stops)

	card_style := ui.BoxStyle{
		Background   = ui.Hex(0x151515),
		BorderColor  = ui.Hex(0x2B2B2B),
		BorderWidth  = ui.Edge(1),
		CornerRadius = ui.Corners(8),
	}
	title_style := ui.LabelStyle{Color = ui.Hex(0xF2F2F2), Size = 16}
	muted := ui.LabelStyle{Color = ui.Hex(0x9A9A9A), Size = 13}
	section := ui.LabelStyle{Color = ui.Hex(0x9A9A9A), Size = 12}

	for !rl.WindowShouldClose() {
		backend.Update()

		blend := ext.GradientBlend.Constant if st.Blend == 1 else ext.GradientBlend.Linear
		flags := ext.GradientFlags{}
		if st.SnapGrid do flags += {.SnapGrid}

		res: ext.GradientResult

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(18), Gap = 14}) {
			// Header.
			ui.Label("Gradient Editor", Style = title_style)

			// Gradient ramp editor (full width).
			ext.GradientEditor(
				&st.Stops,
				{
					Width  = ui.Fill(),
					Height = ui.Fixed(104),
					Blend  = blend,
					Flags  = flags + {.ColorPicker},
				},
				Result = &res,
			)

			// Bottom workspace: ramp controls + selected stop color inspector.
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 14}) {
				// Left column: preset, blend mode, stop position, and 1D LUT sample preview.
				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(16), Gap = 16}, card_style) {
					if ui.Row({Width = ui.Fill(), Gap = 12}) {
						if ui.Column({Width = ui.Fill(), Gap = 6}) {
							ui.Label("PRESET", Style = section)
							if widgets.DropDown(&st.Preset, PRESET_LABELS[:], {Width = ui.Fill()}) {
								ext.ApplyGradientPreset(&st.Stops, PRESET_VALUES[st.Preset])
							}
						}
						if ui.Column({Width = ui.Fill(), Gap = 6}) {
							ui.Label("INTERPOLATION", Style = section)
							widgets.DropDown(&st.Blend, BLEND_LABELS[:], {Width = ui.Fill()})
						}
					}

					widgets.Checkbox("Snap to 5% grid", &st.SnapGrid)

					if ui.Column({Width = ui.Fill(), Gap = 6}) {
						ui.Label("SELECTED STOP", Style = section)
						if res.Selected >= 0 && res.Selected < len(st.Stops) {
							stop := &st.Stops[res.Selected]
							if widgets.NumberInput(&stop.Pos, {
								Width    = ui.Fill(),
								Min      = 0,
								Max      = 1,
								Step     = 0.005,
								Decimals = 3,
								Prefix   = "Pos  ",
							}) {
								ext.SortGradient(st.Stops[:])
							}
							ui.Label(
								fmt.tprintf("Stop %d of %d   ·   RGBA(%d, %d, %d, %d)",
									res.Selected + 1, len(st.Stops),
									stop.Color.r, stop.Color.g, stop.Color.b, stop.Color.a,
								),
								Style = muted,
							)
						} else {
							ui.Label("Click a stop below the ramp to edit its color and position.", Style = muted)
						}
					}

					if ui.Column({Width = ui.Fill(), Gap = 8}) {
						ui.Label("1D LUT SAMPLES (SampleGradient)", Style = section)
						lut: LutPreview
						ext.SampleGradient(st.Stops[:], lut.Colors[:], blend)
						ui.Custom(draw_lut_preview, {Width = ui.Fill(), Height = ui.Fixed(28), Hit = .Ignore}, User = lut)
					}
				}

				// Right column: live color picker for the selected stop.
				if ui.Column({Width = ui.Fixed(316), Height = ui.Fill(), Pad = ui.Edge(16), Gap = 10}, card_style) {
					ui.Label("STOP COLOR", Style = section)
					if res.Selected >= 0 && res.Selected < len(st.Stops) {
						widgets.ColorPicker(
							&st.Stops[res.Selected].Color,
							{.Field, .Hue, .Alpha, .Hex, .Chip},
							{Width = ui.Fill()},
						)
					} else {
						ui.Label("Select a stop to pick its color.", Style = muted)
					}
				}
			}

			// Shortcut footer bar.
			if ui.Row({Width = ui.Fill(), Align = .Center, Gap = 18}) {
				keycap_hint("Double-click", "Add / Pick Color")
				keycap_hint("Drag Down", "Remove")
				keycap_hint("Del", "Remove")
				keycap_hint("Shift", "Snap 5%")
				keycap_hint("Arrows", "Nudge")
			}
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}
