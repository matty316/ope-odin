#version 330 core
out vec4 FragColor;

in vec2 uv;
in vec4 vColor;

uniform sampler2D fontAtlas;

void main() {
  float alpha = texture(fontAtlas, uv).r * vColor.a;
  FragColor = vec4(vColor.rgb, alpha);
}
