package main

import "core:fmt"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	Flags:         widgets.TreeFlags,
	Selected:      string,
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

ASSETS :: [?]string{
	"hero_mesh.glb",
	"floor_tile.png",
	"studio_hdri.exr",
	"pbr_shader.glsl",
	"ui_theme.json",
	"camera_rig.odin",
	"audio_bank.wav",
	"readme.md",
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(840, 540, "Glaze tree")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		Flags         = {.Lines},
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
			flag_bar(&state)

			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Gap = 16}) {
				scene_panel(&state)
				inspector_panel(&state)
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

flag_toggle :: proc(Label: string, Flags: ^widgets.TreeFlags, Flag: widgets.TreeFlag, loc := #caller_location) {
	on := Flag in Flags^
	if widgets.Checkbox(Label, &on, loc = loc) {
		if on do Flags^ += {Flag}
		else do Flags^ -= {Flag}
	}
}

flag_bar :: proc(S: ^State) {
	if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Pad = ui.Edge(12, 8), Gap = 14, Align = .Center}, panel_box()) {
		flag_toggle("Lines", &S.Flags, .Lines)
		flag_toggle("OpenOnArrow", &S.Flags, .OpenOnArrow)
		flag_toggle("OpenOnDoubleClick", &S.Flags, .OpenOnDoubleClick)
		flag_toggle("NoArrow", &S.Flags, .NoArrow)
		flag_toggle("Bullet", &S.Flags, .Bullet)
		flag_toggle("Framed", &S.Flags, .Framed)
	}
}

node_flags :: proc(S: ^State, Name: string, DefaultOpen := false) -> widgets.TreeFlags {
	flags := S.Flags - {.Bullet}
	if DefaultOpen do flags += {.DefaultOpen}
	if S.Selected == Name do flags += {.Selected}
	return flags
}

leaf_flags :: proc(S: ^State, Name: string) -> widgets.TreeFlags {
	flags := S.Flags & {.NoArrow, .Bullet}
	if S.Selected == Name do flags += {.Selected}
	return flags
}

@(require_results, deferred_none = ui.CloseNode)
prop_row :: proc(Label: string, loc := #caller_location) -> bool {
	theme := widgets.CurrentTheme()
	ui.OpenNode({Width = ui.Fill(), Height = ui.Fit(), Gap = 8, Align = .Center}, {}, .Row, loc)
	ui.Label(Label, {Width = ui.Fixed(48), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
	return true
}

scene_panel :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(12), Gap = 8, Scroll = {Vertical = .Auto}}, panel_box()) {
		ui.Label("Scene Hierarchy", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})

		if widgets.TreeNode("World", {Icon = .Globe, Flags = node_flags(S, "World", DefaultOpen = true)}) {
			if widgets.TreeNode("Camera", {Icon = .Camera, Flags = node_flags(S, "Camera", DefaultOpen = true)}) {
				if prop_row("FOV") {
					widgets.HSlider(&S.CamFov, 30, 110, {Width = ui.Fill()})
					ui.Label(fmt.tprintf("%.0f°", S.CamFov), {Width = ui.Fixed(34), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Text], TextAlign = .Right})
				}
				widgets.Checkbox("HDR Tonemapping", &S.CamHdr)
			}
			if ui.Clicked() do S.Selected = "Camera"

			if widgets.TreeNode("Lighting", {Icon = .Sun, Flags = node_flags(S, "Lighting", DefaultOpen = true)}) {
				if widgets.TreeLeaf("Directional Sun", {Icon = .Sun, Flags = leaf_flags(S, "Directional Sun")}) {
					S.Selected = "Directional Sun"
				}
				if prop_row("Color") {
					widgets.ColorField(&S.SunColor, Config = {Width = ui.Fill()})
				}
				if prop_row("Power") {
					widgets.HSlider(&S.SunIntensity, 0, 5, {Width = ui.Fill()})
				}
			}
			if ui.Clicked() do S.Selected = "Lighting"

			if widgets.TreeNode("Assets", {
				Icon   = .Folder,
				Flags  = node_flags(S, "Assets", DefaultOpen = true),
				Height = ui.Sizing{Kind = .Fit, Max = 115},
				Scroll = {Vertical = .Auto},
			}) {
				for asset in ASSETS {
					ui.PushId(asset)
					if widgets.TreeLeaf(asset, {Icon = .File, Flags = leaf_flags(S, asset)}) {
						S.Selected = asset
					}
					ui.PopId()
				}
			}
			if ui.Clicked() do S.Selected = "Assets"
		}
		if ui.Clicked() do S.Selected = "World"
	}
}

inspector_panel :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(12), Gap = 8, Scroll = {Vertical = .Auto}}, panel_box()) {
		ui.Label("Custom Leaves & Controls", {Hit = .Ignore}, {Size = 15, Color = theme.Color[.Text]})

		if widgets.TreeNode("Render Layer", {Icon = .Layers3, Flags = node_flags(S, "Render Layer", DefaultOpen = true)}) {
			if widgets.TreeItem({Flags = leaf_flags(S, "Hero Mesh")}) {
				ui.Glyph(.Box, {Hit = .Ignore}, {Color = theme.Color[.Muted], Size = 14})
				ui.Label("Hero Mesh", {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Text]})
				if widgets.ButtonIcon(.Eye if S.MeshVisible else .Ban, {Width = ui.Fixed(24), Height = ui.Fixed(24)}) {
					S.MeshVisible = !S.MeshVisible
				}
			}
			if ui.Clicked() do S.Selected = "Hero Mesh"

			if widgets.TreeItem({Flags = leaf_flags(S, "Lighting Switch")}) {
				ui.Label("Lighting", {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Text]})
				widgets.Switch("", &S.LightsEnabled)
			}
			if ui.Clicked() do S.Selected = "Lighting Switch"

			if widgets.TreeItem({Flags = leaf_flags(S, "Environment")}) {
				ui.Label("Env", {Width = ui.Fixed(34), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
				widgets.TextInput(&S.EnvName, {Width = ui.Fill()})
			}
			if ui.Clicked() do S.Selected = "Environment"
			if widgets.TreeNode("Shadows", {Icon = .Contrast, Flags = node_flags(S, "Shadows", DefaultOpen = true)}) {
				widgets.Checkbox("Cast Shadows", &S.MeshShadows)
				if prop_row("Scale") {
					widgets.HSlider(&S.MeshScale, 0.2, 3.0, {Width = ui.Fill()})
				}
				if widgets.Button("Reset Defaults", {Width = ui.Fill()}) {
					S.MeshScale = 1.0
					S.MeshShadows = true
				}
			}
			if ui.Clicked() do S.Selected = "Shadows"
		}
		if ui.Clicked() do S.Selected = "Render Layer"
	}
}
