package widgets

import "core:math"
import ui "../ui"

// TreeFlag configures how a tree node opens, draws, and responds to clicks.
TreeFlag :: enum u8 {
	DefaultOpen,
	OpenOnArrow,
	OpenOnDoubleClick,
	NoArrow,
	Bullet,
	Lines,
	Selected,
	Framed,
	Leaf,
}

// TreeFlags is the set of behavior and display flags for a tree node or leaf.
TreeFlags :: bit_set[TreeFlag]

// TreeConfig configures a tree node, leaf, or item: layout, scroll, flags, and icon.
TreeConfig :: struct {
	using container: ContainerConfig,
	Flags:           TreeFlags,
	Icon:            ui.Icon,
}

// TreeStyle paints a tree node, leaf, and the indented children gutter.
TreeStyle :: struct {
	using common:  WidgetStyle,
	Row:           [WidgetState]ui.BoxStyle,
	Selected:      [WidgetState]ui.BoxStyle,
	Framed:        [WidgetState]ui.BoxStyle,
	SelectedText:  [WidgetState]ui.Color,
	Icon:          [WidgetState]ui.Color,
	Arrow:         [WidgetState]ui.Color,
	ArrowSize:     f32,
	ArrowGap:      f32,
	IconGap:       f32,
	Indent:        f32,
	RowGap:        f32,
	BodyGap:       f32,
	LineColor:     ui.Color,
	LineThickness: f32,
	BulletRadius:  f32,
}

// TreeNode opens a collapsible section and returns whether it is expanded.
// Pass `Open` to manage state externally; `Height`, `Scroll`, and layout fields apply to the body.
@(require_results, deferred_out = close_tree_node)
TreeNode :: proc(
	Text:      string,
	Config:    TreeConfig = {},
	Style:     ^TreeStyle = nil,
	Open:      ^bool = nil,
	Direction: ui.Direction = .Column,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Tree
	width := Config.Width.? or_else ui.Fill()

	outer_h := ui.Fit()
	if h, ok := Config.Height.?; ok && h.Grow > 0 {
		preview_id := ui.MakeId(loc = loc)
		open_est := false
		if Open != nil {
			open_est = Open^
		} else {
			ost := ui.Storage(preview_id, tree_node_state, Persist = true)
			open_est = ost.Open if ost.Init else (.DefaultOpen in Config.Flags)
		}
		if open_est {
			outer_h = ui.Sizing{Kind = .Fit, Grow = h.Grow, Shrink = h.Shrink, Min = h.Min, Max = h.Max}
		}
	}

	outer_id := ui.OpenNode({Width = width, Height = outer_h, Gap = style.BodyGap}, {}, .Column, loc)

	header_cfg := Config
	header_cfg.Width = ui.Fill()
	header_cfg.Height = nil
	header_id, is_open, _, state := open_tree_header(header_cfg, style, Open)
	draw_tree_label(Text, Config.Icon, .Selected in Config.Flags, state, header_id, style)
	ui.CloseNode()

	if h, ok := Config.Height.?; ok && h.Grow > 0 && Open == nil {
		ui.Storage(outer_id, tree_node_state, Persist = true)^ = {Open = is_open, Init = true}
	}

	if .Leaf in Config.Flags {
		ui.CloseNode()
		ui.SetLastId(header_id)
		return false
	}

	// Track reveal on the persistent header id so `.DefaultOpen` snaps to 1 on frame 1 without fading.
	reveal := ui.Animate(f32(1) if is_open else f32(0), 0.14, .OutCubic, Element = header_id)
	if !is_open {
		ui.CloseNode()
		ui.SetLastId(header_id)
		return false
	}

	register_tree_anchor(outer_id, header_id)
	open_tree_body(Config, style, .Lines in Config.Flags, reveal, Direction)
	return true
}

// TreeLeaf draws a clickable labeled leaf row aligned with sibling `TreeNode`s.
TreeLeaf :: proc(
	Text:   string,
	Config: TreeConfig = {},
	Style:  ^TreeStyle = nil,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Tree
	cfg := Config
	cfg.Flags += {.Leaf}
	header_id, _, clicked, state := open_tree_header(cfg, style, nil, loc)
	draw_tree_label(Text, Config.Icon, .Selected in Config.Flags, state, header_id, style)
	ui.CloseNode()
	return clicked
}

