package main

import "core:fmt"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

State :: struct {
	ShowGrid:      bool,
	ShowWireframe: bool,
	ShowColliders: bool,
	AutoSave:      bool,
	DebugBuild:    bool,
	Playing:       bool,
	SnapStep:      f64,
	LastAction:    string,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(760, 440, "Glaze menu bar")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		ShowGrid   = true,
		AutoSave   = true,
		DebugBuild = true,
		SnapStep   = 0.25,
		LastAction = "Ready",
	}

	bar_menu := widgets.CurrentMenuStyle()
	bar_menu.Button = widgets.CurrentButtonIconStyle()
	bar_menu.Button.FontSize = 14
	bar_menu.Button.Pad = ui.Edge(10, 5)
	bar_menu.PanelGap = 2

	menu_check := widgets.CurrentCheckboxStyle()
	menu_check.FontSize = 14
	menu_check.Metric = 15
	menu_check.Pad = ui.Edge(8, 5)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		theme := widgets.CurrentTheme()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill()}) {
			menu_bar(&state, &bar_menu, &menu_check)

			if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 8, Justify = .Center, Align = .Center}) {
				ui.Label(state.LastAction, {Hit = .Ignore}, {Size = 16, Color = theme.Color[.Text]})
				ui.Label(
					fmt.tprintf("State: %s   |   Grid: %v   |   Wireframe: %v   |   Snap: %.2fm", "Playing" if state.Playing else "Editing", state.ShowGrid, state.ShowWireframe, state.SnapStep),
					{Hit = .Ignore},
					{Size = 13, Color = theme.Color[.Muted]},
				)
			}
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}

