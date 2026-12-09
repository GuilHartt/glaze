package ui

import "core:math"
import "vendor:fontstash"

// Vertex is one point of the frame's mesh: position in layout units, atlas coordinate and
// flat color. Color per vertex is what lets any shape carry a gradient.
Vertex :: struct #packed {
	Pos:   Vec2,
	UV:    Vec2,
	Color: Color,
}

// Texture is a backend texture and its pixel size. The backend owns the texture; the
// engine only copies the value, and the zero value means no texture.
Texture :: struct {
	Handle: rawptr,
	Width:  f32,
	Height: f32,
}

// DrawCommand is one draw call: a slice of the index buffer, drawn with one texture,
// clipped to one rect.
DrawCommand :: struct {
	Clip:    Rect,
	Texture: Texture,
	Offset:  u32,
	Count:   u32,
}

// PathPoint is one point of the path being built: where it is and the color it carries,
// which is what lets any shape fade.
@(private)
PathPoint :: struct {
	pos: Vec2,
	col: Color,
}

// DrawList is the shape buffer of one frame. Shapes append in call order, so later calls
// paint over earlier ones. `fringe` is one pixel in layout units, cached once per frame, and
// `antialias` says whether shapes pay for the transparent edge that blends them.
@(private)
DrawList :: struct {
	vertices:   [dynamic]Vertex,
	indices:    [dynamic]u32,
	commands:   [dynamic]DrawCommand,
	path:       [dynamic]PathPoint,
	offsets:    [dynamic]Vec2,
	clip_stack: [dynamic]Rect,
	aa_stack:   [dynamic]bool,
	clip:       Rect,
	texture:    Texture,
	antialias:  bool,
	fringe:     f32,
}

// Frame is what a backend needs in order to draw one frame.
Frame :: struct {
	Vertices: []Vertex,
	Indices:  []u32,
	Commands: []DrawCommand,
	Scale:    f32,
}

@(private)
list: DrawList = {antialias = true}

// SetAntialias turns the blended edge of every shape on or off. It keeps its value across frames,
// and a shape drawn without it is cheaper and keeps hard pixel edges.
SetAntialias :: proc(Enabled: bool = true) {
	list.antialias = Enabled
}

// DrawData returns the mesh and draw commands of the last completed frame. The slices are
// only valid until the next call to Begin.
DrawData :: proc() -> Frame {
	return {list.vertices[:], list.indices[:], list.commands[:], effective_scale()}
}

// PushClipRect narrows the visible area to `Rect` for everything appended after it. The
// new clip is the overlap with the current one, so nesting only shrinks it.
PushClipRect :: proc(Rect: Rect) {
	append(&list.clip_stack, list.clip)
	list.clip = RectIntersect(list.clip, Rect)
}

// PopClipRect restores the clip saved by the matching PushClipRect.
PopClipRect :: proc() {
	assert(len(list.clip_stack) > 0, "PopClipRect without a matching PushClipRect")
	list.clip = pop(&list.clip_stack)
}

// PushAntialias sets whether the shapes appended after it blend their edges, until the matching
// PopAntialias. It restores the previous value, so it nests.
PushAntialias :: proc(Enabled: bool) {
	append(&list.aa_stack, list.antialias)
	list.antialias = Enabled
}

// PopAntialias restores the antialias setting saved by the matching PushAntialias.
PopAntialias :: proc() {
	assert(len(list.aa_stack) > 0, "PopAntialias without a matching PushAntialias")
	list.antialias = pop(&list.aa_stack)
}

// mesh_command grows the last draw command when it still matches, or opens a new one
// covering the indices just written.
@(private)
mesh_command :: proc(List: ^DrawList, Count: u32) {
	if len(List.commands) > 0 {
		last := &List.commands[len(List.commands) - 1]
		if last.Texture == List.texture && last.Clip == List.clip {
			last.Count += Count
			return
		}
	}
	append(&List.commands, DrawCommand{
		Clip    = List.clip,
		Texture = List.texture,
		Offset  = u32(len(List.indices)) - Count,
		Count   = Count,
	})
}

// AddText appends `Text` with its top left corner at `Pos`. `Pos` and `Size` are in layout
// units. It takes a slice, so a prefix of a longer string draws without a copy; a `cstring`
// converts with `string(c)`.
AddText :: proc(Pos: Vec2, Text: string, Tint: Color, Font: Font = 0, Size: f32 = 16) {
	add_text_run(&list, Pos, Text, Tint, Font, Size)
}

// add_text_run appends a run that needs no terminator, so a wrapped line is drawn as the
// slice of the source it already is. `Extra` is the space a justified line adds after each
// space, in layout units.
@(private)
add_text_run :: proc(List: ^DrawList, Pos: Vec2, Run: string, Tint: Color, Font: Font, Size: f32, Extra: f32 = 0) {
	if len(Run) == 0 || len(font_ctx.fonts) == 0 || Size <= 0 do return

	scale := effective_scale()
	fontstash.SetFont(&font_ctx, int(Font))
	fontstash.SetSize(&font_ctx, Size * scale)
	fontstash.SetAV(&font_ctx, .TOP)
	fontstash.SetAH(&font_ctx, .LEFT)

	previous := List.texture
	List.texture = atlas_texture

	iter := fontstash.TextIterInit(&font_ctx, Pos.x * scale, Pos.y * scale, tab_text(Run))
	quad: fontstash.Quad
	pen: f32
	for fontstash.TextIterNext(&font_ctx, &iter, &quad) {
		// A glyph the base font lacks is rasterized from the fallback that has it, and that font may ask
		// for its glyphs to sit elsewhere. The shift is in em, so it follows the size of this run.
		shift := shift_of(Font, iter.codepoint) * Size
		append_quad(
			List,
			quad.x0 / scale + pen, quad.y0 / scale + shift,
			quad.x1 / scale + pen, quad.y1 / scale + shift,
			{quad.s0, quad.t0}, {quad.s1, quad.t1}, Tint,
		)
		if Extra != 0 && iter.codepoint == ' ' do pen += Extra
	}

	List.texture = previous
}

// draw_begin_frame clears the list and resets its clip and texture.
@(private)
draw_begin_frame :: proc() {
	clear(&list.vertices)
	clear(&list.indices)
	clear(&list.commands)
	clear(&list.path)
	clear(&list.offsets)
	clear(&list.clip_stack)
	clear(&list.aa_stack)
	size := viewport_size()
	list.clip = {0, 0, size.x, size.y}
	list.texture = {}
	list.fringe = 1 / effective_scale()
}

// rect_has_corners reports whether any corner of `C` is rounded.
@(private="file")
rect_has_corners :: #force_inline proc "contextless" (C: CornerRadius) -> bool {
	return C.TopLeft > 0 || C.TopRight > 0 || C.BottomRight > 0 || C.BottomLeft > 0
}

// rect_fill_fast emits an axis-aligned rectangle directly without going through the polygon path
// or computing square roots for miter normals.
@(private="file")
rect_fill_fast :: proc(List: ^DrawList, R: Rect, C0, C1, C2, C3: Color) {
	if R.w <= 0 || R.h <= 0 do return

	uv := use_atlas(List)
	x0, y0 := R.x, R.y
	x1, y1 := R.x + R.w, R.y + R.h
	feather := List.fringe if List.antialias else 0

	base := u32(len(List.vertices))
	if feather <= 0 {
		reserve(&List.vertices, len(List.vertices) + 4)
		reserve(&List.indices, len(List.indices) + 6)
		append(&List.vertices,
			Vertex{Pos = {x0, y0}, UV = uv, Color = C0},
			Vertex{Pos = {x1, y0}, UV = uv, Color = C1},
			Vertex{Pos = {x1, y1}, UV = uv, Color = C2},
			Vertex{Pos = {x0, y1}, UV = uv, Color = C3},
		)
		quad_indices(List, base, base + 1, base + 2, base + 3)
		mesh_command(List, 6)
		return
	}

	e0, e1, e2, e3 := C0, C1, C2, C3
	e0.a, e1.a, e2.a, e3.a = 0, 0, 0, 0

	reserve(&List.vertices, len(List.vertices) + 8)
	reserve(&List.indices, len(List.indices) + 30)
	append(&List.vertices,
		Vertex{Pos = {x0, y0}, UV = uv, Color = C0},
		Vertex{Pos = {x1, y0}, UV = uv, Color = C1},
		Vertex{Pos = {x1, y1}, UV = uv, Color = C2},
		Vertex{Pos = {x0, y1}, UV = uv, Color = C3},
		Vertex{Pos = {x0 - feather, y0 - feather}, UV = uv, Color = e0},
		Vertex{Pos = {x1 + feather, y0 - feather}, UV = uv, Color = e1},
		Vertex{Pos = {x1 + feather, y1 + feather}, UV = uv, Color = e2},
		Vertex{Pos = {x0 - feather, y1 + feather}, UV = uv, Color = e3},
	)
	quad_indices(List, base, base + 1, base + 2, base + 3)
	outer := base + 4
	quad_indices(List, base + 0, outer + 0, outer + 1, base + 1)
	quad_indices(List, base + 1, outer + 1, outer + 2, base + 2)
	quad_indices(List, base + 2, outer + 2, outer + 3, base + 3)
	quad_indices(List, base + 3, outer + 3, outer + 0, base + 0)
	mesh_command(List, 30)
}

