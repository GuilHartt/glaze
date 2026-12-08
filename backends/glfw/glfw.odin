// Package glfw_backend adapts GLFW window input, timing, clipboard, and cursors to Glaze.
// It is renderer-agnostic and pairs with any graphics backend such as `backends/opengl`.
// Call `Setup` once after creating the window, `Update` once per frame before `ui.Begin`, and
// `Shutdown` before destroying the window.
package glfw_backend

import "core:c"
import "core:strings"
import "vendor:glfw"
import ui "../../ui"

@(private="file")
MAX_RUNES :: 64

@(private="file")
State :: struct {
	window:      glfw.WindowHandle,
	last_time:   f64,
	wheel:       ui.Vec2,
	runes:       [MAX_RUNES]rune,
	rune_count:  int,
	cursors:     [ui.CursorIcon]glfw.CursorHandle,
	last_cursor: ui.CursorIcon,
	has_cursor:  bool,
	prev_scroll: glfw.ScrollProc,
	prev_char:   glfw.CharProc,
}

@(private="file")
state: State

// Setup binds GLFW clipboard callbacks, creates standard cursors, and chains GLFW's scroll and
// character callbacks onto `Window` without overwriting existing host callbacks.
Setup :: proc(Window: glfw.WindowHandle) {
	when ODIN_DEBUG {
		for key in ui.Key {
			assert(KEY_MAP[key] != 0, "glfw_backend: every ui.Key needs an entry in KEY_MAP")
		}
	}

	state = {
		window    = Window,
		last_time = glfw.GetTime(),
	}

	for icon in ui.CursorIcon {
		state.cursors[icon] = glfw.CreateStandardCursor(CURSOR_SHAPES[icon])
	}

	state.prev_scroll = glfw.SetScrollCallback(Window, scroll_callback)
	state.prev_char = glfw.SetCharCallback(Window, char_callback)
	ui.BindClipboard(clipboard_get, clipboard_set)
}

// Shutdown restores previous GLFW callbacks and destroys cursors created by `Setup`.
Shutdown :: proc() {
	if state.window != nil {
		glfw.SetScrollCallback(state.window, state.prev_scroll)
		glfw.SetCharCallback(state.window, state.prev_char)
	}
	for &cur in state.cursors {
		if cur != nil {
			glfw.DestroyCursor(cur)
			cur = nil
		}
	}
	state = {}
}

// OnScroll forwards a scroll event manually when the host replaces GLFW's scroll callback after `Setup`.
OnScroll :: proc "c" (X, Y: f64) {
	state.wheel.x += f32(X)
	state.wheel.y += f32(Y)
}

// OnChar forwards a typed rune manually when the host replaces GLFW's char callback after `Setup`.
OnChar :: proc "c" (Codepoint: rune) {
	if state.rune_count < MAX_RUNES {
		state.runes[state.rune_count] = Codepoint
		state.rune_count += 1
	}
}

