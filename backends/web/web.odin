#+build js
// WebGL2 + DOM input backend for Glaze on Odin's `js_wasm32` target.
// Works out of the box with Odin's standard `core:sys/wasm/js/odin.js` runtime (zero custom JS required).
package web_backend

import "base:runtime"
import "core:math"
import "core:sys/wasm/js"
import "core:unicode/utf8"
import gl "vendor:wasm/WebGL"
import ui "../../ui"

@(private="file")
VERTEX_SRC :: `#version 300 es
precision highp float;

layout (location = 0) in vec2 aPos;
layout (location = 1) in vec2 aUV;
layout (location = 2) in vec4 aColor;

uniform vec2 uViewport;

out vec2 vUV;
out vec4 vColor;

void main() {
	vUV = aUV;
	vColor = aColor;
	vec2 ndc = (aPos / uViewport) * 2.0 - 1.0;
	gl_Position = vec4(ndc.x, -ndc.y, 0.0, 1.0);
}
`

@(private="file")
FRAGMENT_SRC :: `#version 300 es
precision mediump float;

in vec2 vUV;
in vec4 vColor;

uniform sampler2D uTex;
uniform int uIsAtlas;

out vec4 FragColor;

void main() {
	vec4 texel = (uIsAtlas != 0)
		? vec4(1.0, 1.0, 1.0, texture(uTex, vUV).r)
		: texture(uTex, vUV);
	FragColor = vColor * texel;
}
`

@(private="file")
State :: struct {
	canvas_id:   string,
	program:     gl.Program,
	u_viewport:  i32,
	u_tex:       i32,
	u_is_atlas:  i32,
	vao:         gl.VertexArrayObject,
	vbo:         gl.Buffer,
	ebo:         gl.Buffer,
	atlas:       gl.Texture,
	atlas_w:     i32,
	atlas_h:     i32,
	fb_w:            i32,
	fb_h:            i32,
	last_cursor:     ui.CursorIcon,
	last_mouse:      ui.Vec2,
	has_mouse:       bool,
	pressed_frame:       [ui.MouseButton]bool,
	pending_release:     [ui.MouseButton]bool,
	key_pressed_frame:   [ui.Key]bool,
	key_pending_release: [ui.Key]bool,
	key_lookup:          map[string]ui.Key,
	clipboard:           [dynamic]u8,
	clipboard_dirty:    bool,
	external_clipboard: bool,
	pending_paste:      bool,
	release_paste_v:    bool,
	release_paste_ctrl: bool,
	ready:              bool,
}

@(private="file")
be: State

// Setup binds a WebGL2 context to the canvas with id `CanvasId`, uploads the initial font atlas,
// and attaches DOM pointer, wheel, keyboard, and focus listeners.
Setup :: proc(CanvasId: string = "glaze") -> bool {
	if !gl.CreateCurrentContextById(CanvasId, {}) {
		return false
	}

	prog, ok := gl.CreateProgramFromStrings({VERTEX_SRC}, {FRAGMENT_SRC})
	if !ok do return false

	be.canvas_id = CanvasId
	be.program = prog
	be.u_viewport = gl.GetUniformLocation(prog, "uViewport")
	be.u_tex = gl.GetUniformLocation(prog, "uTex")
	be.u_is_atlas = gl.GetUniformLocation(prog, "uIsAtlas")

	be.vao = gl.CreateVertexArray()
	be.vbo = gl.CreateBuffer()
	be.ebo = gl.CreateBuffer()

	gl.BindVertexArray(be.vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, be.vbo)
	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, be.ebo)

	stride := size_of(ui.Vertex)
	gl.EnableVertexAttribArray(0)
	gl.VertexAttribPointer(0, 2, gl.FLOAT, false, stride, offset_of(ui.Vertex, Pos))
	gl.EnableVertexAttribArray(1)
	gl.VertexAttribPointer(1, 2, gl.FLOAT, false, stride, offset_of(ui.Vertex, UV))
	gl.EnableVertexAttribArray(2)
	gl.VertexAttribPointer(2, 4, gl.UNSIGNED_BYTE, true, stride, offset_of(ui.Vertex, Color))
	gl.BindVertexArray(0)

	be.atlas = gl.CreateTexture()
	upload_atlas()
	ui.BindClipboard(get_clipboard, set_clipboard)

	be.key_lookup = make(map[string]ui.Key, len(KEY_CODES))
	for code, key in KEY_CODES {
		if len(code) > 0 do be.key_lookup[code] = key
	}

	js.add_event_listener(CanvasId, .Pointer_Down, nil, on_pointer_down)
	js.add_event_listener(CanvasId, .Wheel, nil, on_wheel)
	js.add_event_listener(CanvasId, .Context_Menu, nil, on_context_menu)

	js.add_window_event_listener(.Pointer_Move, nil, on_pointer_move)
	js.add_window_event_listener(.Pointer_Up, nil, on_pointer_up)
	js.add_window_event_listener(.Key_Down, nil, on_key_down)
	js.add_window_event_listener(.Key_Up, nil, on_key_up)
	js.add_window_event_listener(.Blur, nil, on_blur)

	be.last_cursor = .Arrow
	be.ready = true
	return true
}

