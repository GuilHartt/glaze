package main

import "core:fmt"
import "core:math"
import "core:math/linalg"
import gl "vendor:OpenGL"
import "vendor:glfw"
import platform "../../backends/glfw"
import renderer "../../backends/opengl"
import ui "../../ui"
import widgets "../../widgets"

INSPECTOR_W :: f32(310)

MESH_VS :: `#version 330 core
layout (location = 0) in vec3 aPos;
layout (location = 1) in vec3 aNormal;

uniform mat4 uMVP;
uniform mat4 uModel;

out vec3 vNormal;

void main() {
	vNormal = normalize(mat3(uModel) * aNormal);
	gl_Position = uMVP * vec4(aPos, 1.0);
}
`

MESH_FS :: `#version 330 core
in vec3 vNormal;

uniform vec3  uColor;
uniform float uLight;
uniform int   uFlat;

out vec4 FragColor;

void main() {
	if (uFlat != 0) {
		FragColor = vec4(uColor, 1.0);
		return;
	}
	vec3 n = normalize(vNormal);
	vec3 key_dir = normalize(vec3(0.55, 0.85, 0.65));
	vec3 rim_dir = normalize(vec3(-0.75, 0.40, -0.55));
	float key = max(dot(n, key_dir), 0.0) * uLight;
	float rim = max(dot(n, rim_dir), 0.0);
	float hemi = 0.5 + 0.5 * n.y;

	vec3 col = uColor * (0.22 + 0.72 * key + 0.16 * hemi) + vec3(0.55, 0.72, 1.0) * (0.18 * rim);
	FragColor = vec4(col, 1.0);
}
`

Vertex3D :: struct {
	Pos:    [3]f32,
	Normal: [3]f32,
}

Scene :: struct {
	program:   u32,
	u_mvp:     i32,
	u_model:   i32,
	u_color:   i32,
	u_light:   i32,
	u_flat:    i32,
	cube_vao:  u32,
	cube_vbo:  u32,
	octa_vao:  u32,
	octa_vbo:  u32,
	grid_vao:  u32,
	grid_vbo:  u32,
	grid_cnt:  i32,
}

State :: struct {
	Mesh:      int, // 0 = Cube, 1 = Octahedron
	RotDeg:    [3]f64,
	Scale:     f64,
	AutoSpin:  bool,
	Fov:       f64,
	Distance:  f64,
	KeyLight:  f64,
	Wireframe: bool,
	ShowGrid:  bool,
	Color:     ui.Color,
	Orbiting:  bool,
	ShowReset: bool,
}

make_mesh_vbo :: proc(verts: []Vertex3D) -> (vao, vbo: u32) {
	gl.GenVertexArrays(1, &vao)
	gl.GenBuffers(1, &vbo)
	gl.BindVertexArray(vao)
	gl.BindBuffer(gl.ARRAY_BUFFER, vbo)
	gl.BufferData(gl.ARRAY_BUFFER, len(verts) * size_of(Vertex3D), raw_data(verts), gl.STATIC_DRAW)
	gl.EnableVertexAttribArray(0)
	gl.VertexAttribPointer(0, 3, gl.FLOAT, gl.FALSE, size_of(Vertex3D), offset_of(Vertex3D, Pos))
	gl.EnableVertexAttribArray(1)
	gl.VertexAttribPointer(1, 3, gl.FLOAT, gl.FALSE, size_of(Vertex3D), offset_of(Vertex3D, Normal))
	gl.BindVertexArray(0)
	return
}

