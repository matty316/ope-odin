#version 330 core
in vec3 frag_pos;

uniform vec3 light_pos;
uniform float far_plane;

void main() {
  float lightDistance = length(frag_pos - light_pos);
  gl_FragDepth = lightDistance / far_plane;
}
