package main

import "core:fmt"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	ShowLines:     bool,
	OpenOnArrow:   bool,
	OpenOnDbl:     bool,
	NoArrow:       bool,
	UseBullets:    bool,
	UseFramed:     bool,
	Selected:      int,
	CamFov:        f64,
	CamHdr:        bool,
	SunColor:      ui.Color,
	SunIntensity:  f64,
	LightsEnabled: bool,
	MeshVisible:   bool,
	MeshShadows:   bool,
	MeshScale:     f64,
	EnvName:       [dynamic]u8,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(840, 540, "Glaze tree")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		ShowLines     = true,
		CamFov        = 60,
		CamHdr        = true,
		SunColor      = ui.Hex(0xF6C46D),
		SunIntensity  = 2.4,
		LightsEnabled = true,
		MeshVisible   = true,
		MeshShadows   = true,
		MeshScale     = 1.0,
	}
	append(&state.EnvName, "Studio HDRI")
	defer delete(state.EnvName)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(20), Gap = 14}) {
			controls(&state)
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 16}) {
				scene_tree(&state)
				inspector_tree(&state)
			}
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}

panel_box :: proc() -> ui.BoxStyle {
	theme := widgets.CurrentTheme()
	return {
		Background   = theme.Color[.Surface],
		BorderColor  = theme.Color[.BorderColor],
		BorderWidth  = ui.Edge(1),
		CornerRadius = ui.Corners(theme.Metric[.Radius]),
	}
}

controls :: proc(S: ^State) {
	if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Pad = ui.Edge(12, 8), Gap = 14, Align = .Center}, panel_box()) {
		widgets.Checkbox("Lines", &S.ShowLines)
		widgets.Checkbox("OpenOnArrow", &S.OpenOnArrow)
		widgets.Checkbox("OpenOnDoubleClick", &S.OpenOnDbl)
		widgets.Checkbox("NoArrow", &S.NoArrow)
		widgets.Checkbox("Bullet", &S.UseBullets)
		widgets.Checkbox("Framed", &S.UseFramed)
	}
}

node_flags :: proc(S: ^State, Id: int, DefaultOpen := false) -> widgets.TreeFlags {
	flags: widgets.TreeFlags
	if DefaultOpen do flags += {.DefaultOpen}
	if S.ShowLines do flags += {.Lines}
	if S.OpenOnArrow do flags += {.OpenOnArrow}
	if S.OpenOnDbl do flags += {.OpenOnDoubleClick}
	if S.NoArrow do flags += {.NoArrow}
	if S.UseFramed do flags += {.Framed}
	if S.Selected == Id do flags += {.Selected}
	return flags
}

leaf_flags :: proc(S: ^State, Id: int) -> widgets.TreeFlags {
	flags: widgets.TreeFlags
	if S.NoArrow do flags += {.NoArrow}
	if S.UseBullets do flags += {.Bullet}
	if S.Selected == Id do flags += {.Selected}
	return flags
}

scene_tree :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(12), Gap = 6, Scroll = {Vertical = .Auto}}, panel_box()) {
		ui.Label("Scene Hierarchy", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})

		res: widgets.TreeResult
		if widgets.TreeNode("World", {Icon = .Globe, Flags = node_flags(S, 1, DefaultOpen = true)}, Result = &res) {
			if res.Clicked do S.Selected = 1

			if widgets.TreeNode("Camera", {Icon = .Camera, Flags = node_flags(S, 2, DefaultOpen = true)}, Result = &res) {
				if res.Clicked do S.Selected = 2
				if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Gap = 8, Align = .Center}) {
					ui.Label("FOV", {Width = ui.Fixed(44), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
					widgets.HSlider(&S.CamFov, 30, 110, {Width = ui.Fill()})
					ui.Label(fmt.tprintf("%.0f°", S.CamFov), {Width = ui.Fixed(34), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Text], TextAlign = .Right})
				}
				widgets.Checkbox("HDR Tonemapping", &S.CamHdr)
			} else if res.Clicked {
				S.Selected = 2
			}

			if widgets.TreeNode("Lighting", {Icon = .Sun, Flags = node_flags(S, 3, DefaultOpen = true)}, Result = &res) {
				if res.Clicked do S.Selected = 3
				if widgets.TreeLeaf("Directional Sun", {Icon = .Sun, Flags = leaf_flags(S, 4)}) do S.Selected = 4
				if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Gap = 8, Align = .Center}) {
					ui.Label("Color", {Width = ui.Fixed(48), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
					widgets.ColorField(&S.SunColor, Config = {Width = ui.Fill()})
				}
				if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Gap = 8, Align = .Center}) {
					ui.Label("Power", {Width = ui.Fixed(48), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
					widgets.HSlider(&S.SunIntensity, 0, 5, {Width = ui.Fill()})
				}
			} else if res.Clicked {
				S.Selected = 3
			}

			if widgets.TreeLeaf("README.md", {Icon = .Book, Flags = leaf_flags(S, 5)}) do S.Selected = 5
		} else if res.Clicked {
			S.Selected = 1
		}
	}
}

inspector_tree :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(12), Gap = 6, Scroll = {Vertical = .Auto}}, panel_box()) {
		ui.Label("Custom Leaves & Controls", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})

		res: widgets.TreeResult
		if widgets.TreeNode("Render Layer", {Icon = .Layers3, Flags = node_flags(S, 10, DefaultOpen = true)}, Result = &res) {
			if res.Clicked do S.Selected = 10

			leaf: widgets.TreeResult
			if widgets.TreeLeafRow({Flags = leaf_flags(S, 11)}, Result = &leaf) {
				ui.Glyph(.Box, {Hit = .Ignore}, {Color = theme.Color[.Muted], Size = 14})
				ui.Label("Hero Mesh", {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Text]})
				if widgets.ButtonIcon(.Eye if S.MeshVisible else .Ban, {Width = ui.Fixed(24), Height = ui.Fixed(24)}) {
					S.MeshVisible = !S.MeshVisible
				}
			}
			if leaf.Clicked do S.Selected = 11

			if widgets.TreeLeafRow({Flags = leaf_flags(S, 12)}, Result = &leaf) {
				ui.Label("Lighting", {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Text]})
				widgets.Switch("", &S.LightsEnabled)
			}
			if leaf.Clicked do S.Selected = 12

			if widgets.TreeLeafRow({Flags = leaf_flags(S, 13)}, Result = &leaf) {
				ui.Label("Env", {Width = ui.Fixed(34), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
				widgets.TextInput(&S.EnvName, {Width = ui.Fill()})
			}
			if leaf.Clicked do S.Selected = 13

			if widgets.TreeNode("Shadows", {Icon = .Contrast, Flags = node_flags(S, 14, DefaultOpen = true)}, Result = &res) {
				if res.Clicked do S.Selected = 14
				widgets.Checkbox("Cast Shadows", &S.MeshShadows)
				if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Gap = 8, Align = .Center}) {
					ui.Label("Scale", {Width = ui.Fixed(44), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
					widgets.HSlider(&S.MeshScale, 0.2, 3.0, {Width = ui.Fill()})
				}
				if widgets.Button("Reset Defaults", {Width = ui.Fill()}) {
					S.MeshScale = 1.0
					S.MeshShadows = true
				}
			} else if res.Clicked {
				S.Selected = 14
			}
		} else if res.Clicked {
			S.Selected = 10
		}
	}
}