init_scene :: proc() -> (s: Scene, ok: bool) {
	s.program, ok = gl.load_shaders_source(MESH_VS, MESH_FS)
	if !ok do return
	s.u_mvp = gl.GetUniformLocation(s.program, "uMVP")
	s.u_model = gl.GetUniformLocation(s.program, "uModel")
	s.u_color = gl.GetUniformLocation(s.program, "uColor")
	s.u_light = gl.GetUniformLocation(s.program, "uLight")
	s.u_flat = gl.GetUniformLocation(s.program, "uFlat")

	cube := [?]Vertex3D{
		{{-0.7, -0.7,  0.7}, { 0,  0,  1}}, {{ 0.7, -0.7,  0.7}, { 0,  0,  1}}, {{ 0.7,  0.7,  0.7}, { 0,  0,  1}},
		{{-0.7, -0.7,  0.7}, { 0,  0,  1}}, {{ 0.7,  0.7,  0.7}, { 0,  0,  1}}, {{-0.7,  0.7,  0.7}, { 0,  0,  1}},
		{{ 0.7, -0.7, -0.7}, { 0,  0, -1}}, {{-0.7, -0.7, -0.7}, { 0,  0, -1}}, {{-0.7,  0.7, -0.7}, { 0,  0, -1}},
		{{ 0.7, -0.7, -0.7}, { 0,  0, -1}}, {{-0.7,  0.7, -0.7}, { 0,  0, -1}}, {{ 0.7,  0.7, -0.7}, { 0,  0, -1}},
		{{ 0.7, -0.7,  0.7}, { 1,  0,  0}}, {{ 0.7, -0.7, -0.7}, { 1,  0,  0}}, {{ 0.7,  0.7, -0.7}, { 1,  0,  0}},
		{{ 0.7, -0.7,  0.7}, { 1,  0,  0}}, {{ 0.7,  0.7, -0.7}, { 1,  0,  0}}, {{ 0.7,  0.7,  0.7}, { 1,  0,  0}},
		{{-0.7, -0.7, -0.7}, {-1,  0,  0}}, {{-0.7, -0.7,  0.7}, {-1,  0,  0}}, {{-0.7,  0.7,  0.7}, {-1,  0,  0}},
		{{-0.7, -0.7, -0.7}, {-1,  0,  0}}, {{-0.7,  0.7,  0.7}, {-1,  0,  0}}, {{-0.7,  0.7, -0.7}, {-1,  0,  0}},
		{{-0.7,  0.7,  0.7}, { 0,  1,  0}}, {{ 0.7,  0.7,  0.7}, { 0,  1,  0}}, {{ 0.7,  0.7, -0.7}, { 0,  1,  0}},
		{{-0.7,  0.7,  0.7}, { 0,  1,  0}}, {{ 0.7,  0.7, -0.7}, { 0,  1,  0}}, {{-0.7,  0.7, -0.7}, { 0,  1,  0}},
		{{-0.7, -0.7, -0.7}, { 0, -1,  0}}, {{ 0.7, -0.7, -0.7}, { 0, -1,  0}}, {{ 0.7, -0.7,  0.7}, { 0, -1,  0}},
		{{-0.7, -0.7, -0.7}, { 0, -1,  0}}, {{ 0.7, -0.7,  0.7}, { 0, -1,  0}}, {{-0.7, -0.7,  0.7}, { 0, -1,  0}},
	}
	s.cube_vao, s.cube_vbo = make_mesh_vbo(cube[:])

	octa_tri :: proc(dst: ^[dynamic]Vertex3D, a, b, c: [3]f32) {
		n := linalg.normalize(linalg.cross(b - a, c - a))
		append(dst, Vertex3D{a, n}, Vertex3D{b, n}, Vertex3D{c, n})
	}
	octa: [dynamic]Vertex3D
	defer delete(octa)
	top, bot := [3]f32{0, 1.05, 0}, [3]f32{0, -1.05, 0}
	ring := [4][3]f32{{1, 0, 0}, {0, 0, -1}, {-1, 0, 0}, {0, 0, 1}}
	for i in 0 ..< 4 {
		p0, p1 := ring[i], ring[(i + 1) % 4]
		octa_tri(&octa, p0, p1, top)
		octa_tri(&octa, p1, p0, bot)
	}
	s.octa_vao, s.octa_vbo = make_mesh_vbo(octa[:])

	grid: [dynamic]Vertex3D
	defer delete(grid)
	HALF :: 7
	Y :: f32(-1.15)
	for i in -HALF ..= HALF {
		fi := f32(i) * 0.80
		ext := f32(HALF) * 0.80
		append(&grid, Vertex3D{{-ext, Y, fi}, {0, 1, 0}}, Vertex3D{{ext, Y, fi}, {0, 1, 0}})
		append(&grid, Vertex3D{{fi, Y, -ext}, {0, 1, 0}}, Vertex3D{{fi, Y, ext}, {0, 1, 0}})
	}
	s.grid_vao, s.grid_vbo = make_mesh_vbo(grid[:])
	s.grid_cnt = i32(len(grid))
	return
}