// AddRectFilled appends a filled rectangle, rounding each corner by its own radius.
AddRectFilled :: proc(Rect: Rect, Tint: Color, CornerRadius: CornerRadius = {}) {
	if !rect_has_corners(CornerRadius) {
		rect_fill_fast(&list, Rect, Tint, Tint, Tint, Tint)
		return
	}
	path_rect(&list, Rect, CornerRadius, Tint)
	path_fill_convex(&list)
}

// AddRectStroke appends the outline of a rectangle, `Thickness` pixels wide.
AddRectStroke :: proc(Rect: Rect, Tint: Color, Thickness: f32 = 1, CornerRadius: CornerRadius = {}) {
	path_rect(&list, Rect, CornerRadius, Tint)
	path_stroke(&list, Tint, Thickness)
}

// AddRectGradient appends a rectangle fading across its four corner colors.
AddRectGradient :: proc(Rect: Rect, #no_broadcast Colors: Gradient, CornerRadius: CornerRadius = {}) {
	if !rect_has_corners(CornerRadius) {
		rect_fill_fast(&list, Rect, Colors[0], Colors[1], Colors[2], Colors[3])
		return
	}
	path_rect(&list, Rect, CornerRadius, Colors[0])
	path_gradient(&list, Rect, Colors)
	path_fill_convex(&list)
}

// AddRectShadow appends a soft drop shadow behind `Rect` with independent per-corner radii.
// Uses adaptive concentric Gaussian rings directly in the draw list with zero extra draw calls.
AddRectShadow :: proc(Rect: Rect, Shadow: Shadow, CornerRadius: CornerRadius = {}) {
	add_rect_shadow(&list, Rect, Shadow, CornerRadius)
}

@(private="file")
add_rect_shadow :: proc(List: ^DrawList, R: Rect, S: Shadow, CR: CornerRadius) {
	if S.Color.a == 0 do return

	spread_corner :: #force_inline proc "contextless" (Radius, Spread: f32) -> f32 {
		if Radius <= 0 && Spread >= 0 do return 0
		return max(Radius + Spread, 0)
	}

	base := Rect{
		x = R.x + S.Offset.x - S.Spread,
		y = R.y + S.Offset.y - S.Spread,
		w = R.w + S.Spread * 2,
		h = R.h + S.Spread * 2,
	}
	cr_base := CornerRadius{
		TopLeft     = spread_corner(CR.TopLeft, S.Spread),
		TopRight    = spread_corner(CR.TopRight, S.Spread),
		BottomRight = spread_corner(CR.BottomRight, S.Spread),
		BottomLeft  = spread_corner(CR.BottomLeft, S.Spread),
	}

	blur := max(S.Blur, 0)
	if blur <= 0.01 {
		if base.w > 0 && base.h > 0 do AddRectFilled(base, S.Color, cr_base)
		return
	}

	half := blur * 0.5
	outer := Rect{base.x - half, base.y - half, base.w + blur, base.h + blur}
	if outer.w <= 0 || outer.h <= 0 do return

	cov_x := clamp(base.w / blur + 0.5, 0, 1)
	cov_y := clamp(base.h / blur + 0.5, 0, 1)
	peak_a := f32(S.Color.a) * cov_x * cov_y
	if peak_a < 0.5 do return

	inset_x := min(half, max(base.w * 0.5, 0))
	inset_y := min(half, max(base.h * 0.5, 0))
	inner := Rect{
		x = base.x + inset_x,
		y = base.y + inset_y,
		w = max(base.w - inset_x * 2, 0),
		h = max(base.h - inset_y * 2, 0),
	}

	outer_lim := min(outer.w, outer.h) * 0.5
	inner_lim := min(inner.w, inner.h) * 0.5
	in_shrink := min(inset_x, inset_y)
	r_outer := [4]f32{
		clamp(cr_base.TopLeft + half, 0, outer_lim),
		clamp(cr_base.TopRight + half, 0, outer_lim),
		clamp(cr_base.BottomRight + half, 0, outer_lim),
		clamp(cr_base.BottomLeft + half, 0, outer_lim),
	}
	r_inner := [4]f32{
		clamp(cr_base.TopLeft - in_shrink, 0, inner_lim),
		clamp(cr_base.TopRight - in_shrink, 0, inner_lim),
		clamp(cr_base.BottomRight - in_shrink, 0, inner_lim),
		clamp(cr_base.BottomLeft - in_shrink, 0, inner_lim),
	}

	// Relaxed chord tolerance for blurry shadow arcs keeps vertex count low without visible facets.
	SHADOW_ARC_ERROR :: f32(0.65)
	SHADOW_MAX_SEGS :: 10
	max_r := max(r_outer[0], r_outer[1], r_outer[2], r_outer[3])
	segs := 3
	if pixels := max_r / max(List.fringe, 0.0001); pixels > SHADOW_ARC_ERROR {
		step := 2 * math.acos(1 - SHADOW_ARC_ERROR / pixels)
		segs = clamp(int(math.ceil((math.PI * 0.5) / step)), 3, SHADOW_MAX_SEGS)
	}

	// Precompute quarter-circle unit vectors once on stack and mirror across all four corners.
	arc: [SHADOW_MAX_SEGS + 1]Vec2
	for s in 0 ..= segs {
		a := (math.PI * 0.5) * f32(s) / f32(segs)
		arc[s] = {math.cos(a), math.sin(a)}
	}

	ShadowStop :: struct { t, alpha: f32 }
	STOPS_1 :: [1]ShadowStop{{1.0, 0.0}}
	STOPS_3 :: [3]ShadowStop{{0.33, 0.74}, {0.67, 0.22}, {1.0, 0.0}}
	STOPS_4 :: [4]ShadowStop{{0.25, 0.84}, {0.50, 0.50}, {0.75, 0.16}, {1.0, 0.0}}

	stops_1 := STOPS_1
	stops_3 := STOPS_3
	stops_4 := STOPS_4
	stops: []ShadowStop
	if blur <= 4 do stops = stops_1[:]
	else if blur <= 14 do stops = stops_3[:]
	else do stops = stops_4[:]

	uv := use_atlas(List)
	ring_len := 4 * (segs + 1)
	point_core := inner.w <= 0.001 && inner.h <= 0.001

	emit_ring :: proc(Dst: ^DrawList, Box: Rect, Radii: [4]f32, Arc: []Vec2, UV: Vec2, Col: Color) -> u32 {
		start := u32(len(Dst.vertices))
		x0, y0, x1, y1 := Box.x, Box.y, Box.x + Box.w, Box.y + Box.h
		tl, tr, br, bl := Radii[0], Radii[1], Radii[2], Radii[3]
		for u in Arc do append(&Dst.vertices, Vertex{{x0 + tl - u.x * tl, y0 + tl - u.y * tl}, UV, Col})
		for u in Arc do append(&Dst.vertices, Vertex{{x1 - tr + u.y * tr, y0 + tr - u.x * tr}, UV, Col})
		for u in Arc do append(&Dst.vertices, Vertex{{x1 - br + u.x * br, y1 - br + u.y * br}, UV, Col})
		for u in Arc do append(&Dst.vertices, Vertex{{x0 + bl - u.y * bl, y1 - bl + u.x * bl}, UV, Col})
		return start
	}

	core_col := Color{S.Color.r, S.Color.g, S.Color.b, u8(clamp(peak_a + 0.5, 0, 255))}
	vtx_needed := (1 if point_core else ring_len) + len(stops) * ring_len
	idx_needed := (ring_len * 3 if point_core else (ring_len - 2) * 3) + (len(stops) - (1 if point_core else 0)) * ring_len * 6
	reserve(&List.vertices, len(List.vertices) + vtx_needed)
	reserve(&List.indices, len(List.indices) + idx_needed)

	idx_before := len(List.indices)
	prev_ring: u32
	center_vtx: u32
	if point_core {
		center_vtx = u32(len(List.vertices))
		append(&List.vertices, Vertex{{inner.x, inner.y}, uv, core_col})
	} else {
		prev_ring = emit_ring(List, inner, r_inner, arc[:segs + 1], uv, core_col)
		for j in u32(1) ..< u32(ring_len - 1) {
			append(&List.indices, prev_ring, prev_ring + j, prev_ring + j + 1)
		}
	}

	for stop, si in stops {
		t := stop.t
		rt := Rect{
			x = inner.x + (outer.x - inner.x) * t,
			y = inner.y + (outer.y - inner.y) * t,
			w = inner.w + (outer.w - inner.w) * t,
			h = inner.h + (outer.h - inner.h) * t,
		}
		lim := min(rt.w, rt.h) * 0.5
		radii := [4]f32{
			clamp(r_inner[0] + (r_outer[0] - r_inner[0]) * t, 0, lim),
			clamp(r_inner[1] + (r_outer[1] - r_inner[1]) * t, 0, lim),
			clamp(r_inner[2] + (r_outer[2] - r_inner[2]) * t, 0, lim),
			clamp(r_inner[3] + (r_outer[3] - r_inner[3]) * t, 0, lim),
		}
		col := Color{S.Color.r, S.Color.g, S.Color.b, u8(clamp(peak_a * stop.alpha + 0.5, 0, 255))}
		curr_ring := emit_ring(List, rt, radii, arc[:segs + 1], uv, col)

		if point_core && si == 0 {
			for j in u32(0) ..< u32(ring_len) {
				next := (j + 1) % u32(ring_len)
				append(&List.indices, center_vtx, curr_ring + j, curr_ring + next)
			}
		} else {
			for j in u32(0) ..< u32(ring_len) {
				next := (j + 1) % u32(ring_len)
				quad_indices(List, prev_ring + j, curr_ring + j, curr_ring + next, prev_ring + next)
			}
		}
		prev_ring = curr_ring
	}

	mesh_command(List, u32(len(List.indices) - idx_before))
}

