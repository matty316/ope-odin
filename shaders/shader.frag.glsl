#version 330 core

#define MAX_POINT_LIGHTS 4

struct DirLight {
  vec3 direction;
  vec3 ambient;
  vec3 diffuse;
  vec3 specular;
};

struct PointLight {
  vec3 position;
  vec3 ambient;
  vec3 diffuse;
  vec3 specular;
  vec3 attenuation;
};

out vec4 FragColor;
out vec4 BrightColor;

in vec3 frag_pos;
in vec3 normal;
in vec2 uv;
in vec4 frag_pos_light_space;

uniform sampler2D diffuseSampler;
uniform sampler2D specularSampler;
uniform sampler2D normalSampler;
uniform sampler2D shadowMap;
uniform samplerCube pointShadowMaps[MAX_POINT_LIGHTS];
uniform float point_far_plane;

uniform vec3 view_pos;
uniform vec4 color;
uniform float tiling;
uniform float shininess;
uniform DirLight dirLight;
uniform PointLight pointLights[MAX_POINT_LIGHTS];
uniform int numOfPointLights;
uniform float emissive;

vec3 calcDirLight(DirLight light, vec3 normal, vec3 viewDir, vec3 diffTexture, vec3 specTexture);
vec3 calcPointLight(PointLight light, vec3 normal, vec3 fragPos, vec3 viewDir, vec3 diffTexture, vec3 specTexture, int index);
float dirShadow(vec4 fragPosLightSpace, DirLight light);
float pointShadow(vec3 fragPos, PointLight light, int index);
vec3 perturbNormal(vec3 N, vec3 pos, vec2 texcoord);

void main() {
  vec3 result;
  if (emissive > 0.0) {
    result = color.rgb * emissive;
  } else {
    vec3 norm = perturbNormal(normalize(normal), frag_pos, uv * tiling);
    vec3 viewDir = normalize(view_pos - frag_pos);

    vec3 diffTexture = vec3(texture(diffuseSampler, uv * tiling));
    vec3 specTexture = vec3(texture(specularSampler, uv * tiling));

    result = calcDirLight(dirLight, norm, viewDir, diffTexture, specTexture);
    for (int i = 0; i < min(numOfPointLights, MAX_POINT_LIGHTS); i++)
      result += calcPointLight(pointLights[i], norm, frag_pos, viewDir, diffTexture, specTexture, i);
    result *= color.rgb;
  }

  FragColor = vec4(result, color.a);
  float brightness = dot(result, vec3(0.2126, 0.7152, 0.0722));
  BrightColor = (brightness > 1.0) ? vec4(result, 1.0) : vec4(0.0, 0.0, 0.0, 1.0);
}

vec3 calcDirLight(DirLight light, vec3 normal, vec3 viewDir, vec3 diffTexture, vec3 specTexture) {
  vec3 lightDir = normalize(-light.direction);
  // diffuse shading
  float diff = max(dot(normal, lightDir), 0.0);
  // specular shading
  vec3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(max(dot(normal, halfwayDir), 0.0), shininess);
  // combine results
  vec3 ambient = light.ambient * diffTexture;
  vec3 diffuse = light.diffuse * diff * diffTexture;
  vec3 specular = light.specular * spec * specTexture;
  float shadow = dirShadow(frag_pos_light_space, light);
  return (ambient + (1.0 - shadow) * (diffuse + specular));
}

