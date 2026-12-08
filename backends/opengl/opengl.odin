// Package opengl_backend renders Glaze draw lists with OpenGL 3.3 Core.
// It is window-agnostic and pairs with any platform backend (such as `backends/glfw` or
// `backends/sdl3`) or a custom host window loop. Call `Setup` once after creating and loading the
// OpenGL context (`gl.load_up_to(3, 3, ...)`), `Render` after `ui.End`, and `Shutdown` on exit.
package opengl_backend

import "core:c"
import "core:math"
import "core:strings"
import gl "vendor:OpenGL"
import stbi "vendor:stb/image"
import ui "../../ui"

@(private="file")
VS_SOURCE :: `#version 330 core
layout (location = 0) in vec2 aPos;
layout (location = 1) in vec2 aUV;
layout (location = 2) in vec4 aColor;

uniform mat4 uProj;

out vec2 vUV;
out vec4 vColor;

void main() {
	vUV = aUV;
	vColor = aColor;
	gl_Position = uProj * vec4(aPos, 0.0, 1.0);
}
`

@(private="file")
FS_SOURCE :: `#version 330 core
in vec2 vUV;
in vec4 vColor;

uniform sampler2D uTex;

out vec4 FragColor;

void main() {
	FragColor = vColor * texture(uTex, vUV);
}
`

@(private="file")
State :: struct {
	program:   u32,
	u_proj:    i32,
	u_tex:     i32,
	vao:       u32,
	vbo:       u32,
	ebo:       u32,
	vbo_cap:   int,
	ebo_cap:   int,
	atlas:     u32,
	atlas_w:   int,
	atlas_h:   int,
	white_tex: u32,
}

@(private="file")
state: State

// Setup creates the shader program, vertex buffers, fallback white texture, and uploads the
// initial font atlas. Call once after loading OpenGL 3.3 procedures.
Setup :: proc() -> bool {
	prog, ok := gl.load_shaders_source(VS_SOURCE, FS_SOURCE)
	if !ok do return false

	state.program = prog
	state.u_proj = gl.GetUniformLocation(prog, "uProj")
	state.u_tex = gl.GetUniformLocation(prog, "uTex")

	gl.GenVertexArrays(1, &state.vao)
	gl.GenBuffers(1, &state.vbo)
	gl.GenBuffers(1, &state.ebo)

	gl.BindVertexArray(state.vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, state.vbo)
	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, state.ebo)

	stride := i32(size_of(ui.Vertex))
	gl.EnableVertexAttribArray(0)
	gl.VertexAttribPointer(0, 2, gl.FLOAT, gl.FALSE, stride, offset_of(ui.Vertex, Pos))
	gl.EnableVertexAttribArray(1)
	gl.VertexAttribPointer(1, 2, gl.FLOAT, gl.FALSE, stride, offset_of(ui.Vertex, UV))
	gl.EnableVertexAttribArray(2)
	gl.VertexAttribPointer(2, 4, gl.UNSIGNED_BYTE, gl.TRUE, stride, offset_of(ui.Vertex, Color))
	gl.BindVertexArray(0)

	// 1x1 opaque white fallback texture when a draw command carries no texture handle.
	white := [4]u8{255, 255, 255, 255}
	gl.GenTextures(1, &state.white_tex)
	gl.BindTexture(gl.TEXTURE_2D, state.white_tex)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, &white[0])
	gl.BindTexture(gl.TEXTURE_2D, 0)

	sync_atlas()
	return true
}

// Shutdown releases all OpenGL resources owned by the backend.
Shutdown :: proc() {
	if state.atlas != 0 do gl.DeleteTextures(1, &state.atlas)
	if state.white_tex != 0 do gl.DeleteTextures(1, &state.white_tex)
	if state.ebo != 0 do gl.DeleteBuffers(1, &state.ebo)
	if state.vbo != 0 do gl.DeleteBuffers(1, &state.vbo)
	if state.vao != 0 do gl.DeleteVertexArrays(1, &state.vao)
	if state.program != 0 do gl.DeleteProgram(state.program)
	state = {}
}