// Shutdown removes DOM event listeners and frees all WebGL2 resources owned by the backend.
Shutdown :: proc() {
	if !be.ready do return
	js.remove_event_listener(be.canvas_id, .Pointer_Down, nil, on_pointer_down)
	js.remove_event_listener(be.canvas_id, .Wheel, nil, on_wheel)
	js.remove_event_listener(be.canvas_id, .Context_Menu, nil, on_context_menu)

	js.remove_window_event_listener(.Pointer_Move, nil, on_pointer_move)
	js.remove_window_event_listener(.Pointer_Up, nil, on_pointer_up)
	js.remove_window_event_listener(.Key_Down, nil, on_key_down)
	js.remove_window_event_listener(.Key_Up, nil, on_key_up)
	js.remove_window_event_listener(.Blur, nil, on_blur)

	gl.DeleteTexture(be.atlas)
	gl.DeleteBuffer(be.ebo)
	gl.DeleteBuffer(be.vbo)
	gl.DeleteVertexArray(be.vao)
	gl.DeleteProgram(be.program)
	delete(be.key_lookup)
	delete(be.clipboard)
	be = {}
}

// Update synchronizes canvas framebuffer dimensions with CSS size and device pixel ratio, then
// feeds framebuffer size, DPI scale, and delta time to Glaze. Call once per frame before `ui.Begin`.
Update :: proc(DeltaTime: f32) {
	if !be.ready do return

	rect := js.get_bounding_client_rect(be.canvas_id)
	dpi := max(f32(js.device_pixel_ratio()), 1)
	fb_w := max(i32(math.round(rect.width * f64(dpi))), 1)
	fb_h := max(i32(math.round(rect.height * f64(dpi))), 1)

	if fb_w != be.fb_w || fb_h != be.fb_h {
		js.set_element_key_f64(be.canvas_id, "width", f64(fb_w))
		js.set_element_key_f64(be.canvas_id, "height", f64(fb_h))
		be.fb_w = fb_w
		be.fb_h = fb_h
	}

	ui.AddFramebufferSize({f32(fb_w), f32(fb_h)})
	ui.AddDpiScale(dpi)
	ui.AddDeltaTime(clamp(DeltaTime, 0, 0.1))
	if be.has_mouse {
		ui.AddMousePos(be.last_mouse)
	}

	// Release any fast-tap mouse button or key whose down and up both arrived before the previous frame ran.
	for btn in ui.MouseButton {
		if be.pending_release[btn] && !be.pressed_frame[btn] {
			ui.AddMouseButton(btn, false)
			be.pending_release[btn] = false
		}
		be.pressed_frame[btn] = false
	}
	for key in ui.Key {
		if be.key_pending_release[key] && !be.key_pressed_frame[key] {
			ui.AddKey(key, false)
			be.key_pending_release[key] = false
		}
		be.key_pressed_frame[key] = false
	}

	// Drive synthetic Ctrl+V for browser `paste` events across two frames so KeyPressed(.V) fires cleanly.
	if be.release_paste_v {
		ui.AddKey(.V, false)
		be.release_paste_v = false
		if be.release_paste_ctrl {
			ui.AddKey(.LeftCtrl, false)
			be.release_paste_ctrl = false
		}
	} else if be.pending_paste {
		if !ui.ModifierDown(.Ctrl) && !ui.ModifierDown(.Super) {
			ui.AddKey(.LeftCtrl, true)
			be.release_paste_ctrl = true
		}
		ui.AddKey(.V, true)
		be.release_paste_v = true
		be.pending_paste = false
	}
}

