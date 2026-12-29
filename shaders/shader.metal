#include <metal_stdlib>
using namespace metal;

#define MAX_POINT_LIGHTS 16
#define MAX_SHADOW_MAPS 4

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
  float emissive;
};

struct BloomUniforms {
  float filterRadius;
  float bloomIntensity;
  float exposure;
  int isFirstDownsample;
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

struct FragmentOut {
    float4 color       [[color(0)]];
    float4 brightColor [[color(1)]];
};

float dirShadow(float4 fragPosLightSpace,
                float3 normal,
                DirLight light,
                depth2d<float> shadowMap,
                sampler shadowSampler);

float pointShadow(float3 fragPos,
                  float3 normal,
                  float3 viewPos,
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
                      float3 geomNormal,
                      float3 fragPos,
                      float3 viewPos,
                      float3 viewDir,
                      float shininess,
                      float3 diffuseSample,
                      float3 specularSample,
                      float farPlane,
                      depthcube<float> shadowCube,
                      bool castShadow);

float3 perturbNormal(float3 N, float3 pos, float2 texcoord, texture2d<float> normalTex, sampler s);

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

FragmentOut fragment fragment_main(vertex_out in [[stage_in]],
                                   texture2d<float> diffuseTexture [[texture(0)]],
                                   texture2d<float> specularTexture [[texture(1)]],
                                   texture2d<float> normalTexture [[texture(7)]],
                                   depth2d<float> shadowMap [[texture(2)]],
                                   array<depthcube<float>, MAX_SHADOW_MAPS> pointShadowMaps [[texture(3)]],
                                   sampler shadowSampler [[sampler(1)]],
                                   constant FragmentUniforms& uniforms [[buffer(11)]]) {
  FragmentOut out;
  float3 result;

  if (uniforms.emissive > 0.0) {
    result = float3(uniforms.color.rgb) * uniforms.emissive;
  } else {
    constexpr sampler textureSampler (mag_filter::linear,
                                      min_filter::linear,
                                      mip_filter::linear,
                                      max_anisotropy(16),
                                      address::repeat);
    const float3 diffuseSample = float3(diffuseTexture.sample(textureSampler, in.uv * uniforms.tiling));
    const float3 specularSample = float3(specularTexture.sample(textureSampler, in.uv * uniforms.tiling));

    float3 geomNorm = normalize(in.normal);
    float3 norm = perturbNormal(geomNorm, in.fragPos, in.uv * uniforms.tiling, normalTexture, textureSampler);
    float3 viewDir = normalize(float3(uniforms.viewPos) - in.fragPos);

    result = calcDirLight(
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
        geomNorm,
        in.fragPos,
        float3(uniforms.viewPos),
        viewDir,
        uniforms.shininess,
        diffuseSample,
        specularSample,
        uniforms.pointFarPlane,
        pointShadowMaps[min(i, MAX_SHADOW_MAPS - 1)],
        i < MAX_SHADOW_MAPS
      );
    }

    result *= float3(uniforms.color.rgb);
  }

