package main

import "core:fmt"
import rl "vendor:raylib"
import backend "../../backends/raylib"
import ui "../../ui"
import widgets "../../widgets"

DEFAULT_TABS :: [?]widgets.TabItem{
	{Text = "main.odin",   Icon = .Code,     Close = .Hover},
	{Text = "layout.odin", Icon = .Layout,   Close = .Always},
	{Text = "draw.odin",   Icon = .Image,    Close = .Hover},
	{Text = "input.odin",  Icon = .Terminal, Close = .Hover},
	{Text = "text.odin",   Icon = .Type,     Close = .Hover},
	{Text = "scroll.odin", Icon = .Folder,   Close = .Hover},
	{Text = "notes.md",    Icon = .Book},
}

State :: struct {
	Tabs:      [dynamic]widgets.TabItem,
	Current:   int,
	EventBuf:  [128]u8,
	LastEvent: string,
}

main :: proc() {
	rl.SetTraceLogLevel(.WARNING)
	rl.InitWindow(660, 260, "Glaze tab bar")
	defer rl.CloseWindow()
	rl.SetTargetFPS(60)
	backend.Setup()

	state := State{
		Current   = 1,
		LastEvent = "Click a tab to select, drag to reorder, press x to close, or use Ctrl+Tab.",
	}
	reset_tabs(&state)
	defer delete(state.Tabs)

	for !rl.WindowShouldClose() {
		backend.Update()

		ui.Begin()
		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Pad = ui.Edge(22)}) {
			editor(&state)
		}
		ui.End()

		rl.BeginDrawing()
		rl.ClearBackground(rl.Color{18, 18, 18, 255})
		backend.Render()
		rl.EndDrawing()
	}
}

reset_tabs :: proc(S: ^State) {
	clear(&S.Tabs)
	for item in DEFAULT_TABS do append(&S.Tabs, item)
	S.Current = clamp(S.Current, 0, len(S.Tabs) - 1)
}

editor :: proc(S: ^State) {
	theme := widgets.CurrentTheme()
	res: widgets.TabBarResult
	if widgets.TabBar(S.Tabs[:], &S.Current, {Arrows = .Auto, Reorder = true}, Result = &res) {
		if closed, ok := res.Closed.?; ok {
			S.LastEvent = fmt.bprintf(S.EventBuf[:], "Closed %s", S.Tabs[closed].Text)
			ordered_remove(&S.Tabs, closed)
			if closed < S.Current do S.Current -= 1
			S.Current = clamp(S.Current, 0, max(len(S.Tabs) - 1, 0))
			return
		}
		if moved, ok := res.Moved.?; ok {
			S.LastEvent = fmt.bprintf(S.EventBuf[:], "Moved %s (%d -> %d)", S.Tabs[moved.To].Text, moved.From + 1, moved.To + 1)
		}

		if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Gap = 10}) {
			if ui.Row({Width = ui.Fill(), Align = .Center, Justify = .SpaceBetween}) {
				ui.Label(S.Tabs[S.Current].Text, {Hit = .Ignore}, {Size = 18, Color = theme.Color[.Text]})
				ui.Label(fmt.tprintf("%d / %d", S.Current + 1, len(S.Tabs)), {Hit = .Ignore}, {Size = 13, Color = theme.Color[.Muted]})
			}
			ui.Label(S.LastEvent, {Width = ui.Fill(), Hit = .Ignore}, {Size = 14, Color = theme.Color[.Muted], Wrap = .Word})

			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Hit = .Ignore}) {}
			if len(S.Tabs) < len(DEFAULT_TABS) {
				if widgets.LinkButton("Restore closed tabs", Icon = .Folder) {
					reset_tabs(S)
					S.LastEvent = "Restored all tabs."
				}
			}
		}
	}
}