// Render uploads the latest font atlas if dirty and draws the frame's batched command list,
// saving and restoring host OpenGL state so 3D scenes behind or after the UI are undisturbed.
Render :: proc() {
	if state.program == 0 do return
	sync_atlas()

	frame := ui.DrawData()
	if len(frame.Commands) == 0 || len(frame.Vertices) == 0 || len(frame.Indices) == 0 do return

	vp := ui.ViewportSize()
	if vp.x <= 0 || vp.y <= 0 || frame.Scale <= 0 do return

	fb_w := i32(math.round(vp.x * frame.Scale))
	fb_h := i32(math.round(vp.y * frame.Scale))
	if fb_w <= 0 || fb_h <= 0 do return

	// Save host OpenGL state.
	last_program, last_vao, last_vbo, last_ebo, last_active_tex, last_tex: i32
	last_viewport, last_scissor: [4]i32
	last_blend_src_rgb, last_blend_dst_rgb, last_blend_src_a, last_blend_dst_a: i32
	last_blend_eq_rgb, last_blend_eq_a: i32
	last_polygon_mode: [2]i32

	gl.GetIntegerv(gl.CURRENT_PROGRAM, &last_program)
	gl.GetIntegerv(gl.VERTEX_ARRAY_BINDING, &last_vao)
	gl.GetIntegerv(gl.ARRAY_BUFFER_BINDING, &last_vbo)
	gl.GetIntegerv(gl.ELEMENT_ARRAY_BUFFER_BINDING, &last_ebo)
	gl.GetIntegerv(gl.ACTIVE_TEXTURE, &last_active_tex)
	gl.ActiveTexture(gl.TEXTURE0)
	gl.GetIntegerv(gl.TEXTURE_BINDING_2D, &last_tex)
	gl.GetIntegerv(gl.VIEWPORT, &last_viewport[0])
	gl.GetIntegerv(gl.SCISSOR_BOX, &last_scissor[0])
	gl.GetIntegerv(gl.BLEND_SRC_RGB, &last_blend_src_rgb)
	gl.GetIntegerv(gl.BLEND_DST_RGB, &last_blend_dst_rgb)
	gl.GetIntegerv(gl.BLEND_SRC_ALPHA, &last_blend_src_a)
	gl.GetIntegerv(gl.BLEND_DST_ALPHA, &last_blend_dst_a)
	gl.GetIntegerv(gl.BLEND_EQUATION_RGB, &last_blend_eq_rgb)
	gl.GetIntegerv(gl.BLEND_EQUATION_ALPHA, &last_blend_eq_a)
	gl.GetIntegerv(gl.POLYGON_MODE, &last_polygon_mode[0])

	was_blend := gl.IsEnabled(gl.BLEND)
	was_cull := gl.IsEnabled(gl.CULL_FACE)
	was_depth := gl.IsEnabled(gl.DEPTH_TEST)
	was_scissor := gl.IsEnabled(gl.SCISSOR_TEST)

	// Configure UI render state.
	gl.Enable(gl.BLEND)
	gl.BlendEquation(gl.FUNC_ADD)
	gl.BlendFuncSeparate(gl.SRC_ALPHA, gl.ONE_MINUS_SRC_ALPHA, gl.ONE, gl.ONE_MINUS_SRC_ALPHA)
	gl.Disable(gl.CULL_FACE)
	gl.Disable(gl.DEPTH_TEST)
	gl.Enable(gl.SCISSOR_TEST)
	gl.PolygonMode(gl.FRONT_AND_BACK, gl.FILL)
	gl.Viewport(0, 0, fb_w, fb_h)

	// Column-major orthographic projection: layout (0..vp.x, 0..vp.y) -> NDC (-1..1, 1..-1).
	proj := [16]f32{
		2 / vp.x, 0, 0, 0,
		0, -2 / vp.y, 0, 0,
		0, 0, -1, 0,
		-1, 1, 0, 1,
	}

	gl.UseProgram(state.program)
	gl.UniformMatrix4fv(state.u_proj, 1, gl.FALSE, &proj[0])
	gl.Uniform1i(state.u_tex, 0)

	gl.BindVertexArray(state.vao)

	vtx_bytes := len(frame.Vertices) * size_of(ui.Vertex)
	gl.BindBuffer(gl.ARRAY_BUFFER, state.vbo)
	if vtx_bytes > state.vbo_cap {
		state.vbo_cap = max(vtx_bytes, state.vbo_cap * 2)
		gl.BufferData(gl.ARRAY_BUFFER, state.vbo_cap, nil, gl.STREAM_DRAW)
	}
	gl.BufferSubData(gl.ARRAY_BUFFER, 0, vtx_bytes, raw_data(frame.Vertices))

	idx_bytes := len(frame.Indices) * size_of(u32)
	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, state.ebo)
	if idx_bytes > state.ebo_cap {
		state.ebo_cap = max(idx_bytes, state.ebo_cap * 2)
		gl.BufferData(gl.ELEMENT_ARRAY_BUFFER, state.ebo_cap, nil, gl.STREAM_DRAW)
	}
	gl.BufferSubData(gl.ELEMENT_ARRAY_BUFFER, 0, idx_bytes, raw_data(frame.Indices))

	bound_tex: u32 = max(u32)
	for cmd in frame.Commands {
		if cmd.Count == 0 do continue

		tex := texture_id(cmd.Texture)
		if tex != bound_tex {
			gl.BindTexture(gl.TEXTURE_2D, tex)
			bound_tex = tex
		}

		clip := cmd.Clip
		sx := i32(math.floor(clip.x * frame.Scale))
		sy := i32(math.floor(f32(fb_h) - (clip.y + clip.h) * frame.Scale))
		sw := max(i32(math.ceil(clip.w * frame.Scale)), 0)
		sh := max(i32(math.ceil(clip.h * frame.Scale)), 0)
		gl.Scissor(sx, sy, sw, sh)

		offset := uintptr(cmd.Offset) * size_of(u32)
		gl.DrawElements(gl.TRIANGLES, i32(cmd.Count), gl.UNSIGNED_INT, rawptr(offset))
	}

	// Restore host OpenGL state.
	gl.UseProgram(u32(last_program))
	gl.BindTexture(gl.TEXTURE_2D, u32(last_tex))
	gl.ActiveTexture(u32(last_active_tex))
	gl.BindVertexArray(u32(last_vao))
	gl.BindBuffer(gl.ARRAY_BUFFER, u32(last_vbo))
	gl.BindBuffer(gl.ELEMENT_ARRAY_BUFFER, u32(last_ebo))
	gl.BlendEquationSeparate(u32(last_blend_eq_rgb), u32(last_blend_eq_a))
	gl.BlendFuncSeparate(u32(last_blend_src_rgb), u32(last_blend_dst_rgb), u32(last_blend_src_a), u32(last_blend_dst_a))
	set_cap(gl.BLEND, was_blend)
	set_cap(gl.CULL_FACE, was_cull)
	set_cap(gl.DEPTH_TEST, was_depth)
	set_cap(gl.SCISSOR_TEST, was_scissor)
	gl.PolygonMode(gl.FRONT_AND_BACK, u32(last_polygon_mode[0]))
	gl.Viewport(last_viewport[0], last_viewport[1], last_viewport[2], last_viewport[3])
	gl.Scissor(last_scissor[0], last_scissor[1], last_scissor[2], last_scissor[3])
}