// AddCircleGradient appends a filled circle fading across `Colors`, sampled over the box
// that encloses it.
AddCircleGradient :: proc(Center: Vec2, Radius: f32, #no_broadcast Colors: Gradient, Segments: int = 0) {
	path_arc_to(&list, Center, Radius, 0, math.TAU, Colors[0], Segments)
	path_gradient(&list, {Center.x - Radius, Center.y - Radius, Radius * 2, Radius * 2}, Colors)
	path_fill_convex(&list)
}

// AddTriangleGradient appends a filled triangle fading across `Colors`, sampled over the box
// that encloses its three points.
AddTriangleGradient :: proc(A, B, C: Vec2, #no_broadcast Colors: Gradient) {
	path_line_to(&list, A, Colors[0])
	path_line_to(&list, B, Colors[0])
	path_line_to(&list, C, Colors[0])
	points := [3]Vec2{A, B, C}
	path_gradient(&list, points_box(points[:]), Colors)
	path_fill_convex(&list)
}

// AddPolygonGradient appends a filled convex polygon fading across `Colors`, sampled over the
// box that encloses its points.
AddPolygonGradient :: proc(Points: []Vec2, #no_broadcast Colors: Gradient) {
	for p in Points do path_line_to(&list, p, Colors[0])
	path_gradient(&list, points_box(Points), Colors)
	path_fill_convex(&list)
}

// AddRegularPolygonGradient appends a filled regular polygon with `Sides` sides, fading across
// `Colors` over the box that encloses it.
AddRegularPolygonGradient :: proc(Center: Vec2, Sides: int, Radius: f32, #no_broadcast Colors: Gradient, Start: f32 = 0) {
	points: [MAX_POLYGON_SIDES]Vec2
	p := regular_polygon(points[:], Sides, Center, Radius, Start)
	if len(p) == 0 do return
	AddPolygonGradient(p, Colors)
}

// AddCircleFilled appends a filled circle.
AddCircleFilled :: proc(Center: Vec2, Radius: f32, Tint: Color, Segments: int = 0) {
	path_arc_to(&list, Center, Radius, 0, math.TAU, Tint, Segments)
	path_fill_convex(&list)
}

// AddCircleStroke appends a circle outline, `Thickness` pixels wide.
AddCircleStroke :: proc(Center: Vec2, Radius: f32, Tint: Color, Thickness: f32 = 1, Segments: int = 0) {
	path_arc_to(&list, Center, Radius, 0, math.TAU, Tint, Segments)
	path_stroke(&list, Tint, Thickness)
}

// AddArc appends an arc outline from `A0` to `A1` radians.
AddArc :: proc(Center: Vec2, Radius: f32, A0, A1: f32, Tint: Color, Thickness: f32 = 1, Segments: int = 0) {
	path_arc_to(&list, Center, Radius, A0, A1, Tint, Segments)
	path_stroke(&list, Tint, Thickness, Closed = false)
}

// AddTriangleFilled appends a filled triangle.
AddTriangleFilled :: proc(A, B, C: Vec2, Tint: Color) {
	path_line_to(&list, A, Tint)
	path_line_to(&list, B, Tint)
	path_line_to(&list, C, Tint)
	path_fill_convex(&list)
}

// AddTriangleStroke appends the outline of a triangle, `Thickness` pixels wide.
AddTriangleStroke :: proc(A, B, C: Vec2, Tint: Color, Thickness: f32 = 1) {
	path_line_to(&list, A, Tint)
	path_line_to(&list, B, Tint)
	path_line_to(&list, C, Tint)
	path_stroke(&list, Tint, Thickness)
}

// AddLine appends a line segment `Thickness` wide.
AddLine :: proc(A, B: Vec2, Tint: Color, Thickness: f32 = 1) {
	path_line_to(&list, A, Tint)
	path_line_to(&list, B, Tint)
	path_stroke(&list, Tint, Thickness, Closed = false)
}

// AddPolygonFilled appends a filled convex polygon.
AddPolygonFilled :: proc(Points: []Vec2, Tint: Color) {
	for p in Points do path_line_to(&list, p, Tint)
	path_fill_convex(&list)
}

// AddPolygonStroke appends the outline of a polygon through `Points`. Pass
// `Closed = false` to trace an open polyline instead.
AddPolygonStroke :: proc(Points: []Vec2, Tint: Color, Thickness: f32 = 1, Closed: bool = true) {
	for p in Points do path_line_to(&list, p, Tint)
	path_stroke(&list, Tint, Thickness, Closed)
}

// AddRegularPolygonFilled appends a filled regular polygon with `Sides` sides, starting
// at angle `Start` radians.
AddRegularPolygonFilled :: proc(Center: Vec2, Sides: int, Radius: f32, Tint: Color, Start: f32 = 0) {
	points: [MAX_POLYGON_SIDES]Vec2
	p := regular_polygon(points[:], Sides, Center, Radius, Start)
	if len(p) == 0 do return
	AddPolygonFilled(p, Tint)
}

// AddRegularPolygonStroke appends the outline of a regular polygon with `Sides` sides,
// `Thickness` pixels wide.
AddRegularPolygonStroke :: proc(
	Center: Vec2,
	Sides: int,
	Radius: f32,
	Tint: Color,
	Thickness: f32 = 1,
	Start: f32 = 0,
) {
	points: [MAX_POLYGON_SIDES]Vec2
	p := regular_polygon(points[:], Sides, Center, Radius, Start)
	if len(p) == 0 do return
	AddPolygonStroke(p, Tint, Thickness)
}

// AddImage appends a quad that samples the `UV0`..`UV1` region of `Texture` over `Rect`,
// tinted by `Tint`.
AddImage :: proc(
	Rect:    Rect,
	Texture: Texture,
	Tint:    Color,
	UV0:     Vec2 = {0, 0},
	UV1:     Vec2 = {1, 1},
) {
	previous := list.texture
	list.texture = Texture
	append_quad(&list, Rect.x, Rect.y, Rect.x + Rect.w, Rect.y + Rect.h, UV0, UV1, Tint)
	list.texture = previous
}