vec3 calcPointLight(PointLight light, vec3 normal, vec3 fragPos, vec3 viewDir, vec3 diffTexture, vec3 specTexture, int index) {
  vec3 lightDir = normalize(light.position - fragPos);
  // diffuse shading
  float wrap = 0.35;
  float diff = clamp((dot(normal, lightDir) + wrap) / (1.0 + wrap), 0.0, 1.0);
  // specular shading
  vec3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(max(dot(normal, halfwayDir), 0.0), shininess);
  // attenuation
  float distance = length(light.position - fragPos);
  float attenuation = 1.0 / (light.attenuation.x + light.attenuation.y * distance +
        light.attenuation.z * (distance * distance));
  // combine results
  vec3 ambient = light.ambient * diffTexture;
  vec3 diffuse = light.diffuse * diff * diffTexture;
  vec3 specular = light.specular * spec * specTexture;
  ambient *= attenuation;
  diffuse *= attenuation;
  specular *= attenuation;
  float shadow = pointShadow(fragPos, light, index);
  return (ambient + (1.0 - shadow) * (diffuse + specular));
}

float dirShadow(vec4 fragPosLightSpace, DirLight light) {
  // perform perspective divide
  vec3 projCoords = fragPosLightSpace.xyz / fragPosLightSpace.w;
  // transform to [0,1] range
  projCoords = projCoords * 0.5 + 0.5;
  // get closest depth value from light's perspective (using [0,1] range fragPosLight as coords)
  float closestDepth = texture(shadowMap, projCoords.xy).r;
  // get depth of current fragment from light's perspective
  float currentDepth = projCoords.z;
  // calculate bias (based on depth map resolution and slope)
  vec3 normal = normalize(normal);

  float bias = max(0.001 * (1.0 - dot(normal, light.direction)), 0.0001);
  if (projCoords.x < 0.0 || projCoords.x > 1.0 ||
      projCoords.y < 0.0 || projCoords.y > 1.0 ||
      projCoords.z > 1.0)
    return 0.0;

  // check whether current frag pos is in shadow
  // float shadow = currentDepth - bias > closestDepth  ? 1.0 : 0.0;
  // PCF
  float shadow = 0.0;
  vec2 texelSize = 1.0 / textureSize(shadowMap, 0);
  for (int x = -1; x <= 1; ++x)
  {
    for (int y = -1; y <= 1; ++y)
    {
      float pcfDepth = texture(shadowMap, projCoords.xy + vec2(x, y) * texelSize).r;
      shadow += currentDepth - bias > pcfDepth ? 1.0 : 0.0;
    }
  }
  shadow /= 9.0;

  // keep the shadow at 0.0 when outside the far_plane region of the light's frustum.
  if (projCoords.z > 1.0)
    shadow = 0.0;

  return shadow;
}

float samplePointShadowMap(int index, vec3 dir) {
  switch (index) {
    case 0:
    return texture(pointShadowMaps[0], dir).r;
    case 1:
    return texture(pointShadowMaps[1], dir).r;
    case 2:
    return texture(pointShadowMaps[2], dir).r;
    case 3:
    return texture(pointShadowMaps[3], dir).r;
  }
  return 1.0;
}

float pointShadow(vec3 fragPos, PointLight light, int index) {
  vec3 fragToLight = fragPos - light.position;
  float currentDepth = length(fragToLight);
  if (currentDepth >= point_far_plane)
    return 0.0;

  float closestDepth = samplePointShadowMap(index, fragToLight) * point_far_plane;
  float bias = 0.05;
  return (currentDepth - bias) > closestDepth ? 1.0 : 0.0;
}

vec3 perturbNormal(vec3 N, vec3 pos, vec2 texcoord) {
  vec3 mapN = texture(normalSampler, texcoord).xyz * 2.0 - 1.0;
  vec3 dp1 = dFdx(pos);
  vec3 dp2 = dFdy(pos);
  vec2 duv1 = dFdx(texcoord);
  vec2 duv2 = dFdy(texcoord);

  vec3 dp2perp = cross(dp2, N);
  vec3 dp1perp = cross(N, dp1);
  vec3 T = dp2perp * duv1.x + dp1perp * duv2.x;
  vec3 B = dp2perp * duv1.y + dp1perp * duv2.y;

  float invmax = inversesqrt(max(dot(T, T), dot(B, B)));
  mat3 TBN = mat3(T * invmax, B * invmax, N);
  return normalize(TBN * mapN);
}
