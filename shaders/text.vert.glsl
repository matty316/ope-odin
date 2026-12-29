#version 330 core
layout(location = 0) in vec2 aPos;
layout(location = 1) in vec2 aUV;
layout(location = 2) in vec4 aColor;

out vec2 uv;
out vec4 vColor;

uniform vec2 screenSize;

void main() {
  vec2 ndc = (aPos / screenSize) * 2.0 - 1.0;
  gl_Position = vec4(ndc.x, -ndc.y, 0.0, 1.0);
  uv = aUV;
  vColor = aColor;
}
