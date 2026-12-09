#+feature global-context
package widgets

import "core:encoding/json"
import "core:strings"
import ui "../ui"

// WidgetState is the interaction state a widget paints for. A widget picks one per frame from
// the interaction queries and indexes its style with it. Every name is seven letters, so a style
// struct reads as one aligned column. The focus is not a state: the ring is painted outside the
// widget and survives the pointer moving over it.
WidgetState :: enum u8 {
	Default,
	Hovered,
	Pressed,
	Disable,
}

// WidgetStyle is what every widget shares: the tint of its label in each interaction state, the font
// that label is set in, and the padding it keeps inside its own box. It carries no shape: a widget that
// paints a box declares `Box` itself, since each one paints a different rect with different corners.
WidgetStyle :: struct {
	Text:     [WidgetState]ui.Color,
	Font:     ui.Font,
	FontSize: f32,
	Pad:      ui.Edges,
}

// WidgetConfig is what every widget takes: its size and whether it answers. A size left out falls
// back to the widget's own default, and so does `Focusable`, which only a widget that stays out of
// the keyboard order, like the paging control of a strip, sets to false.
WidgetConfig :: struct {
	Width, Height: Maybe(ui.Sizing),
	Disabled:      bool,
	Focusable:     Maybe(bool),
}

// ContainerConfig is what container widgets (`TreeNode`, `TreeItem`, `TabBar`, `Modal`, `TooltipBox`)
// share: `WidgetConfig` plus layout spacing, alignment, and scrolling for the container they open.
ContainerConfig :: struct {
	using widget: WidgetConfig,
	Gap:          Maybe(f32),
	Justify:      ui.Justify,
	Align:        ui.Align,
	Scroll:       ui.Scroll,
}

// SliderConfig is what a slider takes besides its value: the box it fills, the step the keys use, and
// whether it answers.
SliderConfig :: struct {
	using widget: WidgetConfig,
	Step:         f64,
}

// TextConfig is what both text widgets take: the box, the label drawn while the text is empty, and
// the rules an edit obeys.
TextConfig :: struct {
	using widget: WidgetConfig,
	Placeholder:  string,
	MaxChars:     int,
	Filter:       CharFilter,
	ReadOnly:     bool,
}

// TextInputConfig is TextConfig plus the rune a single-line field shows instead of the text.
TextInputConfig :: struct {
	using text: TextConfig,
	Mask:       rune,
}

// TextEditConfig is TextConfig plus wrapping and the mode each axis of the editor scrolls in.
TextEditConfig :: struct {
	using text: TextConfig,
	Wrap:       bool,
	Scroll:     Maybe(ui.Scroll),
}

// ThemeColor names every color role a theme provides. Widgets read the roles they need, and a
// theme change swaps the whole palette. `Disabled` is the text and glyph tone of a widget that
// takes no input, kept apart from `Muted` so a disabled control reads as off and not as quiet.
ThemeColor :: enum u8 {
	Background,
	Surface,
	SurfaceHovered,
	SurfacePressed,
	SurfaceDisabled,
	Text,
	Muted,
	Disabled,
	Accent,
	BorderColor,
	Focus,
}

// ThemeMetric names the scalar roles a theme provides: the corner radius, the gap between
// content, and the text size.
ThemeMetric :: enum u8 {
	Radius,
	Gap,
	FontSize,
}

// ThemeCommon is the part of a theme every widget reads: the color and metric roles, the base
// padding, and the font.
ThemeCommon :: struct {
	Color:  [ThemeColor]ui.Color,
	Metric: [ThemeMetric]f32,
	Pad:    ui.Edges,
	Font:   ui.Font,
}

// Theme is the base every widget derives its style from: the common tokens plus the default
// style of each widget type. An instance style overrides its own widget only.
Theme :: struct {
	using common: ThemeCommon,
	Button:       ButtonStyle,
	ButtonIcon:   ButtonStyle,
	LinkButton:   LinkButtonStyle,
	Checkbox:     CheckboxStyle,
	ColorField:   ColorFieldStyle,
	ColorPicker:  ColorPickerStyle,
	DropDown:     DropDownStyle,
	Menu:         MenuStyle,
	Modal:        ModalStyle,
	Radio:        RadioStyle,
	Selectable:   SelectableStyle,
	Slider:       SliderStyle,
	Switch:       SwitchStyle,
	TabBar:       TabBarStyle,
	Text:         TextStyle,
	Tooltip:      TooltipStyle,
	Tree:         TreeStyle,
	Separator:    SeparatorStyle,
	Swatch:       SwatchStyle,
	Scrollbar:    ui.ScrollbarStyle,
}

// DefaultTheme returns the built-in dark theme, with every widget default derived from its
// tokens.
DefaultTheme :: proc() -> Theme {
	return BuildTheme({
		Color = {
			.Background      = ui.Hex(0x121212),
			.Surface         = ui.Hex(0x1B1B1B),
			.SurfaceHovered  = ui.Hex(0x252525),
			.SurfacePressed  = ui.Hex(0x151515),
			.SurfaceDisabled = ui.Hex(0x171717),
			.Text            = ui.Hex(0xF2F2F2),
			.Muted           = ui.Hex(0x8E8E8E),
			.Disabled        = ui.Hex(0x565656),
			.Accent          = ui.Hex(0x5B8CFF),
			.BorderColor     = ui.Hex(0x2B2B2B),
			.Focus           = ui.Hex(0x5B8CFF, 190),
		},
		Metric = {
			.Radius   = 6,
			.Gap      = 8,
			.FontSize = 16,
		},
		Pad  = ui.Edge(12, 8),
		Font = 0,
	})
}

// is_light_color reports whether `Color` has high perceived luminance (used to pick contrasting
// foregrounds and elevation shifts for both dark and light themes).
@(private)
is_light_color :: proc(Color: ui.Color) -> bool {
	lum := 0.2126 * f32(Color.r) + 0.7152 * f32(Color.g) + 0.0722 * f32(Color.b)
	return lum > 148
}

// contrast_text returns crisp dark or light foreground text over `Background`.
@(private)
contrast_text :: proc(Background: ui.Color) -> ui.Color {
	return ui.Hex(0x121212) if is_light_color(Background) else ui.Hex(0xFFFFFF)
}