// Clear clears the full WebGL2 drawing buffer with `Color`.
Clear :: proc(Color: ui.Color) {
	if !be.ready do return
	gl.Disable(gl.SCISSOR_TEST)
	gl.Viewport(0, 0, be.fb_w, be.fb_h)
	gl.ClearColor(f32(Color.r) / 255.0, f32(Color.g) / 255.0, f32(Color.b) / 255.0, f32(Color.a) / 255.0)
	gl.Clear(u32(gl.COLOR_BUFFER_BIT))
}

// Render uploads any dirty font atlas update, draws the frame's batched draw list, and updates the
// canvas CSS cursor icon.
Render :: proc() {
	if !be.ready do return

	if ui.TakeAtlasUpdate() {
		upload_atlas()
	}

	if cur := ui.Cursor(); cur != be.last_cursor {
		js.set_element_style(be.canvas_id, "cursor", CURSOR_CSS[cur])
		be.last_cursor = cur
	}

	frame := ui.DrawData()
	if len(frame.Vertices) == 0 || len(frame.Indices) == 0 || len(frame.Commands) == 0 do return

	vp := ui.ViewportSize()
	if vp.x <= 0 || vp.y <= 0 || frame.Scale <= 0 do return

	fb_w := gl.DrawingBufferWidth()
	fb_h := gl.DrawingBufferHeight()
	if fb_w <= 0 || fb_h <= 0 do return

	gl.Enable(gl.BLEND)
	gl.BlendEquation(gl.FUNC_ADD)
	gl.BlendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA)
	gl.Disable(gl.CULL_FACE)
	gl.Disable(gl.DEPTH_TEST)
	gl.Disable(gl.STENCIL_TEST)
	gl.Enable(gl.SCISSOR_TEST)

	gl.Viewport(0, 0, fb_w, fb_h)
	gl.UseProgram(be.program)
	gl.Uniform2f(be.u_viewport, vp.x, vp.y)
	gl.Uniform1i(be.u_tex, 0)

	gl.BindVertexArray(be.vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, be.vbo)
	gl.BufferData(gl.ARRAY_BUFFER, len(frame.Vertices) * size_of(ui.Vertex), raw_data(frame.Vertices), gl.STREAM_DRAW)
	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, be.ebo)
	gl.BufferData(gl.ELEMENT_ARRAY_BUFFER, len(frame.Indices) * size_of(u32), raw_data(frame.Indices), gl.STREAM_DRAW)

	gl.ActiveTexture(gl.TEXTURE0)
	bound_tex: gl.Texture = 0
	last_atlas: i32 = -1

	for cmd in frame.Commands {
		if cmd.Count == 0 do continue

		tex := gl.Texture(uintptr(cmd.Texture.Handle))
		if tex == 0 do tex = be.atlas
		if tex != bound_tex {
			gl.BindTexture(gl.TEXTURE_2D, tex)
			bound_tex = tex
		}

		is_atlas: i32 = 1 if tex == be.atlas else 0
		if is_atlas != last_atlas {
			gl.Uniform1i(be.u_is_atlas, is_atlas)
			last_atlas = is_atlas
		}

		x := max(i32(math.floor(cmd.Clip.x * frame.Scale)), 0)
		y_top := max(i32(math.floor(cmd.Clip.y * frame.Scale)), 0)
		x2 := min(i32(math.ceil((cmd.Clip.x + cmd.Clip.w) * frame.Scale)), fb_w)
		y2 := min(i32(math.ceil((cmd.Clip.y + cmd.Clip.h) * frame.Scale)), fb_h)
		w := x2 - x
		h := y2 - y_top
		if w <= 0 || h <= 0 do continue

		gl.Scissor(x, fb_h - y2, w, h)
		gl.DrawElements(gl.TRIANGLES, int(cmd.Count), gl.UNSIGNED_INT, rawptr(uintptr(cmd.Offset) * size_of(u32)))
	}

	gl.Disable(gl.SCISSOR_TEST)
	gl.BindVertexArray(0)
	gl.UseProgram(0)
}

