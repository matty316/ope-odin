#version 330 core
out vec4 FragColor;
in vec2 uv;

uniform sampler2D hdrBuffer;
uniform sampler2D bloomBlur;
uniform float bloomIntensity;
uniform float exposure;

void main() {
  vec3 hdrColor = texture(hdrBuffer, uv).rgb;
  vec3 bloomColor = texture(bloomBlur, uv).rgb;
  hdrColor += bloomColor * bloomIntensity;

  vec3 mapped = vec3(1.0) - exp(-hdrColor * exposure);
  FragColor = vec4(mapped, 1.0);
}
