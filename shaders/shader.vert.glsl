#version 460 core

layout(location = 0) in vec3 in_pos;
layout(location = 1) in vec2 in_uv;

uniform mat4 model;
uniform mat4 vp;

out vec2 uv;

void main() {
  gl_Position = vp * model * vec4(in_pos, 1.0);
  uv = in_uv;
}
