package main

import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

// BODY is the text every page shows, so the demo stays about the bar and not about the content.
BODY :: "Every tab keeps the width of its name, and a strip that does not fit scrolls. Click a tab to select it, press the x to close it, and the bar reports the index so the caller drops it."

tabs: [dynamic]widgets.TabItem
pages: [dynamic]widgets.TabItem
current: int
page: int

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(720, 440, "Glaze tab bar")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	append(&tabs,
		widgets.TabItem{Text = "main.odin", Icon = .Code, Close = .Hover},
		widgets.TabItem{Text = "layout.odin", Icon = .Layout, Close = .Always},
		widgets.TabItem{Text = "draw.odin", Icon = .Image, Close = .Hover},
		widgets.TabItem{Text = "input.odin", Icon = .Terminal, Close = .Hover},
		widgets.TabItem{Text = "text.odin", Icon = .Type, Close = .Hover},
		widgets.TabItem{Text = "icon.odin", Icon = .Hash, Close = .Hover},
		widgets.TabItem{Text = "scroll.odin", Icon = .Folder, Close = .Hover},
		widgets.TabItem{Text = "notes.md", Icon = .Book},
	)
	append(&pages,
		widgets.TabItem{Text = "Overview", Icon = .Layout},
		widgets.TabItem{Text = "Guides", Icon = .Book},
		widgets.TabItem{Text = "Reference", Icon = .Library},
	)
	current = 1
	defer delete(tabs)
	defer delete(pages)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(24), Gap = 16}) {
			editor()
			disabled()
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.BLACK)
		backend.Render()
		rl.EndDrawing()
	}
}

// editor draws the bar and the page of the current tab. Closing a tab drops it from the list, which is
// what makes the list mutable: it grows and shrinks while the demo runs.
editor :: proc() {
	closed, ok := widgets.TabBar(tabs[:], &current, {Arrows = .Auto})
	if !ok do return

	if closed >= 0 {
		ordered_remove(&tabs, closed)
		if closed < current do current -= 1
		current = clamp(current, 0, max(len(tabs) - 1, 0))
		return
	}

	theme := widgets.CurrentTheme()
	ui.Label(tabs[current].Text, {Width = ui.Fill(), Hit = .Ignore}, {Size = 20, Color = theme.Color[.Text]})
	ui.Label(BODY, {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Muted], Wrap = .Word})
}

// disabled is the same bar with `Disabled` set: it still shows its tabs and the tone of the current one,
// and takes no press. `Arrows = .Always` keeps the paging control visible here, since these tabs fit.
disabled :: proc() {
	theme := widgets.CurrentTheme()
	if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 8}) {
		ui.Label("Disabled, with arrows always shown", {Width = ui.Fill(), Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
		if _, ok := widgets.TabBar(pages[:], &page, {Disabled = true, Arrows = .Always}); ok {
			ui.Label("A disabled bar still shows its tabs and takes no press.", {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Muted], Wrap = .Word})
		}
	}
}