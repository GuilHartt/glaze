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

// WidgetStyle is the visual every box-shaped widget shares: a background, text and border for
// each interaction state, plus the shape and type used to lay the content out.
WidgetStyle :: struct {
	Background:  [WidgetState]ui.Background,
	Text:        [WidgetState]ui.Color,
	BorderColor: [WidgetState]ui.Color,
	BorderWidth: ui.Edges,
	CornerRadius: ui.CornerRadius,
	Pad:         ui.Edges,
	Font:        ui.Font,
	FontSize:    f32,
}

// WidgetConfig is what every widget takes: its size and whether it answers. A size left out falls
// back to the widget's own default.
WidgetConfig :: struct {
	Width, Height: Maybe(ui.Sizing),
	Disabled:      bool,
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
	Checkbox:     CheckboxStyle,
	DropDown:     DropDownStyle,
	Radio:        RadioStyle,
	Slider:       SliderStyle,
	Switch:       SwitchStyle,
	TabBar:       TabBarStyle,
	Text:         TextStyle,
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
	value.Button = {common = default_widget_style(value)}

	value.Checkbox = {
		common = default_widget_style(value),
		Check  = {
			.Default = value.Color[.Accent],
			.Hovered = value.Color[.Accent],
			.Pressed = value.Color[.Accent],
			.Disable = value.Color[.Disabled],
		},
		Box = value.Metric[.FontSize],
		Gap = value.Metric[.Gap],
	}

	value.Radio = value.Checkbox

	value.DropDown = {
		common = default_widget_style(value),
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
		Gap     = value.Metric[.Gap],
	}

	value.TabBar = {
		common = default_widget_style(value),
		Bar    = {Background = value.Color[.Background]},
		Tab    = {
			.Default = {},
			.Hovered = value.Color[.SurfaceHovered],
			.Pressed = value.Color[.SurfacePressed],
			.Disable = {},
		},
		TabText = {
			.Default = value.Color[.Muted],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		Selected = {
			.Default = value.Color[.Surface],
			.Hovered = value.Color[.Surface],
			.Pressed = value.Color[.Surface],
			.Disable = value.Color[.SurfaceDisabled],
		},
		SelectedText = {
			.Default = value.Color[.Text],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		Close = {
			.Default = value.Color[.Muted],
			.Hovered = value.Color[.Text],
			.Pressed = value.Color[.Text],
			.Disable = value.Color[.Disabled],
		},
		Underline = value.Color[.Accent],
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
		Gap    = value.Metric[.Gap],
		Width  = 44,
		Height = 24,
	}

	value.Slider = {
		Track = {
			.Default = value.Color[.SurfacePressed],
			.Hovered = value.Color[.SurfacePressed],
			.Pressed = value.Color[.SurfacePressed],
			.Disable = value.Color[.SurfaceDisabled],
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
		Gap         = 4,
	}

	value.Text = {
		common      = default_widget_style(value),
		Caret       = value.Color[.Text],
		Selection   = ui.Hex(0x5B8CFF, 90),
		Placeholder = value.Color[.Disabled],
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

// CurrentTextStyle returns a copy of the theme's text style, for one call to extend.
CurrentTextStyle :: proc() -> TextStyle {
	return theme.Text
}

// Every widget runs the same pipeline: widget_box opens and closes the box, widget_state
// resolves the visual, widget_style builds the box style, and widget_cursor asks for the pointer.

// widget_box opens the node every widget sits in, with the hit and focus a disabled widget
// turns off, and closes it at the end of the block.
@(private)
@(require_results, deferred_none = ui.CloseNode)
widget_box :: proc(Config: ui.ContainerConfig, Disabled: bool, Direction: ui.Direction = .Row, loc := #caller_location) -> bool {
	config := Config
	config.Hit = .Ignore if Disabled else .Stop
	config.Focusable = !Disabled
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

// widget_style builds the box style of one state. The focus ring is not part of it: the engine paints
// it outside the box.
@(private)
widget_style :: proc(Style: ^WidgetStyle, State: WidgetState) -> ui.BoxStyle {
	return {
		Background   = Style.Background[State],
		CornerRadius = Style.CornerRadius,
		BorderColor  = Style.BorderColor[State],
		BorderWidth  = Style.BorderWidth,
	}
}

// widget_cursor asks for `Icon` while a widget is hovered and enabled. The hand is the default,
// since most widgets are clickable.
@(private)
widget_cursor :: proc(Element: ui.ElementId, Disabled: bool, Icon: ui.CursorIcon = .Hand) {
	if !Disabled && ui.Hovered(Element) do ui.SetCursor(Icon)
}

// default_widget_style derives the shared box style from the theme's color and metric roles.
@(private)
default_widget_style :: proc(Source: Theme) -> WidgetStyle {
	return {
		Background = {
			.Default = Source.Color[.Surface],
			.Hovered = Source.Color[.SurfaceHovered],
			.Pressed = Source.Color[.SurfacePressed],
			.Disable = Source.Color[.SurfaceDisabled],
		},
		Text = {
			.Default = Source.Color[.Text],
			.Hovered = Source.Color[.Text],
			.Pressed = Source.Color[.Text],
			.Disable = Source.Color[.Disabled],
		},
		BorderColor = {
			.Default = Source.Color[.BorderColor],
			.Hovered = Source.Color[.BorderColor],
			.Pressed = Source.Color[.BorderColor],
			.Disable = Source.Color[.BorderColor],
		},
		BorderWidth  = ui.Edge(1),
		CornerRadius = ui.Corners(Source.Metric[.Radius]),
		Pad          = Source.Pad,
		Font         = Source.Font,
		FontSize     = Source.Metric[.FontSize],
	}
}

@(private)
theme: Theme = DefaultTheme()