// WrapTexture wraps an existing WebGL2 RGBA texture handle as a `ui.Texture` for `ui.Image`.
WrapTexture :: proc(Tex: gl.Texture, Width, Height: int) -> ui.Texture {
	return {Handle = rawptr(uintptr(Tex)), Width = f32(Width), Height = f32(Height)}
}

@(private="file")
upload_atlas :: proc() {
	pixels, w, h := ui.FontAtlas()
	if len(pixels) == 0 || w <= 0 || h <= 0 do return

	gl.ActiveTexture(gl.TEXTURE0)
	gl.BindTexture(gl.TEXTURE_2D, be.atlas)
	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, i32(gl.LINEAR))
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, i32(gl.LINEAR))
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, i32(gl.CLAMP_TO_EDGE))
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, i32(gl.CLAMP_TO_EDGE))

	iw, ih := i32(w), i32(h)
	if iw != be.atlas_w || ih != be.atlas_h {
		gl.TexImage2D(gl.TEXTURE_2D, 0, gl.R8, iw, ih, 0, gl.RED, gl.UNSIGNED_BYTE, len(pixels), raw_data(pixels))
		be.atlas_w = iw
		be.atlas_h = ih
	} else {
		gl.TexSubImage2D(gl.TEXTURE_2D, 0, 0, 0, iw, ih, gl.RED, gl.UNSIGNED_BYTE, len(pixels), raw_data(pixels))
	}

	ui.SetAtlasTexture({Handle = rawptr(uintptr(be.atlas)), Width = f32(w), Height = f32(h)})
}

@(private="file")
canvas_mouse_pos :: proc(e: js.Event) -> ui.Vec2 {
	rect := js.get_bounding_client_rect(be.canvas_id)
	pos := ui.Vec2{f32(f64(e.mouse.client.x) - rect.x), f32(f64(e.mouse.client.y) - rect.y)}
	be.last_mouse = pos
	be.has_mouse = true
	return pos
}

@(private="file")
on_pointer_move :: proc(e: js.Event) {
	ui.AddMousePos(canvas_mouse_pos(e))
}

@(private="file")
on_pointer_down :: proc(e: js.Event) {
	ui.AddMousePos(canvas_mouse_pos(e))
	if btn, ok := map_mouse_button(e.mouse.button); ok {
		be.pressed_frame[btn] = true
		be.pending_release[btn] = false
		ui.AddMouseButton(btn, true)
	}
}

@(private="file")
on_pointer_up :: proc(e: js.Event) {
	ui.AddMousePos(canvas_mouse_pos(e))
	if btn, ok := map_mouse_button(e.mouse.button); ok {
		if be.pressed_frame[btn] {
			be.pending_release[btn] = true
		} else {
			ui.AddMouseButton(btn, false)
		}
	}
}

@(private="file")
on_wheel :: proc(e: js.Event) {
	js.event_prevent_default()
	scale: f64 = 1.0 / 40.0
	switch e.wheel.delta_mode {
	case .Pixel: scale = 1.0 / 40.0
	case .Line:  scale = 1.0
	case .Page:  scale = 12.0
	}
	ui.AddMouseWheel({f32(-e.wheel.delta.x * scale), f32(-e.wheel.delta.y * scale)})
}

