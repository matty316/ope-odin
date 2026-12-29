#version 330 core
out vec4 FragColor;
in vec2 uv;

uniform sampler2D srcTexture;
uniform bool isFirstDownsample;

vec3 karisAverage(vec3 c) {
  float luma = dot(c, vec3(0.2126, 0.7152, 0.0722)) * 0.25;
  return c / (1.0 + luma);
}

void main() {
  vec2 ts = 1.0 / vec2(textureSize(srcTexture, 0));

  vec3 a = texture(srcTexture, uv + ts * vec2(-2, 2)).rgb;
  vec3 b = texture(srcTexture, uv + ts * vec2(0, 2)).rgb;
  vec3 c = texture(srcTexture, uv + ts * vec2(2, 2)).rgb;
  vec3 d = texture(srcTexture, uv + ts * vec2(-2, 0)).rgb;
  vec3 e = texture(srcTexture, uv).rgb;
  vec3 f = texture(srcTexture, uv + ts * vec2(2, 0)).rgb;
  vec3 g = texture(srcTexture, uv + ts * vec2(-2, -2)).rgb;
  vec3 h = texture(srcTexture, uv + ts * vec2(0, -2)).rgb;
  vec3 i = texture(srcTexture, uv + ts * vec2(2, -2)).rgb;

  vec3 j = texture(srcTexture, uv + ts * vec2(-1, 1)).rgb;
  vec3 k = texture(srcTexture, uv + ts * vec2(1, 1)).rgb;
  vec3 l = texture(srcTexture, uv + ts * vec2(-1, -1)).rgb;
  vec3 m = texture(srcTexture, uv + ts * vec2(1, -1)).rgb;

  vec3 g0 = (a + b + d + e) * 0.25;
  vec3 g1 = (b + c + e + f) * 0.25;
  vec3 g2 = (d + e + g + h) * 0.25;
  vec3 g3 = (e + f + h + i) * 0.25;
  vec3 g4 = (j + k + l + m) * 0.25;

  vec3 downsample;
  if (isFirstDownsample) {
    downsample = karisAverage(g0) * 0.125 +
        karisAverage(g1) * 0.125 +
        karisAverage(g2) * 0.125 +
        karisAverage(g3) * 0.125 +
        karisAverage(g4) * 0.5;
  } else {
    downsample = (g0 + g1 + g2 + g3) * 0.125 + g4 * 0.5;
  }

  FragColor = vec4(max(downsample, 0.0001), 1.0);
}