// Update polls the window state and feeds delta time, viewport, DPI, pointer, scroll, keyboard,
// and typed text into Glaze, then applies the cursor shape requested by the previous frame.
Update :: proc() {
	if state.window == nil do return

	now := glfw.GetTime()
	dt := f32(now - state.last_time)
	state.last_time = now
	ui.AddDeltaTime(clamp(dt, 0, 0.25))

	fb_w, fb_h := glfw.GetFramebufferSize(state.window)
	win_w, win_h := glfw.GetWindowSize(state.window)
	dpi: f32 = 1
	if fb_w > 0 && win_w > 0 {
		dpi = f32(fb_w) / f32(win_w)
	}
	_ = win_h

	ui.AddFramebufferSize({f32(fb_w), f32(fb_h)})
	ui.AddDpiScale(dpi)

	mx, my := glfw.GetCursorPos(state.window)
	ui.AddMousePos({f32(mx), f32(my)})
	ui.AddMouseButton(.Left,   glfw.GetMouseButton(state.window, glfw.MOUSE_BUTTON_LEFT)   == glfw.PRESS)
	ui.AddMouseButton(.Right,  glfw.GetMouseButton(state.window, glfw.MOUSE_BUTTON_RIGHT)  == glfw.PRESS)
	ui.AddMouseButton(.Middle, glfw.GetMouseButton(state.window, glfw.MOUSE_BUTTON_MIDDLE) == glfw.PRESS)

	if state.wheel != {} {
		ui.AddMouseWheel(state.wheel)
		state.wheel = {}
	}

	for key in ui.Key {
		ui.AddKey(key, glfw.GetKey(state.window, KEY_MAP[key]) == glfw.PRESS)
	}

	for i in 0 ..< state.rune_count {
		ui.AddTypedRune(state.runes[i])
	}
	state.rune_count = 0

	cursor := ui.Cursor()
	if !state.has_cursor || cursor != state.last_cursor {
		if cur := state.cursors[cursor]; cur != nil {
			glfw.SetCursor(state.window, cur)
		}
		state.last_cursor = cursor
		state.has_cursor = true
	}
}

@(private="file")
scroll_callback :: proc "c" (window: glfw.WindowHandle, xoffset, yoffset: f64) {
	OnScroll(xoffset, yoffset)
	if state.prev_scroll != nil do state.prev_scroll(window, xoffset, yoffset)
}

@(private="file")
char_callback :: proc "c" (window: glfw.WindowHandle, codepoint: rune) {
	OnChar(codepoint)
	if state.prev_char != nil do state.prev_char(window, codepoint)
}

@(private="file")
clipboard_get :: proc(User: rawptr) -> string {
	if state.window == nil do return ""
	return glfw.GetClipboardString(state.window)
}

@(private="file")
clipboard_set :: proc(Text: string, User: rawptr) {
	if state.window == nil do return
	glfw.SetClipboardString(state.window, strings.clone_to_cstring(Text, context.temp_allocator))
}