@(private="file")
on_context_menu :: proc(e: js.Event) {
	js.event_prevent_default()
}

@(private="file")
on_key_down :: proc(e: js.Event) {
	key, mapped := be.key_lookup[e.key.code]
	if mapped {
		// When the JS clipboard bridge is active, let the browser fire the native `paste` event
		// on Ctrl/Cmd+V so we receive the real OS clipboard text without permission prompts.
		if be.external_clipboard && key == .V && (e.key.ctrl || e.key.meta) && !e.key.alt {
			return
		}
		if !e.key.repeat {
			be.key_pressed_frame[key] = true
			be.key_pending_release[key] = false
			ui.AddKey(key, true)
		}
		// Prevent browser scrolling, focus stealing, or back navigation on UI keys.
		#partial switch key {
		case .Tab, .Backspace, .Space, .Up, .Down, .Left, .Right, .Home, .End, .PageUp, .PageDown:
			js.event_prevent_default()
		case .A, .C, .V, .X, .Z, .Y:
			if e.key.ctrl || e.key.meta do js.event_prevent_default()
		}
	}

	if !e.key.ctrl && !e.key.alt && !e.key.meta && len(e.key.key) > 0 {
		r, n := utf8.decode_rune_in_string(e.key.key)
		if n == len(e.key.key) && r >= 32 && r != 127 {
			ui.AddTypedRune(r)
		}
	}
}

@(private="file")
on_key_up :: proc(e: js.Event) {
	if key, ok := be.key_lookup[e.key.code]; ok {
		if key == .V && be.release_paste_v do return
		if be.key_pressed_frame[key] {
			be.key_pending_release[key] = true
		} else {
			ui.AddKey(key, false)
		}
	}
}

@(private="file")
on_blur :: proc(e: js.Event) {
	ui.AddMouseButton(.Left, false)
	ui.AddMouseButton(.Right, false)
	ui.AddMouseButton(.Middle, false)
	ui.AddKey(.LeftShift, false)
	ui.AddKey(.RightShift, false)
	ui.AddKey(.LeftCtrl, false)
	ui.AddKey(.RightCtrl, false)
	ui.AddKey(.LeftAlt, false)
	ui.AddKey(.RightAlt, false)
	ui.AddKey(.LeftSuper, false)
	ui.AddKey(.RightSuper, false)
}

@(private="file")
get_clipboard :: proc(User: rawptr) -> string {
	return string(be.clipboard[:])
}

@(private="file")
set_clipboard :: proc(Text: string, User: rawptr) {
	clear(&be.clipboard)
	append(&be.clipboard, Text)
	be.clipboard_dirty = true
}

// Optional JS clipboard bridge exports. Calling `glaze_clipboard_enable` from the host page
// switches Ctrl/Cmd+V to native browser `paste` events and lets the page sync copied text out
// via `glaze_clipboard_take_dirty` + `glaze_clipboard_ptr`.
@(export)
glaze_clipboard_enable :: proc "c" () {
	be.external_clipboard = true
}

@(export)
glaze_clipboard_alloc :: proc "c" (Size: i32) -> rawptr {
	context = runtime.default_context()
	n := max(int(Size), 0)
	resize(&be.clipboard, n)
	return raw_data(be.clipboard) if n > 0 else nil
}

@(export)
glaze_clipboard_paste :: proc "c" () {
	be.pending_paste = true
}

@(export)
glaze_clipboard_take_dirty :: proc "c" () -> i32 {
	if !be.clipboard_dirty do return -1
	be.clipboard_dirty = false
	return i32(len(be.clipboard))
}

@(export)
glaze_clipboard_ptr :: proc "c" () -> rawptr {
	return raw_data(be.clipboard) if len(be.clipboard) > 0 else nil
}

