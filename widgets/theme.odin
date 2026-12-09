#+feature global-context
package widgets

import "core:encoding/json"
import "core:strconv"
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
load_theme_bytes :: proc(Data: []u8) -> (Theme, bool) {
	if len(Data) == 0 do return {}, false

	root, err := json.parse(Data, .JSON5, allocator = context.allocator)
	if err != nil do return {}, false
	defer json.destroy_value(root, context.allocator)

	obj, is_obj := root.(json.Object)
	if !is_obj do return {}, false

	common := DefaultTheme().common
	has_color: [ThemeColor]bool

	if colors_val, ok := obj["colors"]; ok {
		colors, ok_obj := colors_val.(json.Object)
		if !ok_obj do return {}, false

		if !opt_color(colors, "background",       &common.Color[.Background],      &has_color[.Background])      do return {}, false
		if !opt_color(colors, "surface",          &common.Color[.Surface],         &has_color[.Surface])         do return {}, false
		if !opt_color(colors, "surface_hovered",  &common.Color[.SurfaceHovered],  &has_color[.SurfaceHovered])  do return {}, false
		if !opt_color(colors, "surface_pressed",  &common.Color[.SurfacePressed],  &has_color[.SurfacePressed])  do return {}, false
		if !opt_color(colors, "surface_disabled", &common.Color[.SurfaceDisabled], &has_color[.SurfaceDisabled]) do return {}, false
		if !opt_color(colors, "text",             &common.Color[.Text],            &has_color[.Text])            do return {}, false
		if !opt_color(colors, "muted",            &common.Color[.Muted],           &has_color[.Muted])           do return {}, false
		if !opt_color(colors, "disabled",         &common.Color[.Disabled],        &has_color[.Disabled])        do return {}, false
		if !opt_color(colors, "accent",           &common.Color[.Accent],          &has_color[.Accent])          do return {}, false
		if !opt_color(colors, "border",           &common.Color[.BorderColor],     &has_color[.BorderColor])     do return {}, false
		if !opt_color(colors, "border_color",     &common.Color[.BorderColor],     &has_color[.BorderColor])     do return {}, false
		if !opt_color(colors, "focus",            &common.Color[.Focus],           &has_color[.Focus])           do return {}, false

		// Derive any omitted semantic tokens from the base palette so minimal themes stay cohesive.
		bg := common.Color[.Background]
		surf := common.Color[.Surface]
		txt := common.Color[.Text]
		acc := common.Color[.Accent]
		light := is_light_color(bg)

		if !has_color[.Surface] && has_color[.Background] {
			surf = ui.Blend(bg, ui.Hex(0xFFFFFF), 0.06 if !light else 0.55)
			common.Color[.Surface] = surf
		}
		if !has_color[.SurfaceHovered] && (has_color[.Surface] || has_color[.Background]) {
			common.Color[.SurfaceHovered] = ui.Blend(surf, txt, 0.08 if !light else 0.07)
		}
		if !has_color[.SurfacePressed] && (has_color[.Surface] || has_color[.Background]) {
			common.Color[.SurfacePressed] = ui.Blend(surf, bg, 0.45) if !light else ui.Blend(surf, txt, 0.13)
		}
		if !has_color[.SurfaceDisabled] && (has_color[.Surface] || has_color[.Background]) {
			common.Color[.SurfaceDisabled] = ui.Blend(surf, bg, 0.40)
		}
		if !has_color[.Muted] && (has_color[.Text] || has_color[.Background]) {
			common.Color[.Muted] = ui.Blend(txt, bg, 0.42)
		}
		if !has_color[.Disabled] && (has_color[.Text] || has_color[.Background]) {
			common.Color[.Disabled] = ui.Blend(txt, bg, 0.65)
		}
		if !has_color[.BorderColor] && (has_color[.Surface] || has_color[.Background]) {
			common.Color[.BorderColor] = ui.Blend(surf, txt, 0.14 if !light else 0.16)
		}
		if !has_color[.Focus] && has_color[.Accent] {
			common.Color[.Focus] = ui.Color{acc.r, acc.g, acc.b, 190}
		}
	}

	if metrics_val, ok := obj["metrics"]; ok {
		metrics, ok_obj := metrics_val.(json.Object)
		if !ok_obj do return {}, false
		if !opt_f32(metrics, "radius",    &common.Metric[.Radius],   0) do return {}, false
		if !opt_f32(metrics, "gap",       &common.Metric[.Gap],      0) do return {}, false
		if !opt_f32(metrics, "font_size", &common.Metric[.FontSize], 1) do return {}, false
	}

	if pad_val, ok := obj["pad"]; ok {
		pad, parsed := parse_json_edges(pad_val)
		if !parsed do return {}, false
		common.Pad = pad
	}

	result := BuildTheme(common)

	if widgets_val, ok := obj["widgets"]; ok {
		wobj, ok_obj := widgets_val.(json.Object)
		if !ok_obj do return {}, false
		if !apply_widget_overrides(&result, wobj) do return {}, false
	}

	return result, true
}

