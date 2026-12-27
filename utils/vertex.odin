package utils

Vertex :: struct {
	pos: [3]f32,
	uv:  [2]f32,
}

//odinfmt: disable
triangle_vertices: []Vertex = {
	{pos = {-0.5, -0.5, 0.0}, uv = {  0, 0}},
	{pos = { 0.5, -0.5, 0.0}, uv = {0.5, 1}},
	{pos = { 0.0,  0.5, 0.0}, uv = {  1, 0}},
}

quad_vertices : []Vertex = {
	{pos = {-0.5,  0.5, 0.0}, uv = {0, 0}},
	{pos = { 0.5,  0.5, 0.0}, uv = {1, 0}},
	{pos = {-0.5, -0.5, 0.0}, uv = {0, 1}},
	{pos = { 0.5, -0.5, 0.0}, uv = {1, 1}},
}

quad_indices : []u32 = {
	0, 1, 2,
	2, 1, 3
}
//odinfmt: enable
