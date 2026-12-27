#version 460 core

out vec4 FragColor;

in vec2 uv;

uniform sampler2D textureSampler;
uniform vec4 color;
uniform float tiling;

void main() {
  FragColor = texture(textureSampler, uv * tiling) * color;
}