@(private="file")
map_mouse_button :: proc(btn: i16) -> (ui.MouseButton, bool) {
	switch btn {
	case 0: return .Left, true
	case 1: return .Middle, true
	case 2: return .Right, true
	}
	return .Left, false
}

@(private="file")
CURSOR_CSS := [ui.CursorIcon]string{
	.Arrow      = "default",
	.IBeam      = "text",
	.Crosshair  = "crosshair",
	.Hand       = "pointer",
	.ResizeEW   = "ew-resize",
	.ResizeNS   = "ns-resize",
	.ResizeNWSE = "nwse-resize",
	.ResizeNESW = "nesw-resize",
	.ResizeAll  = "move",
	.NotAllowed = "not-allowed",
}

@(private="file")
KEY_CODES := [ui.Key]string{
	.A = "KeyA", .B = "KeyB", .C = "KeyC", .D = "KeyD", .E = "KeyE", .F = "KeyF",
	.G = "KeyG", .H = "KeyH", .I = "KeyI", .J = "KeyJ", .K = "KeyK", .L = "KeyL",
	.M = "KeyM", .N = "KeyN", .O = "KeyO", .P = "KeyP", .Q = "KeyQ", .R = "KeyR",
	.S = "KeyS", .T = "KeyT", .U = "KeyU", .V = "KeyV", .W = "KeyW", .X = "KeyX",
	.Y = "KeyY", .Z = "KeyZ",

	.Num0 = "Digit0", .Num1 = "Digit1", .Num2 = "Digit2", .Num3 = "Digit3",
	.Num4 = "Digit4", .Num5 = "Digit5", .Num6 = "Digit6", .Num7 = "Digit7",
	.Num8 = "Digit8", .Num9 = "Digit9",

	.Escape = "Escape", .Enter = "Enter", .Tab = "Tab",
	.Backspace = "Backspace", .Insert = "Insert", .Delete = "Delete",

	.Right = "ArrowRight", .Left = "ArrowLeft", .Down = "ArrowDown", .Up = "ArrowUp",
	.PageUp = "PageUp", .PageDown = "PageDown", .Home = "Home", .End = "End",

	.CapsLock = "CapsLock", .ScrollLock = "ScrollLock", .NumLock = "NumLock",
	.PrintScreen = "PrintScreen", .Pause = "Pause",

	.F1 = "F1", .F2 = "F2", .F3 = "F3", .F4 = "F4",
	.F5 = "F5", .F6 = "F6", .F7 = "F7", .F8 = "F8",
	.F9 = "F9", .F10 = "F10", .F11 = "F11", .F12 = "F12",

	.LeftShift = "ShiftLeft", .LeftCtrl = "ControlLeft",
	.LeftAlt = "AltLeft", .LeftSuper = "MetaLeft",
	.RightShift = "ShiftRight", .RightCtrl = "ControlRight",
	.RightAlt = "AltRight", .RightSuper = "MetaRight",

	.Space = "Space",
	.Apostrophe = "Quote", .Comma = "Comma", .Minus = "Minus",
	.Period = "Period", .Slash = "Slash", .Semicolon = "Semicolon", .Equal = "Equal",
	.LeftBracket = "BracketLeft", .Backslash = "Backslash",
	.RightBracket = "BracketRight", .Grave = "Backquote",

	.Kp0 = "Numpad0", .Kp1 = "Numpad1", .Kp2 = "Numpad2", .Kp3 = "Numpad3",
	.Kp4 = "Numpad4", .Kp5 = "Numpad5", .Kp6 = "Numpad6", .Kp7 = "Numpad7",
	.Kp8 = "Numpad8", .Kp9 = "Numpad9",

	.KpDecimal = "NumpadDecimal", .KpDivide = "NumpadDivide",
	.KpMultiply = "NumpadMultiply", .KpSubtract = "NumpadSubtract",
	.KpAdd = "NumpadAdd", .KpEnter = "NumpadEnter", .KpEqual = "NumpadEqual",
}