// AddImageGradient appends a quad that samples the `UV0`..`UV1` region of `Texture` over
// `Rect`, fading across `Colors`.
AddImageGradient :: proc(
	Rect:    Rect,
	Texture: Texture,
	#no_broadcast Colors: Gradient,
	UV0:     Vec2 = {0, 0},
	UV1:     Vec2 = {1, 1},
) {
	previous := list.texture
	list.texture = Texture
	append_quad_gradient(&list, Rect, UV0, UV1, Colors)
	list.texture = previous
}

// MAX_POLYGON_SIDES is the largest polygon the regular shape helpers build.
@(private="file")
MAX_POLYGON_SIDES :: 64

// ARC_SEGMENT_MAX caps how finely an arc is split, and ARC_ERROR is how far, in pixels, a chord
// may sit from the arc it approximates.
@(private="file")
ARC_SEGMENT_MAX :: 96

@(private="file")
ARC_ERROR :: 0.15

// path_gradient samples `Colors` at every point of the path, over `Box`.
@(private="file")
path_gradient :: proc(List: ^DrawList, Box: Rect, Colors: Gradient) {
	for &p in List.path {
		p.col = gradient_at(p.pos, Box, Colors[0], Colors[1], Colors[2], Colors[3])
	}
}

// points_box returns the smallest rect that encloses `Points`.
@(private="file")
points_box :: proc(Points: []Vec2) -> Rect {
	if len(Points) == 0 do return {}
	lo, hi := Points[0], Points[0]
	for p in Points[1:] {
		lo = {min(lo.x, p.x), min(lo.y, p.y)}
		hi = {max(hi.x, p.x), max(hi.y, p.y)}
	}
	return {lo.x, lo.y, hi.x - lo.x, hi.y - lo.y}
}

// path_line_to appends `P` to the path, carrying `Tint`.
@(private="file")
path_line_to :: proc(List: ^DrawList, P: Vec2, Tint: Color) {
	append(&List.path, PathPoint{pos = P, col = Tint})
}

// path_arc_to appends the points of an arc around `Center`, from `A0` to `A1` radians.
// `Segments` of zero picks the fewest points that hold the arc within ARC_ERROR pixels.
@(private="file")
path_arc_to :: proc(List: ^DrawList, Center: Vec2, Radius: f32, A0, A1: f32, Tint: Color, Segments: int = 0) {
	if Radius <= 0 do return

	n := Segments
	if n <= 0 {
		// A chord leaves a sagitta of radius * (1 - cos(step / 2)), so the step that keeps it at
		// the error is 2 * acos(1 - error / radius).
		pixels := Radius / max(List.fringe, 0.0001)
		n = 2
		if pixels > ARC_ERROR {
			step := 2 * math.acos(1 - ARC_ERROR / pixels)
			n = clamp(int(math.ceil(abs(A1 - A0) / step)), 2, ARC_SEGMENT_MAX)
		}
	}

	// Step by rotating the radius vector, so the whole arc costs two sines and two cosines.
	step := (A1 - A0) / f32(n)
	c, s := math.cos(step), math.sin(step)
	x, y := math.cos(A0) * Radius, math.sin(A0) * Radius

	// A full turn ends where it starts, so its last point would duplicate the first and leave the
	// seam between two normals. The path closes implicitly instead, as every closed path does.
	count := n + 1
	if abs(A1 - A0) >= math.TAU do count = n

	reserve(&List.path, len(List.path) + count)
	for _ in 0 ..< count {
		append(&List.path, PathPoint{pos = {Center.x + x, Center.y + y}, col = Tint})
		x, y = x * c - y * s, x * s + y * c
	}
}

// path_corner appends an arc when the corner rounds, or the corner point itself when it
// does not.
@(private="file")
path_corner :: proc(List: ^DrawList, Center, Corner: Vec2, Radius: f32, A0, A1: f32, Tint: Color) {
	if Radius > 0 {
		path_arc_to(List, Center, Radius, A0, A1, Tint)
	} else {
		path_line_to(List, Corner, Tint)
	}
}

// path_rect appends a rectangle, rounding each corner by its own radius.
@(private="file")
path_rect :: proc(List: ^DrawList, Rect: Rect, CornerRadius: CornerRadius, Tint: Color) {
	limit := min(Rect.w, Rect.h) / 2
	tl := clamp(CornerRadius.TopLeft, 0, limit)
	tr := clamp(CornerRadius.TopRight, 0, limit)
	br := clamp(CornerRadius.BottomRight, 0, limit)
	bl := clamp(CornerRadius.BottomLeft, 0, limit)

	x0, y0 := Rect.x, Rect.y
	x1, y1 := Rect.x + Rect.w, Rect.y + Rect.h
	half_pi: f32 = math.PI / 2

	path_corner(List, {x0 + tl, y0 + tl}, {x0, y0}, tl, half_pi * 2, half_pi * 3, Tint)
	path_corner(List, {x1 - tr, y0 + tr}, {x1, y0}, tr, half_pi * 3, half_pi * 4, Tint)
	path_corner(List, {x1 - br, y1 - br}, {x1, y1}, br, 0, half_pi, Tint)
	path_corner(List, {x0 + bl, y1 - bl}, {x0, y1}, bl, half_pi, half_pi * 2, Tint)
}

// MITER_LIMIT caps stroke joins, FILL_MITER_LIMIT caps fill antialias fringes on sharp tips,
// and MITER_MIN keeps the miter division finite on doubled-back edges.
@(private="file")
MITER_LIMIT :: 2.5

@(private="file")
FILL_MITER_LIMIT :: 2.2

@(private="file")
MITER_MIN :: 0.0001

// EDGE_MIN is the shortest edge whose direction carries meaning. Below it the two points are the seam
// between two tessellated arcs, where the direction is noise, so the edge contributes no normal.
@(private="file")
EDGE_MIN :: 0.0001

// edge_normal returns the outward unit normal of the edge from `A` to `B`, for a path that winds
// clockwise on a y-down screen. It is zero when the edge is shorter than EDGE_MIN, which keeps a
// degenerate edge from feeding a NaN into the path.
@(private="file")
edge_normal :: #force_inline proc(A, B: Vec2) -> Vec2 {
	d := B - A
	length := math.sqrt(d.x * d.x + d.y * d.y)
	if length <= EDGE_MIN do return {}
	return {d.y / length, -d.x / length}
}

// path_signed_area returns twice the signed area of `List.path` on a y-down screen (positive CW).
@(private="file")
path_signed_area :: proc(List: ^DrawList) -> f32 {
	n := len(List.path)
	area: f32
	for i in 0 ..< n {
		a := List.path[i].pos
		b := List.path[(i + 1) % n].pos
		area += (b.x - a.x) * (b.y + a.y)
	}
	return -area
}

// path_ensure_cw flips a counter-clockwise convex path to clockwise (y-down) so outward antialias
// fringes and triangle winding are always consistent regardless of caller point order.
@(private="file")
path_ensure_cw :: proc(List: ^DrawList) -> bool {
	area := path_signed_area(List)
	if abs(area) <= 1e-6 do return false
	if area < 0 {
		n := len(List.path)
		for i in 0 ..< n / 2 {
			List.path[i], List.path[n - 1 - i] = List.path[n - 1 - i], List.path[i]
		}
	}
	return true
}

// path_miter_normals fills `offsets` with the outward normal of every point, so a stroke edge and
// a fill rim offset the path once instead of per edge. A sharp corner clamps the miter, so it
// never spikes out of the shape.
@(private="file")
path_miter_normals :: proc(List: ^DrawList, Closed: bool, Limit: f32 = MITER_LIMIT) {
	n := len(List.path)
	clear(&List.offsets)
	reserve(&List.offsets, n)

	for i in 0 ..< n {
		prev := (i - 1 + n) % n
		next := (i + 1) % n

		first_edge := Closed || i > 0
		last_edge := Closed || i < n - 1

		n_in, n_out: Vec2
		if first_edge do n_in = edge_normal(List.path[prev].pos, List.path[i].pos)
		if last_edge do n_out = edge_normal(List.path[i].pos, List.path[next].pos)
		if !first_edge do n_in = n_out
		if !last_edge do n_out = n_in

		s := n_in + n_out
		d := 1 + n_in.x * n_out.x + n_in.y * n_out.y
		if d < MITER_MIN do d = MITER_MIN
		m := s / d

		length := math.sqrt(m.x * m.x + m.y * m.y)
		if length > Limit do m = m * (Limit / length)
		append(&List.offsets, m)
	}
}

