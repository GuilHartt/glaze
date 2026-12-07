package main

import "core:fmt"
import "core:math"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ext "../../extensions"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	Mode:          int, // 0 = Single curve, 1 = Multi-channel (X/Y/Z)
	Preset:        int,
	SnapGrid:      bool,
	Shaded:        bool,
	Playing:       bool,
	Playhead:      f32,
	MultiPlayhead: f32,
	Single:        [dynamic]ext.CurvePoint,
	ChanX:         [dynamic]ext.CurvePoint,
	ChanY:         [dynamic]ext.CurvePoint,
	ChanZ:         [dynamic]ext.CurvePoint,
	HideX:         bool,
	HideY:         bool,
	HideZ:         bool,
}

PreviewData :: struct {
	Time:  f32,
	Value: f32,
}

PRESET_LABELS := [?]string{"Ease In Out", "Linear", "Ease In", "Ease Out", "Smooth Step", "Bell", "Bounce"}
PRESET_VALUES := [?]ext.CurvePreset{.EaseInOut, .Linear, .EaseIn, .EaseOut, .SmoothStep, .Bell, .Bounce}
TANGENT_LABELS := [?]string{"Auto", "Aligned", "Free", "Linear", "Step"}
MODE_LABELS := [?]string{"Single Curve", "Multi-Channel"}

init_channels :: proc(St: ^State) {
	ext.ApplyCurvePreset(&St.Single, .EaseInOut)

	clear(&St.ChanX)
	append(&St.ChanX,
		ext.CurvePoint{Time = 0.0, Value = -0.6, Mode = .Auto},
		ext.CurvePoint{Time = 0.7, Value = 0.85, Mode = .Auto},
		ext.CurvePoint{Time = 1.4, Value = -0.25, Mode = .Auto},
		ext.CurvePoint{Time = 2.0, Value = 0.4, Mode = .Auto},
	)
	ext.AutoTangents(St.ChanX[:])

	clear(&St.ChanY)
	append(&St.ChanY,
		ext.CurvePoint{Time = 0.0, Value = 0.0, OutHandle = {0.25, 0.9}, Mode = .Aligned},
		ext.CurvePoint{Time = 0.9, Value = 0.55, InHandle = {-0.25, 0}, OutHandle = {0.25, 0}, Mode = .Aligned},
		ext.CurvePoint{Time = 2.0, Value = -0.5, Mode = .Auto},
	)
	ext.AutoTangents(St.ChanY[:])

	clear(&St.ChanZ)
	append(&St.ChanZ,
		ext.CurvePoint{Time = 0.0, Value = -0.8, Mode = .Linear},
		ext.CurvePoint{Time = 0.6, Value = 0.2, Mode = .Linear},
		ext.CurvePoint{Time = 1.3, Value = 0.2, Mode = .Step},
		ext.CurvePoint{Time = 2.0, Value = 0.8, Mode = .Linear},
	)
}