destroy_scene :: proc(s: ^Scene) {
	gl.DeleteBuffers(1, &s.cube_vbo)
	gl.DeleteVertexArrays(1, &s.cube_vao)
	gl.DeleteBuffers(1, &s.octa_vbo)
	gl.DeleteVertexArrays(1, &s.octa_vao)
	gl.DeleteBuffers(1, &s.grid_vbo)
	gl.DeleteVertexArrays(1, &s.grid_vao)
	gl.DeleteProgram(s.program)
}

render_scene :: proc(s: ^Scene, st: ^State, fb_w, fb_h, sidebar_px: i32) {
	if fb_w <= 0 || fb_h <= 0 do return

	gl.Disable(gl.SCISSOR_TEST)
	gl.Viewport(0, 0, fb_w, fb_h)
	gl.ClearColor(0.07, 0.07, 0.07, 1.0)
	gl.Clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)

	view_w := max(fb_w - sidebar_px, 1)
	gl.Viewport(0, 0, view_w, fb_h)
	gl.Enable(gl.DEPTH_TEST)
	gl.Enable(gl.CULL_FACE)
	gl.CullFace(gl.BACK)

	aspect := f32(view_w) / f32(fb_h)
	proj := linalg.matrix4_perspective_f32(f32(st.Fov) * math.RAD_PER_DEG, aspect, 0.1, 60.0)
	dist := f32(st.Distance)
	view := linalg.matrix4_look_at_f32({0.0, 1.25 * (dist / 4.0), dist}, {0.0, -0.05, 0.0}, {0, 1, 0})
	vp := proj * view

	gl.UseProgram(s.program)

	if st.ShowGrid {
		ident := linalg.MATRIX4F32_IDENTITY
		gl.UniformMatrix4fv(s.u_mvp, 1, gl.FALSE, &vp[0, 0])
		gl.UniformMatrix4fv(s.u_model, 1, gl.FALSE, &ident[0, 0])
		gl.Uniform3f(s.u_color, 0.16, 0.16, 0.16)
		gl.Uniform1f(s.u_light, 1.0)
		gl.Uniform1i(s.u_flat, 1)
		gl.PolygonMode(gl.FRONT_AND_BACK, gl.LINE)
		gl.BindVertexArray(s.grid_vao)
		gl.DrawArrays(gl.LINES, 0, s.grid_cnt)
	}

	sc := f32(st.Scale)
	model := linalg.matrix4_rotate_f32(f32(st.RotDeg.y) * math.RAD_PER_DEG, {0, 1, 0}) *
		linalg.matrix4_rotate_f32(f32(st.RotDeg.x) * math.RAD_PER_DEG, {1, 0, 0}) *
		linalg.matrix4_rotate_f32(f32(st.RotDeg.z) * math.RAD_PER_DEG, {0, 0, 1}) *
		linalg.matrix4_scale_f32({sc, sc, sc})
	mvp := vp * model

	gl.UniformMatrix4fv(s.u_mvp, 1, gl.FALSE, &mvp[0, 0])
	gl.UniformMatrix4fv(s.u_model, 1, gl.FALSE, &model[0, 0])
	gl.Uniform3f(s.u_color, f32(st.Color.r) / 255, f32(st.Color.g) / 255, f32(st.Color.b) / 255)
	gl.Uniform1f(s.u_light, f32(st.KeyLight))
	gl.Uniform1i(s.u_flat, 0)
	gl.PolygonMode(gl.FRONT_AND_BACK, gl.LINE if st.Wireframe else gl.FILL)

	if st.Mesh == 0 {
		gl.BindVertexArray(s.cube_vao)
		gl.DrawArrays(gl.TRIANGLES, 0, 36)
	} else {
		gl.BindVertexArray(s.octa_vao)
		gl.DrawArrays(gl.TRIANGLES, 0, 24)
	}

	gl.PolygonMode(gl.FRONT_AND_BACK, gl.FILL)
	gl.BindVertexArray(0)
	gl.UseProgram(0)
}

