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
		js.set_element_style(be.canvas_id, "cursor", css_cursor(cur))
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
	key, mapped := map_key(e.key.code)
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
	if key, ok := map_key(e.key.code); ok {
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
css_cursor :: proc(cur: ui.CursorIcon) -> string {
	switch cur {
	case .Arrow:       return "default"
	case .Hand:        return "pointer"
	case .IBeam:       return "text"
	case .Crosshair:   return "crosshair"
	case .ResizeEW:    return "ew-resize"
	case .ResizeNS:    return "ns-resize"
	case .ResizeNESW:  return "nesw-resize"
	case .ResizeNWSE:  return "nwse-resize"
	case .ResizeAll:   return "move"
	case .NotAllowed:  return "not-allowed"
	}
	return "default"
}

@(private="file")
map_key :: proc(code: string) -> (ui.Key, bool) {
	switch code {
	case "Space":        return .Space, true
	case "Enter":        return .Enter, true
	case "NumpadEnter":  return .KpEnter, true
	case "Escape":       return .Escape, true
	case "Backspace":    return .Backspace, true
	case "Tab":          return .Tab, true
	case "Delete":       return .Delete, true
	case "Insert":       return .Insert, true
	case "ArrowLeft":    return .Left, true
	case "ArrowRight":   return .Right, true
	case "ArrowUp":      return .Up, true
	case "ArrowDown":    return .Down, true
	case "Home":         return .Home, true
	case "End":          return .End, true
	case "PageUp":       return .PageUp, true
	case "PageDown":     return .PageDown, true
	case "CapsLock":     return .CapsLock, true
	case "ScrollLock":   return .ScrollLock, true
	case "NumLock":      return .NumLock, true
	case "PrintScreen":  return .PrintScreen, true
	case "Pause":        return .Pause, true
	case "ShiftLeft":    return .LeftShift, true
	case "ShiftRight":   return .RightShift, true
	case "ControlLeft":  return .LeftCtrl, true
	case "ControlRight": return .RightCtrl, true
	case "AltLeft":      return .LeftAlt, true
	case "AltRight":     return .RightAlt, true
	case "MetaLeft":     return .LeftSuper, true
	case "MetaRight":    return .RightSuper, true
	case "Quote":        return .Apostrophe, true
	case "Comma":        return .Comma, true
	case "Minus":        return .Minus, true
	case "Period":       return .Period, true
	case "Slash":        return .Slash, true
	case "Semicolon":    return .Semicolon, true
	case "Equal":        return .Equal, true
	case "BracketLeft":  return .LeftBracket, true
	case "Backslash":    return .Backslash, true
	case "BracketRight": return .RightBracket, true
	case "Backquote":    return .Grave, true
	case "KeyA":         return .A, true
	case "KeyB":         return .B, true
	case "KeyC":         return .C, true
	case "KeyD":         return .D, true
	case "KeyE":         return .E, true
	case "KeyF":         return .F, true
	case "KeyG":         return .G, true
	case "KeyH":         return .H, true
	case "KeyI":         return .I, true
	case "KeyJ":         return .J, true
	case "KeyK":         return .K, true
	case "KeyL":         return .L, true
	case "KeyM":         return .M, true
	case "KeyN":         return .N, true
	case "KeyO":         return .O, true
	case "KeyP":         return .P, true
	case "KeyQ":         return .Q, true
	case "KeyR":         return .R, true
	case "KeyS":         return .S, true
	case "KeyT":         return .T, true
	case "KeyU":         return .U, true
	case "KeyV":         return .V, true
	case "KeyW":         return .W, true
	case "KeyX":         return .X, true
	case "KeyY":         return .Y, true
	case "KeyZ":         return .Z, true
	case "Digit0":       return .Num0, true
	case "Digit1":       return .Num1, true
	case "Digit2":       return .Num2, true
	case "Digit3":       return .Num3, true
	case "Digit4":       return .Num4, true
	case "Digit5":       return .Num5, true
	case "Digit6":       return .Num6, true
	case "Digit7":       return .Num7, true
	case "Digit8":       return .Num8, true
	case "Digit9":       return .Num9, true
	case "Numpad0":      return .Kp0, true
	case "Numpad1":      return .Kp1, true
	case "Numpad2":      return .Kp2, true
	case "Numpad3":      return .Kp3, true
	case "Numpad4":      return .Kp4, true
	case "Numpad5":      return .Kp5, true
	case "Numpad6":      return .Kp6, true
	case "Numpad7":      return .Kp7, true
	case "Numpad8":      return .Kp8, true
	case "Numpad9":      return .Kp9, true
	case "NumpadDecimal":  return .KpDecimal, true
	case "NumpadDivide":   return .KpDivide, true
	case "NumpadMultiply": return .KpMultiply, true
	case "NumpadSubtract": return .KpSubtract, true
	case "NumpadAdd":      return .KpAdd, true
	case "NumpadEqual":    return .KpEqual, true
	case "F1":           return .F1, true
	case "F2":           return .F2, true
	case "F3":           return .F3, true
	case "F4":           return .F4, true
	case "F5":           return .F5, true
	case "F6":           return .F6, true
	case "F7":           return .F7, true
	case "F8":           return .F8, true
	case "F9":           return .F9, true
	case "F10":          return .F10, true
	case "F11":          return .F11, true
	case "F12":          return .F12, true
	}
	return {}, false
}