@(private="file")
KEY_MAP := [ui.Key]c.int{
	.A = glfw.KEY_A, .B = glfw.KEY_B, .C = glfw.KEY_C, .D = glfw.KEY_D, .E = glfw.KEY_E, .F = glfw.KEY_F,
	.G = glfw.KEY_G, .H = glfw.KEY_H, .I = glfw.KEY_I, .J = glfw.KEY_J, .K = glfw.KEY_K, .L = glfw.KEY_L,
	.M = glfw.KEY_M, .N = glfw.KEY_N, .O = glfw.KEY_O, .P = glfw.KEY_P, .Q = glfw.KEY_Q, .R = glfw.KEY_R,
	.S = glfw.KEY_S, .T = glfw.KEY_T, .U = glfw.KEY_U, .V = glfw.KEY_V, .W = glfw.KEY_W, .X = glfw.KEY_X,
	.Y = glfw.KEY_Y, .Z = glfw.KEY_Z,

	.Num0 = glfw.KEY_0, .Num1 = glfw.KEY_1, .Num2 = glfw.KEY_2, .Num3 = glfw.KEY_3,
	.Num4 = glfw.KEY_4, .Num5 = glfw.KEY_5, .Num6 = glfw.KEY_6, .Num7 = glfw.KEY_7,
	.Num8 = glfw.KEY_8, .Num9 = glfw.KEY_9,

	.Escape = glfw.KEY_ESCAPE, .Enter = glfw.KEY_ENTER, .Tab = glfw.KEY_TAB,
	.Backspace = glfw.KEY_BACKSPACE, .Insert = glfw.KEY_INSERT, .Delete = glfw.KEY_DELETE,

	.Right = glfw.KEY_RIGHT, .Left = glfw.KEY_LEFT, .Down = glfw.KEY_DOWN, .Up = glfw.KEY_UP,
	.PageUp = glfw.KEY_PAGE_UP, .PageDown = glfw.KEY_PAGE_DOWN, .Home = glfw.KEY_HOME, .End = glfw.KEY_END,

	.CapsLock = glfw.KEY_CAPS_LOCK, .ScrollLock = glfw.KEY_SCROLL_LOCK, .NumLock = glfw.KEY_NUM_LOCK,
	.PrintScreen = glfw.KEY_PRINT_SCREEN, .Pause = glfw.KEY_PAUSE,

	.F1 = glfw.KEY_F1, .F2 = glfw.KEY_F2, .F3 = glfw.KEY_F3, .F4 = glfw.KEY_F4,
	.F5 = glfw.KEY_F5, .F6 = glfw.KEY_F6, .F7 = glfw.KEY_F7, .F8 = glfw.KEY_F8,
	.F9 = glfw.KEY_F9, .F10 = glfw.KEY_F10, .F11 = glfw.KEY_F11, .F12 = glfw.KEY_F12,

	.LeftShift = glfw.KEY_LEFT_SHIFT, .LeftCtrl = glfw.KEY_LEFT_CONTROL,
	.LeftAlt = glfw.KEY_LEFT_ALT, .LeftSuper = glfw.KEY_LEFT_SUPER,
	.RightShift = glfw.KEY_RIGHT_SHIFT, .RightCtrl = glfw.KEY_RIGHT_CONTROL,
	.RightAlt = glfw.KEY_RIGHT_ALT, .RightSuper = glfw.KEY_RIGHT_SUPER,

	.Space = glfw.KEY_SPACE,
	.Apostrophe = glfw.KEY_APOSTROPHE, .Comma = glfw.KEY_COMMA, .Minus = glfw.KEY_MINUS,
	.Period = glfw.KEY_PERIOD, .Slash = glfw.KEY_SLASH, .Semicolon = glfw.KEY_SEMICOLON, .Equal = glfw.KEY_EQUAL,
	.LeftBracket = glfw.KEY_LEFT_BRACKET, .Backslash = glfw.KEY_BACKSLASH,
	.RightBracket = glfw.KEY_RIGHT_BRACKET, .Grave = glfw.KEY_GRAVE_ACCENT,

	.Kp0 = glfw.KEY_KP_0, .Kp1 = glfw.KEY_KP_1, .Kp2 = glfw.KEY_KP_2, .Kp3 = glfw.KEY_KP_3,
	.Kp4 = glfw.KEY_KP_4, .Kp5 = glfw.KEY_KP_5, .Kp6 = glfw.KEY_KP_6, .Kp7 = glfw.KEY_KP_7,
	.Kp8 = glfw.KEY_KP_8, .Kp9 = glfw.KEY_KP_9,

	.KpDecimal = glfw.KEY_KP_DECIMAL, .KpDivide = glfw.KEY_KP_DIVIDE,
	.KpMultiply = glfw.KEY_KP_MULTIPLY, .KpSubtract = glfw.KEY_KP_SUBTRACT,
	.KpAdd = glfw.KEY_KP_ADD, .KpEnter = glfw.KEY_KP_ENTER, .KpEqual = glfw.KEY_KP_EQUAL,
}

@(private="file")
CURSOR_SHAPES := [ui.CursorIcon]c.int{
	.Arrow      = glfw.ARROW_CURSOR,
	.IBeam      = glfw.IBEAM_CURSOR,
	.Crosshair  = glfw.CROSSHAIR_CURSOR,
	.Hand       = glfw.POINTING_HAND_CURSOR,
	.ResizeEW   = glfw.RESIZE_EW_CURSOR,
	.ResizeNS   = glfw.RESIZE_NS_CURSOR,
	.ResizeNWSE = glfw.RESIZE_NWSE_CURSOR,
	.ResizeNESW = glfw.RESIZE_NESW_CURSOR,
	.ResizeAll  = glfw.RESIZE_ALL_CURSOR,
	.NotAllowed = glfw.NOT_ALLOWED_CURSOR,
}