reset_state :: proc(st: ^State) {
	st.Mesh = 0
	st.RotDeg = {16, 36, 0}
	st.Scale = 1.0
	st.AutoSpin = true
	st.Fov = 45
	st.Distance = 4.0
	st.KeyLight = 1.0
	st.Wireframe = false
	st.ShowGrid = true
	st.Color = ui.Hex(0x5B8CFF)
}

// Two-column property row: muted label on the left, control on the right.
@(require_results, deferred_none = close_prop_row)
details_row :: proc(Label: string, loc := #caller_location) -> bool {
	ui.OpenNode({Width = ui.Fill(), Height = ui.Fit(), Pad = ui.Edge(14, 6), Gap = 10, Align = .Center}, {}, .Row, loc)
	ui.Label(Label, {Width = ui.Fixed(76), Hit = .Ignore}, {Color = ui.Hex(0x9E9E9E), Size = 12.5, Ellipsis = true})
	ui.OpenNode({Width = ui.Fill(), Height = ui.Fit(), Gap = 6, Align = .Center}, {}, .Row)
	return true
}

close_prop_row :: proc() {
	ui.CloseNode()
	ui.CloseNode()
}

// UE5-style XYZ vector field with colored left axis bars (Red X, Green Y, Blue Z).
vec3_row :: proc(Label: string, V: ^[3]f64, Step: f64, Decimals: u8, Suffix: string = "", Min: Maybe(f64) = nil, Max: Maybe(f64) = nil, loc := #caller_location) {
	axis_colors := [3]ui.Color{ui.Hex(0xE04F5F), ui.Hex(0x45B966), ui.Hex(0x4A89F3)}
	if details_row(Label, loc) {
		for i in 0 ..< 3 {
			ui.PushId(i)
			if ui.Row({Width = ui.Fill(), Height = ui.Fixed(26), Align = .Stretch, Clip = true}, {
				Background   = ui.Hex(0x111111),
				BorderColor  = ui.Hex(0x2B2B2B),
				BorderWidth  = ui.Edge(1),
				CornerRadius = ui.Corners(5),
			}) {
				if ui.Row({Width = ui.Fixed(3), Height = ui.Fill()}, {Background = axis_colors[i]}) {}
				st := widgets.CurrentTextStyle()
				for &b in st.Box {
					b.Background = {}
					b.BorderWidth = {}
					b.CornerRadius = {}
				}
				st.Pad = ui.Edge(5, 4)
				st.FontSize = 12
				widgets.NumberInput(&V[i], widgets.NumberConfig(f64){
					Width    = ui.Fill(),
					Height   = ui.Fill(),
					Min      = Min,
					Max      = Max,
					Step     = Step,
					Decimals = Decimals,
					Suffix   = Suffix,
				}, &st)
			}
			ui.PopId()
		}
	}
}