@(private="file")
set_cap :: #force_inline proc(Cap: u32, Enabled: bool) {
	if Enabled do gl.Enable(Cap)
	else do gl.Disable(Cap)
}

// WrapTexture wraps an existing host OpenGL texture ID for use in `ui.Image` or `ui.AddImage`
// without taking ownership of it.
WrapTexture :: #force_inline proc "contextless" (Id: u32, Width, Height: f32) -> ui.Texture {
	return {Handle = rawptr(uintptr(Id)), Width = Width, Height = Height}
}

// AddTextureFile loads an image file into an RGBA8 OpenGL texture and returns it as a `ui.Texture`.
// Call `RemoveTexture` when the texture is no longer needed.
AddTextureFile :: proc(Path: string) -> (T: ui.Texture, ok: bool) {
	cpath := strings.clone_to_cstring(Path, context.temp_allocator)
	w, h, comp: c.int
	pixels := stbi.load(cpath, &w, &h, &comp, 4)
	if pixels == nil || w <= 0 || h <= 0 do return {}, false
	defer stbi.image_free(pixels)

	last_tex, last_align: i32
	gl.GetIntegerv(gl.TEXTURE_BINDING_2D, &last_tex)
	gl.GetIntegerv(gl.UNPACK_ALIGNMENT, &last_align)

	tex: u32
	gl.GenTextures(1, &tex)
	gl.BindTexture(gl.TEXTURE_2D, tex)
	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
	gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
	gl.TexImage2D(gl.TEXTURE_2D, 0, gl.RGBA8, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, pixels)

	gl.PixelStorei(gl.UNPACK_ALIGNMENT, last_align)
	gl.BindTexture(gl.TEXTURE_2D, u32(last_tex))

	return WrapTexture(tex, f32(w), f32(h)), true
}

