package widgets

import ui "../ui"

// TooltipPlacement chooses where a tooltip appears relative to the pointer or its target element.
TooltipPlacement :: enum u8 {
	Pointer,
	Bottom,
	Top,
	Right,
	Left,
}

// TooltipConfig configures a tooltip's delay, max width, placement, and container layout.
TooltipConfig :: struct {
	using container: ContainerConfig,
	Delay:           Maybe(f32),
	MaxWidth:        Maybe(f32),
	Placement:       TooltipPlacement,
	AllowDisabled:   bool,
}

// TooltipStyle paints a tooltip box and defines its default delay, offsets, and wrap width.
TooltipStyle :: struct {
	Box:           ui.BoxStyle,
	Text:          ui.Color,
	Font:          ui.Font,
	FontSize:      f32,
	Pad:           ui.Edges,
	Gap:           f32,
	MaxWidth:      f32,
	Delay:         f32,
	PointerOffset: ui.Vec2,
	AnchorGap:     f32,
}

// Tooltip attaches a wrapping text tooltip to `Element` (defaulting to the last element or widget
// declared). Appears after the hover delay and hides while a mouse button is held.
Tooltip :: proc(
	Text:    string,
	Config:  TooltipConfig = {},
	Style:   ^TooltipStyle = nil,
	Element: ui.ElementId = 0,
	loc := #caller_location,
) {
	if len(Text) == 0 do return
	style := Style if Style != nil else &theme.Tooltip
	if TooltipBox(Config, style, Element, .Column, loc) {
		ui.Label(Text, {Width = ui.Fit(), Hit = .Ignore}, {
			Color = style.Text,
			Font  = style.Font,
			Size  = style.FontSize,
			Wrap  = .Word,
		})
	}
}

// TooltipBox opens a floating tooltip container for `Element` (defaulting to `LastId()`) after hover delay.
@(require_results, deferred_out = close_tooltip)
TooltipBox :: proc(
	Config:    TooltipConfig = {},
	Style:     ^TooltipStyle = nil,
	Element:   ui.ElementId = 0,
	Direction: ui.Direction = .Column,
	loc := #caller_location,
) -> bool {
	target := Element if Element != 0 else ui.LastId()
	if target == 0 do return false

	style := Style if Style != nil else &theme.Tooltip
	pressed := ui.MouseDown(.Left) || ui.MouseDown(.Right) || ui.MouseDown(.Middle)
	hovered := !pressed && ui.Hovered(target)
	if !hovered && !pressed && Config.AllowDisabled {
		rect := ui.ElementRect(target)
		hovered = rect.w > 0 && rect.h > 0 && ui.RectContains(rect, ui.MousePos())
	}

	if !hovered {
		if tooltip_state.Target == target {
			tooltip_state.Target = 0
			tooltip_state.HoverTime = 0
		}
		return false
	}

	// Moving quickly between tooltip targets while one was recently shown skips the initial delay.
	HOT_GRACE :: f32(0.30)
	delay := max(Config.Delay.? or_else style.Delay, 0)
	frame := ui.FrameCount()
	now := ui.ElapsedTime()

	if tooltip_state.Target != target || tooltip_state.Frame + 1 < frame {
		warm := tooltip_state.LastShown > 0 && now - tooltip_state.LastShown <= HOT_GRACE
		tooltip_state.Target = target
		tooltip_state.HoverTime = delay if warm else 0
		tooltip_state.Frame = frame
	} else if tooltip_state.Frame != frame {
		tooltip_state.HoverTime += ui.DeltaTime()
		tooltip_state.Frame = frame
	}

	if tooltip_state.HoverTime < delay do return false
	tooltip_state.LastShown = now

	anchor: ui.Anchor = ui.AnchorKind.Pointer
	offset := style.PointerOffset
	pivot: ui.Vec2
	if Config.Placement != .Pointer {
		rect := ui.ElementRect(target)
		gap := style.AnchorGap
		anchor = ui.AnchorKind.Root
		#partial switch Config.Placement {
		case .Bottom: offset, pivot = {rect.x + rect.w * 0.5, rect.y + rect.h + gap}, {0.5, 0}
		case .Top:    offset, pivot = {rect.x + rect.w * 0.5, rect.y - gap},          {0.5, 1}
		case .Right:  offset, pivot = {rect.x + rect.w + gap, rect.y + rect.h * 0.5}, {0, 0.5}
		case .Left:   offset, pivot = {rect.x - gap,          rect.y + rect.h * 0.5}, {1, 0.5}
		}
	}

	max_w := Config.MaxWidth.? or_else style.MaxWidth
	width := Config.Width.? or_else ui.Sizing{Kind = .Fit, Max = max_w}
	height := Config.Height.? or_else ui.Fit()
	tip_id := ui.OpenFloating(anchor, offset, pivot, {
		Width   = width,
		Height  = height,
		Pad     = style.Pad,
		Gap     = Config.Gap.? or_else style.Gap,
		Justify = Config.Justify,
		Align   = Config.Align,
		Scroll  = Config.Scroll,
		Hit     = .Ignore,
	}, style.Box, Direction, loc)

	t := ui.Animate(f32(1), 0.12, .OutCubic, From = f32(0), Element = tip_id, Seed = u32(target))
	if t < 0.9999 {
		scale := 0.95 + 0.05 * t
		ui.SetTransform(tip_id, Offset = {0, (1 - t) * 4}, Scale = {scale, scale}, Opacity = t)
	}
	return true
}

@(private="file")
close_tooltip :: proc(Open: bool) {
	if Open do ui.CloseNode()
}

@(private="file")
tooltip_tracker :: struct {
	Target:    ui.ElementId,
	HoverTime: f32,
	LastShown: f32,
	Frame:     u32,
}

@(private="file")
tooltip_state: tooltip_tracker