menu_bar :: proc(S: ^State, Style: ^widgets.MenuStyle, Check: ^widgets.CheckboxStyle) {
	theme := widgets.CurrentTheme()
	strip := ui.BoxStyle{
		Background  = theme.Color[.Surface],
		BorderColor = theme.Color[.BorderColor],
		BorderWidth = {Bottom = 1},
	}
	if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Pad = ui.Edge(8, 4), Gap = 2, Align = .Center}, strip) {
		ui.Glyph(.Layers3, {Pad = {Left = 4, Right = 8}, Hit = .Ignore}, {Color = theme.Color[.Accent], Size = 16})

		if widgets.MenuButton("File", {NoChevron = true}, Style) {
			if widgets.MenuItem("New Scene", {Icon = .File, Shortcut = "Ctrl+N"}) do S.LastAction = "Created new scene"
			if widgets.MenuItem("Open Scene...", {Icon = .Folder, Shortcut = "Ctrl+O"}) do S.LastAction = "Opened scene browser"
			if widgets.MenuItem("Save", {Icon = .Save, Shortcut = "Ctrl+S"}) do S.LastAction = "Saved scene"
			if widgets.MenuItem("Save All", {Icon = .Files, Shortcut = "Ctrl+Shift+S"}) do S.LastAction = "Saved all assets"
			widgets.HSeparator()
			if widgets.MenuButton("Export", Icon = .Download) {
				if widgets.MenuItem("GLTF 2.0 (.glb)", {Icon = .Box}) do S.LastAction = "Exported GLTF 2.0 mesh"
				if widgets.MenuItem("Wavefront (.obj)", {Icon = .Boxes}) do S.LastAction = "Exported OBJ mesh"
				if widgets.MenuItem("Asset Bundle (.pak)", {Icon = .Package}) do S.LastAction = "Exported asset bundle"
				widgets.HSeparator()
				if widgets.MenuButton("Textures", Icon = .Images) {
					if widgets.MenuItem("PNG (Lossless)", {Icon = .Image}) do S.LastAction = "Exported PNG textures"
					if widgets.MenuItem("KTX2 (Compressed)", {Icon = .Archive}) do S.LastAction = "Exported KTX2 textures"
					if widgets.MenuItem("HDR Environment", {Icon = .Sun}) do S.LastAction = "Exported HDR skybox"
				}
			}
			widgets.HSeparator()
			widgets.Checkbox("Auto Save", &S.AutoSave, {Width = ui.Fill()}, Check)
			widgets.HSeparator()
			widgets.MenuItem("Close Project", {Icon = .X, Disabled = true})
		}

		if widgets.MenuButton("Edit", {NoChevron = true}, Style) {
			if widgets.MenuItem("Undo", {Icon = .Undo, Shortcut = "Ctrl+Z"}) do S.LastAction = "Undo"
			if widgets.MenuItem("Redo", {Icon = .Redo, Shortcut = "Ctrl+Y"}) do S.LastAction = "Redo"
			widgets.HSeparator()
			if widgets.MenuItem("Cut", {Icon = .Scissors, Shortcut = "Ctrl+X"}) do S.LastAction = "Cut selection"
			if widgets.MenuItem("Copy", {Icon = .Copy, Shortcut = "Ctrl+C"}) do S.LastAction = "Copied selection"
			if widgets.MenuItem("Paste", {Icon = .Clipboard, Shortcut = "Ctrl+V"}) do S.LastAction = "Pasted selection"
			if widgets.MenuItem("Duplicate", {Icon = .Layers3, Shortcut = "Ctrl+D"}) do S.LastAction = "Duplicated entity"
			if widgets.MenuItem("Delete", {Icon = .Trash, Shortcut = "Del"}) do S.LastAction = "Deleted entity"
			widgets.HSeparator()
			if widgets.MenuItem("Preferences...", {Icon = .Settings, Shortcut = "Ctrl+,"}) do S.LastAction = "Opened preferences"
		}

		if widgets.MenuButton("Scene", {NoChevron = true}, Style) {
			if widgets.MenuButton("Add Entity", Icon = .Plus) {
				if widgets.MenuItem("Mesh", {Icon = .Box}) do S.LastAction = "Spawned Mesh entity"
				if widgets.MenuItem("Camera", {Icon = .Camera}) do S.LastAction = "Spawned Camera entity"
				if widgets.MenuItem("Directional Light", {Icon = .Sun}) do S.LastAction = "Spawned Directional Light"
				if widgets.MenuItem("Empty Group", {Icon = .Folders}) do S.LastAction = "Spawned Empty Group"
			}
			widgets.HSeparator()
			if widgets.MenuItem("Bake Lighting", {Icon = .Zap, Shortcut = "Ctrl+B"}) do S.LastAction = "Baking lightmaps..."
			if widgets.MenuItem("Reload Shaders", {Icon = .Wrench, Shortcut = "Ctrl+R"}) do S.LastAction = "Shaders reloaded"
		}

		if widgets.MenuButton("View", {NoChevron = true}, Style) {
			widgets.Checkbox("Show Grid", &S.ShowGrid, {Width = ui.Fill()}, Check)
			widgets.Checkbox("Wireframe", &S.ShowWireframe, {Width = ui.Fill()}, Check)
			widgets.Checkbox("Colliders", &S.ShowColliders, {Width = ui.Fill()}, Check)
			widgets.HSeparator()
			if ui.Row({Width = ui.Fill(), Pad = ui.Edge(8, 4), Gap = 8, Align = .Center}) {
				ui.Label("Snap", {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
				widgets.HSlider(&S.SnapStep, 0.05, 1.0, {Width = ui.Fill()})
				ui.Label(fmt.tprintf("%.2f", S.SnapStep), {Width = ui.Fixed(34), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted], TextAlign = .Right})
			}
			widgets.HSeparator()
			if widgets.MenuItem("Profiler", {Icon = .Cpu, Shortcut = "F3"}) do S.LastAction = "Toggled profiler"
			if widgets.MenuItem("Console", {Icon = .Terminal, Shortcut = "`"}) do S.LastAction = "Toggled console"
			if widgets.MenuItem("Fullscreen", {Icon = .Maximize, Shortcut = "F11"}) do S.LastAction = "Toggled fullscreen"
		}

		if widgets.MenuButton("Build", {NoChevron = true}, Style) {
			if widgets.MenuItem("Stop Scene" if S.Playing else "Play Scene", {Icon = .Pause if S.Playing else .Play, Shortcut = "F5"}) {
				S.Playing = !S.Playing
				S.LastAction = "Scene playing" if S.Playing else "Scene stopped"
			}
			if widgets.MenuItem("Build Project", {Icon = .Hammer, Shortcut = "Ctrl+Shift+B"}) do S.LastAction = "Building project..."
			widgets.HSeparator()
			widgets.Checkbox("Debug Symbols", &S.DebugBuild, {Width = ui.Fill()}, Check)
			if widgets.MenuItem("Memory Inspector", {Icon = .Bug}) do S.LastAction = "Opened memory inspector"
		}

		if widgets.MenuButton("Help", {NoChevron = true}, Style) {
			if widgets.MenuItem("Documentation", {Icon = .Book, Shortcut = "F1"}) do S.LastAction = "Opened documentation"
			if widgets.MenuItem("Glaze on GitHub", {Icon = .Code}) do rl.OpenURL("https://github.com/GuilHartt/glaze")
			widgets.HSeparator()
			if widgets.MenuItem("About Engine", {Icon = .Sparkles}) do S.LastAction = "Glaze UI Engine Demo"
		}

		if ui.Row({Width = ui.Fill(), Hit = .Ignore}) {}

		if widgets.ButtonIcon(.Pause if S.Playing else .Play, {Width = ui.Fixed(28), Height = ui.Fixed(28)}) {
			S.Playing = !S.Playing
			S.LastAction = "Scene playing" if S.Playing else "Scene stopped"
		}
		widgets.Tooltip("Stop scene (F5)" if S.Playing else "Play scene (F5)", {Placement = .Bottom})

		if widgets.MenuButtonIcon(.Layout, {Width = ui.Fixed(28), Height = ui.Fixed(28)}, Style) {
			if widgets.MenuItem("Default Workspace", {Icon = .Monitor}) do S.LastAction = "Loaded Default layout"
			if widgets.MenuItem("Shader Editor", {Icon = .Palette}) do S.LastAction = "Loaded Shader layout"
			widgets.HSeparator()
			if widgets.MenuItem("Reset Layout", {Icon = .Wrench}) do S.LastAction = "Layout reset"
		}
		widgets.Tooltip("Workspace layout", {Placement = .Bottom})
	}
}
