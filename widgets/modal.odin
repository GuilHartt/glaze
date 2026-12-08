package widgets

import ui "../ui"

// ModalFlag configures how a modal dialog dismisses and displays its header.
ModalFlag :: enum u8 {
	CloseOnBackdrop,
	CloseOnEscape,
	NoCloseButton,
	NoHeader,
}

// ModalFlags is the set of behavior and display flags for `Modal`.
ModalFlags :: bit_set[ModalFlag]

// DEFAULT_MODAL_FLAGS dismisses on Escape or backdrop click and shows the header and close button.
DEFAULT_MODAL_FLAGS :: ModalFlags{.CloseOnBackdrop, .CloseOnEscape}

// ModalConfig configures a modal dialog's sizing, max height, and dismissal flags.
ModalConfig :: struct {
	Width:     Maybe(ui.Sizing),
	Height:    Maybe(ui.Sizing),
	MaxHeight: Maybe(f32),
	Flags:     Maybe(ModalFlags),
}

// ModalStyle paints a modal's backdrop scrim, elevated card, optional title bar, and body.
ModalStyle :: struct {
	Backdrop:    ui.Color,
	Box:         ui.BoxStyle,
	HeaderPad:   ui.Edges,
	HeaderGap:   f32,
	Divider:     ui.Color,
	Title:       ui.Color,
	Font:        ui.Font,
	TitleSize:   f32,
	CloseButton: ButtonStyle,
	BodyPad:     ui.Edges,
	BodyGap:     f32,
	DefaultW:    f32,
	Margin:      f32,
}

// Modal opens a centered modal dialog controlled by `Open`, as `if Modal("Delete?", &open) { ... }`.
// Renders a fullscreen backdrop that blocks pointer and wheel input behind the dialog, traps keyboard
// focus inside the card, and shares the popup stack with nested dropdowns, menus, and sub-modals.
@(require_results, deferred_out = close_modal)
Modal :: proc(
	Title:     string,
	Open:      ^bool,
	Config:    ModalConfig = {},
	Style:     ^ModalStyle = nil,
	Direction: ui.Direction = .Column,
	loc := #caller_location,
) -> bool {
	if Open == nil do return false
	modal_id := ui.MakeId(loc = loc)

	if !Open^ {
		if ui.IsPopupVisible(modal_id) do ui.HidePopup(modal_id)
		return false
	}

	flags := Config.Flags.? or_else DEFAULT_MODAL_FLAGS
	popup_flags := ui.PopupFlags{.TrapFocus, .RestoreFocus}
	if .CloseOnBackdrop in flags do popup_flags += {.CloseOnOutside}
	if .CloseOnEscape in flags do popup_flags += {.CloseOnEscape}

	st := ui.Storage(modal_id, modal_state)
	frame := ui.FrameCount()
	was_open := st.Active && st.Frame + 1 >= frame

	if !was_open {
		st.Active = true
		st.Frame = frame
		ui.ShowPopup(modal_id, popup_flags)
	} else if !ui.IsPopupVisible(modal_id) {
		st.Active = false
		Open^ = false
		return false
	} else {
		st.Frame = frame
		ui.ShowPopup(modal_id, popup_flags)
	}

	style := Style if Style != nil else &theme.Modal
	vp := ui.ViewportSize()

	// Fullscreen backdrop absorbs hover, clicks, drags, and mouse wheel behind the modal.
	fade := ui.Animate(f32(1), 0.14, .OutQuad, From = f32(0), Element = modal_id)
	scrim := style.Backdrop
	scrim.a = u8(f32(scrim.a) * fade + 0.5)
	if ui.Floating(.Root, {0, 0}, {0, 0}, {Width = ui.Fixed(vp.x), Height = ui.Fixed(vp.y), Hit = .Stop}, {Background = scrim}) {}

	margin := max(style.Margin, 0)
	max_w := max(vp.x - margin * 2, 0)
	max_h := Config.MaxHeight.? or_else max(vp.y - margin * 2, 0)

	width := Config.Width.? or_else ui.Fixed(min(style.DefaultW, max_w))
	if width.Max <= 0 do width.Max = max_w
	height := Config.Height.? or_else ui.Sizing{Kind = .Fit, Max = max_h}
	if height.Max <= 0 do height.Max = max_h

	if !ui.OpenPopup(
		modal_id,
		.Root,
		vp * 0.5,
		{0.5, 0.5},
		{Width = width, Height = height, Hit = .Stop},
		style.Box,
		.Column,
		loc,
	) {
		st.Active = false
		Open^ = false
		return false
	}

	// Replace OpenPopup's top-edge slide with a centered spring entrance.
	card_id := ui.LastId()
	pop := ui.Spring(f32(1), Stiffness = 440, Damping = 30, From = f32(0), Element = card_id)
	alpha := ui.Animate(f32(1), 0.14, .OutQuad, From = f32(0), Element = card_id)
	if abs(1 - pop) > 1e-4 || alpha < 0.9999 {
		scale := 0.94 + 0.06 * pop
		ui.SetTransform(card_id, Offset = {0, (1 - pop) * 10}, Scale = {scale, scale}, Origin = {0.5, 0.5}, Opacity = alpha)
	} else {
		ui.SetTransform(card_id)
	}

	show_header := .NoHeader not_in flags && (len(Title) > 0 || .NoCloseButton not_in flags)
	if show_header {
		header_box := ui.BoxStyle{BorderColor = style.Divider, BorderWidth = {Bottom = 1}} if style.Divider.a > 0 else ui.BoxStyle{}
		if ui.Row({Width = ui.Fill(), Height = ui.Fit(), Pad = style.HeaderPad, Gap = style.HeaderGap, Justify = .SpaceBetween, Align = .Center}, header_box) {
			if len(Title) > 0 {
				ui.Label(Title, {Width = ui.Fill(), Hit = .Ignore}, {Color = style.Title, Font = style.Font, Size = style.TitleSize, Ellipsis = true})
			} else if ui.Row({Width = ui.Fill()}) {}
			if .NoCloseButton not_in flags {
				if ButtonIcon(.X, {Width = ui.Fixed(26), Height = ui.Fixed(26)}, &style.CloseButton) {
					Open^ = false
					st.Active = false
					ui.HidePopup(modal_id)
				}
			}
		}
	}

	body_h := ui.Fill() if height.Kind == .Fixed else ui.Sizing{Kind = .Fit, Shrink = 1}
	ui.OpenNode({
		Width  = ui.Fill(),
		Height = body_h,
		Pad    = style.BodyPad,
		Gap    = style.BodyGap,
		Scroll = {Vertical = .Auto},
	}, {}, Direction)
	return true
}

@(private="file")
close_modal :: proc(Open: bool) {
	if !Open do return
	ui.CloseNode()
	ui.CloseNode()
}

@(private="file")
modal_state :: struct {
	Active: bool,
	Frame:  u32,
}
