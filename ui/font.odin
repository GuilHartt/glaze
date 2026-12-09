#+feature global-context
package ui

import "core:fmt"
import "vendor:fontstash"
import "vendor:stb/truetype"

// Font identifies a font loaded into the engine. Zero is the first font loaded.
Font :: distinct int

// FontStyle is how a font is loaded. `Shift` moves every glyph of the font down by that many em, which is
// what aligns a font whose baseline does not agree with the text it joins; `Borrow` keeps the engine from
// freeing data the caller owns, as when the font is compiled into the binary.
FontStyle :: struct {
	Shift:  f32,
	Borrow: bool,
}

// font_shifts is the shift each loaded font asks for, in em, indexed by handle.
@(private="file")
font_shifts: [dynamic]f32

// any_shift reports whether some loaded font asks for a shift, so text in the common case costs one compare.
@(private="file")
any_shift: bool

// font_ctx is the shared glyph atlas. Every font rasterizes into it, which is what lets text and shapes
// share one texture.
@(private)
font_ctx: fontstash.FontContext

// atlas_texture is the handle the backend created for the atlas.
@(private)
atlas_texture: Texture

// AddFontFile loads a font from a file and returns its handle. Returns false on js/wasm targets
// where host filesystem access is unavailable (use `AddFontData` instead).
AddFontFile :: proc(Path: string, Style := FontStyle{}) -> (Font, bool) {
	when ODIN_OS == .JS {
		return 0, false
	} else {
		data, ok := read_font_file(Path)
		if !ok do return 0, false
		return AddFontData(data, Style), true
	}
}

// AddFontData loads a font from memory and returns its handle. `Style` says where its glyphs sit and
// whether the caller keeps the data.
AddFontData :: proc(Data: []u8, Style := FontStyle{}) -> Font {
	name := fmt.tprintf("font-%d", len(font_ctx.fonts))
	handle := Font(fontstash.AddFontMem(&font_ctx, name, Data, !Style.Borrow))
	for len(font_shifts) <= int(handle) do append(&font_shifts, 0)
	font_shifts[handle] = Style.Shift
	if Style.Shift != 0 do any_shift = true
	return handle
}

// AddFallbackFont makes `Fallback` supply the glyphs that `Base` lacks, which is how an icon font joins a
// text font.
AddFallbackFont :: proc(Base, Fallback: Font) -> bool {
	return fontstash.AddFallbackFont(&font_ctx, int(Base), int(Fallback))
}

// font_maps reports whether `Base` draws `Code` itself instead of taking it from a fallback.
@(private="file")
font_maps :: #force_inline proc "contextless" (Base: Font, Code: rune) -> bool {
	return truetype.FindGlyphIndex(&font_ctx.fonts[Base].info, Code) != 0
}

// shift_of returns the shift, in em, that `Code` is drawn with in `Base`. It follows the route the
// rasterizer takes, the base font first and then each fallback, so a glyph is charged to its own font.
@(private)
shift_of :: proc(Base: Font, Code: rune) -> f32 {
	if !any_shift do return 0
	if font_maps(Base, Code) do return font_shifts[Base]
	base_font := &font_ctx.fonts[Base]
	for i in 0 ..< base_font.nfallbacks {
		fallback := Font(base_font.fallbacks[i])
		if font_maps(fallback, Code) do return font_shifts[fallback]
	}
	return 0
}

// FontAtlas returns the atlas pixels and its size, for the backend to upload. The pixels are one byte of
// coverage per texel.
FontAtlas :: proc() -> (Pixels: []u8, Width, Height: int) {
	return font_ctx.textureData, font_ctx.width, font_ctx.height
}

// TakeAtlasUpdate reports whether the atlas changed since the last call and clears the pending region.
TakeAtlasUpdate :: proc() -> bool {
	dirty: [4]f32
	return fontstash.ValidateTexture(&font_ctx, &dirty)
}

// SetAtlasTexture stores the handle the backend created for the atlas.
SetAtlasTexture :: proc(T: Texture) {
	atlas_texture = T
}

// BUILTIN_FONT_DATA is the font the engine starts with: Lato Regular, under the SIL Open Font License in
// fonts/OFL.txt.
@(private)
BUILTIN_FONT_DATA :: #load("fonts/Lato-Regular.ttf")

// BUILTIN_ICON_DATA is the icon font the engine starts with: Lucide, under the ISC License in
// fonts/Lucide-ISC.txt. The text font falls back to it, so one string can hold text and icons.
@(private)
BUILTIN_ICON_DATA :: #load("fonts/Lucide.ttf")

// font_init builds the glyph atlas and loads the builtin fonts before main runs. The builtin data lives in
// the binary, so the atlas borrows it. The icon font is merged into the text font, so a label draws an icon
// without naming a font.
@(private="file", init)
font_init :: proc() {
	fontstash.Init(&font_ctx, 512, 512, .TOPLEFT)
	text := AddFontData(BUILTIN_FONT_DATA, {Borrow = true})
	ICON_FONT = AddFontData(BUILTIN_ICON_DATA, {Shift = ICON_SHIFT, Borrow = true})
	AddFallbackFont(text, ICON_FONT)
}

// ICON_SHIFT moves the icon glyphs down so their baseline agrees with the text font's, in em. The icon font
// paints around the middle of its box instead of resting on the baseline, and the amount was measured across
// 12, 14, 16 and 24 units: every size wants the same 0.24 em to bring the two centres together.
@(private)
ICON_SHIFT :: 0.24
