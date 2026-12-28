#include <metal_stdlib>
using namespace metal;

#define MAX_POINT_LIGHTS 4

struct DirLight {
  packed_float3 direction;
  packed_float3 ambient;
  packed_float3 diffuse;
  packed_float3 specular;
};

struct PointLight {
  packed_float3 position;
  packed_float3 ambient;
  packed_float3 diffuse;
  packed_float3 specular;
  packed_float3 attenuation;
};

struct VertexUniforms {
  float4x4 model;
  float4x4 vp;
  float4x4 normalMat;
  float4x4 lightSpaceMat;
};

struct ShadowUniforms {
  float4x4 model;
  float4x4 vp;
  packed_float3 lightPos;
  float farPlane;
};

struct FragmentUniforms {
  packed_float3 viewPos;
  packed_float4 color;
  float tiling;
  float shininess;
  DirLight dirLight;
  PointLight pointLights[MAX_POINT_LIGHTS];
  int numOfPointLights;
  float pointFarPlane;
};

struct VertexIn {
    float3 position [[attribute(0)]];
    float3 normal   [[attribute(1)]];
    float2 uv       [[attribute(2)]];
};

struct vertex_out {
    float4 position [[position]];
    float3 fragPos;
    float3 normal;
    float2 uv;
    float4 fragPosLightSpace;
};

float dirShadow(float4 fragPosLightSpace,
                float3 normal,
                DirLight light,
                depth2d<float> shadowMap,
                sampler shadowSampler);

float pointShadow(float3 fragPos,
                  PointLight light,
                  float farPlane,
                  depthcube<float> shadowCube);

float3 calcDirLight(DirLight light,
                    float3 normal,
                    float3 viewDir,
                    float shininess,
                    float3 diffuseSample,
                    float3 specularSample,
                    float4 fragPosLightSpace,
                    depth2d<float> shadowMap,
                    sampler shadowSampler);

float3 calcPointLight(PointLight light,
                      float3 normal,
                      float3 fragPos,
                      float3 viewDir,
                      float shininess,
                      float3 diffuseSample,
                      float3 specularSample,
                      float farPlane,
                      depthcube<float> shadowCube);

vertex_out vertex vertex_main(VertexIn in [[stage_in]],
                              constant VertexUniforms& uniforms [[buffer(11)]]) {
    vertex_out out;
    out.fragPos = float3(uniforms.model * float4(in.position, 1.0));
    out.position = uniforms.vp * float4(out.fragPos, 1.0);
    out.fragPosLightSpace = uniforms.lightSpaceMat * float4(out.fragPos, 1.0);
    out.uv = in.uv;
    float3x3 normalMatrix = float3x3(
      uniforms.normalMat[0].xyz,
      uniforms.normalMat[1].xyz,
      uniforms.normalMat[2].xyz
    );
    out.normal = normalMatrix * in.normal;
    return out;
}

float4 fragment fragment_main(vertex_out in [[stage_in]],
                              texture2d<float> diffuseTexture [[texture(0)]],
                              texture2d<float> specularTexture [[texture(1)]],
                              depth2d<float> shadowMap [[texture(2)]],
                              array<depthcube<float>, MAX_POINT_LIGHTS> pointShadowMaps [[texture(3)]],
                              sampler shadowSampler [[sampler(1)]],
                              constant FragmentUniforms& uniforms [[buffer(11)]]) {
  constexpr sampler textureSampler (mag_filter::linear,
                                    min_filter::linear,
                                    address::repeat);
  const float3 diffuseSample = float3(diffuseTexture.sample(textureSampler, in.uv * uniforms.tiling));
  const float3 specularSample = float3(specularTexture.sample(textureSampler, in.uv * uniforms.tiling));

  float3 norm = normalize(in.normal);
  float3 viewDir = normalize(uniforms.viewPos - in.fragPos);

  float3 result = calcDirLight(
    uniforms.dirLight,
    norm,
    viewDir,
    uniforms.shininess,
    diffuseSample,
    specularSample,
    in.fragPosLightSpace,
    shadowMap,
    shadowSampler
  );

  int count = min(uniforms.numOfPointLights, MAX_POINT_LIGHTS);
  for (int i = 0; i < count; i++) {
    result += calcPointLight(
      uniforms.pointLights[i],
      norm,
      in.fragPos,
      viewDir,
      uniforms.shininess,
      diffuseSample,
      specularSample,
      uniforms.pointFarPlane,
      pointShadowMaps[i]
    );
  }

  return float4(result, 1.0) * uniforms.color;
}

float dirShadow(float4 fragPosLightSpace,
                float3 normal,
                DirLight light,
                depth2d<float> shadowMap,
                sampler shadowSampler) {
  float3 projCoords = fragPosLightSpace.xyz / fragPosLightSpace.w;
  float2 uv = float2(projCoords.x * 0.5 + 0.5, 1.0 - (projCoords.y * 0.5 + 0.5));
  float currentDepth = projCoords.z;

  if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || currentDepth > 1.0 || currentDepth < 0.0)
    return 0.0;

  float3 lightDir = normalize(-float3(light.direction));
  float bias = max(0.0025 * (1.0 - dot(normal, lightDir)), 0.0005);

  float shadow = 0.0;
  float2 texelSize = 1.0 / float2(shadowMap.get_width(), shadowMap.get_height());
  for (int x = -1; x <= 1; ++x) {
    for (int y = -1; y <= 1; ++y) {
      float pcfDepth = shadowMap.sample(shadowSampler, uv + float2(x, y) * texelSize);
      shadow += (currentDepth - bias > pcfDepth) ? 1.0 : 0.0;
    }
  }
  return shadow / 9.0;
}

