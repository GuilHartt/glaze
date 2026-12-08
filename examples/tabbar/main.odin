package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

Document :: struct {
	Name:    string,
	Summary: string,
	Icon:    ui.Icon,
	Open:    bool,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(660, 260, "Glaze tab bar")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	docs := [?]Document{
		{Name = "main.odin",   Summary = "Application entry point and frame loop.",        Icon = .Code,     Open = true},
		{Name = "layout.odin", Summary = "Four-pass flexbox layout engine.",               Icon = .Layout,   Open = true},
		{Name = "draw.odin",   Summary = "Tessellation, shadows, and command batching.",   Icon = .Image,    Open = true},
		{Name = "input.odin",  Summary = "Pointer hit testing, clicks, and drag-and-drop.", Icon = .Terminal, Open = true},
		{Name = "text.odin",   Summary = "Font atlas caching, wrapping, and ellipsis.",    Icon = .Type,     Open = true},
	}

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		theme := widgets.CurrentTheme()
		title := ui.LabelStyle{Size = 18, Color = theme.Color[.Text]}
		muted := ui.LabelStyle{Size = 14, Color = theme.Color[.Muted], Wrap = .Word}

		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(22), Gap = 12}) {
			if widgets.TabBar({Arrows = .Auto, Reorder = true, Gap = 8, Scroll = {Vertical = .Auto}}) {
				for &doc in docs {
					ui.PushId(doc.Name)
					if widgets.Tab(doc.Name, {Icon = doc.Icon}, &doc.Open) {
						ui.Label(doc.Name, {Hit = .Ignore}, title)
						ui.Label(doc.Summary, {Width = ui.Fill(), Hit = .Ignore}, muted)
					}
					ui.PopId()
				}

				if widgets.Tab("notes.md", {Icon = .Book}) {
					ui.Label("notes.md", {Hit = .Ignore}, title)
					ui.Label("Pinned tab: omitting Open disables the close button.", {Width = ui.Fill(), Hit = .Ignore}, muted)
				}
			}

			closed := false
			for d in docs do if !d.Open do closed = true

			if ui.Row({Width = ui.Fill(), Align = .Center, Justify = .SpaceBetween}) {
				ui.Label("Drag tabs to reorder or press Ctrl+Tab.", {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
				if widgets.LinkButton("Restore tabs", {Disabled = !closed}, Icon = .Undo) {
					for &d in docs do d.Open = true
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