  out.color = float4(result, uniforms.color.a);
  float3 clamped = min(result, float3(10.0, 10.0, 10.0));
  float brightness = dot(clamped, float3(0.2126, 0.7152, 0.0722));
  out.brightColor = (brightness > 1.0) ? float4(clamped, 1.0) : float4(0.0, 0.0, 0.0, 1.0);
  return out;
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

constant float3 gridSamplingDisk[20] = {
  float3( 1,  1,  1), float3( 1, -1,  1), float3(-1, -1,  1), float3(-1,  1,  1),
  float3( 1,  1, -1), float3( 1, -1, -1), float3(-1, -1, -1), float3(-1,  1, -1),
  float3( 1,  1,  0), float3( 1, -1,  0), float3(-1, -1,  0), float3(-1,  1,  0),
  float3( 1,  0,  1), float3(-1,  0,  1), float3( 1,  0, -1), float3(-1,  0, -1),
  float3( 0,  1,  1), float3( 0, -1,  1), float3( 0, -1, -1), float3( 0,  1, -1)
};

float pointShadow(float3 fragPos,
                  float3 normal,
                  float3 viewPos,
                  PointLight light,
                  float farPlane,
                  depthcube<float> shadowCube) {

  constexpr sampler cubeSampler(coord::normalized, address::clamp_to_edge, filter::nearest);
  float3 lightDir = normalize(float3(light.position) - fragPos);
  float cosTheta = saturate(dot(normal, lightDir));

  float normalOffset = (1.0 - cosTheta) * 0.03;
  float3 biasedPos = fragPos + normal * normalOffset;

  float3 fragToLight = biasedPos - float3(light.position);
  float currentDepth = length(fragToLight);
  if (currentDepth >= farPlane)
    return 0.0;

  float bias = max(0.01 * (1.0 - cosTheta), 0.002);
  float viewDistance = length(viewPos - fragPos);
  float diskRadius = (1.0 + (viewDistance / farPlane)) / 200.0;

  float shadow = 0.0;
  for (int i = 0; i < 20; ++i) {
    float3 offsetDir = fragToLight + gridSamplingDisk[i] * diskRadius;
    float3 sampleDir = float3(offsetDir.x, offsetDir.y, -offsetDir.z);
    float closestDepth = shadowCube.sample(cubeSampler, sampleDir) * farPlane;
    if (currentDepth - bias > closestDepth)
      shadow += 1.0;
  }
  return shadow / 20.0;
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
                      float3 geomNormal,
                      float3 fragPos,
                      float3 viewPos,
                      float3 viewDir,
                      float shininess,
                      float3 diffuseSample,
                      float3 specularSample,
                      float farPlane,
                      depthcube<float> shadowCube,
                      bool castShadow) {
  float3 lightDir = normalize(float3(light.position) - fragPos);
  float wrap = 0.35;
  float diff = saturate((dot(normal, lightDir) + wrap) / (1.0 + wrap));
  float3 halfwayDir = normalize(lightDir + viewDir);
  float spec = pow(saturate(dot(normal, halfwayDir)), shininess);

  float distance = length(float3(light.position) - fragPos);
  float attenuation = 1.0 / (light.attenuation.x + light.attenuation.y * distance + light.attenuation.z * (distance * distance));

  float3 ambient = light.ambient * diffuseSample * attenuation;
  float3 diffuse = light.diffuse * diff * diffuseSample * attenuation;
  float3 specular = light.specular * spec * specularSample * attenuation;
  float shadow = castShadow ? pointShadow(fragPos, geomNormal, viewPos, light, farPlane, shadowCube) : 0.0;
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

fragment FragmentOut skybox_fragment(
    SkyboxVertexOut in [[stage_in]],
    texturecube<float> skybox [[texture(0)]]) {
    constexpr sampler skybox_sampler(
            coord::normalized,
            address::clamp_to_edge,
            filter::linear
        );
    float3 dir = float3(in.tex_coord.x, in.tex_coord.y, -in.tex_coord.z);
    FragmentOut out;
    out.color = skybox.sample(skybox_sampler, dir);
    out.brightColor = float4(0.0, 0.0, 0.0, 1.0);
    return out;
}

// --- Bloom Pyramid & Composite Shaders ---
struct FullscreenOut {
    float4 position [[position]];
    float2 uv;
};

vertex FullscreenOut bloom_vertex(uint id [[vertex_id]]) {
    FullscreenOut out;
    out.uv = float2((id << 1) & 2, id & 2);
    out.position = float4(out.uv * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.0, 1.0);
    return out;
}

float3 karisAverage(float3 c) {
    float luma = dot(c, float3(0.2126, 0.7152, 0.0722)) * 0.25;
    return c / (1.0 + luma);
}

fragment float4 bloom_downsample(FullscreenOut in [[stage_in]],
                                 texture2d<float> tex0 [[texture(0)]],
                                 constant BloomUniforms& uniforms [[buffer(11)]]) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 ts = 1.0 / float2(tex0.get_width(), tex0.get_height());
    float2 uv = in.uv;

    float3 a = tex0.sample(linearSampler, uv + ts * float2(-2,  2)).rgb;
    float3 b = tex0.sample(linearSampler, uv + ts * float2( 0,  2)).rgb;
    float3 c = tex0.sample(linearSampler, uv + ts * float2( 2,  2)).rgb;
    float3 d = tex0.sample(linearSampler, uv + ts * float2(-2,  0)).rgb;
    float3 e = tex0.sample(linearSampler, uv).rgb;
    float3 f = tex0.sample(linearSampler, uv + ts * float2( 2,  0)).rgb;
    float3 g = tex0.sample(linearSampler, uv + ts * float2(-2, -2)).rgb;
    float3 h = tex0.sample(linearSampler, uv + ts * float2( 0, -2)).rgb;
    float3 i = tex0.sample(linearSampler, uv + ts * float2( 2, -2)).rgb;

    float3 j = tex0.sample(linearSampler, uv + ts * float2(-1,  1)).rgb;
    float3 k = tex0.sample(linearSampler, uv + ts * float2( 1,  1)).rgb;
    float3 l = tex0.sample(linearSampler, uv + ts * float2(-1, -1)).rgb;
    float3 m = tex0.sample(linearSampler, uv + ts * float2( 1, -1)).rgb;

    float3 g0 = (a + b + d + e) * 0.25;
    float3 g1 = (b + c + e + f) * 0.25;
    float3 g2 = (d + e + g + h) * 0.25;
    float3 g3 = (e + f + h + i) * 0.25;
    float3 g4 = (j + k + l + m) * 0.25;

    float3 downsample;
    if (uniforms.isFirstDownsample != 0) {
        downsample = karisAverage(g0) * 0.125 +
                     karisAverage(g1) * 0.125 +
                     karisAverage(g2) * 0.125 +
                     karisAverage(g3) * 0.125 +
                     karisAverage(g4) * 0.5;
    } else {
        downsample = (g0 + g1 + g2 + g3) * 0.125 + g4 * 0.5;
    }

    return float4(max(downsample, 0.0001), 1.0);
}

fragment float4 bloom_upsample(FullscreenOut in [[stage_in]],
                               texture2d<float> tex0 [[texture(0)]],
                               constant BloomUniforms& uniforms [[buffer(11)]]) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float2 r = (1.0 / float2(tex0.get_width(), tex0.get_height())) * uniforms.filterRadius;
    float2 uv = in.uv;