float pointShadow(float3 fragPos,
                  PointLight light,
                  float farPlane,
                  depthcube<float> shadowCube) {
  constexpr sampler cubeSampler(coord::normalized, address::clamp_to_edge, filter::nearest);
  float3 fragToLight = fragPos - float3(light.position);
  float currentDepth = length(fragToLight);
  if (currentDepth >= farPlane)
    return 0.0;

  float3 sampleDir = float3(fragToLight.x, fragToLight.y, -fragToLight.z);
  float closestDepth = shadowCube.sample(cubeSampler, sampleDir) * farPlane;
  float bias = 0.05;
  return (currentDepth - bias > closestDepth) ? 1.0 : 0.0;
}


float3 calcDirLight(DirLight light,
                    float3 normal,
                    float3 viewDir,
                    float shininess,
                    float3 diffuseSample,
                    float3 specularSample,
                    float4 fragPosLightSpace,
                    depth2d<float> shadowMap,
                    sampler shadowSampler) {
  float3 lightDir = normalize(-float3(light.direction));
  float diff = saturate(dot(normal, lightDir));
  float3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(saturate(dot(normal, halfwayDir)), shininess);

  float3 ambient = light.ambient * diffuseSample;
  float3 diffuse = light.diffuse * diff * diffuseSample;
  float3 specular = light.specular * spec * specularSample;
  float shadow = dirShadow(fragPosLightSpace, normal, light, shadowMap, shadowSampler);
  return ambient + (1.0 - shadow) * (diffuse + specular);
}

float3 calcPointLight(PointLight light,
                      float3 normal,
                      float3 fragPos,
                      float3 viewDir,
                      float shininess,
                      float3 diffuseSample,
                      float3 specularSample,
                      float farPlane,
                      depthcube<float> shadowCube) {
  float3 lightDir = normalize(float3(light.position) - fragPos);
  float diff = saturate(dot(normal, lightDir));
  float3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(saturate(dot(normal, halfwayDir)), shininess);

  float distance = length(float3(light.position) - fragPos);
  float attenuation = 1.0 / (light.attenuation.x + light.attenuation.y * distance + light.attenuation.z * (distance * distance));

  float3 ambient = light.ambient * diffuseSample;
  float3 diffuse = light.diffuse * diff * diffuseSample;
  float3 specular = light.specular * spec * specularSample;
  ambient *= attenuation;
  diffuse *= attenuation;
  specular *= attenuation;
  float shadow = pointShadow(fragPos, light, farPlane, shadowCube);
  return ambient + (1.0 - shadow) * (diffuse + specular);
}

// --- Shadow Pass Shaders ---
vertex float4 shadow_vertex(VertexIn in [[stage_in]],
                            constant ShadowUniforms& uniforms [[buffer(11)]]) {
  return uniforms.vp * uniforms.model * float4(in.position, 1.0);
}

struct PointShadowOut {
  float4 position [[position]];
  float3 fragPos;
};

vertex PointShadowOut point_shadow_vertex(VertexIn in [[stage_in]],
                                          constant ShadowUniforms& uniforms [[buffer(11)]]) {
  PointShadowOut out;
  float4 worldPos = uniforms.model * float4(in.position, 1.0);
  out.fragPos = worldPos.xyz;
  out.position = uniforms.vp * worldPos;
  return out;
}

struct PointShadowFragOut {
  float depth [[depth(any)]];
};

fragment PointShadowFragOut point_shadow_fragment(PointShadowOut in [[stage_in]],
                                                  constant ShadowUniforms& uniforms [[buffer(11)]]) {
  PointShadowFragOut out;
  out.depth = length(in.fragPos - float3(uniforms.lightPos)) / uniforms.farPlane;
  return out;
}

// --- Skybox Shaders ---
struct SkyboxVertexIn {
    float3 pos [[attribute(0)]];
};

struct SkyboxVertexOut {
    float4 position [[position]];
    float3 tex_coord;
};

vertex SkyboxVertexOut skybox_vertex(
    SkyboxVertexIn in [[stage_in]],
    constant VertexUniforms &uniforms [[buffer(11)]]
) {
    SkyboxVertexOut out;
    out.tex_coord = in.pos;
    float4 pos = uniforms.vp * float4(in.pos, 1.0);
    out.position = pos.xyww;
    return out;
}

fragment float4 skybox_fragment(
    SkyboxVertexOut in [[stage_in]],
    texturecube<float> skybox [[texture(0)]]) {
    constexpr sampler skybox_sampler(
            coord::normalized,
            address::clamp_to_edge,
            filter::linear
        );
    float3 dir = float3(in.tex_coord.x, in.tex_coord.y, -in.tex_coord.z);
    return skybox.sample(skybox_sampler, dir);
}