// quad_indices appends the two triangles of a quad from its four corners in order.
@(private="file")
quad_indices :: #force_inline proc(List: ^DrawList, A, B, C, D: u32) {
	append(&List.indices, A, B, C, A, C, D)
}

// path_dedup removes consecutive coincident points (such as two quarter-arcs meeting on a pill)
// so every remaining edge has a valid direction and never folds a miter or antialias fringe.
@(private="file")
path_dedup :: proc(List: ^DrawList, Closed: bool) {
	n := len(List.path)
	if n < 2 do return

	eps_sq :: EDGE_MIN * EDGE_MIN
	out := 1
	for i in 1 ..< n {
		d := List.path[i].pos - List.path[out - 1].pos
		if d.x * d.x + d.y * d.y > eps_sq {
			List.path[out] = List.path[i]
			out += 1
		}
	}
	if Closed {
		for out > 1 {
			d := List.path[out - 1].pos - List.path[0].pos
			if d.x * d.x + d.y * d.y <= eps_sq {
				out -= 1
			} else {
				break
			}
		}
	}
	resize(&List.path, out)
}

// path_fill_convex fills the path as a fan from its first point, then clears it. The path must
// be convex. With antialiasing on, a ring of transparent vertices wraps the fill, so the edge
// blends instead of stair-stepping and neighbouring fills still meet with no seam.
@(private="file")
path_fill_convex :: proc(List: ^DrawList) {
	path_dedup(List, true)
	n := len(List.path)
	if n < 3 || !path_ensure_cw(List) {
		clear(&List.path)
		return
	}

	uv := use_atlas(List)
	start := len(List.indices)
	base := u32(len(List.vertices))
	feather: f32
	if List.antialias do feather = List.fringe

	if feather <= 0 {
		reserve(&List.vertices, len(List.vertices) + n)
		reserve(&List.indices, len(List.indices) + (n - 2) * 3)

		for p in List.path do append(&List.vertices, Vertex{Pos = p.pos, UV = uv, Color = p.col})
		for i in 1 ..< n - 1 {
			append(&List.indices, base, base + u32(i), base + u32(i + 1))
		}
	} else {
		path_miter_normals(List, true, FILL_MITER_LIMIT)
		reserve(&List.vertices, len(List.vertices) + n * 2)
		reserve(&List.indices, len(List.indices) + (n - 2) * 3 + n * 6)

		// The rim grows outward, so the fill keeps its declared size and two fills that share an
		// edge leave no background showing through the seam.
		for p in List.path {
			append(&List.vertices, Vertex{Pos = p.pos, UV = uv, Color = p.col})
		}
		for p, i in List.path {
			edge := p.col
			edge.a = 0
			append(&List.vertices, Vertex{Pos = p.pos + List.offsets[i] * feather, UV = uv, Color = edge})
		}

		outer := base + u32(n)
		for i in 1 ..< n - 1 {
			append(&List.indices, base, base + u32(i), base + u32(i + 1))
		}
		for i in 0 ..< n {
			j := u32((i + 1) % n)
			quad_indices(List, base + u32(i), outer + u32(i), outer + j, base + j)
		}
	}

	mesh_command(List, u32(len(List.indices) - start))
	clear(&List.path)
}

// path_stroke traces the path as a band `Thickness` wide, then clears it. Keeping `half = Thickness / 2`
// and a full 1px antialias ramp (`outer = half + feather`) preserves constant peak brightness and
// uniform visual weight across horizontal, vertical, fractional and curved segments alike.
@(private="file")
path_stroke :: proc(List: ^DrawList, Tint: Color, Thickness: f32 = 1, Closed: bool = true) {
	path_dedup(List, Closed)
	n := len(List.path)
	if n < 2 || Thickness <= 0 {
		clear(&List.path)
		return
	}

	uv := use_atlas(List)
	feather := List.fringe if List.antialias else 0
	core := Tint
	half := Thickness * 0.5
	if feather > 0 && Thickness < feather {
		core.a = u8(clamp(f32(Tint.a) * (Thickness / feather) + 0.5, 0, 255))
		half = 0
	}
	outer := half + feather

	path_miter_normals(List, Closed)

	start := len(List.indices)
	base := u32(len(List.vertices))
	edges := n if Closed else n - 1

	if feather <= 0 {
		reserve(&List.vertices, len(List.vertices) + n * 2)
		reserve(&List.indices, len(List.indices) + edges * 6)

		for p, i in List.path {
			m := List.offsets[i]
			append(&List.vertices, Vertex{Pos = p.pos + m * half, UV = uv, Color = core})
			append(&List.vertices, Vertex{Pos = p.pos - m * half, UV = uv, Color = core})
		}
		for i in 0 ..< edges {
			j := (i + 1) % n
			a := base + u32(i * 2)
			b := base + u32(j * 2)
			quad_indices(List, a, a + 1, b + 1, b)
		}
	} else if half <= 0 {
		// Sub-pixel hairline (< 1px): 3 vertices per point (outer, center, outer).
		faded := core
		faded.a = 0

		extra_verts := 6 if !Closed else 0
		extra_indices := 24 if !Closed else 0
		reserve(&List.vertices, len(List.vertices) + n * 3 + extra_verts)
		reserve(&List.indices, len(List.indices) + edges * 12 + extra_indices)

		for p, i in List.path {
			m := List.offsets[i]
			append(&List.vertices, Vertex{Pos = p.pos + m * outer, UV = uv, Color = faded})
			append(&List.vertices, Vertex{Pos = p.pos, UV = uv, Color = core})
			append(&List.vertices, Vertex{Pos = p.pos - m * outer, UV = uv, Color = faded})
		}
		for i in 0 ..< edges {
			j := (i + 1) % n
			a := base + u32(i * 3)
			b := base + u32(j * 3)
			quad_indices(List, a, a + 1, b + 1, b)
			quad_indices(List, a + 1, a + 2, b + 2, b + 1)
		}
		if !Closed {
			stroke_cap_thin(List, base, List.path[0].pos, List.path[0].pos - List.path[1].pos, List.offsets[0], outer, feather, uv, faded, false)
			stroke_cap_thin(List, base + u32((n - 1) * 3), List.path[n - 1].pos, List.path[n - 1].pos - List.path[n - 2].pos, List.offsets[n - 1], outer, feather, uv, faded, true)
		}
	} else {
		faded := core
		faded.a = 0

		extra_verts := 8 if !Closed else 0
		extra_indices := 36 if !Closed else 0
		reserve(&List.vertices, len(List.vertices) + n * 4 + extra_verts)
		reserve(&List.indices, len(List.indices) + edges * 18 + extra_indices)

		for p, i in List.path {
			m := List.offsets[i]
			append(&List.vertices, Vertex{Pos = p.pos + m * outer, UV = uv, Color = faded})
			append(&List.vertices, Vertex{Pos = p.pos + m * half, UV = uv, Color = core})
			append(&List.vertices, Vertex{Pos = p.pos - m * half, UV = uv, Color = core})
			append(&List.vertices, Vertex{Pos = p.pos - m * outer, UV = uv, Color = faded})
		}
		for i in 0 ..< edges {
			j := (i + 1) % n
			a := base + u32(i * 4)
			b := base + u32(j * 4)
			quad_indices(List, a, a + 1, b + 1, b)
			quad_indices(List, a + 1, a + 2, b + 2, b + 1)
			quad_indices(List, a + 2, a + 3, b + 3, b + 2)
		}
		if !Closed {
			stroke_cap(List, base, List.path[0].pos, List.path[0].pos - List.path[1].pos, List.offsets[0], half, outer, feather, uv, faded, false)
			stroke_cap(List, base + u32((n - 1) * 4), List.path[n - 1].pos, List.path[n - 1].pos - List.path[n - 2].pos, List.offsets[n - 1], half, outer, feather, uv, faded, true)
		}
	}

	if count := len(List.indices) - start; count > 0 do mesh_command(List, u32(count))
	clear(&List.path)
}

