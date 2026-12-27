#version 460 core

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec3 in_normal;
layout(location = 2) in vec2 in_uv;

uniform mat4 model;
uniform mat4 vp;
uniform mat4 normal_mat;

layout(location = 0) out vec3 frag_pos;
layout(location = 1) out vec3 normal;
layout(location = 2) out vec2 uv;

void main() {
  frag_pos = vec3(model * vec4(in_pos, 1.0));
  normal = mat3(normal_mat) * in_normal;
  uv = in_uv;

  gl_Position = vp * vec4(frag_pos, 1.0);
}