@(private="file")
apply_widget_overrides :: proc(T: ^Theme, Obj: json.Object) -> bool {
	if sub, ok := get_sub_object(Obj, "button"); ok {
		if !apply_common_override(&T.Button.common, sub) do return false
		if !apply_boxes_override(&T.Button.Box, sub) do return false
		if !opt_f32(sub, "gap", &T.Button.Gap, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "button_icon"); ok {
		if !apply_common_override(&T.ButtonIcon.common, sub) do return false
		if !apply_boxes_override(&T.ButtonIcon.Box, sub) do return false
		if !opt_f32(sub, "gap", &T.ButtonIcon.Gap, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "link_button"); ok {
		if !apply_common_override(&T.LinkButton.common, sub) do return false
		if !opt_f32(sub, "gap", &T.LinkButton.Gap, 0) do return false
		if v, exists := sub["underline"]; exists {
			s, is_str := v.(json.String)
			if !is_str do return false
			switch strings.to_lower(s, context.temp_allocator) {
			case "hover":  T.LinkButton.Underline = .Hover
			case "always": T.LinkButton.Underline = .Always
			case "never":  T.LinkButton.Underline = .Never
			case: return false
			}
		}
	}
	if sub, ok := get_sub_object(Obj, "checkbox"); ok {
		if !apply_common_override(&T.Checkbox.common, sub) do return false
		if !apply_boxes_override(&T.Checkbox.Box, sub) do return false
		if !opt_color_all(sub, "check", &T.Checkbox.Check) do return false
		if !opt_box_bg(sub, "checked_background", &T.Checkbox.BoxChecked[.Default]) do return false
		if !opt_box_border(sub, "checked_border", &T.Checkbox.BoxChecked[.Default]) do return false
		if !opt_f32(sub, "metric", &T.Checkbox.Metric, 1) do return false
		if !opt_f32(sub, "gap", &T.Checkbox.Gap, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "radio"); ok {
		if !apply_common_override(&T.Radio.common, sub) do return false
		if !apply_boxes_override(&T.Radio.Box, sub) do return false
		if !opt_color_all(sub, "check", &T.Radio.Check) do return false
		if !opt_f32(sub, "metric", &T.Radio.Metric, 1) do return false
		if !opt_f32(sub, "gap", &T.Radio.Gap, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "selectable"); ok {
		if !apply_common_override(&T.Selectable.common, sub) do return false
		if !apply_boxes_override(&T.Selectable.Box, sub) do return false
		if !opt_box_bg(sub, "selected_background", &T.Selectable.BoxSelected[.Default]) do return false
		if !opt_box_border(sub, "selected_border", &T.Selectable.BoxSelected[.Default]) do return false
		if !opt_color_all(sub, "selected_text", &T.Selectable.TextSelected) do return false
		if !opt_f32(sub, "gap", &T.Selectable.Gap, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "slider"); ok {
		if !opt_color_all(sub, "track", &T.Slider.Track) do return false
		if !opt_color_all(sub, "fill", &T.Slider.Fill) do return false
		if !opt_color_all(sub, "knob", &T.Slider.Knob) do return false
		if !opt_f32(sub, "height", &T.Slider.Height, 1) do return false
		if !opt_f32(sub, "track_height", &T.Slider.TrackHeight, 1) do return false
		if !opt_f32(sub, "knob_radius", &T.Slider.KnobRadius, 1) do return false
	}
	if sub, ok := get_sub_object(Obj, "switch"); ok {
		if !apply_common_override(&T.Switch.common, sub) do return false
		if !opt_color_all(sub, "track", &T.Switch.Track) do return false
		if !opt_color_all(sub, "track_on", &T.Switch.TrackOn) do return false
		if !opt_color_all(sub, "knob", &T.Switch.Knob) do return false
		if !opt_color_all(sub, "border", &T.Switch.BorderColor) do return false
		if !opt_f32(sub, "metric", &T.Switch.Metric, 1) do return false
		if !opt_f32(sub, "gap", &T.Switch.Gap, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "text"); ok {
		if !apply_common_override(&T.Text.common, sub) do return false
		if !apply_boxes_override(&T.Text.Box, sub) do return false
		if !opt_color(sub, "caret", &T.Text.Caret) do return false
		if !opt_color(sub, "selection", &T.Text.Selection) do return false
		if !opt_color(sub, "placeholder", &T.Text.Placeholder) do return false
		if !opt_color(sub, "prefix", &T.Text.Prefix) do return false
		if !opt_color(sub, "suffix", &T.Text.Suffix) do return false
	}
	if sub, ok := get_sub_object(Obj, "dropdown"); ok {
		if !apply_common_override(&T.DropDown.common, sub) do return false
		if !apply_boxes_override(&T.DropDown.Box, sub) do return false
		if !opt_color(sub, "item_hovered", &T.DropDown.Item[.Hovered]) do return false
		if !opt_color(sub, "item_pressed", &T.DropDown.Item[.Pressed]) do return false
		if !opt_f32(sub, "max_height", &T.DropDown.MaxHeight, 1) do return false
	}
	if sub, ok := get_sub_object(Obj, "menu"); ok {
		if !apply_common_override(&T.Menu.common, sub) do return false
		if !opt_box_override(&T.Menu.Panel, sub) do return false
		if !opt_box_bg(sub, "item_hovered", &T.Menu.Item[.Hovered]) do return false
		if !opt_box_bg(sub, "item_pressed", &T.Menu.Item[.Pressed]) do return false
		if !opt_f32(sub, "min_width", &T.Menu.MinWidth, 1) do return false
	}
	if sub, ok := get_sub_object(Obj, "modal"); ok {
		if !opt_box_override(&T.Modal.Box, sub) do return false
		if !opt_color(sub, "backdrop", &T.Modal.Backdrop) do return false
		if !opt_color(sub, "divider", &T.Modal.Divider) do return false
		if !opt_color(sub, "title", &T.Modal.Title) do return false
		if !opt_f32(sub, "title_size", &T.Modal.TitleSize, 1) do return false
		if !opt_f32(sub, "default_width", &T.Modal.DefaultW, 1) do return false
	}
	if sub, ok := get_sub_object(Obj, "tabbar"); ok {
		if !opt_box_override(&T.TabBar.Strip, sub) do return false
		if !opt_box_bg(sub, "selected_background", &T.TabBar.Selected[.Default]) do return false
		if !opt_color_all(sub, "indicator_color", &T.TabBar.Indicator.Color) do return false
		if !opt_f32(sub, "indicator_thickness", &T.TabBar.Indicator.Thickness, 0) do return false
		if !opt_f32(sub, "tab_height", &T.TabBar.TabHeight, 1) do return false
		if !opt_f32(sub, "font_size", &T.TabBar.FontSize, 1) do return false
		if v, exists := sub["indicator_edge"]; exists {
			s, is_str := v.(json.String)
			if !is_str do return false
			switch strings.to_lower(s, context.temp_allocator) {
			case "top":    T.TabBar.Indicator.Edge = .Top
			case "bottom": T.TabBar.Indicator.Edge = .Bottom
			case: return false
			}
		}
	}
	if sub, ok := get_sub_object(Obj, "tooltip"); ok {
		if !opt_box_override(&T.Tooltip.Box, sub) do return false
		if !opt_color(sub, "text", &T.Tooltip.Text) do return false
		if !opt_f32(sub, "font_size", &T.Tooltip.FontSize, 1) do return false
		if !opt_f32(sub, "max_width", &T.Tooltip.MaxWidth, 1) do return false
		if !opt_f32(sub, "delay", &T.Tooltip.Delay, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "tree"); ok {
		if !apply_common_override(&T.Tree.common, sub) do return false
		if !opt_box_bg(sub, "row_hovered", &T.Tree.Row[.Hovered]) do return false
		if !opt_box_bg(sub, "selected_background", &T.Tree.Selected[.Default]) do return false
		if !opt_color(sub, "line_color", &T.Tree.LineColor) do return false
		if !opt_f32(sub, "indent", &T.Tree.Indent, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "color_field"); ok {
		if !apply_common_override(&T.ColorField.common, sub) do return false
		if !apply_boxes_override(&T.ColorField.Box, sub) do return false
		if !opt_f32(sub, "chip", &T.ColorField.Chip, 1) do return false
		if !opt_f32(sub, "panel_width", &T.ColorField.PanelWidth, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "separator"); ok {
		if !opt_color(sub, "color", &T.Separator.Color) do return false
		if !opt_f32(sub, "thickness", &T.Separator.Thickness, 0) do return false
	}
	if sub, ok := get_sub_object(Obj, "scrollbar"); ok {
		if !opt_color(sub, "track", &T.Scrollbar.Track) do return false
		if !opt_color(sub, "thumb", &T.Scrollbar.Thumb) do return false
		if !opt_color(sub, "thumb_hovered", &T.Scrollbar.ThumbHovered) do return false
		if !opt_f32(sub, "thickness", &T.Scrollbar.Thickness, 1) do return false
		if !opt_f32(sub, "gap", &T.Scrollbar.Gap, 0) do return false
	}
	return true
}

@(private="file")
get_sub_object :: proc(Obj: json.Object, Key: string) -> (json.Object, bool) {
	v, exists := Obj[Key]
	if !exists do return nil, false
	sub, ok := v.(json.Object)
	return sub, ok
}

@(private="file")
apply_common_override :: proc(C: ^WidgetStyle, Obj: json.Object) -> bool {
	if !opt_color(Obj, "text", &C.Text[.Default]) do return false
	if _, has_text := Obj["text"]; has_text {
		C.Text[.Hovered] = C.Text[.Default]
		C.Text[.Pressed] = C.Text[.Default]
	}
	if !opt_color(Obj, "text_hovered", &C.Text[.Hovered]) do return false
	if !opt_color(Obj, "text_pressed", &C.Text[.Pressed]) do return false
	if !opt_color(Obj, "text_disabled", &C.Text[.Disable]) do return false
	if !opt_f32(Obj, "font_size", &C.FontSize, 1) do return false
	if v, exists := Obj["pad"]; exists {
		pad, ok := parse_json_edges(v)
		if !ok do return false
		C.Pad = pad
	}
	return true
}

@(private="file")
apply_boxes_override :: proc(Boxes: ^[WidgetState]ui.BoxStyle, Obj: json.Object) -> bool {
	if !opt_box_bg(Obj, "background", &Boxes[.Default]) do return false
	if !opt_box_bg(Obj, "background_hovered", &Boxes[.Hovered]) do return false
	if !opt_box_bg(Obj, "background_pressed", &Boxes[.Pressed]) do return false
	if !opt_box_bg(Obj, "background_disabled", &Boxes[.Disable]) do return false
	if !opt_box_border(Obj, "border", &Boxes[.Default]) do return false
	if _, has_b := Obj["border"]; has_b {
		Boxes[.Hovered].BorderColor = Boxes[.Default].BorderColor
		Boxes[.Pressed].BorderColor = Boxes[.Default].BorderColor
		Boxes[.Disable].BorderColor = Boxes[.Default].BorderColor
	}
	if !opt_box_border(Obj, "border_hovered", &Boxes[.Hovered]) do return false
	if !opt_box_border(Obj, "border_pressed", &Boxes[.Pressed]) do return false
	if v, exists := Obj["radius"]; exists {
		r, ok := parse_json_f32(v)
		if !ok do return false
		corners := ui.Corners(max(r, 0))
		for &b in Boxes do b.CornerRadius = corners
	}
	return true
}

@(private="file")
opt_box_override :: proc(Box: ^ui.BoxStyle, Obj: json.Object) -> bool {
	if !opt_box_bg(Obj, "background", Box) do return false
	if !opt_box_border(Obj, "border", Box) do return false
	if v, exists := Obj["radius"]; exists {
		r, ok := parse_json_f32(v)
		if !ok do return false
		Box.CornerRadius = ui.Corners(max(r, 0))
	}
	return true
}

@(private="file")
opt_box_bg :: proc(Obj: json.Object, Key: string, Box: ^ui.BoxStyle) -> bool {
	v, exists := Obj[Key]
	if !exists do return true
	c, ok := parse_json_color(v)
	if !ok do return false
	Box.Background = c
	return true
}

@(private="file")
opt_box_border :: proc(Obj: json.Object, Key: string, Box: ^ui.BoxStyle) -> bool {
	v, exists := Obj[Key]
	if !exists do return true
	c, ok := parse_json_color(v)
	if !ok do return false
	Box.BorderColor = c
	return true
}

@(private="file")
opt_color :: proc(Obj: json.Object, Key: string, Target: ^ui.Color, Flag: ^bool = nil) -> bool {
	v, exists := Obj[Key]
	if !exists do return true
	c, ok := parse_json_color(v)
	if !ok do return false
	Target^ = c
	if Flag != nil do Flag^ = true
	return true
}

@(private="file")
opt_color_all :: proc(Obj: json.Object, Key: string, Target: ^[WidgetState]ui.Color) -> bool {
	v, exists := Obj[Key]
	if !exists do return true
	c, ok := parse_json_color(v)
	if !ok do return false
	Target[.Default] = c
	Target[.Hovered] = c
	Target[.Pressed] = c
	return true
}

@(private="file")
opt_f32 :: proc(Obj: json.Object, Key: string, Target: ^f32, Min: f32) -> bool {
	v, exists := Obj[Key]
	if !exists do return true
	f, ok := parse_json_f32(v)
	if !ok do return false
	Target^ = max(f, Min)
	return true
}

@(private="file")
parse_json_f32 :: proc(Val: json.Value) -> (f32, bool) {
	#partial switch v in Val {
	case json.Float:   return f32(v), true
	case json.Integer: return f32(v), true
	}
	return 0, false
}

@(private="file")
parse_json_edges :: proc(Val: json.Value) -> (ui.Edges, bool) {
	if f, ok := parse_json_f32(Val); ok {
		return ui.Edge(max(f, 0)), true
	}
	arr, is_arr := Val.(json.Array)
	if !is_arr do return {}, false

	switch len(arr) {
	case 1:
		a, ok := parse_json_f32(arr[0])
		if !ok do return {}, false
		return ui.Edge(max(a, 0)), true
	case 2:
		x, ok0 := parse_json_f32(arr[0])
		y, ok1 := parse_json_f32(arr[1])
		if !ok0 || !ok1 do return {}, false
		return ui.Edge(max(x, 0), max(y, 0)), true
	case 4:
		l, ok0 := parse_json_f32(arr[0])
		t, ok1 := parse_json_f32(arr[1])
		r, ok2 := parse_json_f32(arr[2])
		b, ok3 := parse_json_f32(arr[3])
		if !ok0 || !ok1 || !ok2 || !ok3 do return {}, false
		return {Left = max(l, 0), Top = max(t, 0), Right = max(r, 0), Bottom = max(b, 0)}, true
	}
	return {}, false
}

@(private="file")
parse_json_color :: proc(Val: json.Value) -> (ui.Color, bool) {
	#partial switch v in Val {
	case json.String:
		return parse_hex_color(v)
	case json.Array:
		if len(v) != 3 && len(v) != 4 do return {}, false
		r, ok0 := parse_json_f32(v[0])
		g, ok1 := parse_json_f32(v[1])
		b, ok2 := parse_json_f32(v[2])
		if !ok0 || !ok1 || !ok2 do return {}, false
		a: f32 = 255
		if len(v) == 4 {
			ok3: bool
			a, ok3 = parse_json_f32(v[3])
			if !ok3 do return {}, false
		}
		return ui.Color{
			u8(clamp(r, 0, 255)),
			u8(clamp(g, 0, 255)),
			u8(clamp(b, 0, 255)),
			u8(clamp(a, 0, 255)),
		}, true
	}
	return {}, false
}

@(private="file")
parse_hex_color :: proc(Raw: string) -> (ui.Color, bool) {
	s := strings.trim_space(Raw)
	if len(s) > 0 && s[0] == '#' do s = s[1:]

	switch len(s) {
	case 3, 4:
		r, ok0 := strconv.parse_u64_of_base(s[0:1], 16)
		g, ok1 := strconv.parse_u64_of_base(s[1:2], 16)
		b, ok2 := strconv.parse_u64_of_base(s[2:3], 16)
		if !ok0 || !ok1 || !ok2 do return {}, false
		a: u64 = 15
		if len(s) == 4 {
			ok3: bool
			a, ok3 = strconv.parse_u64_of_base(s[3:4], 16)
			if !ok3 do return {}, false
		}
		return ui.Color{u8(r * 17), u8(g * 17), u8(b * 17), u8(a * 17)}, true
	case 6, 8:
		r, ok0 := strconv.parse_u64_of_base(s[0:2], 16)
		g, ok1 := strconv.parse_u64_of_base(s[2:4], 16)
		b, ok2 := strconv.parse_u64_of_base(s[4:6], 16)
		if !ok0 || !ok1 || !ok2 do return {}, false
		a: u64 = 255
		if len(s) == 8 {
			ok3: bool
			a, ok3 = strconv.parse_u64_of_base(s[6:8], 16)
			if !ok3 do return {}, false
		}
		return ui.Color{u8(r), u8(g), u8(b), u8(a)}, true
	}
	return {}, false
}