// TreeItem opens a selectable leaf container for custom widgets aligned with sibling `TreeNode`s.
@(require_results, deferred_none = close_tree_item)
TreeItem :: proc(
	Config:    TreeConfig = {},
	Style:     ^TreeStyle = nil,
	Direction: ui.Direction = .Row,
	loc := #caller_location,
) -> bool {
	style := Style if Style != nil else &theme.Tree
	cfg := Config
	cfg.Flags += {.Leaf}
	_, _, _, _ = open_tree_header(cfg, style, nil, loc)
	horiz := Direction == .Row || Direction == .RowReverse
	align := Config.Align if Config.Align != .Start else (.Center if horiz else .Stretch)
	ui.OpenNode({
		Width   = ui.Fill(),
		Height  = ui.Fit(),
		Gap     = Config.Gap.? or_else (style.ArrowGap if horiz else style.RowGap),
		Justify = Config.Justify,
		Align   = align,
		Scroll  = Config.Scroll,
		Hit     = .Pass,
	}, {}, Direction)
	return true
}

@(private="file")
close_tree_item :: proc() {
	ui.CloseNode()
	ui.CloseNode()
}

@(private="file")
close_tree_node :: proc(Open: bool) {
	if !Open do return
	ui.CloseNode()
	ui.CloseNode()
	ui.CloseNode()
	ui.CloseNode()
	ui.SetLastId(ui.FirstChild())
}

// tree_anchors maps expanded `TreeNode` outer columns to their header rows for O(1) lookup when
// a parent draws its branch guidelines. Cleared once per frame, reusing map capacity.
@(private="file") tree_anchors: map[ui.ElementId]ui.ElementId
@(private="file") tree_anchor_frame: u32

@(private="file")
register_tree_anchor :: proc(Outer, Header: ui.ElementId) {
	if frame := ui.FrameCount(); tree_anchor_frame != frame {
		clear(&tree_anchors)
		tree_anchor_frame = frame
	}
	tree_anchors[Outer] = Header
}

@(private="file")
tree_node_state :: struct {
	Open, Init: bool,
}

@(private="file")
tree_arrow_data :: struct {
	Color:  ui.Color,
	Angle:  f32,
	Radius: f32,
	Bullet: bool,
}

@(private="file")
tree_line_data :: struct {
	Color:     ui.Color,
	Thickness: f32,
	OffsetX:   f32,
	TopExtend: f32,
}

// open_tree_header opens the header row, draws its arrow/bullet slot, updates expansion state,
// applies box styling, and leaves the row open for content.
@(private="file")
open_tree_header :: proc(
	Config: TreeConfig,
	Style:  ^TreeStyle,
	Open:   ^bool,
	loc := #caller_location,
) -> (header_id: ui.ElementId, is_open: bool, clicked: bool, state: WidgetState) {
	is_leaf := .Leaf in Config.Flags
	open_on_arrow := .OpenOnArrow in Config.Flags
	open_on_dbl := .OpenOnDoubleClick in Config.Flags

	row_id := ui.OpenNode(
		{
			Width     = Config.Width.? or_else ui.Fill(),
			Height    = Config.Height.? or_else ui.Fit(),
			Pad       = Style.Pad,
			Gap       = Style.ArrowGap,
			Align     = .Center,
			Hit       = .Ignore if Config.Disabled else .Stop,
			Focusable = (Config.Focusable.? or_else true) && !Config.Disabled,
		},
		{},
		.Row,
		loc,
	)
	header_id = row_id

	state = widget_state(row_id, Config.Disabled, Activated = false)
	if !Config.Disabled && ui.Pressed(row_id) do state = .Pressed

	// Only unmanaged collapsible nodes allocate persistent open/closed storage.
	st: ^tree_node_state
	if !is_leaf {
		if Open != nil {
			is_open = Open^
		} else {
			st = ui.Storage(row_id, tree_node_state, Persist = true)
			if !st.Init {
				st.Init = true
				st.Open = .DefaultOpen in Config.Flags
			}
			is_open = st.Open
		}
	}

	arrow_clicked := false
	if .NoArrow not_in Config.Flags {
		arrow_clicked = draw_tree_slot(row_id, is_leaf, is_open, open_on_arrow, .Bullet in Config.Flags, Config.Disabled, state, Style)
	}

	clicked = !Config.Disabled && ui.Clicked(row_id)
	row_dbl := !Config.Disabled && ui.DoubleClicked(row_id)
	if !Config.Disabled && !is_leaf {
		toggled := (open_on_arrow && arrow_clicked) || (open_on_dbl && row_dbl) || (!open_on_arrow && !open_on_dbl && clicked)
		if ui.Focused(row_id) {
			toggled ||= ui.KeyPressed(.Enter) || ui.KeyPressed(.Space) ||
				(ui.KeyPressed(.Right) && !is_open) || (ui.KeyPressed(.Left) && is_open)
		}
		if toggled {
			is_open = !is_open
			if Open != nil do Open^ = is_open
			else do st.Open = is_open
		}
	}

	box_table := Style.Selected if .Selected in Config.Flags else Style.Framed if .Framed in Config.Flags else Style.Row
	ui.SetStyle(row_id, ui.Animate(box_table[state], ANIM_FAST, Element = row_id))
	widget_cursor(row_id, Config.Disabled)
	return
}

