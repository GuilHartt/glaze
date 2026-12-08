// Package sdl3_backend adapts SDL3 events, timing, clipboard, text input, and cursors to Glaze.
// It is renderer-agnostic and pairs with any graphics backend such as `backends/opengl`.
// Call `Setup` once after creating the window, `ProcessEvent` inside the `sdl.PollEvent` loop,
// `Update` once per frame before `ui.Begin`, and `Shutdown` before destroying the window.
package sdl3_backend

import "core:c"
import "core:strings"
import sdl "vendor:sdl3"
import ui "../../ui"

@(private="file")
State :: struct {
	window:       ^sdl.Window,
	last_counter: u64,
	freq:         u64,
	cursors:      [ui.CursorIcon]^sdl.Cursor,
	last_cursor:  ui.CursorIcon,
	has_cursor:   bool,
	text_active:  bool,
}

@(private="file")
state: State

// Setup binds SDL3 clipboard callbacks, initializes system cursors, and prepares frame timing.
Setup :: proc(Window: ^sdl.Window) {
	when ODIN_DEBUG {
		for key in ui.Key {
			assert(SCANCODE_MAP[key] != .UNKNOWN, "sdl3_backend: every ui.Key needs an entry in SCANCODE_MAP")
		}
	}

	state = {
		window       = Window,
		last_counter = sdl.GetPerformanceCounter(),
		freq         = sdl.GetPerformanceFrequency(),
	}

	for icon in ui.CursorIcon {
		state.cursors[icon] = sdl.CreateSystemCursor(CURSOR_MAP[icon])
	}

	ui.BindClipboard(clipboard_get, clipboard_set)
}

// Shutdown stops text input if active and frees all cursors created by `Setup`.
Shutdown :: proc() {
	if state.window != nil && state.text_active {
		_ = sdl.StopTextInput(state.window)
	}
	for &cur in state.cursors {
		if cur != nil {
			sdl.DestroyCursor(cur)
			cur = nil
		}
	}
	state = {}
}

// ProcessEvent forwards an SDL3 input event into Glaze. Call inside the host `sdl.PollEvent` loop.
ProcessEvent :: proc(Event: ^sdl.Event) {
	#partial switch Event.type {
	case .MOUSE_MOTION:
		ui.AddMousePos({Event.motion.x, Event.motion.y})

	case .MOUSE_BUTTON_DOWN, .MOUSE_BUTTON_UP:
		down := Event.type == .MOUSE_BUTTON_DOWN
		ui.AddMousePos({Event.button.x, Event.button.y})
		switch Event.button.button {
		case sdl.BUTTON_LEFT:   ui.AddMouseButton(.Left, down)
		case sdl.BUTTON_RIGHT:  ui.AddMouseButton(.Right, down)
		case sdl.BUTTON_MIDDLE: ui.AddMouseButton(.Middle, down)
		}

	case .MOUSE_WHEEL:
		dx, dy := Event.wheel.x, Event.wheel.y
		if Event.wheel.direction == .FLIPPED {
			dx, dy = -dx, -dy
		}
		ui.AddMouseWheel({dx, dy})

	case .KEY_DOWN, .KEY_UP:
		if key, ok := key_from_scancode(Event.key.scancode); ok {
			ui.AddKey(key, Event.key.down)
		}

	case .TEXT_INPUT:
		if Event.text.text != nil {
			ui.AddTypedText(string(Event.text.text))
		}
	}
}

// Update feeds frame delta time, pixel framebuffer size, and DPI scale into Glaze, synchronizes
// SDL3 text input with `ui.WantTextInput()`, and applies the requested cursor shape.
Update :: proc() {
	if state.window == nil do return

	now := sdl.GetPerformanceCounter()
	dt: f32 = 0
	if state.freq > 0 {
		dt = f32(f64(now - state.last_counter) / f64(state.freq))
	}
	state.last_counter = now
	ui.AddDeltaTime(clamp(dt, 0, 0.25))

	pix_w, pix_h, win_w, win_h: c.int
	_ = sdl.GetWindowSizeInPixels(state.window, &pix_w, &pix_h)
	_ = sdl.GetWindowSize(state.window, &win_w, &win_h)
	dpi: f32 = 1
	if pix_w > 0 && win_w > 0 {
		dpi = f32(pix_w) / f32(win_w)
	}
	_ = win_h

	ui.AddFramebufferSize({f32(pix_w), f32(pix_h)})
	ui.AddDpiScale(dpi)

	want_text := ui.WantTextInput()
	if want_text != state.text_active {
		if want_text do _ = sdl.StartTextInput(state.window)
		else do _ = sdl.StopTextInput(state.window)
		state.text_active = want_text
	}

	cursor := ui.Cursor()
	if !state.has_cursor || cursor != state.last_cursor {
		if cur := state.cursors[cursor]; cur != nil {
			_ = sdl.SetCursor(cur)
		}
		state.last_cursor = cursor
		state.has_cursor = true
	}
}

