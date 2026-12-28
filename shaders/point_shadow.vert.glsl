#version 330 core
layout(location = 0) in vec3 aPos;

uniform mat4 model;
uniform mat4 shadow_mat;

out vec3 frag_pos;

void main() {
  frag_pos = vec3(model * vec4(aPos, 1.0));
  gl_Position = shadow_mat * vec4(frag_pos, 1.0);
}
