#version 460 core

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

layout(location = 0) out vec4 FragColor;

layout(location = 0) in vec3 frag_pos;
layout(location = 1) in vec3 normal;
layout(location = 2) in vec2 uv;

layout(binding = 0) uniform sampler2D diffuseSampler;
layout(binding = 1) uniform sampler2D specularSampler;

uniform vec3 view_pos;
uniform vec4 color;
uniform float tiling;
uniform float shininess;
uniform DirLight dirLight;
uniform PointLight pointLights[MAX_POINT_LIGHTS];
uniform int numOfPointLights;

vec3 calcDirLight(DirLight light, vec3 normal, vec3 viewDir, vec3 diffTexture, vec3 specTexture);
vec3 calcPointLight(PointLight light, vec3 normal, vec3 fragPos, vec3 viewDir, vec3 diffTexture, vec3 specTexture);

void main() {
  vec3 norm = normalize(normal);
  vec3 viewDir = normalize(view_pos - frag_pos);

  vec3 diffTexture = vec3(texture(diffuseSampler, uv * tiling));
  vec3 specTexture = vec3(texture(specularSampler, uv * tiling));

  vec3 result = calcDirLight(dirLight, norm, viewDir, diffTexture, specTexture);
  for (int i = 0; i < min(numOfPointLights, MAX_POINT_LIGHTS); i++)
    result += calcPointLight(pointLights[i], norm, frag_pos, viewDir, diffTexture, specTexture);
  FragColor = vec4(result, 1.0) * color;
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
  return (ambient + diffuse + specular);
}

vec3 calcPointLight(PointLight light, vec3 normal, vec3 fragPos, vec3 viewDir, vec3 diffTexture, vec3 specTexture) {
  vec3 lightDir = normalize(light.position - fragPos);
  // diffuse shading
  float diff = max(dot(normal, lightDir), 0.0);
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
  return (ambient + diffuse + specular);
}
