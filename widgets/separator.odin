package widgets

import ui "../ui"

// SeparatorStyle is the line both separators paint. It has no state: a separator answers neither the
// pointer nor the keyboard, so it has nothing to say per interaction.
SeparatorStyle :: struct {
	Color:     ui.Color,
	Thickness: f32,
}

// HSeparator draws a line across the width it is given, `Thickness` tall, and returns its id. It is a
// plain leaf, so it takes the width of its parent and needs no row to be placed. `Width` left out fills.
HSeparator :: proc(Width: Maybe(ui.Sizing) = nil, Style: ^SeparatorStyle = nil, loc := #caller_location) -> ui.ElementId {
	style := Style if Style != nil else &theme.Separator
	size := Width.? or_else ui.Fill()
	node := ui.OpenNode({Width = size, Height = ui.Fixed(style.Thickness), Hit = .Ignore}, {Background = style.Color}, .Row, loc)
	ui.CloseNode()
	return node
}

// VSeparator is HSeparator on the other axis: a line down the height it is given, `Thickness` wide.
// `Height` left out fills.
VSeparator :: proc(Height: Maybe(ui.Sizing) = nil, Style: ^SeparatorStyle = nil, loc := #caller_location) -> ui.ElementId {
	style := Style if Style != nil else &theme.Separator
	size := Height.? or_else ui.Fill()
	node := ui.OpenNode({Width = ui.Fixed(style.Thickness), Height = size, Hit = .Ignore}, {Background = style.Color}, .Column, loc)
	ui.CloseNode()
	return node
}