// RemoveTexture deletes an OpenGL texture created by `AddTextureFile`.
RemoveTexture :: proc(T: ui.Texture) {
	id := u32(uintptr(T.Handle))
	if id == 0 do return
	gl.DeleteTextures(1, &id)
}

@(private="file")
texture_id :: #force_inline proc "contextless" (T: ui.Texture) -> u32 {
	id := u32(uintptr(T.Handle))
	return id if id != 0 else state.white_tex
}

// sync_atlas uploads the single-channel coverage atlas directly as GL_R8 with an RGBA swizzle
// (1, 1, 1, R), avoiding CPU RGBA expansion and using 4x less texture memory.
@(private="file")
sync_atlas :: proc() {
	pixels, width, height := ui.FontAtlas()
	if width == 0 || height == 0 do return

	changed := ui.TakeAtlasUpdate()
	resized := state.atlas == 0 || state.atlas_w != width || state.atlas_h != height
	if !changed && !resized do return

	last_tex, last_align: i32
	gl.GetIntegerv(gl.TEXTURE_BINDING_2D, &last_tex)
	gl.GetIntegerv(gl.UNPACK_ALIGNMENT, &last_align)
	gl.PixelStorei(gl.UNPACK_ALIGNMENT, 1)

	if state.atlas == 0 {
		gl.GenTextures(1, &state.atlas)
		gl.BindTexture(gl.TEXTURE_2D, state.atlas)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE)
		gl.TexParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
		swizzle := [4]i32{gl.ONE, gl.ONE, gl.ONE, gl.RED}
		gl.TexParameteriv(gl.TEXTURE_2D, gl.TEXTURE_SWIZZLE_RGBA, &swizzle[0])
	} else {
		gl.BindTexture(gl.TEXTURE_2D, state.atlas)
	}

	if resized {
		gl.TexImage2D(gl.TEXTURE_2D, 0, gl.R8, i32(width), i32(height), 0, gl.RED, gl.UNSIGNED_BYTE, raw_data(pixels))
		state.atlas_w = width
		state.atlas_h = height
		ui.SetAtlasTexture(WrapTexture(state.atlas, f32(width), f32(height)))
	} else {
		gl.TexSubImage2D(gl.TEXTURE_2D, 0, 0, 0, i32(width), i32(height), gl.RED, gl.UNSIGNED_BYTE, raw_data(pixels))
	}

	gl.PixelStorei(gl.UNPACK_ALIGNMENT, last_align)
	gl.BindTexture(gl.TEXTURE_2D, u32(last_tex))
}