// draw_tree_slot paints the chevron, bullet dot, or alignment spacer on the left of a header row
// and reports whether the chevron itself was clicked in `.OpenOnArrow` mode.
@(private="file")
draw_tree_slot :: proc(
	RowId:       ui.ElementId,
	IsLeaf:      bool,
	IsOpen:      bool,
	OpenOnArrow: bool,
	Bullet:      bool,
	Disabled:    bool,
	State:       WidgetState,
	Style:       ^TreeStyle,
) -> bool {
	size := max(Style.ArrowSize, 1)
	box := ui.ElementConfig{Width = ui.Fixed(size), Height = ui.Fixed(size), Hit = .Ignore}

	if IsLeaf {
		if Bullet {
			ui.Custom(draw_tree_arrow, box, User = tree_arrow_data{
				Color  = ui.Animate(Style.Arrow[State], ANIM_FAST, Element = RowId),
				Radius = Style.BulletRadius,
				Bullet = true,
			})
		} else if ui.Row({Width = box.Width, Height = box.Height, Hit = .Ignore}) {}
		return false
	}

	if OpenOnArrow && !Disabled do box.Hit = .Stop
	t := ui.Spring(f32(1) if IsOpen else f32(0), Stiffness = 460, Damping = 30, Element = RowId)
	arrow_id := ui.Custom(draw_tree_arrow, box, User = tree_arrow_data{
		Color = ui.Animate(Style.Arrow[State], ANIM_FAST, Element = RowId),
		Angle = clamp(t, -0.15, 1.15) * (math.PI * 0.5),
	})
	if OpenOnArrow && !Disabled {
		if ui.Hovered(arrow_id) do ui.SetCursor(.Hand)
		return ui.Clicked(arrow_id)
	}
	return false
}

// draw_tree_label paints the optional icon and label text inside an already-open header row.
@(private="file")
draw_tree_label :: proc(Label: string, Icon: ui.Icon, Selected: bool, State: WidgetState, HeaderId: ui.ElementId, Style: ^TreeStyle) {
	if Icon == .Unknown && len(Label) == 0 do return
	text_color := ui.Animate((Style.SelectedText if Selected else Style.Text)[State], ANIM_FAST, Element = HeaderId)

	if Icon != .Unknown {
		if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Gap = Style.IconGap, Align = .Center, Hit = .Ignore}) {
			ui.Glyph(Icon, {Hit = .Ignore}, {Color = ui.Animate(Style.Icon[State], ANIM_FAST, Element = HeaderId), Size = Style.FontSize})
			if len(Label) > 0 {
				ui.Label(Label, {Width = ui.Fill(), Hit = .Ignore}, {Color = text_color, Size = Style.FontSize, Font = Style.Font})
			}
		}
		return
	}
	ui.Label(Label, {Width = ui.Fill(), Hit = .Ignore}, {Color = text_color, Size = Style.FontSize, Font = Style.Font})
}

// open_tree_body opens the scrollable viewport, the gutter row (with optional branch guidelines),
// and the indented children container, leaving three nodes open for `close_tree_node` (plus outer).
@(private="file")
open_tree_body :: proc(Config: TreeConfig, Style: ^TreeStyle, Lines: bool, Reveal: f32, Direction: ui.Direction, loc := #caller_location) {
	indent := max(Style.Indent, 0)
	pad := ui.Edges{} if Lines else ui.Edges{Left = indent}

	body_h := ui.Fit()
	if h, ok := Config.Height.?; ok {
		body_h = ui.Fill() if h.Grow > 0 else h
	}
	scrolls_h := Config.Scroll.Horizontal != .Disabled

	// Scroll box clips both the branch guidelines and children together so guidelines scroll smoothly
	// without ever getting culled early.
	scroll_id := ui.OpenNode({Width = ui.Fill(), Height = body_h, Scroll = Config.Scroll}, {}, .Column, loc)
	if Reveal < 0.9999 {
		ui.SetTransform(scroll_id, Offset = {0, -(1 - Reveal) * 4}, Opacity = 0.25 + 0.75 * Reveal)
	}

	row_w := ui.Fit() if scrolls_h else ui.Fill()
	ui.OpenNode({Width = row_w, Height = ui.Fit(), Align = .Stretch, Pad = pad}, {}, .Row, loc)

	if Lines && indent > 0 {
		line_x := clamp(Style.Pad.Left + Style.ArrowSize * 0.5, 1, max(indent - 6, 1))
		ui.Custom(
			draw_tree_lines,
			{Width = ui.Fixed(indent), Height = ui.Fill(), Hit = .Ignore},
			User = tree_line_data{
				Color     = Style.LineColor,
				Thickness = Style.LineThickness,
				OffsetX   = line_x,
				TopExtend = Style.BodyGap,
			},
		)
	}

	ui.OpenNode({
		Width   = row_w,
		Height  = ui.Fit(),
		Gap     = Config.Gap.? or_else Style.RowGap,
		Justify = Config.Justify,
		Align   = Config.Align,
	}, {}, Direction, loc)
}

