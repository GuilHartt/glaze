#+feature global-context
package widgets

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
	Checkbox:     CheckboxStyle,
	ColorField:   ColorFieldStyle,
	ColorPicker:  ColorPickerStyle,
	DropDown:     DropDownStyle,
	Radio:        RadioStyle,
	Slider:       SliderStyle,
	Switch:       SwitchStyle,
	TabBar:       TabBarStyle,
	Text:         TextStyle,
	Separator:    SeparatorStyle,
	Swatch:       SwatchStyle,
	Scrollbar:    ui.ScrollbarStyle,
}

// DefaultTheme returns the built-in dark theme, with every widget default derived from its
// tokens.
DefaultTheme :: proc() -> Theme {
	value := Theme{
		common = {
			Color = {
				.Background      = ui.Hex(0x141416),
				.Surface         = ui.Hex(0x1F1F23),
				.SurfaceHovered  = ui.Hex(0x2B2B31),
				.SurfacePressed  = ui.Hex(0x18181B),
				.SurfaceDisabled = ui.Hex(0x1B1B1E),
				.Text            = ui.Hex(0xF4F4F6),
				.Muted           = ui.Hex(0x9A9AA4),
				.Disabled        = ui.Hex(0x5E5E68),
				.Accent          = ui.Hex(0x5B8CFF),
				.BorderColor     = ui.Hex(0x34343B),
				.Focus           = ui.Hex(0x5B8CFF, 190),
			},
			Metric = {
				.Radius   = 6,
				.Gap      = 8,
				.FontSize = 16,
			},
			Pad  = ui.Edge(12, 8),
			Font = 0,
		},
	}
	value.Button = {
		common = default_widget_style(value),
		Box    = default_box(value),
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
	value.ButtonIcon.Box[.Hovered].Background = value.Color[.SurfaceHovered]
	value.ButtonIcon.Box[.Disable].Background = {}
	value.ButtonIcon.Box[.Default].BorderWidth = {}
	value.ButtonIcon.Box[.Hovered].BorderWidth = {}
	value.ButtonIcon.Box[.Pressed].BorderWidth = {}
	value.ButtonIcon.Box[.Disable].BorderWidth = {}
	value.ButtonIcon.Pad = ui.Edge(2)

	value.Checkbox = {
		common = default_widget_style(value),
		Box    = default_box(value),
		Check  = {
			.Default = value.Color[.Accent],
			.Hovered = value.Color[.Accent],
			.Pressed = value.Color[.Accent],
			.Disable = value.Color[.Disabled],
		},
		Metric = value.Metric[.FontSize],
		Gap    = value.Metric[.Gap],
	}

	value.Radio = value.Checkbox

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
		Edge    = ui.Hex(0x000000, 90),
		Cell    = 6,
	}

	value.ColorField = {
		common = default_widget_style(value),
		Box    = default_box(value),
		Chip   = 18,
		Gap    = 10,
	}

	value.DropDown = {
		common = default_widget_style(value),
		Box    = default_box(value),
		Item   = {
			.Default = {},
			.Hovered = value.Color[.SurfaceHovered],
			.Pressed = value.Color[.SurfacePressed],
			.Disable = {},
		},
		Chevron = {
			.Default = value.Color[.Muted],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		TextGap  = value.Metric[.Gap],
		PanelPad = ui.Edge(4),
		PanelGap = 2,
	}

	value.TabBar = {
		Font      = value.Font,
		FontSize  = value.Metric[.FontSize],
		// The hairline runs along the bottom of the strip, between the bar and the page, and the selected
		// tab is drawn over it in the page's own tone, so the two read as one piece.
		Strip = {
			Background   = value.Color[.Background],
			BorderColor  = value.Color[.BorderColor],
			BorderWidth  = {Bottom = 1},
			CornerRadius = {
				TopLeft  = max(value.Metric[.Radius] - 1, 0),
				TopRight = max(value.Metric[.Radius] - 1, 0),
			},
		},
		StripPad = ui.Edge(8, 4),
		// Tall enough to hold the text with room around it, so a tab reads as a raised piece of chrome.
		TabHeight = value.Metric[.FontSize] + 16,
		TabGap    = 2,
		Tab       = {
			.Default = {Background = {}},
			.Hovered = {Background = value.Color[.SurfaceHovered]},
			.Pressed = {Background = value.Color[.SurfacePressed]},
			.Disable = {Background = {}},
		},
		TabText = {
			.Default = value.Color[.Muted],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		// A tab keeps no bottom padding, so its box reaches the bottom of the strip and covers the hairline
		// there; the top corners are the only ones rounded.
		TabPad = ui.Edge(10, 0),
		Selected = {
			.Default = {Background = value.Color[.Surface]},
			.Hovered = {Background = value.Color[.Surface]},
			.Pressed = {Background = value.Color[.Surface]},
			.Disable = {Background = value.Color[.SurfaceDisabled]},
		},
		SelectedText = {
			.Default = value.Color[.Text],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		Icon = {
			.Default = value.Color[.Muted],
			.Hovered = value.Color[.Muted],
			.Pressed = value.Color[.Muted],
			.Disable = value.Color[.Disabled],
		},
		IconGap = 6,
		CloseGap = 8,
		// The selected tab carries the page tone and covers the hairline, and the accent mark along its top
		// says which one is current.
		Indicator = {
			Edge      = .Top,
			Thickness = 2,
			Color     = {
				.Default = value.Color[.Accent],
				.Hovered = value.Color[.Accent],
				.Pressed = value.Color[.Accent],
				.Disable = value.Color[.BorderColor],
			},
		},
		PageCorners = ui.Corners(value.Metric[.Radius]),
		PagePad = ui.Edge(24, 18),
		PageGap = 0,
		Close   = {
			.Default = value.Color[.Muted],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		CloseSize = 14,
		Arrows    = value.ButtonIcon,
		// A strip of tabs wants a thinner bar than the rest of the frame, and no track behind it: only the
		// thumb shows, so the bar never reads as a line crossing the strip.
		Scrollbar = {
			Track        = {},
			Thumb        = {255, 255, 255, 70},
			ThumbHovered = {255, 255, 255, 120},
			Corners      = {2, 2, 2, 2},
			Thickness    = 3,
			Gap          = 2,
		},
	}

	value.Switch = {
		common = default_widget_style(value),
		Track  = {
			.Default = value.Color[.SurfaceHovered],
			.Hovered = value.Color[.SurfacePressed],
			.Pressed = value.Color[.SurfaceDisabled],
			.Disable = value.Color[.SurfaceDisabled],
		},
		TrackOn = {
			.Default = value.Color[.Accent],
			.Hovered = value.Color[.Accent],
			.Pressed = value.Color[.Accent],
			.Disable = value.Color[.Disabled],
		},
		Knob = {
			.Default = value.Color[.Text],
			.Hovered = value.Color[.Text],
			.Pressed = ui.Hex(0xFFFFFF),
			.Disable = value.Color[.Disabled],
		},
		BorderColor = {
			.Default = value.Color[.BorderColor],
			.Hovered = value.Color[.BorderColor],
			.Pressed = value.Color[.BorderColor],
			.Disable = value.Color[.BorderColor],
		},
		BorderWidth = ui.Edge(1),
		Gap         = value.Metric[.Gap],
		Metric      = 24,
	}

	value.Slider = {
		Track = {
			.Default = value.Color[.BorderColor],
			.Hovered = value.Color[.BorderColor],
			.Pressed = value.Color[.BorderColor],
			.Disable = value.Color[.SurfaceHovered],
		},
		Fill = {
			.Default = value.Color[.Accent],
			.Hovered = value.Color[.Accent],
			.Pressed = value.Color[.Accent],
			.Disable = value.Color[.Disabled],
		},
		Knob = {
			.Default = value.Color[.Text],
			.Hovered = value.Color[.Text],
			.Pressed = ui.Hex(0xFFFFFF),
			.Disable = value.Color[.Disabled],
		},
		Height      = 24,
		TrackHeight = 4,
		KnobRadius  = 7,
		Inset       = 4,
	}

	value.Text = {
		common      = default_widget_style(value),
		Box         = default_box(value),
		Caret       = value.Color[.Text],
		Selection   = ui.Hex(0x5B8CFF, 90),
		Placeholder = value.Color[.Disabled],
		Prefix      = value.Color[.Muted],
		Suffix      = value.Color[.Muted],
	}

	// The channel rows pack four fields into the picker width, so they follow the theme's field with a
	// smaller pad and size.
	value.ColorPicker.Channel = value.Text
	value.ColorPicker.Channel.Pad = ui.Edge(5, 5)
	value.ColorPicker.Channel.FontSize = 13

	value.Separator = {
		Color     = value.Color[.BorderColor],
		Thickness = 1,
	}

	value.Scrollbar = ui.CurrentScrollbarStyle()
	return value
}

// SetTheme replaces the global theme. Widgets declared after it use the new defaults, the scroll bars
// take the theme's bar style, and the focus ring takes its focus color.
SetTheme :: proc(Value: Theme) {
	theme = Value
	ui.SetScrollbarStyle(Value.Scrollbar)
	ui.SetFocusStyle({Color = Value.Color[.Focus], Width = 1, Gap = 2})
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

// CurrentSwitchStyle returns a copy of the theme's switch style, for one call to extend.
CurrentSwitchStyle :: proc() -> SwitchStyle {
	return theme.Switch
}

// CurrentDropDownStyle returns a copy of the theme's drop down style, for one call to extend.
CurrentDropDownStyle :: proc() -> DropDownStyle {
	return theme.DropDown
}

// CurrentTabBarStyle returns a copy of the theme's tab bar style, for one call to extend.
CurrentTabBarStyle :: proc() -> TabBarStyle {
	return theme.TabBar
}

// CurrentTextStyle returns a copy of the theme's text style, for one call to extend.
CurrentTextStyle :: proc() -> TextStyle {
	return theme.Text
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

// SetReduceMotion toggles reduced motion for widgets and the underlying UI animation system.
// When enabled, animated transitions snap directly to their target state.
SetReduceMotion :: proc(Enabled: bool) {
	ui.SetReduceMotion(Enabled)
}

// ReduceMotion reports whether reduced motion is enabled.
ReduceMotion :: proc() -> bool {
	return ui.ReduceMotion()
}

@(private) ANIM_FAST :: f32(0.15)
@(private) ANIM_BASE :: f32(0.18)

@(private)
theme: Theme = DefaultTheme()