// stroke_cap_thin appends the 1px antialias fringe past one open end of a 3-vertex thin stroke.
@(private="file")
stroke_cap_thin :: proc(List: ^DrawList, EdgeBase: u32, Pos, OutDir, Miter: Vec2, Outer, Feather: f32, UV: Vec2, Faded: Color, Forward: bool) {
	length := math.sqrt(OutDir.x * OutDir.x + OutDir.y * OutDir.y)
	if length <= EDGE_MIN do return
	dir := (OutDir / length) * Feather

	cap := u32(len(List.vertices))
	append(&List.vertices, Vertex{Pos = Pos + Miter * Outer + dir, UV = UV, Color = Faded})
	append(&List.vertices, Vertex{Pos = Pos + dir, UV = UV, Color = Faded})
	append(&List.vertices, Vertex{Pos = Pos - Miter * Outer + dir, UV = UV, Color = Faded})

	a, b := EdgeBase, cap
	if !Forward do a, b = b, a
	quad_indices(List, a, a + 1, b + 1, b)
	quad_indices(List, a + 1, a + 2, b + 2, b + 1)
}

// stroke_cap appends the 1px antialias fringe past one open end of a stroke.
@(private="file")
stroke_cap :: proc(List: ^DrawList, EdgeBase: u32, Pos, OutDir, Miter: Vec2, Half, Outer, Feather: f32, UV: Vec2, Faded: Color, Forward: bool) {
	length := math.sqrt(OutDir.x * OutDir.x + OutDir.y * OutDir.y)
	if length <= EDGE_MIN do return
	dir := (OutDir / length) * Feather

	cap := u32(len(List.vertices))
	append(&List.vertices, Vertex{Pos = Pos + Miter * Outer + dir, UV = UV, Color = Faded})
	append(&List.vertices, Vertex{Pos = Pos + Miter * Half + dir, UV = UV, Color = Faded})
	append(&List.vertices, Vertex{Pos = Pos - Miter * Half + dir, UV = UV, Color = Faded})
	append(&List.vertices, Vertex{Pos = Pos - Miter * Outer + dir, UV = UV, Color = Faded})

	a, b := EdgeBase, cap
	if !Forward do a, b = b, a
	quad_indices(List, a, a + 1, b + 1, b)
	quad_indices(List, a + 1, a + 2, b + 2, b + 1)
	quad_indices(List, a + 2, a + 3, b + 3, b + 2)
}

// regular_polygon fills `out` with the vertices of a regular polygon of `Sides` sides and
// returns the slice it filled, or nothing when `Sides` is below three.
@(private="file")
regular_polygon :: proc(out: []Vec2, Sides: int, Center: Vec2, Radius: f32, Start: f32) -> []Vec2 {
	if Sides < 3 do return nil
	n := min(Sides, MAX_POLYGON_SIDES)

	step := math.TAU / f32(n)
	for _, i in out[:n] {
		angle := Start + f32(i) * step
		out[i] = {Center.x + math.cos(angle) * Radius, Center.y + math.sin(angle) * Radius}
	}
	return out[:n]
}

// use_atlas points the list at the atlas and returns the coordinate of its white texel, so
// a solid fill shares the batch with the text around it.
@(private="file")
use_atlas :: #force_inline proc(List: ^DrawList) -> Vec2 {
	List.texture = atlas_texture
	return {0.5 / f32(font_ctx.width), 0.5 / f32(font_ctx.height)}
}

// append_quad writes four vertices and six indices for a textured quad, and closes its own
// command.
@(private)
append_quad :: proc(List: ^DrawList, X0, Y0, X1, Y1: f32, UV0, UV1: Vec2, Tint: Color) {
	vtx := u32(len(List.vertices))

	append(&List.vertices, Vertex{Pos = {X0, Y0}, UV = {UV0.x, UV0.y}, Color = Tint})
	append(&List.vertices, Vertex{Pos = {X1, Y0}, UV = {UV1.x, UV0.y}, Color = Tint})
	append(&List.vertices, Vertex{Pos = {X1, Y1}, UV = {UV1.x, UV1.y}, Color = Tint})
	append(&List.vertices, Vertex{Pos = {X0, Y1}, UV = {UV0.x, UV1.y}, Color = Tint})

	append(&List.indices, vtx + 0)
	append(&List.indices, vtx + 1)
	append(&List.indices, vtx + 2)
	append(&List.indices, vtx + 0)
	append(&List.indices, vtx + 2)
	append(&List.indices, vtx + 3)

	mesh_command(List, 6)
}

// append_quad_gradient writes four vertices and six indices for a textured quad, one corner
// color each, and closes its own command.
@(private="file")
append_quad_gradient :: proc(List: ^DrawList, Rect: Rect, UV0, UV1: Vec2, Colors: Gradient) {
	vtx := u32(len(List.vertices))
	x0, y0 := Rect.x, Rect.y
	x1, y1 := Rect.x + Rect.w, Rect.y + Rect.h

	append(&List.vertices, Vertex{Pos = {x0, y0}, UV = {UV0.x, UV0.y}, Color = Colors[0]})
	append(&List.vertices, Vertex{Pos = {x1, y0}, UV = {UV1.x, UV0.y}, Color = Colors[1]})
	append(&List.vertices, Vertex{Pos = {x1, y1}, UV = {UV1.x, UV1.y}, Color = Colors[2]})
	append(&List.vertices, Vertex{Pos = {x0, y1}, UV = {UV0.x, UV1.y}, Color = Colors[3]})

	append(&List.indices, vtx + 0)
	append(&List.indices, vtx + 1)
	append(&List.indices, vtx + 2)
	append(&List.indices, vtx + 0)
	append(&List.indices, vtx + 2)
	append(&List.indices, vtx + 3)

	mesh_command(List, 6)
}

// draw_build walks the flow tree in paint order, then the floating layer in declaration order,
// so a floating node paints over everything and the last one sits on top. The focus ring paints
// last of all, since it sits outside its element and a later sibling would otherwise cover it.
@(private)
draw_build :: proc() {
	draw_node(0)
	for &f in state.floats do draw_node(f.node)

	if state.focus_id != 0 {
		if i := node_of(state.focus_id); i != NO_NODE do draw_focus(i)
	}
}

// fit_image returns the rect and the UV range an image draws with inside `Target`. Stretch
// uses the whole target, Contain centers the source inside it, and Cover crops the source
// to the target's aspect ratio.
@(private="file")
fit_image :: proc(Target: Rect, Source: Vec2, Fit: ImageFit) -> (rect: Rect, uv0, uv1: Vec2) {
	size := Vec2{Target.w, Target.h}
	drawn := size
	uv1 = {1, 1}

	if Source.x > 0 && Source.y > 0 {
		#partial switch Fit {
		case .Contain: {
			scales := size / Source
			drawn = Source * min(scales.x, scales.y)
		}
		case .Cover: {
			scales := size / Source
			visible := size / max(scales.x, scales.y)
			uv0 = (Source - visible) / 2 / Source
			uv1 = uv0 + visible / Source
		}
		}
	}

	at := Vec2{Target.x, Target.y} + (size - drawn) / 2
	return {at.x, at.y, drawn.x, drawn.y}, uv0, uv1
}

// draw_background paints `Value` over `Rect`, skipping it when fully transparent. A gradient
// goes top left, top right, bottom right, bottom left, as `Gradient` documents.
//
// `Border` is the thickness of the border the box draws over it. The fill stops there instead of at
// the outer edge, so the border is the only thing in the strip it takes, and a rounded corner keeps
// the radius one border deep, which is what makes the band and the fill share one arc.
@(private="file")
draw_background :: proc(Rect: Rect, Value: Background, CornerRadius: CornerRadius, Border: Edges) {
	inner, corners := background_box(Rect, CornerRadius, Border)
	switch f in Value {
	case Color:
		if f.a != 0 do AddRectFilled(inner, f, corners)
	case Gradient: {
		if f[0].a != 0 || f[1].a != 0 || f[2].a != 0 || f[3].a != 0 {
			AddRectGradient(inner, f, corners)
		}
	}
	}
}