main :: proc() {
	if !glfw.Init() {
		fmt.eprintln("Failed to initialize GLFW")
		return
	}
	defer glfw.Terminate()

	glfw.WindowHint(glfw.CONTEXT_VERSION_MAJOR, 3)
	glfw.WindowHint(glfw.CONTEXT_VERSION_MINOR, 3)
	glfw.WindowHint(glfw.OPENGL_PROFILE, glfw.OPENGL_CORE_PROFILE)
	glfw.WindowHint(glfw.SAMPLES, 4)
	when ODIN_OS == .Darwin {
		glfw.WindowHint(glfw.OPENGL_FORWARD_COMPAT, 1)
	}

	window := glfw.CreateWindow(1160, 700, "Glaze — OpenGL 3.3 Inspector", nil, nil)
	if window == nil {
		fmt.eprintln("Failed to create GLFW window")
		return
	}
	defer glfw.DestroyWindow(window)

	glfw.MakeContextCurrent(window)
	glfw.SwapInterval(1)
	gl.load_up_to(3, 3, glfw.gl_set_proc_address)
	gl.Enable(gl.MULTISAMPLE)

	platform.Setup(window)
	defer platform.Shutdown()

	if !renderer.Setup() {
		fmt.eprintln("Failed to initialize OpenGL backend")
		return
	}
	defer renderer.Shutdown()

	scene, ok := init_scene()
	if !ok {
		fmt.eprintln("Failed to initialize 3D scene")
		return
	}
	defer destroy_scene(&scene)

	// Glaze DefaultTheme with compact inspector typography and UE5-style TreeNode category bands.
	theme := widgets.DefaultTheme()
	theme.Metric[.FontSize] = 13
	theme.Text.FontSize = 13
	theme.Text.Pad = ui.Edge(8, 5)
	theme.DropDown.FontSize = 12.5
	theme.DropDown.Pad = ui.Edge(8, 5)
	theme.ColorField.FontSize = 12.5
	theme.ColorField.Pad = ui.Edge(8, 5)
	theme.ColorField.Chip = 16
	theme.Button.FontSize = 12.5
	theme.Button.Pad = ui.Edge(12, 6)
	theme.Checkbox.Pad = ui.Edge(0, 2)
	theme.Slider.Height = 20
	theme.Slider.TrackHeight = 4
	theme.Slider.KnobRadius = 6
	theme.Tree.FontSize = 12.5
	theme.Tree.Pad = ui.Edge(12, 6)
	theme.Tree.Indent = 0
	theme.Tree.RowGap = 0
	theme.Tree.BodyGap = 0
	band := ui.BoxStyle{Background = ui.Hex(0x1E1E1E), BorderColor = ui.Hex(0x282828), BorderWidth = {Top = 1, Bottom = 1}}
	band_hov := ui.BoxStyle{Background = ui.Hex(0x252525), BorderColor = ui.Hex(0x282828), BorderWidth = {Top = 1, Bottom = 1}}
	band_prs := ui.BoxStyle{Background = ui.Hex(0x1A1A1A), BorderColor = ui.Hex(0x282828), BorderWidth = {Top = 1, Bottom = 1}}
	theme.Tree.Framed = {.Default = band, .Hovered = band_hov, .Pressed = band_prs, .Disable = band}
	widgets.SetTheme(theme)

	st: State
	reset_state(&st)
	meshes := [?]string{"Cube", "Octahedron"}

	for !glfw.WindowShouldClose(window) {
		glfw.PollEvents()
		platform.Update()

		if ui.MousePressed(.Left) && !ui.WantCaptureMouse() do st.Orbiting = true
		if !ui.MouseDown(.Left) do st.Orbiting = false
		if st.Orbiting {
			d := ui.MouseDelta()
			st.RotDeg.y = math.mod(st.RotDeg.y + f64(d.x) * 0.45, 360)
			st.RotDeg.x = clamp(st.RotDeg.x + f64(d.y) * 0.45, -80, 80)
		} else if st.AutoSpin {
			st.RotDeg.y = math.mod(st.RotDeg.y + f64(ui.DeltaTime()) * 32, 360)
		}
		if !ui.WantCaptureMouse() {
			if wy := ui.MouseWheel().y; wy != 0 {
				st.Distance = clamp(st.Distance - f64(wy) * 0.35, 2.2, 8.0)
			}
		}

		ui.Begin()
		sidebar_box := ui.BoxStyle{
			Background  = ui.Hex(0x161616),
			BorderColor = ui.Hex(0x272727),
			BorderWidth = {Left = 1},
		}

		if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Hit = .Pass}) {
			// Pass-through area over the live OpenGL 3D viewport.
			if ui.Row({Width = ui.Fill(), Height = ui.Fill(), Hit = .Pass}) {}

			// Docked right-hand Inspector panel.
			if ui.Column({Width = ui.Fixed(INSPECTOR_W), Height = ui.Fill(), Hit = .Stop}, sidebar_box) {
				if ui.Row({Width = ui.Fill(), Pad = ui.Edge(14, 10), Justify = .SpaceBetween, Align = .Center}, {Background = ui.Hex(0x1A1A1A)}) {
					if ui.Row({Gap = 7, Align = .Center}) {
						ui.Glyph(.SlidersVertical, {Hit = .Ignore}, {Color = ui.Hex(0x5B8CFF), Size = 14})
						ui.Label("Inspector", {Hit = .Ignore}, {Color = ui.Hex(0xF2F2F2), Size = 13.5})
					}
					if widgets.ButtonIcon(.Undo, {Width = ui.Fixed(26), Height = ui.Fixed(26)}) {
						st.ShowReset = true
					}
					widgets.Tooltip("Reset Scene")
				}

				if ui.Column({Width = ui.Fill(), Height = ui.Fill(), Scroll = {Vertical = .Auto}}) {
					if widgets.TreeNode("Transform", {Flags = {.DefaultOpen, .Framed}}) {
						vec3_row("Rotation", &st.RotDeg, 1.0, 0, "°")
						if details_row("Scale") {
							widgets.HSlider(&st.Scale, 0.4, 1.8, {Width = ui.Fill()})
							ui.Label(fmt.tprintf("%.2fx", st.Scale), {Width = ui.Fixed(36)}, {Color = ui.Hex(0xD8D8D8), Size = 12, TextAlign = .Right})
						}
						if details_row("Auto Spin") {
							widgets.Checkbox("", &st.AutoSpin)
						}
					}

					if widgets.TreeNode("Mesh", {Flags = {.DefaultOpen, .Framed}}) {
						if details_row("Shape") {
							widgets.DropDown(&st.Mesh, meshes[:], {Width = ui.Fill()})
						}
						if details_row("Color") {
							widgets.ColorField(&st.Color, {.Field, .Hue, .Hex, .Chip}, {Width = ui.Fill()})
						}
						if details_row("Light") {
							widgets.HSlider(&st.KeyLight, 0.2, 1.5, {Width = ui.Fill()})
							ui.Label(fmt.tprintf("%.0f%%", st.KeyLight * 100), {Width = ui.Fixed(36)}, {Color = ui.Hex(0xD8D8D8), Size = 12, TextAlign = .Right})
						}
					}

					if widgets.TreeNode("Viewport", {Flags = {.DefaultOpen, .Framed}}) {
						if details_row("Wireframe") {
							widgets.Checkbox("", &st.Wireframe)
						}
						if details_row("Floor Grid") {
							widgets.Checkbox("", &st.ShowGrid)
						}
						if details_row("FOV") {
							widgets.HSlider(&st.Fov, 25, 75, {Width = ui.Fill()})
							ui.Label(fmt.tprintf("%.0f°", st.Fov), {Width = ui.Fixed(36)}, {Color = ui.Hex(0xD8D8D8), Size = 12, TextAlign = .Right})
						}
					}
				}
			}
		}

		// Strict modal: requires explicit Cancel, Reset, or X click.
		if widgets.Modal("Reset Scene?", &st.ShowReset, {Width = ui.Fixed(340)}) {
			ui.Label("Restore default Transform, Mesh, and Viewport properties?", {Width = ui.Fill()}, {
				Color = ui.Hex(0x969696),
				Size  = 13.5,
				Wrap  = .Word,
			})
			if ui.Row({Width = ui.Fill(), Justify = .End, Gap = 8}) {
				if widgets.Button("Cancel") do st.ShowReset = false
				if widgets.Button("Reset", Icon = .Undo) {
					reset_state(&st)
					st.ShowReset = false
				}
			}
		}

		ui.End()

		fb_w, fb_h := glfw.GetFramebufferSize(window)
		win_w, _ := glfw.GetWindowSize(window)
		dpi := f32(fb_w) / f32(win_w) if win_w > 0 else f32(1)
		sidebar_px := i32(math.round(INSPECTOR_W * dpi))

		render_scene(&scene, &st, fb_w, fb_h, sidebar_px)
		renderer.Render()

		glfw.SwapBuffers(window)
		free_all(context.temp_allocator)
	}
}