// BuildTheme derives every widget style from `Common`'s color, metric, padding, and font tokens.
// Works uniformly for both dark and light palettes.
BuildTheme :: proc(Common: ThemeCommon) -> Theme {
	value := Theme{common = Common}

	bg := value.Color[.Background]
	surf := value.Color[.Surface]
	surf_hov := value.Color[.SurfaceHovered]
	surf_prs := value.Color[.SurfacePressed]
	surf_dis := value.Color[.SurfaceDisabled]
	txt := value.Color[.Text]
	muted := value.Color[.Muted]
	dis := value.Color[.Disabled]
	acc := value.Color[.Accent]
	border := value.Color[.BorderColor]

	light := is_light_color(bg)
	on_acc := contrast_text(acc)
	acc_hov := ui.Blend(acc, ui.Hex(0x000000) if light else ui.Hex(0xFFFFFF), 0.12)
	acc_prs := ui.Blend(acc, ui.Hex(0x000000), 0.16)
	acc_dis := ui.Blend(surf_dis, acc, 0.35)
	border_hi := ui.Blend(border, txt, 0.18)
	shadow_a := u8(45 if light else 135)
	shadow_soft := u8(35 if light else 75)

	button_box := default_box(value)
	button_box[.Default].Background = ui.Blend(surf, txt, 0.04 if !light else 0.02)
	button_box[.Default].BorderColor = ui.Blend(border, txt, 0.06)
	button_box[.Default].Shadow = {Offset = {0, 1}, Blur = 2, Color = ui.Color{0, 0, 0, shadow_soft}}
	button_box[.Hovered].Background = ui.Blend(surf_hov, txt, 0.03)
	button_box[.Hovered].BorderColor = border_hi
	button_box[.Hovered].Shadow = {Offset = {0, 1}, Blur = 3, Color = ui.Color{0, 0, 0, u8(min(int(shadow_soft) + 15, 255))}}
	button_box[.Pressed].Background = surf_prs
	button_box[.Pressed].BorderColor = border
	value.Button = {
		common = default_widget_style(value),
		Box    = button_box,
		Gap    = value.Metric[.Gap],
	}

	// An icon button is quiet by default: no box until the pointer is over it, which is what a paging arrow or
	// a close button in a crowded strip wants.
	value.ButtonIcon = {
		common = default_widget_style(value),
		Box    = default_box(value),
		Gap    = value.Metric[.Gap],
	}
	value.ButtonIcon.Box[.Default].Background = {}
	value.ButtonIcon.Box[.Hovered].Background = surf_hov
	value.ButtonIcon.Box[.Disable].Background = {}
	value.ButtonIcon.Box[.Default].BorderWidth = {}
	value.ButtonIcon.Box[.Hovered].BorderWidth = {}
	value.ButtonIcon.Box[.Pressed].BorderWidth = {}
	value.ButtonIcon.Box[.Disable].BorderWidth = {}
	value.ButtonIcon.Pad = ui.Edge(2)

	value.LinkButton = {
		common = {
			Text = {
				.Default = acc,
				.Hovered = acc_hov,
				.Pressed = acc_prs,
				.Disable = dis,
			},
			Font     = value.Font,
			FontSize = value.Metric[.FontSize],
			Pad      = ui.Edge(2, 2),
		},
		Gap       = 6,
		Underline = .Hover,
	}

	check_corners := ui.Corners(4)
	checkbox_box := default_box(value)
	for &b in checkbox_box do b.CornerRadius = check_corners
	checkbox_box[.Default].Background = ui.Blend(bg, surf, 0.20)
	checkbox_box[.Default].BorderColor = ui.Blend(border, txt, 0.14)
	checkbox_box[.Hovered].Background = ui.Blend(bg, surf_hov, 0.45)
	checkbox_box[.Hovered].BorderColor = ui.Blend(border, txt, 0.28)
	checkbox_box[.Pressed].Background = bg
	checkbox_box[.Pressed].BorderColor = border_hi

	checkbox_checked := checkbox_box
	checkbox_checked[.Default].Background, checkbox_checked[.Default].BorderColor = acc, acc
	checkbox_checked[.Hovered].Background, checkbox_checked[.Hovered].BorderColor = acc_hov, acc_hov
	checkbox_checked[.Pressed].Background, checkbox_checked[.Pressed].BorderColor = acc_prs, acc_prs
	checkbox_checked[.Disable].Background, checkbox_checked[.Disable].BorderColor = acc_dis, acc_dis

	value.Checkbox = {
		common     = default_widget_style(value),
		Box        = checkbox_box,
		BoxChecked = checkbox_checked,
		Check = {
			.Default = on_acc,
			.Hovered = on_acc,
			.Pressed = on_acc,
			.Disable = dis,
		},
		Metric = 18,
		Gap    = value.Metric[.Gap],
	}

	value.Radio = {
		common = default_widget_style(value),
		Box    = checkbox_box,
		Check  = {
			.Default = acc,
			.Hovered = acc_hov,
			.Pressed = acc,
			.Disable = dis,
		},
		Metric = 18,
		Gap    = value.Metric[.Gap],
	}

	sel_box := default_box(value)
	sel_box[.Default].Background = surf
	sel_box[.Default].BorderColor = border
	sel_box[.Hovered].Background = surf_hov
	sel_box[.Hovered].BorderColor = border_hi
	sel_box[.Pressed].Background = surf_prs
	sel_box[.Pressed].BorderColor = border

	sel_active := sel_box
	sel_active[.Default].Background  = ui.Color{acc.r, acc.g, acc.b, 48 if !light else 38}
	sel_active[.Default].BorderColor = acc
	sel_active[.Hovered].Background  = ui.Color{acc.r, acc.g, acc.b, 68 if !light else 56}
	sel_active[.Hovered].BorderColor = acc_hov
	sel_active[.Pressed].Background  = ui.Color{acc.r, acc.g, acc.b, 86 if !light else 74}
	sel_active[.Pressed].BorderColor = acc_prs
	sel_active[.Disable].Background  = ui.Color{acc.r, acc.g, acc.b, 22}
	sel_active[.Disable].BorderColor = ui.Color{acc.r, acc.g, acc.b, 70}

	sel_common := default_widget_style(value)
	sel_common.Pad = ui.Edge(10, 6)
	sel_common.Text[.Default] = muted
	sel_common.Text[.Hovered] = txt
	sel_common.Text[.Pressed] = txt
	sel_text_active := txt if light else ui.Hex(0xFFFFFF)
	value.Selectable = {
		common      = sel_common,
		Box         = sel_box,
		BoxSelected = sel_active,
		TextSelected = {
			.Default = sel_text_active,
			.Hovered = sel_text_active,
			.Pressed = sel_text_active,
			.Disable = dis,
		},
		Gap = 6,
	}

	value.ColorPicker = {
		Thumb         = {255, 255, 255, 255},
		ThumbEdge     = 2,
		ThumbSize     = 14,
		FieldHeight   = 140,
		BarHeight     = 14,
		HexHeight     = 26,
		ChipHeight    = 28,
		ChannelHeight = 26,
		ChannelGap    = 4,
		Cell          = 6,
		Corners       = ui.Corners(value.Metric[.Radius]),
		Gap           = 8,
	}

	value.Swatch = {
		Corners = ui.Corners(value.Metric[.Radius] / 2),
		Edge    = ui.Color{0, 0, 0, 75 if light else 95},
		Cell    = 6,
	}

	value.ColorField = {
		common      = default_widget_style(value),
		Box         = default_box(value),
		Chip        = 18,
		Gap         = 10,
		PanelWidth  = 280,
		PanelShadow = {Offset = {0, 10}, Blur = 24, Spread = -2, Color = ui.Color{0, 0, 0, shadow_a}},
	}

	value.DropDown = {
		common = default_widget_style(value),
		Box    = default_box(value),
		Item   = {
			.Default = {},
			.Hovered = ui.Color{acc.r, acc.g, acc.b, 68 if !light else 48},
			.Pressed = ui.Color{acc.r, acc.g, acc.b, 96 if !light else 72},
			.Disable = {},
		},
		Chevron = {
			.Default = muted,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		TextGap     = value.Metric[.Gap],
		PanelPad    = ui.Edge(4),
		PanelGap    = 3,
		MaxHeight   = 280,
		PanelShadow = {Offset = {0, 8}, Blur = 22, Spread = -2, Color = ui.Color{0, 0, 0, shadow_a}},
	}

	menu_item_corners := ui.Corners(max(value.Metric[.Radius] - 2, 0))
	value.Menu = {
		common = {
			Text = {
				.Default = txt,
				.Hovered = txt,
				.Pressed = txt,
				.Disable = dis,
			},
			Font     = value.Font,
			FontSize = 14,
			Pad      = ui.Edge(8, 6),
		},
		Button     = value.Button,
		IconButton = value.ButtonIcon,
		Panel      = {
			Background   = ui.Blend(surf, surf_hov, 0.35) if !light else surf,
			BorderColor  = border_hi,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(value.Metric[.Radius]),
			Shadow       = {Offset = {0, 8}, Blur = 24, Spread = -2, Color = ui.Color{0, 0, 0, shadow_a}},
		},
		PanelPad   = ui.Edge(4),
		PanelGap   = 4,
		ItemPad    = ui.Edge(8, 6),
		ItemGap    = 8,
		Item       = {
			.Default = {CornerRadius = menu_item_corners},
			.Hovered = {Background = ui.Color{acc.r, acc.g, acc.b, 64 if !light else 48}, CornerRadius = menu_item_corners},
			.Pressed = {Background = ui.Color{acc.r, acc.g, acc.b, 92 if !light else 72}, CornerRadius = menu_item_corners},
			.Disable = {CornerRadius = menu_item_corners},
		},
		Icon = {
			.Default = muted,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		Shortcut = {
			.Default = muted,
			.Hovered = muted,
			.Pressed = muted,
			.Disable = dis,
		},
		MinWidth  = 180,
		IconSlot  = 16,
		SubGap    = 4,
	}

	value.TabBar = {
		Font      = value.Font,
		FontSize  = value.Metric[.FontSize],
		Strip = {
			Background   = bg,
			BorderColor  = border,
			BorderWidth  = {Bottom = 1},
			CornerRadius = {
				TopLeft  = max(value.Metric[.Radius] - 1, 0),
				TopRight = max(value.Metric[.Radius] - 1, 0),
			},
		},
		StripPad  = ui.Edge(8, 4),
		TabHeight = value.Metric[.FontSize] + 16,
		TabGap    = 2,
		Tab       = {
			.Default = {Background = {}},
			.Hovered = {Background = surf_hov},
			.Pressed = {Background = surf_prs},
			.Disable = {Background = {}},
		},
		TabText = {
			.Default = muted,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		TabPad = ui.Edge(10, 0),
		Selected = {
			.Default = {Background = surf},
			.Hovered = {Background = surf},
			.Pressed = {Background = surf},
			.Disable = {Background = surf_dis},
		},
		SelectedText = {
			.Default = txt,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		Icon = {
			.Default = muted,
			.Hovered = muted,
			.Pressed = muted,
			.Disable = dis,
		},
		IconGap  = 6,
		CloseGap = 8,
		Indicator = {
			Edge      = .Top,
			Thickness = 2,
			Color     = {
				.Default = acc,
				.Hovered = acc,
				.Pressed = acc,
				.Disable = border,
			},
		},
		PageCorners = ui.Corners(value.Metric[.Radius]),
		PagePad     = ui.Edge(24, 18),
		PageGap     = 0,
		Close       = {
			.Default = muted,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		CloseSize = 14,
		Arrows    = value.ButtonIcon,
		Scrollbar = {
			Track        = {},
			Thumb        = {txt.r, txt.g, txt.b, 65},
			ThumbHovered = {txt.r, txt.g, txt.b, 115},
			Corners      = {2, 2, 2, 2},
			Thickness    = 3,
			Gap          = 2,
		},
	}

	knob_base := ui.Hex(0xFFFFFF) if light else txt
	knob_hi := ui.Hex(0xFFFFFF)
	value.Switch = {
		common = default_widget_style(value),
		Track  = {
			.Default = surf_hov,
			.Hovered = surf_prs,
			.Pressed = surf_dis,
			.Disable = surf_dis,
		},
		TrackOn = {
			.Default = acc,
			.Hovered = acc,
			.Pressed = acc,
			.Disable = ui.Blend(surf_dis, acc, 0.30),
		},
		Knob = {
			.Default = knob_base,
			.Hovered = knob_base,
			.Pressed = knob_hi,
			.Disable = dis,
		},
		BorderColor = {
			.Default = border,
			.Hovered = border,
			.Pressed = border,
			.Disable = border,
		},
		BorderWidth = ui.Edge(1),
		Gap         = value.Metric[.Gap],
		Metric      = 24,
	}

	value.Slider = {
		Track = {
			.Default = border,
			.Hovered = border,
			.Pressed = border,
			.Disable = surf_hov,
		},
		Fill = {
			.Default = acc,
			.Hovered = acc,
			.Pressed = acc,
			.Disable = dis,
		},
		Knob = {
			.Default = acc if light else txt,
			.Hovered = acc_hov if light else txt,
			.Pressed = acc_prs if light else knob_hi,
			.Disable = dis,
		},
		Height      = 24,
		TrackHeight = 4,
		KnobRadius  = 7,
		Inset       = 4,
	}

	text_box := default_box(value)
	text_bg := bg if !light else ui.Blend(surf, ui.Hex(0xFFFFFF), 0.55)
	text_box[.Default].Background = text_bg
	text_box[.Default].BorderColor = border
	text_box[.Hovered].Background = ui.Blend(text_bg, surf_hov, 0.35)
	text_box[.Hovered].BorderColor = border_hi
	text_box[.Pressed].Background = text_bg
	text_box[.Pressed].BorderColor = border_hi
	value.Text = {
		common      = default_widget_style(value),
		Box         = text_box,
		Caret       = txt,
		Selection   = {acc.r, acc.g, acc.b, 90 if !light else 70},
		Placeholder = dis,
		Prefix      = muted,
		Suffix      = muted,
	}

	// The channel rows pack four fields into the picker width, so they follow the theme's field with a
	// smaller pad and size.
	value.ColorPicker.Channel = value.Text
	value.ColorPicker.Channel.Pad = ui.Edge(5, 5)
	value.ColorPicker.Channel.FontSize = 13

	value.Separator = {
		Color     = border,
		Thickness = 1,
	}

	value.Tooltip = {
		Box = {
			Background   = ui.Blend(surf, surf_hov, 0.45) if !light else surf,
			BorderColor  = border,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(max(value.Metric[.Radius] - 1, 0)),
			Shadow       = {Offset = {0, 6}, Blur = 18, Spread = -2, Color = ui.Color{0, 0, 0, shadow_a}},
		},
		Text          = txt,
		Font          = value.Font,
		FontSize      = 13,
		Pad           = ui.Edge(10, 6),
		Gap           = 4,
		MaxWidth      = 280,
		Delay         = 0.45,
		PointerOffset = {14, 18},
		AnchorGap     = 6,
	}

	value.Modal = {
		Backdrop = ui.Color{0, 0, 0, 105 if light else 145},
		Box = {
			Background   = surf,
			BorderColor  = border_hi,
			BorderWidth  = ui.Edge(1),
			CornerRadius = ui.Corners(10),
			Shadow       = {Offset = {0, 14}, Blur = 36, Spread = -4, Color = ui.Color{0, 0, 0, u8(min(int(shadow_a) + 25, 255))}},
		},
		HeaderPad   = ui.Edge(18, 12),
		HeaderGap   = 10,
		Divider     = border,
		Title       = txt,
		Font        = value.Font,
		TitleSize   = 16,
		CloseButton = value.ButtonIcon,
		BodyPad     = ui.Edge(18, 16),
		BodyGap     = 12,
		DefaultW    = 420,
		Margin      = 24,
	}

	tree_corners := ui.Corners(max(value.Metric[.Radius] - 2, 0))
	value.Tree = {
		common = {
			Text = {
				.Default = txt,
				.Hovered = txt,
				.Pressed = txt,
				.Disable = dis,
			},
			Font     = value.Font,
			FontSize = value.Metric[.FontSize],
			Pad      = ui.Edge(6, 4),
		},
		Row = {
			.Default = {CornerRadius = tree_corners},
			.Hovered = {Background = surf_hov, CornerRadius = tree_corners},
			.Pressed = {Background = surf_prs, CornerRadius = tree_corners},
			.Disable = {CornerRadius = tree_corners},
		},
		Selected = {
			.Default = {Background = ui.Color{acc.r, acc.g, acc.b, 48 if !light else 38}, CornerRadius = tree_corners},
			.Hovered = {Background = ui.Color{acc.r, acc.g, acc.b, 68 if !light else 56}, CornerRadius = tree_corners},
			.Pressed = {Background = ui.Color{acc.r, acc.g, acc.b, 84 if !light else 72}, CornerRadius = tree_corners},
			.Disable = {Background = surf_dis, CornerRadius = tree_corners},
		},
		Framed = default_box(value),
		SelectedText = {
			.Default = txt,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		Icon = {
			.Default = muted,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		Arrow = {
			.Default = muted,
			.Hovered = txt,
			.Pressed = txt,
			.Disable = dis,
		},
		ArrowSize     = 14,
		ArrowGap      = 6,
		IconGap       = 6,
		Indent        = 26,
		RowGap        = 2,
		BodyGap       = 2,
		LineColor     = ui.Blend(border, muted, 0.42),
		LineThickness = 1.2,
		BulletRadius  = 2.5,
	}

	sb := ui.CurrentScrollbarStyle()
	sb.Track = {txt.r, txt.g, txt.b, 14}
	sb.Thumb = {txt.r, txt.g, txt.b, 64}
	sb.ThumbHovered = {txt.r, txt.g, txt.b, 118}
	value.Scrollbar = sb
	return value
}

// ThemeChangeProc is notified whenever `SetTheme` applies a new global theme.
ThemeChangeProc :: #type proc(Theme: Theme)

// OnThemeChange registers a callback invoked on every `SetTheme` call (used by sibling packages
// like `plot` and `extensions` to stay synchronized with the active theme).
OnThemeChange :: proc(Callback: ThemeChangeProc) {
	if Callback == nil do return
	for existing in theme_listeners[:theme_listener_count] {
		if existing == Callback do return
	}
	if theme_listener_count < len(theme_listeners) {
		theme_listeners[theme_listener_count] = Callback
		theme_listener_count += 1
	}
	if theme_ready {
		Callback(theme)
	}
}

// SetTheme replaces the global theme, or restores `DefaultTheme()` when `Value` is nil. Widgets
// declared after it use the new defaults, scroll bars take the theme's bar style, the focus ring
// takes its focus color, and registered listeners (such as `plot` and `extensions`) are updated.
SetTheme :: proc(Value: Maybe(Theme) = nil) {
	resolved := Value.? or_else DefaultTheme()
	theme = resolved
	theme_ready = true
	ui.SetScrollbarStyle(resolved.Scrollbar)
	ui.SetFocusStyle({Color = resolved.Color[.Focus], Width = 1, Gap = 1})
	for listener in theme_listeners[:theme_listener_count] {
		listener(resolved)
	}
}

// CurrentTheme returns a copy of the global theme, for changing one token or copying a widget
// style before an instance override.
CurrentTheme :: proc() -> Theme {
	return theme
}

// CurrentButtonStyle returns a copy of the theme's button style, for one call to extend.
CurrentButtonStyle :: proc() -> ButtonStyle {
	return theme.Button
}

// CurrentButtonIconStyle returns a copy of the theme's icon button style, for one call to extend.
CurrentButtonIconStyle :: proc() -> ButtonStyle {
	return theme.ButtonIcon
}

// CurrentLinkButtonStyle returns a copy of the theme's link button style, for one call to extend.
CurrentLinkButtonStyle :: proc() -> LinkButtonStyle {
	return theme.LinkButton
}

// CurrentCheckboxStyle returns a copy of the theme's checkbox style, for one call to extend.
CurrentCheckboxStyle :: proc() -> CheckboxStyle {
	return theme.Checkbox
}

// CurrentSliderStyle returns a copy of the theme's slider style, for one call to extend.
CurrentSliderStyle :: proc() -> SliderStyle {
	return theme.Slider
}

// CurrentRadioStyle returns a copy of the theme's radio style, for one call to extend.
CurrentRadioStyle :: proc() -> RadioStyle {
	return theme.Radio
}

// CurrentSelectableStyle returns a copy of the theme's selectable style, for one call to extend.
CurrentSelectableStyle :: proc() -> SelectableStyle {
	return theme.Selectable
}

// CurrentSwitchStyle returns a copy of the theme's switch style, for one call to extend.
CurrentSwitchStyle :: proc() -> SwitchStyle {
	return theme.Switch
}

// CurrentDropDownStyle returns a copy of the theme's drop down style, for one call to extend.
CurrentDropDownStyle :: proc() -> DropDownStyle {
	return theme.DropDown
}

// CurrentMenuStyle returns a copy of the theme's menu style, for one call to extend.
CurrentMenuStyle :: proc() -> MenuStyle {
	return theme.Menu
}

// CurrentModalStyle returns a copy of the theme's modal style, for one call to extend.
CurrentModalStyle :: proc() -> ModalStyle {
	return theme.Modal
}

// CurrentTabBarStyle returns a copy of the theme's tab bar style, for one call to extend.
CurrentTabBarStyle :: proc() -> TabBarStyle {
	return theme.TabBar
}

// CurrentTextStyle returns a copy of the theme's text style, for one call to extend.
CurrentTextStyle :: proc() -> TextStyle {
	return theme.Text
}

// CurrentTooltipStyle returns a copy of the theme's tooltip style, for one call to extend.
CurrentTooltipStyle :: proc() -> TooltipStyle {
	return theme.Tooltip
}

// CurrentTreeStyle returns a copy of the theme's tree style, for one call to extend.
CurrentTreeStyle :: proc() -> TreeStyle {
	return theme.Tree
}

// CurrentSeparatorStyle returns a copy of the theme's separator style, for one call to extend.
CurrentSeparatorStyle :: proc() -> SeparatorStyle {
	return theme.Separator
}

// CurrentColorPickerStyle returns a copy of the theme's color picker style, for one call to extend.
CurrentColorPickerStyle :: proc() -> ColorPickerStyle {
	return theme.ColorPicker
}

// CurrentColorFieldStyle returns a copy of the theme's color field style, for one call to extend.
CurrentColorFieldStyle :: proc() -> ColorFieldStyle {
	return theme.ColorField
}

// CurrentSwatchStyle returns a copy of the theme's swatch style, for one call to extend.
CurrentSwatchStyle :: proc() -> SwatchStyle {
	return theme.Swatch
}

// Every widget runs the same pipeline: widget_box opens and closes the box, widget_state
// resolves the interaction state, the style hands its own `Box` for that state to `ui.SetStyle`,
// and widget_cursor asks for the pointer.

// widget_box opens the node every widget sits in, with the hit and focus a disabled widget
// turns off, and closes it at the end of the block. A widget that takes no keyboard focus passes
// `Focusable = false`, as a tab whose selection follows the pointer.
@(private)
@(require_results, deferred_none = ui.CloseNode)
widget_box :: proc(
	Config: ui.ContainerConfig,
	Disabled: bool,
	Direction: ui.Direction = .Row,
	Focusable: bool = true,
	loc := #caller_location,
) -> bool {
	config := Config
	config.Hit = .Ignore if Disabled else .Stop
	config.Focusable = Focusable && !Disabled
	ui.OpenNode(config, {}, Direction, loc)
	return true
}

// widget_state picks the state a widget paints for from the interaction of `Element`. `Activated` says
// whether the widget answers Enter and Space, which a text field turns off along with the pointer press,
// since there a space is typed text and a click only places the caret.
@(private)
widget_state :: proc(Element: ui.ElementId, Disabled: bool, Activated: bool = true) -> WidgetState {
	switch {
	case Disabled:                           return .Disable
	case Activated && ui.Activated(Element): return .Pressed
	case Activated && ui.Pressed(Element):   return .Pressed
	case ui.Hovered(Element):                return .Hovered
	}
	return .Default
}

// widget_cursor asks for `Icon` while a widget is hovered and enabled. The hand is the default,
// since most widgets are clickable.
@(private)
widget_cursor :: proc(Element: ui.ElementId, Disabled: bool, Icon: ui.CursorIcon = .Hand) {
	if !Disabled && ui.Hovered(Element) do ui.SetCursor(Icon)
}

// default_widget_style derives the shared text style from the theme's color, font and metric roles.
@(private)
default_widget_style :: proc(Source: Theme) -> WidgetStyle {
	return {
		Text = {
			.Default = Source.Color[.Text],
			.Hovered = Source.Color[.Text],
			.Pressed = Source.Color[.Text],
			.Disable = Source.Color[.Disabled],
		},
		Font     = Source.Font,
		FontSize = Source.Metric[.FontSize],
		Pad      = Source.Pad,
	}
}

// default_box derives a widget's box in every state from the theme: one surface color, one border and
// the theme radius, with only the background changing per state.
@(private)
default_box :: proc(Source: Theme) -> [WidgetState]ui.BoxStyle {
	base := ui.BoxStyle{
		Background   = Source.Color[.Surface],
		BorderColor  = Source.Color[.BorderColor],
		BorderWidth  = ui.Edge(1),
		CornerRadius = ui.Corners(Source.Metric[.Radius]),
	}
	box: [WidgetState]ui.BoxStyle
	box[.Default] = base
	box[.Hovered] = base
	box[.Pressed] = base
	box[.Disable] = base
	box[.Hovered].Background = Source.Color[.SurfaceHovered]
	box[.Pressed].Background = Source.Color[.SurfacePressed]
	box[.Disable].Background = Source.Color[.SurfaceDisabled]
	return box
}

@(private) ANIM_FAST :: f32(0.15)
@(private) ANIM_BASE :: f32(0.18)

@(private)
theme: Theme

@(private="file")
theme_ready: bool

@(private="file")
theme_listeners: [16]ThemeChangeProc

@(private="file")
theme_listener_count: int

@(init, private="file")
init_theme :: proc() {
	theme = DefaultTheme()
	theme_ready = true
	for listener in theme_listeners[:theme_listener_count] {
		listener(theme)
	}
}

// LoadThemeFile reads a JSON/JSON5 theme file from `Path` and returns the derived `Theme`.
// Returns false on js/wasm targets where host filesystem access is unavailable (use `LoadThemeData`).
LoadThemeFile :: proc(Path: string) -> (Theme, bool) {
	when ODIN_OS == .JS {
		return {}, false
	} else {
		data, ok := read_theme_file(Path)
		if !ok do return {}, false
		defer delete(data)
		return LoadThemeData(data)
	}
}

// LoadThemeData parses a Glaze JSON/JSON5 theme from bytes or a string, derives all widget styles
// via `BuildTheme`, and applies any optional per-widget overrides under `"widgets"`.
LoadThemeData :: proc{
	load_theme_bytes,
	load_theme_string,
}

@(private="file")
load_theme_string :: proc(Text: string) -> (Theme, bool) {
	return load_theme_bytes(transmute([]u8)Text)
}

@(private="file")
ThemeDoc :: struct {
	colors: struct {
		background, surface, surface_hovered, surface_pressed, surface_disabled: string,
		text, muted, disabled, accent, border, border_color, focus:              string,
	},
	metrics: struct {
		radius, gap, font_size: Maybe(f32),
	},
	pad:     []f32,
	widgets: map[string]WidgetOverride,
}

@(private="file")
WidgetOverride :: struct {
	background, background_hovered, background_pressed, background_disabled: string,
	border, border_hovered, border_pressed:                                  string,
	text, text_hovered, text_pressed, text_disabled:                         string,
	checked_background, checked_border, check:                               string,
	selected_background, selected_border, selected_text:                     string,
	item_hovered, item_pressed, row_hovered:                                 string,
	track, track_on, fill, knob, color, thumb, thumb_hovered:                string,
	caret, selection, placeholder, prefix, suffix:                           string,
	backdrop, divider, title, line_color, indicator_color:                   string,
	underline, indicator_edge:                                               string,
	radius, font_size, gap, metric, height, track_height, knob_radius:       Maybe(f32),
	max_height, min_width, title_size, default_width, tab_height:            Maybe(f32),
	indicator_thickness, max_width, delay, indent, chip, panel_width:        Maybe(f32),
	thickness:                                                               Maybe(f32),
	pad:                                                                     []f32,
}

@(private="file")
load_theme_bytes :: proc(Data: []u8) -> (Theme, bool) {
	if len(Data) == 0 do return {}, false

	doc: ThemeDoc
	if json.unmarshal(Data, &doc, .JSON5, context.temp_allocator) != nil do return {}, false

	common := DefaultTheme().common
	has: [ThemeColor]bool

	c := doc.colors
	if !hex_into(c.background,       &common.Color[.Background],      &has[.Background])      do return {}, false
	if !hex_into(c.surface,          &common.Color[.Surface],         &has[.Surface])         do return {}, false
	if !hex_into(c.surface_hovered,  &common.Color[.SurfaceHovered],  &has[.SurfaceHovered])  do return {}, false
	if !hex_into(c.surface_pressed,  &common.Color[.SurfacePressed],  &has[.SurfacePressed])  do return {}, false
	if !hex_into(c.surface_disabled, &common.Color[.SurfaceDisabled], &has[.SurfaceDisabled]) do return {}, false
	if !hex_into(c.text,             &common.Color[.Text],            &has[.Text])            do return {}, false
	if !hex_into(c.muted,            &common.Color[.Muted],           &has[.Muted])           do return {}, false
	if !hex_into(c.disabled,         &common.Color[.Disabled],        &has[.Disabled])        do return {}, false
	if !hex_into(c.accent,           &common.Color[.Accent],          &has[.Accent])          do return {}, false
	if !hex_into(c.border,           &common.Color[.BorderColor],     &has[.BorderColor])     do return {}, false
	if !hex_into(c.border_color,     &common.Color[.BorderColor],     &has[.BorderColor])     do return {}, false
	if !hex_into(c.focus,            &common.Color[.Focus],           &has[.Focus])           do return {}, false

	// Auto-derive omitted semantic colors so minimal 4-color themes stay cohesive.
	bg, surf, txt, acc := common.Color[.Background], common.Color[.Surface], common.Color[.Text], common.Color[.Accent]
	light := is_light_color(bg)
	if !has[.Surface] && has[.Background] {
		surf = ui.Blend(bg, ui.Hex(0xFFFFFF), 0.06 if !light else 0.55)
		common.Color[.Surface] = surf
	}
	if !has[.SurfaceHovered]  && (has[.Surface] || has[.Background]) do common.Color[.SurfaceHovered]  = ui.Blend(surf, txt, 0.08 if !light else 0.07)
	if !has[.SurfacePressed]  && (has[.Surface] || has[.Background]) do common.Color[.SurfacePressed]  = ui.Blend(surf, bg, 0.45) if !light else ui.Blend(surf, txt, 0.13)
	if !has[.SurfaceDisabled] && (has[.Surface] || has[.Background]) do common.Color[.SurfaceDisabled] = ui.Blend(surf, bg, 0.40)
	if !has[.Muted]           && (has[.Text]    || has[.Background]) do common.Color[.Muted]           = ui.Blend(txt, bg, 0.42)
	if !has[.Disabled]        && (has[.Text]    || has[.Background]) do common.Color[.Disabled]        = ui.Blend(txt, bg, 0.65)
	if !has[.BorderColor]     && (has[.Surface] || has[.Background]) do common.Color[.BorderColor]     = ui.Blend(surf, txt, 0.14 if !light else 0.16)
	if !has[.Focus]           && has[.Accent]                        do common.Color[.Focus]           = ui.Color{acc.r, acc.g, acc.b, 190}

	if v, ok := doc.metrics.radius.?;    ok do common.Metric[.Radius]   = max(v, 0)
	if v, ok := doc.metrics.gap.?;       ok do common.Metric[.Gap]      = max(v, 0)
	if v, ok := doc.metrics.font_size.?; ok do common.Metric[.FontSize] = max(v, 1)
	if len(doc.pad) > 0 {
		pad, ok := slice_edges(doc.pad)
		if !ok do return {}, false
		common.Pad = pad
	}

	result := BuildTheme(common)
	for name, ov in doc.widgets {
		if !apply_widget_override(&result, name, ov) do return {}, false
	}
	return result, true
}

@(private="file")
apply_widget_override :: proc(T: ^Theme, Name: string, O: WidgetOverride) -> bool {
	set_common :: proc(C: ^WidgetStyle, O: WidgetOverride) -> bool {
		if !hex_into(O.text, &C.Text[.Default]) do return false
		if len(O.text) > 0 do C.Text[.Hovered], C.Text[.Pressed] = C.Text[.Default], C.Text[.Default]
		if !hex_into(O.text_hovered,  &C.Text[.Hovered]) do return false
		if !hex_into(O.text_pressed,  &C.Text[.Pressed]) do return false
		if !hex_into(O.text_disabled, &C.Text[.Disable]) do return false
		if v, ok := O.font_size.?; ok do C.FontSize = max(v, 1)
		if len(O.pad) > 0 {
			pad, ok := slice_edges(O.pad)
			if !ok do return false
			C.Pad = pad
		}
		return true
	}
	set_box :: proc(B: ^ui.BoxStyle, Bg, Border: string, Radius: Maybe(f32)) -> bool {
		if c, has_c, ok := opt_hex(Bg); !ok { return false } else if has_c { B.Background = c }
		if c, has_c, ok := opt_hex(Border); !ok { return false } else if has_c { B.BorderColor = c }
		if r, ok := Radius.?; ok do B.CornerRadius = ui.Corners(max(r, 0))
		return true
	}
	set_boxes :: proc(B: ^[WidgetState]ui.BoxStyle, O: WidgetOverride) -> bool {
		if !set_box(&B[.Default], O.background,          O.border,         O.radius) do return false
		if !set_box(&B[.Hovered], O.background_hovered,  O.border_hovered, O.radius) do return false
		if !set_box(&B[.Pressed], O.background_pressed,  O.border_pressed, O.radius) do return false
		if !set_box(&B[.Disable], O.background_disabled, "",               O.radius) do return false
		if len(O.border) > 0 {
			if len(O.border_hovered) == 0 do B[.Hovered].BorderColor = B[.Default].BorderColor
			if len(O.border_pressed) == 0 do B[.Pressed].BorderColor = B[.Default].BorderColor
			B[.Disable].BorderColor = B[.Default].BorderColor
		}
		return true
	}
	set_states :: proc(Hex: string, S: ^[WidgetState]ui.Color) -> bool {
		c, has_c, ok := opt_hex(Hex)
		if !ok do return false
		if has_c do S[.Default], S[.Hovered], S[.Pressed] = c, c, c
		return true
	}

	switch Name {
	case "button":
		if !set_common(&T.Button.common, O) || !set_boxes(&T.Button.Box, O) do return false
		if v, ok := O.gap.?; ok do T.Button.Gap = max(v, 0)
	case "button_icon":
		if !set_common(&T.ButtonIcon.common, O) || !set_boxes(&T.ButtonIcon.Box, O) do return false
		if v, ok := O.gap.?; ok do T.ButtonIcon.Gap = max(v, 0)
	case "link_button":
		if !set_common(&T.LinkButton.common, O) do return false
		if v, ok := O.gap.?; ok do T.LinkButton.Gap = max(v, 0)
		if len(O.underline) > 0 {
			switch strings.to_lower(O.underline, context.temp_allocator) {
			case "hover":  T.LinkButton.Underline = .Hover
			case "always": T.LinkButton.Underline = .Always
			case "never":  T.LinkButton.Underline = .Never
			case: return false
			}
		}
	case "checkbox":
		if !set_common(&T.Checkbox.common, O) || !set_boxes(&T.Checkbox.Box, O) do return false
		if !set_states(O.check, &T.Checkbox.Check) do return false
		if !set_box(&T.Checkbox.BoxChecked[.Default], O.checked_background, O.checked_border, nil) do return false
		if v, ok := O.metric.?; ok do T.Checkbox.Metric = max(v, 1)
		if v, ok := O.gap.?;    ok do T.Checkbox.Gap = max(v, 0)
	case "radio":
		if !set_common(&T.Radio.common, O) || !set_boxes(&T.Radio.Box, O) do return false
		if !set_states(O.check, &T.Radio.Check) do return false
		if v, ok := O.metric.?; ok do T.Radio.Metric = max(v, 1)
		if v, ok := O.gap.?;    ok do T.Radio.Gap = max(v, 0)
	case "selectable":
		if !set_common(&T.Selectable.common, O) || !set_boxes(&T.Selectable.Box, O) do return false
		if !set_box(&T.Selectable.BoxSelected[.Default], O.selected_background, O.selected_border, nil) do return false
		if !set_states(O.selected_text, &T.Selectable.TextSelected) do return false
		if v, ok := O.gap.?; ok do T.Selectable.Gap = max(v, 0)
	case "slider":
		if !set_states(O.track, &T.Slider.Track) || !set_states(O.fill, &T.Slider.Fill) || !set_states(O.knob, &T.Slider.Knob) do return false
		if v, ok := O.height.?;       ok do T.Slider.Height = max(v, 1)
		if v, ok := O.track_height.?; ok do T.Slider.TrackHeight = max(v, 1)
		if v, ok := O.knob_radius.?;  ok do T.Slider.KnobRadius = max(v, 1)
	case "switch":
		if !set_common(&T.Switch.common, O) do return false
		if !set_states(O.track, &T.Switch.Track) || !set_states(O.track_on, &T.Switch.TrackOn) do return false
		if !set_states(O.knob, &T.Switch.Knob) || !set_states(O.border, &T.Switch.BorderColor) do return false
		if v, ok := O.metric.?; ok do T.Switch.Metric = max(v, 1)
		if v, ok := O.gap.?;    ok do T.Switch.Gap = max(v, 0)
	case "text":
		if !set_common(&T.Text.common, O) || !set_boxes(&T.Text.Box, O) do return false
		if !hex_into(O.caret, &T.Text.Caret) || !hex_into(O.selection, &T.Text.Selection) do return false
		if !hex_into(O.placeholder, &T.Text.Placeholder) || !hex_into(O.prefix, &T.Text.Prefix) || !hex_into(O.suffix, &T.Text.Suffix) do return false
	case "dropdown":
		if !set_common(&T.DropDown.common, O) || !set_boxes(&T.DropDown.Box, O) do return false
		if !hex_into(O.item_hovered, &T.DropDown.Item[.Hovered]) || !hex_into(O.item_pressed, &T.DropDown.Item[.Pressed]) do return false
		if v, ok := O.max_height.?; ok do T.DropDown.MaxHeight = max(v, 1)
	case "menu":
		if !set_common(&T.Menu.common, O) || !set_box(&T.Menu.Panel, O.background, O.border, O.radius) do return false
		if !set_box(&T.Menu.Item[.Hovered], O.item_hovered, "", nil) || !set_box(&T.Menu.Item[.Pressed], O.item_pressed, "", nil) do return false
		if v, ok := O.min_width.?; ok do T.Menu.MinWidth = max(v, 1)
	case "modal":
		if !set_box(&T.Modal.Box, O.background, O.border, O.radius) do return false
		if !hex_into(O.backdrop, &T.Modal.Backdrop) || !hex_into(O.divider, &T.Modal.Divider) || !hex_into(O.title, &T.Modal.Title) do return false
		if v, ok := O.title_size.?;    ok do T.Modal.TitleSize = max(v, 1)
		if v, ok := O.default_width.?; ok do T.Modal.DefaultW = max(v, 1)
	case "tabbar":
		if !set_box(&T.TabBar.Strip, O.background, O.border, O.radius) do return false
		if !set_box(&T.TabBar.Selected[.Default], O.selected_background, "", nil) do return false
		if !set_states(O.indicator_color, &T.TabBar.Indicator.Color) do return false
		if v, ok := O.indicator_thickness.?; ok do T.TabBar.Indicator.Thickness = max(v, 0)
		if v, ok := O.tab_height.?;          ok do T.TabBar.TabHeight = max(v, 1)
		if v, ok := O.font_size.?;           ok do T.TabBar.FontSize = max(v, 1)
		if len(O.indicator_edge) > 0 {
			switch strings.to_lower(O.indicator_edge, context.temp_allocator) {
			case "top":    T.TabBar.Indicator.Edge = .Top
			case "bottom": T.TabBar.Indicator.Edge = .Bottom
			case: return false
			}
		}
	case "tooltip":
		if !set_box(&T.Tooltip.Box, O.background, O.border, O.radius) || !hex_into(O.text, &T.Tooltip.Text) do return false
		if v, ok := O.font_size.?; ok do T.Tooltip.FontSize = max(v, 1)
		if v, ok := O.max_width.?; ok do T.Tooltip.MaxWidth = max(v, 1)
		if v, ok := O.delay.?;     ok do T.Tooltip.Delay = max(v, 0)
	case "tree":
		if !set_common(&T.Tree.common, O) do return false
		if !set_box(&T.Tree.Row[.Hovered], O.row_hovered, "", nil) || !set_box(&T.Tree.Selected[.Default], O.selected_background, "", nil) do return false
		if !hex_into(O.line_color, &T.Tree.LineColor) do return false
		if v, ok := O.indent.?; ok do T.Tree.Indent = max(v, 0)
	case "color_field":
		if !set_common(&T.ColorField.common, O) || !set_boxes(&T.ColorField.Box, O) do return false
		if v, ok := O.chip.?;        ok do T.ColorField.Chip = max(v, 1)
		if v, ok := O.panel_width.?; ok do T.ColorField.PanelWidth = max(v, 0)
	case "separator":
		if !hex_into(O.color, &T.Separator.Color) do return false
		if v, ok := O.thickness.?; ok do T.Separator.Thickness = max(v, 0)
	case "scrollbar":
		if !hex_into(O.track, &T.Scrollbar.Track) || !hex_into(O.thumb, &T.Scrollbar.Thumb) || !hex_into(O.thumb_hovered, &T.Scrollbar.ThumbHovered) do return false
		if v, ok := O.thickness.?; ok do T.Scrollbar.Thickness = max(v, 1)
		if v, ok := O.gap.?;       ok do T.Scrollbar.Gap = max(v, 0)
	}
	return true
}

@(private="file")
slice_edges :: proc(V: []f32) -> (ui.Edges, bool) {
	switch len(V) {
	case 1: return ui.Edge(max(V[0], 0)), true
	case 2: return ui.Edge(max(V[0], 0), max(V[1], 0)), true
	case 4: return {Left = max(V[0], 0), Top = max(V[1], 0), Right = max(V[2], 0), Bottom = max(V[3], 0)}, true
	}
	return {}, false
}

@(private="file")
hex_into :: proc(Raw: string, Target: ^ui.Color, Flag: ^bool = nil) -> bool {
	c, has, ok := opt_hex(Raw)
	if !ok do return false
	if has {
		Target^ = c
		if Flag != nil do Flag^ = true
	}
	return true
}

@(private="file")
opt_hex :: proc(Raw: string) -> (col: ui.Color, present, ok: bool) {
	s := strings.trim_space(Raw)
	if len(s) == 0 do return {}, false, true
	if s[0] == '#' do s = s[1:]

	nib :: proc(b: u8) -> (u8, bool) {
		switch b {
		case '0'..='9': return b - '0', true
		case 'a'..='f': return b - 'a' + 10, true
		case 'A'..='F': return b - 'A' + 10, true
		}
		return 0, false
	}

	switch len(s) {
	case 3, 4:
		r, ok0 := nib(s[0]); g, ok1 := nib(s[1]); b, ok2 := nib(s[2])
		a, ok3 := u8(15), true
		if len(s) == 4 do a, ok3 = nib(s[3])
		if !(ok0 && ok1 && ok2 && ok3) do return {}, false, false
		return {r * 17, g * 17, b * 17, a * 17}, true, true
	case 6, 8:
		r0, o0 := nib(s[0]); r1, o1 := nib(s[1])
		g0, o2 := nib(s[2]); g1, o3 := nib(s[3])
		b0, o4 := nib(s[4]); b1, o5 := nib(s[5])
		a0, a1, o6, o7 := u8(15), u8(15), true, true
		if len(s) == 8 { a0, o6 = nib(s[6]); a1, o7 = nib(s[7]) }
		if !(o0 && o1 && o2 && o3 && o4 && o5 && o6 && o7) do return {}, false, false
		return {r0 << 4 | r1, g0 << 4 | g1, b0 << 4 | b1, a0 << 4 | a1}, true, true
	}
	return {}, false, false
}