// draw_tree_arrow paints either the rotating disclosure chevron or a centered bullet dot.
@(private="file")
draw_tree_arrow :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	data := (^tree_arrow_data)(User)
	center := ui.Vec2{Rect.x + Rect.w * 0.5, Rect.y + Rect.h * 0.5}

	if data.Bullet {
		if data.Radius > 0 do ui.AddCircleFilled(center, data.Radius, data.Color)
		return
	}

	s := min(Rect.w, Rect.h) * 0.24
	c, sn := math.cos(data.Angle), math.sin(data.Angle)
	local := [3]ui.Vec2{{-s * 0.55, -s}, {s * 0.65, 0}, {-s * 0.55, s}}
	pts: [3]ui.Vec2
	for p, i in local {
		pts[i] = {center.x + p.x * c - p.y * sn, center.y + p.x * sn + p.y * c}
	}
	ui.AddPolygonStroke(pts[:], data.Color, 1.5, Closed = false)
}

// ELBOW_ARC holds precomputed unit offsets for a 4-segment quarter-circle from PI to PI/2.
@(private="file")
ELBOW_ARC :: [5]ui.Vec2{
	{-1.0, 0.0},
	{-0.9238795, 0.3826834},
	{-0.7071068, 0.7071068},
	{-0.3826834, 0.9238795},
	{0.0, 1.0},
}

// draw_tree_lines paints the vertical trunk and horizontal branch connectors (`├─` and curved `╰─`)
// to every visible direct child in a single zero-allocation pass.
@(private="file")
draw_tree_lines :: proc(Rect: ui.Rect, Element: ui.ElementId, User: rawptr) {
	data := (^tree_line_data)(User)
	if Rect.h <= 0 || data.Thickness <= 0 || data.Color.a == 0 do return

	children_col := ui.NextSibling(Element)
	if children_col == 0 do return

	x := math.floor(Rect.x + data.OffsetX) + 0.5
	x_end := math.floor(Rect.x + Rect.w - 4) + 0.5
	if x_end <= x do x_end = x + 4
	branch_x0 := x + data.Thickness * 0.5

	// Stream horizontal ticks (`├─`) as each child is visited, leaving `last_y` for the curved `╰─`.
	anchors_valid := tree_anchor_frame == ui.FrameCount()
	last_y: f32
	has_child := false

	for c := ui.FirstChild(children_col); c != 0; c = ui.NextSibling(c) {
		target := c
		if anchors_valid {
			if hdr, ok := tree_anchors[c]; ok do target = hdr
		}
		r := ui.ElementRect(target)
		if r.h <= 0 do continue

		y := math.floor(r.y + r.h * 0.5) + 0.5
		if has_child {
			ui.AddLine({branch_x0, last_y}, {x_end, last_y}, data.Color, data.Thickness)
		}
		last_y = y
		has_child = true
	}
	if !has_child do return

	// One continuous stroke for the vertical trunk + curved bottom elbow (`╰─`), avoiding cap overlap.
	top_y := Rect.y - data.TopExtend
	radius := clamp(min(f32(4), (x_end - x) * 0.5, max(last_y - top_y, 0)), 0, 4)
	if radius > 0.5 {
		pts: [len(ELBOW_ARC) + 2]ui.Vec2
		n := 0
		if last_y - radius > top_y + 0.5 {
			pts[n] = {x, top_y}
			n += 1
		}
		cx, cy := x + radius, last_y - radius
		for off in ELBOW_ARC {
			pts[n] = {cx + off.x * radius, cy + off.y * radius}
			n += 1
		}
		pts[n] = {x_end, last_y}
		ui.AddPolygonStroke(pts[:n + 1], data.Color, data.Thickness, Closed = false)
	} else {
		pts := [3]ui.Vec2{{x, top_y}, {x, last_y}, {x_end, last_y}}
		ui.AddPolygonStroke(pts[:], data.Color, data.Thickness, Closed = false)
	}
}
