#version 330 core
out vec4 FragColor;
in vec2 uv;

uniform sampler2D srcTexture;
uniform float filterRadius;

void main() {
  vec2 r = (1.0 / vec2(textureSize(srcTexture, 0))) * filterRadius;

  vec3 a = texture(srcTexture, uv + vec2(-r.x, r.y)).rgb;
  vec3 b = texture(srcTexture, uv + vec2(0.0, r.y)).rgb;
  vec3 c = texture(srcTexture, uv + vec2(r.x, r.y)).rgb;
  vec3 d = texture(srcTexture, uv + vec2(-r.x, 0.0)).rgb;
  vec3 e = texture(srcTexture, uv).rgb;
  vec3 f = texture(srcTexture, uv + vec2(r.x, 0.0)).rgb;
  vec3 g = texture(srcTexture, uv + vec2(-r.x, -r.y)).rgb;
  vec3 h = texture(srcTexture, uv + vec2(0.0, -r.y)).rgb;
  vec3 i = texture(srcTexture, uv + vec2(r.x, -r.y)).rgb;

  vec3 upsample = e * 4.0;
  upsample += (b + d + f + h) * 2.0;
  upsample += (a + c + g + i);
  upsample *= (1.0 / 16.0);

  FragColor = vec4(upsample, 1.0);
}
