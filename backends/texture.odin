package backends

import stb "vendor:stb/image"

load_image :: proc(path: cstring) -> (i32, i32, [^]u8) {
	stb.set_flip_vertically_on_load(1)
	w, h: i32
	pixels := stb.load(path, &w, &h, nil, 4)
	assert(pixels != nil)
	return w, h, pixels
}
