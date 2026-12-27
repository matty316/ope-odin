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
};

struct FragmentUniforms {
  packed_float3 viewPos;
  packed_float4 color;
  float tiling;
  float shininess;
  DirLight dirLight;
  PointLight pointLights[MAX_POINT_LIGHTS];
  int numOfPointLights;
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
};

float3 calcDirLight(DirLight light,
                    float3 normal,
                    float3 viewDir,
                    float shininess,
                    float3 diffuseSample,
                    float3 specularSample);
float3 calcPointLight(PointLight light,
                      float3 normal,
                      float3 fragPos,
                      float3 viewDir,
                      float shininess,
                      float3 diffuseSample,
                      float3 specularSample);

vertex_out vertex vertex_main(VertexIn in [[stage_in]],
                              constant VertexUniforms& uniforms [[buffer(11)]]) {
	vertex_out out;
	out.fragPos = float3(uniforms.model * float4(in.position, 1.0));
	out.position = uniforms.vp * float4(out.fragPos, 1.0);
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
                              constant FragmentUniforms& uniforms [[buffer(11)]]) {
  constexpr sampler textureSampler (mag_filter::linear,
                                    min_filter::linear,
                                    address::repeat);
  const float3 diffuseSample = float3(diffuseTexture.sample(textureSampler, in.uv * uniforms.tiling));
  const float3 specularSample = float3(diffuseTexture.sample(textureSampler, in.uv * uniforms.tiling));

  float3 norm = normalize(in.normal);
  float3 viewDir = normalize(uniforms.viewPos - in.fragPos);

  float3 result = calcDirLight(uniforms.dirLight, norm, viewDir, uniforms.shininess, diffuseSample, specularSample);
  for (int i = 0; i < min(uniforms.numOfPointLights, MAX_POINT_LIGHTS); i++)
    result += calcPointLight(uniforms.pointLights[i], norm, in.fragPos, viewDir, uniforms.shininess, diffuseSample, specularSample);
  return float4(result, 1.0) * uniforms.color;
}

float3 calcDirLight(DirLight light,
                    float3 normal,
                    float3 viewDir,
                    float shininess,
                    float3 diffuseSample,
                    float3 specularSample) {
  float3 lightDir = normalize(-light.direction);
  //diffuse shading
  float diff = saturate(dot(normal, lightDir));
  //specular shading
  float3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(saturate(dot(normal, halfwayDir)), shininess);
  //combine results
  float3 ambient = light.ambient * diffuseSample;
  float3 diffuse = light.diffuse * diff * diffuseSample;
  float3 specular = light.specular * spec * specularSample;
  return ambient + diffuse + specular;
}

float3 calcPointLight(PointLight light,
                      float3 normal,
                      float3 fragPos,
                      float3 viewDir,
                      float shininess,
                      float3 diffuseSample,
                      float3 specularSample) {
  float3 lightDir = normalize(light.position - fragPos);
  //diffuse shading
  float diff = saturate(dot(normal, lightDir));
  //specular shading
  float3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(saturate(dot(normal, halfwayDir)), shininess);
  //attenuation
  float distance = length(light.position - fragPos);
  float attenuation = 1.0 / (light.attenuation.x + light.attenuation.y * distance + light.attenuation.z * (distance * distance));
  //combine results
  float3 ambient = light.ambient * diffuseSample;
  float3 diffuse = light.diffuse * diff * diffuseSample;
  float3 specular = light.specular * spec * specularSample;
  ambient *= attenuation;
  diffuse *= attenuation;
  specular *= attenuation;
  return ambient + diffuse + specular;
}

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