    float3 a = tex0.sample(linearSampler, uv + float2(-r.x,  r.y)).rgb;
    float3 b = tex0.sample(linearSampler, uv + float2( 0.0,  r.y)).rgb;
    float3 c = tex0.sample(linearSampler, uv + float2( r.x,  r.y)).rgb;
    float3 d = tex0.sample(linearSampler, uv + float2(-r.x,  0.0)).rgb;
    float3 e = tex0.sample(linearSampler, uv).rgb;
    float3 f = tex0.sample(linearSampler, uv + float2( r.x,  0.0)).rgb;
    float3 g = tex0.sample(linearSampler, uv + float2(-r.x, -r.y)).rgb;
    float3 h = tex0.sample(linearSampler, uv + float2( 0.0, -r.y)).rgb;
    float3 i = tex0.sample(linearSampler, uv + float2( r.x, -r.y)).rgb;

    float3 upsample = e * 4.0;
    upsample += (b + d + f + h) * 2.0;
    upsample += (a + c + g + i);
    upsample *= (1.0 / 16.0);

    return float4(upsample, 1.0);
}

fragment float4 bloom_composite(FullscreenOut in [[stage_in]],
                                texture2d<float> hdrTex [[texture(0)]],
                                texture2d<float> bloomTex [[texture(1)]],
                                constant BloomUniforms& uniforms [[buffer(11)]]) {
    constexpr sampler linearSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float3 hdrColor   = hdrTex.sample(linearSampler, in.uv).rgb;
    float3 bloomColor = bloomTex.sample(linearSampler, in.uv).rgb;

    hdrColor += bloomColor * uniforms.bloomIntensity;
    float3 mapped = float3(1.0, 1.0, 1.0) - exp(-hdrColor * uniforms.exposure);
    return float4(mapped, 1.0);
}

float3 perturbNormal(float3 N, float3 pos, float2 texcoord, texture2d<float> normalTex, sampler s) {
  float3 mapN = normalTex.sample(s, texcoord).xyz * 2.0 - 1.0;
  if (dot(mapN.xy, mapN.xy) < 0.0002)
    return N;
  float3 dp1  = dfdx(pos);
  float3 dp2  = dfdy(pos);
  float2 duv1 = dfdx(texcoord);
  float2 duv2 = dfdy(texcoord);

  float3 dp2perp = cross(dp2, N);
  float3 dp1perp = cross(N, dp1);
  float3 T = dp2perp * duv1.x + dp1perp * duv2.x;
  float3 B = dp2perp * duv1.y + dp1perp * duv2.y;

  float maxLen = max(dot(T, T), dot(B, B));
  if (maxLen < 1e-8)
    return N;
  float invmax = rsqrt(maxLen);
  T *= invmax;
  B *= invmax;
  return normalize(T * mapN.x + B * mapN.y + N * mapN.z);
}

// --- 2D Text Shaders ---
struct TextVertexIn {
    float2 aPos   [[attribute(0)]];
    float2 aUV    [[attribute(1)]];
    float4 aColor [[attribute(2)]];
};

struct TextVertexOut {
    float4 position [[position]];
    float2 uv;
    float4 vColor;
};

struct TextUniforms {
    float2 screenSize;
};

vertex TextVertexOut text_vertex(TextVertexIn in [[stage_in]],
                                 constant TextUniforms& uniforms [[buffer(11)]]) {
    TextVertexOut out;
    float2 ndc = (in.aPos / uniforms.screenSize) * 2.0 - 1.0;
    out.position = float4(ndc.x, -ndc.y, 0.0, 1.0);
    out.uv = in.aUV;
    out.vColor = in.aColor;
    return out;
}

fragment float4 text_fragment(TextVertexOut in [[stage_in]],
                              texture2d<float> fontAtlas [[texture(0)]]) {
    constexpr sampler textSampler(coord::normalized, address::clamp_to_edge, filter::linear);
    float alpha = fontAtlas.sample(textSampler, in.uv).r * in.vColor.a;
    return float4(in.vColor.rgb, alpha);
}