draw_motion_preview :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	d := (^PreviewData)(User)
	cy := Rect.y + Rect.h * 0.5
	x0 := Rect.x + 12
	x1 := Rect.x + Rect.w - 12
	if x1 <= x0 do return

	ui.AddLine({x0, cy}, {x1, cy}, ui.Hex(0x2B2B2B), 2)
	v := clamp(d.Value, 0, 1)
	px := x0 + (x1 - x0) * v
	ui.AddLine({x0, cy}, {px, cy}, ui.Hex(0x5B8CFF), 2.5)
	ui.AddCircleFilled({px, cy}, 8, ui.Hex(0x5B8CFF, 55))
	ui.AddCircleFilled({px, cy}, 4.5, ui.Hex(0xF2F2F2))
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
	rl.InitWindow(980, 620, "Glaze curve editor")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	st := State{
		Shaded        = true,
		Playhead      = 0.35,
		MultiPlayhead = 0.65,
	}
	init_channels(&st)
	defer {
		delete(st.Single)
		delete(st.ChanX)
		delete(st.ChanY)
		delete(st.ChanZ)
	}

	card_style := ui.BoxStyle{
		Background   = ui.Hex(0x151515),
		BorderColor  = ui.Hex(0x2B2B2B),
		BorderWidth  = ui.Edge(1),
		CornerRadius = ui.Corners(8),
	}
	muted := ui.LabelStyle{Color = ui.Hex(0x9A9A9A), Size = 13}
	section := ui.LabelStyle{Color = ui.Hex(0x9A9A9A), Size = 12}
	title_style := ui.LabelStyle{Color = ui.Hex(0xF2F2F2), Size = 16}

	for !rl.WindowShouldClose() {
		backend.Update()
		dt := rl.GetFrameTime()
		if st.Playing {
			if st.Mode == 0 {
				st.Playhead = math.mod(st.Playhead + dt * 0.45, 1.0)
			} else {
				st.MultiPlayhead = math.mod(st.MultiPlayhead + dt * 0.55, 2.0)
			}
		}

		flags := ext.CurveFlags{}
		if st.SnapGrid do flags += {.SnapGrid}
		if st.Shaded do flags += {.Shaded}

		channels := [3]ext.CurveChannel{
			{Label = "Position X", Points = &st.ChanX, Hidden = st.HideX},
			{Label = "Position Y", Points = &st.ChanY, Hidden = st.HideY},
			{Label = "Scale",      Points = &st.ChanZ, Hidden = st.HideZ},
		}

		res: ext.CurveResult

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(18), Gap = 14}) {
			// Header bar.
			if ui.Row({Width = ui.Fill(), Align = .Center, Justify = .SpaceBetween}) {
				ui.Label("Curve Editor", Style = title_style)
				if widgets.Button(
					"Pause" if st.Playing else "Play",
					{Width = ui.Fixed(92)},
					Icon = .Pause if st.Playing else .Play,
				) {
					st.Playing = !st.Playing
				}
			}

			// Workspace: curve canvas + right inspector.
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 14}) {
				// Left column: editor canvas + live evaluation strip.
				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 12}) {
					if st.Mode == 0 {
						ext.CurveEditor(
							&st.Single,
							{
								Width    = ui.Fill(),
								Height   = ui.Fill(),
								Flags    = flags + {.ClampBounds},
								MinX     = 0, MaxX = 1,
								MinY     = 0, MaxY = 1,
								Playhead = &st.Playhead,
							},
							Result = &res,
						)
					} else {
						ext.MultiCurveEditor(
							channels[:],
							{
								Width    = ui.Fill(),
								Height   = ui.Fill(),
								Flags    = flags,
								MinX     = 0, MaxX = 2,
								MinY     = -1, MaxY = 1,
								Playhead = &st.MultiPlayhead,
							},
							Result = &res,
						)
						st.HideX = channels[0].Hidden
						st.HideY = channels[1].Hidden
						st.HideZ = channels[2].Hidden
					}

					// Compact live evaluation strip.
					if ui.Row({Width = ui.Fill(), Height = ui.Fixed(44), Pad = ui.Edge(14, 0), Gap = 14, Align = .Center}, card_style) {
						if st.Mode == 0 {
							val := ext.EvaluateCurve(st.Single[:], st.Playhead)
							ui.Label(fmt.tprintf("t = %.2f", st.Playhead), {Width = ui.Fixed(68)}, muted)
							ui.Custom(draw_motion_preview, {Width = ui.Fill(), Height = ui.Fixed(24), Hit = .Ignore}, User = PreviewData{st.Playhead, val})
							ui.Label(fmt.tprintf("v = %.3f", val), {Width = ui.Fixed(82)}, {Color = ui.Hex(0xF2F2F2), Size = 13, TextAlign = .Right})
						} else {
							vx := ext.EvaluateCurve(st.ChanX[:], st.MultiPlayhead)
							vy := ext.EvaluateCurve(st.ChanY[:], st.MultiPlayhead)
							vz := ext.EvaluateCurve(st.ChanZ[:], st.MultiPlayhead)
							ui.Label(fmt.tprintf("t = %.2fs", st.MultiPlayhead), {Width = ui.Fixed(78)}, muted)
							ui.Label(fmt.tprintf("X: %.2f", vx), {Width = ui.Fill()}, {Color = ui.Hex(0x5B8CFF), Size = 13})
							ui.Label(fmt.tprintf("Y: %.2f", vy), {Width = ui.Fill()}, {Color = ui.Hex(0x34D399), Size = 13})
							ui.Label(fmt.tprintf("Scale: %.2f", vz), {Width = ui.Fill()}, {Color = ui.Hex(0xF59E0B), Size = 13})
						}
					}
				}

				// Right inspector sidebar.
				if ui.Column({Width = ui.Fixed(228), Height = ui.Fill(), Pad = ui.Edge(16), Gap = 14}, card_style) {
					if ui.Column({Width = ui.Fill(), Gap = 6}) {
						ui.Label("EDITOR", Style = section)
						widgets.DropDown(&st.Mode, MODE_LABELS[:], {Width = ui.Fill()})
					}

					if st.Mode == 0 {
						if ui.Column({Width = ui.Fill(), Gap = 6}) {
							ui.Label("PRESET", Style = section)
							if widgets.DropDown(&st.Preset, PRESET_LABELS[:], {Width = ui.Fill()}) {
								ext.ApplyCurvePreset(&st.Single, PRESET_VALUES[st.Preset])
							}
						}
					}

					if ui.Column({Width = ui.Fill(), Gap = 8}) {
						ui.Label("DISPLAY", Style = section)
						widgets.Checkbox("Snap to Grid", &st.SnapGrid)
						widgets.Checkbox("Shaded Fill", &st.Shaded)
					}

					if ui.Column({Width = ui.Fill(), Gap = 8}) {
						ui.Label("KEYFRAME", Style = section)

						active_pts: ^[dynamic]ext.CurvePoint
						if st.Mode == 0 {
							active_pts = &st.Single
						} else if res.SelectedChannel >= 0 && res.SelectedChannel < len(channels) {
							active_pts = channels[res.SelectedChannel].Points
						}

						if active_pts != nil && res.SelectedPoint >= 0 && res.SelectedPoint < len(active_pts^) {
							pt := &active_pts^[res.SelectedPoint]
							min_x: f32 = 0
							max_x: f32 = 1 if st.Mode == 0 else 2
							min_y: f32 = 0 if st.Mode == 0 else -1
							max_y: f32 = 1

							if widgets.NumberInput(&pt.Time, {
								Width    = ui.Fill(),
								Min      = min_x,
								Max      = max_x,
								Step     = 0.005,
								Decimals = 3,
								Prefix   = "T  ",
							}) {
								ext.SortCurve(active_pts^[:])
								ext.AutoTangents(active_pts^[:])
							}
							if widgets.NumberInput(&pt.Value, {
								Width    = ui.Fill(),
								Min      = min_y,
								Max      = max_y,
								Step     = 0.005,
								Decimals = 3,
								Prefix   = "V  ",
							}) {
								ext.AutoTangents(active_pts^[:])
							}

							tmode := int(pt.Mode)
							if widgets.DropDown(&tmode, TANGENT_LABELS[:], {Width = ui.Fill()}) {
								new_mode := ext.TangentMode(tmode)
								if (new_mode == .Aligned || new_mode == .Free) && pt.InHandle == {} && pt.OutHandle == {} {
									pt.Mode = .Auto
									ext.AutoTangents(active_pts^[:])
								}
								pt.Mode = new_mode
								ext.AutoTangents(active_pts^[:])
							}
						} else {
							ui.Label("Click a keyframe to inspect its time, value, and tangent.", {Width = ui.Fill()}, {
								Color = ui.Hex(0x8A8A8A),
								Size  = 13,
								Wrap  = .Word,
							})
						}
					}
				}
			}

			// Shortcut footer bar.
			if ui.Row({Width = ui.Fill(), Align = .Center, Gap = 18}) {
				keycap_hint("Double-click", "Add")
				keycap_hint("Del", "Remove")
				keycap_hint("1-5", "Tangents")
				keycap_hint("Alt + Drag", "Break Handle")
				keycap_hint("F", "Fit View")
			}
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}