@(private="file")
clipboard_get :: proc(User: rawptr) -> string {
	raw := sdl.GetClipboardText()
	if raw == nil do return ""
	defer sdl.free(raw)
	return strings.clone(string(cstring(raw)), context.temp_allocator)
}

@(private="file")
clipboard_set :: proc(Text: string, User: rawptr) {
	_ = sdl.SetClipboardText(strings.clone_to_cstring(Text, context.temp_allocator))
}

@(private="file")
key_from_scancode :: proc(Code: sdl.Scancode) -> (ui.Key, bool) {
	for key in ui.Key {
		if SCANCODE_MAP[key] == Code do return key, true
	}
	return {}, false
}

@(private="file")
SCANCODE_MAP := [ui.Key]sdl.Scancode{
	.A = .A, .B = .B, .C = .C, .D = .D, .E = .E, .F = .F,
	.G = .G, .H = .H, .I = .I, .J = .J, .K = .K, .L = .L,
	.M = .M, .N = .N, .O = .O, .P = .P, .Q = .Q, .R = .R,
	.S = .S, .T = .T, .U = .U, .V = .V, .W = .W, .X = .X,
	.Y = .Y, .Z = .Z,

	.Num0 = ._0, .Num1 = ._1, .Num2 = ._2, .Num3 = ._3,
	.Num4 = ._4, .Num5 = ._5, .Num6 = ._6, .Num7 = ._7,
	.Num8 = ._8, .Num9 = ._9,

	.Escape = .ESCAPE, .Enter = .RETURN, .Tab = .TAB,
	.Backspace = .BACKSPACE, .Insert = .INSERT, .Delete = .DELETE,

	.Right = .RIGHT, .Left = .LEFT, .Down = .DOWN, .Up = .UP,
	.PageUp = .PAGEUP, .PageDown = .PAGEDOWN, .Home = .HOME, .End = .END,

	.CapsLock = .CAPSLOCK, .ScrollLock = .SCROLLLOCK, .NumLock = .NUMLOCKCLEAR,
	.PrintScreen = .PRINTSCREEN, .Pause = .PAUSE,

	.F1 = .F1, .F2 = .F2, .F3 = .F3, .F4 = .F4,
	.F5 = .F5, .F6 = .F6, .F7 = .F7, .F8 = .F8,
	.F9 = .F9, .F10 = .F10, .F11 = .F11, .F12 = .F12,

	.LeftShift = .LSHIFT, .LeftCtrl = .LCTRL,
	.LeftAlt = .LALT, .LeftSuper = .LGUI,
	.RightShift = .RSHIFT, .RightCtrl = .RCTRL,
	.RightAlt = .RALT, .RightSuper = .RGUI,

	.Space = .SPACE,
	.Apostrophe = .APOSTROPHE, .Comma = .COMMA, .Minus = .MINUS,
	.Period = .PERIOD, .Slash = .SLASH, .Semicolon = .SEMICOLON, .Equal = .EQUALS,
	.LeftBracket = .LEFTBRACKET, .Backslash = .BACKSLASH,
	.RightBracket = .RIGHTBRACKET, .Grave = .GRAVE,

	.Kp0 = .KP_0, .Kp1 = .KP_1, .Kp2 = .KP_2, .Kp3 = .KP_3,
	.Kp4 = .KP_4, .Kp5 = .KP_5, .Kp6 = .KP_6, .Kp7 = .KP_7,
	.Kp8 = .KP_8, .Kp9 = .KP_9,

	.KpDecimal = .KP_PERIOD, .KpDivide = .KP_DIVIDE,
	.KpMultiply = .KP_MULTIPLY, .KpSubtract = .KP_MINUS,
	.KpAdd = .KP_PLUS, .KpEnter = .KP_ENTER, .KpEqual = .KP_EQUALS,
}

@(private="file")
CURSOR_MAP := [ui.CursorIcon]sdl.SystemCursor{
	.Arrow      = .DEFAULT,
	.IBeam      = .TEXT,
	.Crosshair  = .CROSSHAIR,
	.Hand       = .POINTER,
	.ResizeEW   = .EW_RESIZE,
	.ResizeNS   = .NS_RESIZE,
	.ResizeNWSE = .NWSE_RESIZE,
	.ResizeNESW = .NESW_RESIZE,
	.ResizeAll  = .MOVE,
	.NotAllowed = .NOT_ALLOWED,
}
