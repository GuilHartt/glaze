package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(560, 380, "Glaze buttons")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	status := "Click any button, icon, or link."

	flat := widgets.CurrentButtonStyle()
	for &box in flat.Box do box.CornerRadius = {}

	underlined := widgets.CurrentLinkButtonStyle()
	underlined.Underline = .Always

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		theme := widgets.CurrentTheme()
		heading := ui.LabelStyle{Size = 16, Color = theme.Color[.Text]}
		muted := ui.LabelStyle{Size = 14, Color = theme.Color[.Muted]}
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(28), Gap = 18, Justify = .Center}) {
			ui.Label("Buttons", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 10, Align = .Center}) {
				if widgets.Button("Rounded") do status = "Rounded clicked"
				if widgets.Button("Save", Icon = .Save) do status = "Saved"
				widgets.Tooltip("Save changes (Ctrl+S)", {Placement = .Bottom})
				if widgets.Button("Flat", Style = &flat, Icon = .Download) do status = "Downloaded"
				widgets.Button("Disabled", {Disabled = true})
				widgets.Tooltip("Disabled button tooltip.", {AllowDisabled = true, Placement = .Bottom})
			}

			ui.Label("Icon buttons & tooltips", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 8, Align = .Center}) {
				icon := widgets.WidgetConfig{Width = ui.Fixed(34), Height = ui.Fixed(34)}
				if widgets.ButtonIcon(.Plus, icon) do status = "Added item"
				widgets.Tooltip("Add item", {Placement = .Bottom})

				if widgets.ButtonIcon(.Heart, icon) do status = "Liked"
				widgets.Tooltip("Favorite", {Placement = .Bottom})

				if widgets.ButtonIcon(.Share, icon) do status = "Shared"
				if widgets.TooltipBox({Placement = .Bottom, Delay = 0.25}) {
					ui.Label("Share Link", {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Text]})
					ui.Label("Copies a read-only URL to the clipboard.", {Width = ui.Fit(), Hit = .Ignore}, {Size = 12, Color = theme.Color[.Muted], Wrap = .Word})
				}

				if widgets.ButtonIcon(.Settings, icon) do status = "Opened settings"
				widgets.Tooltip("Preferences", {Placement = .Bottom})

				widgets.ButtonIcon(.Trash, {Width = ui.Fixed(34), Height = ui.Fixed(34), Disabled = true})
				widgets.Tooltip("Nothing selected to delete.", {AllowDisabled = true, Placement = .Bottom})
			}

			ui.Label("Link buttons", {Hit = .Ignore}, heading)
			if ui.Row({Gap = 18, Align = .Center}) {
				if widgets.LinkButton("Documentation") do status = "Opened documentation"
				if widgets.LinkButton("Glaze on GitHub", Icon = .Link) do rl.OpenURL("https://github.com/GuilHartt/glaze")
				if widgets.LinkButton("Always underlined", Style = &underlined, Icon = .Globe) do status = "Opened link"
				widgets.LinkButton("Disabled", {Disabled = true})
			}

			widgets.HSeparator()
			ui.Label(status, {Hit = .Ignore}, muted)
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}
