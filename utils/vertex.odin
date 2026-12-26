package utils

Vertex :: struct {
	pos: [3]f32,
}

//odinfmt: disable
triangle_vertices: []Vertex = {
	{pos = {-0.5, -0.5, 0.0}},
	{pos = { 0.5, -0.5, 0.0}},
	{pos = { 0.0,  0.5, 0.0}},
}

quad_vertices : []Vertex = {
	{pos = { 0.5,  0.5, 0.0}},
	{pos = { 0.5, -0.5, 0.0}},
	{pos = {-0.5, -0.5, 0.0}},
	{pos = {-0.5,  0.5, 0.0}},
}

quad_indices : []u32 = {
	0, 1, 3,
	1, 2, 3
}
//odinfmt: enable