// background_box returns the rect a fill covers and the radius each of its corners has, once the border
// is taken out of it. A side with no border keeps the outer edge and the full radius there.
//
// A corner between two sides of different thickness would need an ellipse to sit exactly inside the
// band, and `CornerRadius` is one radius per corner, so the radius shrinks by the thinner of the two
// sides. That keeps the fill inside the band and leaves the corner slightly squarer, which the band
// covers.
@(private="file")
background_box :: proc(Box: Rect, Corners: CornerRadius, Border: Edges) -> (Rect, CornerRadius) {
	if Border.Left <= 0 && Border.Right <= 0 && Border.Top <= 0 && Border.Bottom <= 0 {
		return Box, Corners
	}

	inner := Rect{
		Box.x + Border.Left,
		Box.y + Border.Top,
		max(Box.w - Border.Left - Border.Right, 0),
		max(Box.h - Border.Top - Border.Bottom, 0),
	}
	limit := min(inner.w, inner.h) / 2
	return inner, {
		TopLeft     = clamp(Corners.TopLeft - min(Border.Left, Border.Top), 0, limit),
		TopRight    = clamp(Corners.TopRight - min(Border.Right, Border.Top), 0, limit),
		BottomRight = clamp(Corners.BottomRight - min(Border.Right, Border.Bottom), 0, limit),
		BottomLeft  = clamp(Corners.BottomLeft - min(Border.Left, Border.Bottom), 0, limit),
	}
}

// BorderSide is one side of a box border.
@(private="file")
BorderSide :: enum u8 { Top, Right, Bottom, Left }

// border_arc appends one corner arc. A square corner appends the corner point itself, so a side that
// runs into it keeps its shape.
@(private="file")
border_arc :: proc(Center, Corner: Vec2, Radius, A0, A1: f32, Tint: Color) {
	if Radius > MITER_MIN {
		path_arc_to(&list, Center, Radius, A0, A1, Tint)
	} else {
		path_line_to(&list, Corner, Tint)
	}
}

// border_side strokes one side of a rounded border. The side follows the corner arcs and stops at the
// middle of each corner, where the next side picks it up, so together they trace the whole outline.
//
// A side takes the whole of a corner when the neighbouring side has no border of its own. Splitting a
// corner at its diagonal only works when the other half is drawn by that neighbour; on its own, half an
// arc just stops in midair and the corner reads as cut.
//
// The band is centered half a thickness inside the edge of `Rect`: its outer edge lands on the edge and
// its inner edge one thickness in, which is the strip the layout took from the content.
@(private="file")
border_side :: proc(Side: BorderSide, Rect: Rect, CornerRadius: CornerRadius, Width: Edges, Tint: Color) {
	Thickness := Width.Top if Side == .Top else Width.Bottom if Side == .Bottom else Width.Left if Side == .Left else Width.Right
	half := Thickness / 2
	x0, y0 := Rect.x + half, Rect.y + half
	x1, y1 := Rect.x + Rect.w - half, Rect.y + Rect.h - half
	limit := max(min(Rect.w, Rect.h) / 2, 0)

	tl := clamp(CornerRadius.TopLeft - half, 0, limit)
	tr := clamp(CornerRadius.TopRight - half, 0, limit)
	br := clamp(CornerRadius.BottomRight - half, 0, limit)
	bl := clamp(CornerRadius.BottomLeft - half, 0, limit)

	corner_tl := Vec2{x0, y0}
	corner_tr := Vec2{x1, y0}
	corner_br := Vec2{x1, y1}
	corner_bl := Vec2{x0, y1}

	center_tl := Vec2{x0 + tl, y0 + tl}
	center_tr := Vec2{x1 - tr, y0 + tr}
	center_br := Vec2{x1 - br, y1 - br}
	center_bl := Vec2{x0 + bl, y1 - bl}

	// Angles run clockwise from +X, so an arc goes from one edge of the rect to the next. A corner spans a
	// quarter of a circle: the top side takes the segment that ends at the top-left corner (180 to 270
	// degrees) and the one that starts at the top-right (270 to 360). When the neighbouring side paints
	// nothing, the side takes the whole quarter instead of half of it, because no other band will finish it.
	half_pi: f32 = math.PI / 2
	quarter := half_pi / 2

	switch Side {
	case .Top:
		border_arc(center_tl, corner_tl, tl, half_pi * 3 - (quarter if Width.Left > 0 else quarter * 2), half_pi * 3, Tint)
		border_arc(center_tr, corner_tr, tr, half_pi * 3, half_pi * 3 + (quarter if Width.Right > 0 else quarter * 2), Tint)
	case .Right:
		border_arc(center_tr, corner_tr, tr, half_pi * 3 + (quarter if Width.Top > 0 else quarter * 2), half_pi * 4, Tint)
		border_arc(center_br, corner_br, br, 0, (quarter if Width.Bottom > 0 else quarter * 2), Tint)
	case .Bottom:
		border_arc(center_br, corner_br, br, quarter, half_pi, Tint)
		border_arc(center_bl, corner_bl, bl, half_pi, half_pi + (quarter if Width.Left > 0 else quarter * 2), Tint)
	case .Left:
		border_arc(center_bl, corner_bl, bl, half_pi + (quarter if Width.Bottom > 0 else quarter * 2), half_pi * 2, Tint)
		border_arc(center_tl, corner_tl, tl, half_pi * 3 - (quarter if Width.Top > 0 else quarter * 2), half_pi * 3, Tint)
	}

	path_stroke(&list, Tint, Thickness, Closed = false)
}

// draw_border outlines `Rect` with `Width` in `Color`, and returns when every side is zero.
// Equal sides keep the corner radius through one stroke; a side that differs follows the corner arcs
// on its own, so a divider or a single-sided underline still bends around the radius.
@(private="file")
draw_border :: proc(Rect: Rect, Color: Color, Width: Edges, CornerRadius: CornerRadius) {
	w := Width

	if w.Left == w.Right && w.Top == w.Bottom && w.Left == w.Top {
		if w.Left > 0 {
			half := w.Left * 0.5
			inset := Rect
			inset.x += half
			inset.y += half
			inset.w = max(inset.w - w.Left, 0)
			inset.h = max(inset.h - w.Left, 0)
			limit := min(inset.w, inset.h) * 0.5
			cr := CornerRadius
			cr.TopLeft     = clamp(cr.TopLeft - half, 0, limit)
			cr.TopRight    = clamp(cr.TopRight - half, 0, limit)
			cr.BottomRight = clamp(cr.BottomRight - half, 0, limit)
			cr.BottomLeft  = clamp(cr.BottomLeft - half, 0, limit)
			AddRectStroke(inset, Color, w.Left, cr)
		}
		return
	}

	if w.Top > 0 do border_side(.Top, Rect, CornerRadius, w, Color)
	if w.Bottom > 0 do border_side(.Bottom, Rect, CornerRadius, w, Color)
	if w.Left > 0 do border_side(.Left, Rect, CornerRadius, w, Color)
	if w.Right > 0 do border_side(.Right, Rect, CornerRadius, w, Color)
}

// transform_pivot returns the origin point in layout coordinates for `Rect` and normalized `Origin`.
@(private="file")
transform_pivot :: #force_inline proc "contextless" (R: Rect, Origin: Vec2) -> Vec2 {
	return {R.x + R.w * Origin.x, R.y + R.h * Origin.y}
}

// transform_rect maps `R` through `Scale` around `Pivot` and `Offset`.
@(private="file")
transform_rect :: #force_inline proc "contextless" (R: Rect, Pivot, Scale, Offset: Vec2) -> Rect {
	p0 := Pivot + (Vec2{R.x, R.y} - Pivot) * Scale + Offset
	p1 := Pivot + (Vec2{R.x + R.w, R.y + R.h} - Pivot) * Scale + Offset
	x0, x1 := min(p0.x, p1.x), max(p0.x, p1.x)
	y0, y1 := min(p0.y, p1.y), max(p0.y, p1.y)
	return {x0, y0, x1 - x0, y1 - y0}
}

// apply_node_transform applies a node's paint-only transform to the vertices and inner clip rects
// emitted by its subtree.
@(private="file")
apply_node_transform :: proc(VtxStart, CmdStart: int, ParentClip: Rect, Pivot: Vec2, Tr: NodeTransform) {
	has_geom := Tr.offset != {} || Tr.scale != {1, 1}
	has_fade := Tr.opacity < 0.9999

	if has_geom || has_fade {
		for &v in list.vertices[VtxStart:] {
			if has_geom {
				v.Pos = Pivot + (v.Pos - Pivot) * Tr.scale + Tr.offset
			}
			if has_fade {
				v.Color.a = u8(f32(v.Color.a) * Tr.opacity + 0.5)
			}
		}
	}

	if has_geom {
		for &cmd in list.commands[CmdStart:] {
			if cmd.Clip != ParentClip {
				cmd.Clip = RectIntersect(transform_rect(cmd.Clip, Pivot, Tr.scale, Tr.offset), ParentClip)
			}
		}
	}
}

