#+build !js
package widgets

import "core:os"

@(private)
read_theme_file :: proc(Path: string) -> ([]u8, bool) {
	data, err := os.read_entire_file(Path, context.allocator)
	if err != nil do return nil, false
	return data, true
}