// draw_focus outlines node `i` when it owns the keyboard focus. The ring sits outside the rect, so
// it never takes layout space and focusing an element never reflows what is inside it.
@(private="file")
draw_focus :: proc(i: u32) #no_bounds_check {
	n := &state.nodes[i]
	if !FocusVisible() || n.id != state.focus_id || !n.config.Focusable do return
	if focus_style.Width <= 0 || focus_style.Color.a == 0 do return

	t := Animate(f32(1), 0.16, .OutCubic, From = f32(0), Element = n.id)
	grow := focus_style.Gap + focus_style.Width + (1 - t) * 3
	ring := Rect{n.rect.x - grow, n.rect.y - grow, n.rect.w + grow * 2, n.rect.h + grow * 2}

	tr, has_tr := transform_of(n)
	if has_tr && tr.opacity <= 0.001 do return

	vis := transform_rect(ring, transform_pivot(n.rect, tr.origin), tr.scale, tr.offset) if has_tr else ring
	if !RectOverlaps(vis, list.clip) do return

	corners := n.style.CornerRadius
	corners.TopLeft += grow
	corners.TopRight += grow
	corners.BottomRight += grow
	corners.BottomLeft += grow

	color := focus_style.Color
	color.a = u8(f32(color.a) * clamp(t, 0, 1) + 0.5)

	vtx_start := len(list.vertices)
	cmd_start := len(list.commands)
	parent_clip := list.clip
	AddRectStroke(ring, color, focus_style.Width, corners)

	if has_tr {
		apply_node_transform(vtx_start, cmd_start, parent_clip, transform_pivot(n.rect, tr.origin), tr)
	}
}

// draw_node emits node i and then its subtree. A node that clips pushes its inner rect
// before its content and children, so everything inside is cut to it.
@(private="file")
draw_node :: proc(i: u32) #no_bounds_check {
	n := &state.nodes[i]

	tr, has_tr := transform_of(n)
	if has_tr && tr.opacity <= 0.001 do return

	vtx_start := len(list.vertices)
	cmd_start := len(list.commands)
	parent_clip := list.clip

	// One test decides whether the element paints at all. The border is centered on the
	// edge, so half of the widest side sits outside the rect, and a shadow may extend farther.
	b := n.style.BorderWidth
	bw := max(b.Left, b.Right, b.Top, b.Bottom) / 2
	vis_rect := Rect{n.rect.x - bw, n.rect.y - bw, n.rect.w + bw * 2, n.rect.h + bw * 2}
	if s := n.style.Shadow; s.Color.a > 0 {
		pad := s.Spread + max(s.Blur, 0) * 0.5
		sr := Rect{
			x = n.rect.x + s.Offset.x - pad,
			y = n.rect.y + s.Offset.y - pad,
			w = max(n.rect.w + pad * 2, 0),
			h = max(n.rect.h + pad * 2, 0),
		}
		if sr.w > 0 && sr.h > 0 {
			x0, y0 := min(vis_rect.x, sr.x), min(vis_rect.y, sr.y)
			x1, y1 := max(vis_rect.x + vis_rect.w, sr.x + sr.w), max(vis_rect.y + vis_rect.h, sr.y + sr.h)
			vis_rect = {x0, y0, x1 - x0, y1 - y0}
		}
	}
	if has_tr {
		vis_rect = transform_rect(vis_rect, transform_pivot(n.rect, tr.origin), tr.scale, tr.offset)
	}
	visible := RectOverlaps(vis_rect, list.clip)
	corners := n.style.CornerRadius

	if visible {
		if n.style.Shadow.Color.a > 0 {
			AddRectShadow(n.rect, n.style.Shadow, corners)
		}
		draw_background(n.rect, n.style.Background, corners, n.style.BorderWidth)
		draw_border(n.rect, n.style.BorderColor, n.style.BorderWidth, corners)
	}

	n.clip = list.clip

	clip := n.config.Clip || scrolls(n, .Vertical) || scrolls(n, .Horizontal)
	if clip do PushClipRect(inner_rect(n, n.rect, n.strips))

	switch n.content_kind {
	case .None:
	case .Text: {
		content := &state.texts[n.content_idx]
		text_lines := content.lines
		if len(text_lines) == 0 do break

		inner := inner_rect(n, n.rect, n.strips)
		painted := Rect{inner.x, inner.y, max(inner.w, n.content_size.x), max(inner.h, n.content_size.y)}
		if !RectOverlaps(painted, list.clip) do break

		// A leaf paints inside its own box. Text that overflows either axis is clipped to the box
		// instead of painting over neighboring elements.
		overflow := n.content_size.x > inner.w + 0.5 || n.content_size.y > inner.h + 0.5
		if overflow do PushClipRect(inner)
		defer if overflow do PopClipRect()

		line_height := n.content_size.y / f32(len(text_lines))
		top := inner.y
		if inner.h > n.content_size.y {
			#partial switch content.valign {
			case .Center: top += (inner.h - n.content_size.y) / 2
			case .Bottom: top += inner.h - n.content_size.y
			}
		}

		for line, index in text_lines {
			x := inner.x
			extra: f32
			width := line.Width
			#partial switch content.align {
			case .Center:
				x += max((inner.w - line.Width) / 2, 0)
			case .Right:
				x += max(inner.w - line.Width, 0)
			case .Justify: {
				source := content.text
				if !line.Truncated && line.Width < inner.w && line.End < u32(len(source)) && source[line.End] != '\n' {
					spaces := 0
					for c in source[line.Start:line.End] {
						switch c {
						case ' ':  spaces += 1
						case '\t': spaces += TAB_SIZE
						}
					}
					if spaces > 0 {
						extra = (inner.w - line.Width) / f32(spaces)
						width = inner.w
					}
				}
			}
			}

			y := top + line_height * f32(index)
			if !RectOverlaps({x, y, width, line_height}, list.clip) do continue

			add_text_run(
				&list,
				{x, y},
				content.text[line.Start:line.End],
				content.color,
				content.font,
				content.size,
				extra,
			)

			if line.Truncated && content.ellipsis {
				tail := MeasureText(ELLIPSIS, content.font, content.size).x
				add_text_run(&list, {x + width - tail, y}, ELLIPSIS, content.color, content.font, content.size)
			}
		}
	}
	case .Image: {
		content := &state.images[n.content_idx]
		inner := inner_rect(n, n.rect, n.strips)
		if !RectOverlaps(inner, list.clip) do break

		rect, uv0, uv1 := fit_image(inner, {content.handle.Width, content.handle.Height}, content.fit)
		AddImage(rect, content.handle, content.tint, uv0, uv1)
	}
	case .Custom: {
		content := &state.customs[n.content_idx]
		if visible {
			user: rawptr
			if content.Size > 0 {
				// The offset is arithmetic on a byte buffer, so this access keeps its check.
				#bounds_check {
					user = rawptr(&state.user_data[content.Offset])
				}
			}
			content.Fn(n.rect, n.id, user)
		}
	}
	}

	for c := i + 1; c < n.subtree_end; c = next_sibling(c) {
		if state.nodes[c].floating do continue
		draw_node(c)
	}

	if clip do PopClipRect()
	if visible && bars(n, n.content_size) != {} do draw_scrollbar(i)
	if has_tr {
		apply_node_transform(vtx_start, cmd_start, parent_clip, transform_pivot(n.rect, tr.origin), tr)
	}
}

// draw_scrollbar draws the bar of node i on every axis that has one, with the same geometry
// the drag uses, and after the clip is popped so its own container never cuts it.
@(private="file")
draw_scrollbar :: proc(i: u32) #no_bounds_check {
	style := bar_style(&state.nodes[i])
	for axis in ScrollAxis {
		bar, ok := scrollbar(i, axis)
		if !ok do continue

		hovered := RectContains(bar.track, MousePos())
		Thumb := style.ThumbHovered if hovered else style.Thumb
		AddRectFilled(bar.track, style.Track, style.Corners)
		AddRectFilled(bar.thumb, Thumb, style.Corners)

		// The bar belongs to the layout, not to the content under it, so it takes the pointer back
		// to the neutral shape a widget may have asked for.
		if hovered do SetCursor(.Arrow)
	}
}
