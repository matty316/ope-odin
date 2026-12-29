#define MAX_POINT_LIGHTS 16
#define MAX_SHADOW_MAPS 4

struct DirLight {
    float3 direction; float _pad0;
    float3 ambient;   float _pad1;
    float3 diffuse;   float _pad2;
    float3 specular;  float _pad3;
};

struct PointLight {
    float3 position;    float _pad0;
    float3 ambient;     float _pad1;
    float3 diffuse;     float _pad2;
    float3 specular;    float _pad3;
    float3 attenuation; float _pad4;
};

struct SceneUBO {
    float4x4 vp;
    float4x4 light_space_mat;
    float3 view_pos;
    int numOfPointLights;
    DirLight dirLight;
    PointLight pointLights[MAX_POINT_LIGHTS];
    float point_far_plane;
    float3 _pad_ubo;
};

struct ObjectPushConstants {
    float4x4 model;
    float4x4 normal_mat;
    float4 color;
    float tiling;
    float shininess;
    float emissive;
    float _pad;
};

[[vk::binding(0, 0)]]
ConstantBuffer<SceneUBO> scene;

[[vk::binding(1, 0)]]
Sampler2D shadowMap;

[[vk::binding(2, 0)]]
SamplerCube pointShadowMaps[MAX_SHADOW_MAPS];

[[vk::binding(0, 1)]]
Sampler2D diffuseSampler;

[[vk::binding(1, 1)]]
Sampler2D specularSampler;

[[vk::binding(2, 1)]]
Sampler2D normalSampler;

[[vk::push_constant]]
ObjectPushConstants pc;

struct VSInput {
    [[vk::location(0)]] float3 in_pos : POSITION;
    [[vk::location(1)]] float3 in_normal : NORMAL;
    [[vk::location(2)]] float2 in_uv : TEXCOORD0;
};

struct VSOutput {
    float4 pos : SV_Position;
    [[vk::location(0)]] float3 frag_pos : TEXCOORD0;
    [[vk::location(1)]] float3 normal : TEXCOORD1;
    [[vk::location(2)]] float2 uv : TEXCOORD2;
    [[vk::location(3)]] float4 frag_pos_light_space : TEXCOORD3;
};

[shader("vertex")]
VSOutput vertMain(VSInput input) {
    VSOutput output;
    float4 worldPos = mul(pc.model, float4(input.in_pos, 1.0));
    output.frag_pos = worldPos.xyz;
    output.normal = mul(pc.normal_mat, float4(input.in_normal, 0.0)).xyz;
    output.uv = input.in_uv;
    output.pos = mul(scene.vp, worldPos);
    output.frag_pos_light_space = mul(scene.light_space_mat, worldPos);
    return output;
}

float dirShadow(float4 fragPosLightSpace, float3 normal, DirLight light) {
    float3 projCoords = fragPosLightSpace.xyz / fragPosLightSpace.w;
    float2 uv = projCoords.xy * 0.5 + 0.5;
    float currentDepth = projCoords.z;

    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || currentDepth > 1.0 || currentDepth < 0.0)
        return 0.0;

    float3 lightDir = normalize(-light.direction);
    float bias = max(0.001 * (1.0 - dot(normal, lightDir)), 0.0002);

    uint w, h;
    shadowMap.GetDimensions(w, h);
    float2 texelSize = 1.0 / float2(w, h);

    float shadow = 0.0;
    for (int x = -1; x <= 1; ++x) {
        for (int y = -1; y <= 1; ++y) {
            float pcfDepth = shadowMap.Sample(uv + float2(x, y) * texelSize).r;
            shadow += (currentDepth - bias > pcfDepth) ? 1.0 : 0.0;
        }
    }
    return shadow / 9.0;
}

float samplePointShadowMap(int index, float3 dir) {
    switch (index) {
        case 0: return pointShadowMaps[0].Sample(dir).r;
        case 1: return pointShadowMaps[1].Sample(dir).r;
        case 2: return pointShadowMaps[2].Sample(dir).r;
        case 3: return pointShadowMaps[3].Sample(dir).r;
    }
    return 1.0;
}


static const float3 gridSamplingDisk[20] = {
    float3( 1,  1,  1), float3( 1, -1,  1), float3(-1, -1,  1), float3(-1,  1,  1),
    float3( 1,  1, -1), float3( 1, -1, -1), float3(-1, -1, -1), float3(-1,  1, -1),
    float3( 1,  1,  0), float3( 1, -1,  0), float3(-1, -1,  0), float3(-1,  1,  0),
    float3( 1,  0,  1), float3(-1,  0,  1), float3( 1,  0, -1), float3(-1,  0, -1),
    float3( 0,  1,  1), float3( 0, -1,  1), float3( 0, -1, -1), float3( 0,  1, -1)
};

float pointShadow(float3 fragPos, float3 normal, PointLight light, int index) {
  if (index >= MAX_SHADOW_MAPS)
      return 0.0;

    float3 lightDir = normalize(light.position - fragPos);
    float cosTheta = saturate(dot(normal, lightDir));

    // Shift lookup outward along the geometric normal at grazing angles
    float normalOffset = (1.0 - cosTheta) * 0.03;
    float3 biasedPos = fragPos + normal * normalOffset;

    float3 fragToLight = biasedPos - light.position;
    float currentDepth = length(fragToLight);
    if (currentDepth >= scene.point_far_plane)
        return 0.0;

    float bias = max(0.01 * (1.0 - cosTheta), 0.002);
    float viewDistance = length(scene.view_pos - fragPos);
    float diskRadius = (1.0 + (viewDistance / scene.point_far_plane)) / 200.0;

    float shadow = 0.0;
    for (int i = 0; i < 20; ++i) {
        float closestDepth = samplePointShadowMap(index, fragToLight + gridSamplingDisk[i] * diskRadius) * scene.point_far_plane;
        if (currentDepth - bias > closestDepth)
            shadow += 1.0;
    }
    return shadow / 20.0;
}

float3 calcDirLight(DirLight light, float3 normal, float3 viewDir, float3 diffTexture, float3 specTexture, float4 fragPosLightSpace) {
    float3 lightDir = normalize(-light.direction);
    float diff = max(dot(normal, lightDir), 0.0);
    float3 halfwayDir = normalize(lightDir + viewDir);
    float spec = pow(max(dot(normal, halfwayDir), 0.0), pc.shininess);

    float3 ambient = light.ambient * diffTexture;
    float3 diffuse = light.diffuse * diff * diffTexture;
    float3 specular = light.specular * spec * specTexture;
    float shadow = dirShadow(fragPosLightSpace, normal, light);
    return ambient + (1.0 - shadow) * (diffuse + specular);
}

float3 calcPointLight(PointLight light, float3 normal, float3 fragPos, float3 viewDir, float3 diffTexture, float3 specTexture, int index) {
    float3 lightDir = normalize(light.position - fragPos);
    float wrap = 0.35;
    float diff = saturate((dot(normal, lightDir) + wrap) / (1.0 + wrap));
    float3 halfwayDir = normalize(lightDir + viewDir);
    float spec = pow(max(dot(normal, halfwayDir), 0.0), pc.shininess);

    float distance = length(light.position - fragPos);
    float attenuation = 1.0 / (light.attenuation.x + light.attenuation.y * distance +
        light.attenuation.z * (distance * distance));

    float3 ambient = light.ambient * diffTexture * attenuation;
    float3 diffuse = light.diffuse * diff * diffTexture * attenuation;
    float3 specular = light.specular * spec * specTexture * attenuation;
    float shadow = pointShadow(fragPos, normal, light, index);
    return ambient + (1.0 - shadow) * (diffuse + specular);
}

struct FragOutput {
    float4 color       : SV_Target0;
    float4 brightColor : SV_Target1;
};

float3 perturbNormal(float3 N, float3 V, float2 texcoord) {
    float3 mapN = normalSampler.Sample(texcoord).xyz * 2.0 - 1.0;
    if (dot(mapN.xy, mapN.xy) < 0.0002)
        return N;
    float3 dp1  = ddx(V);
    float3 dp2  = ddy(V);
    float2 duv1 = ddx(texcoord);
    float2 duv2 = ddy(texcoord);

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

[shader("fragment")]
FragOutput fragMain(VSOutput input) {
    FragOutput output;
    float3 result;

    if (pc.emissive > 0.0) {
        result = pc.color.rgb * pc.emissive;
    } else {
        float3 norm = perturbNormal(normalize(input.normal), input.frag_pos, input.uv * pc.tiling);
        float3 viewDir = normalize(scene.view_pos - input.frag_pos);

        float3 diffTexture = diffuseSampler.Sample(input.uv * pc.tiling).rgb;
        float3 specTexture = specularSampler.Sample(input.uv * pc.tiling).rgb;

        result = calcDirLight(scene.dirLight, norm, viewDir, diffTexture, specTexture, input.frag_pos_light_space);
        int count = min(scene.numOfPointLights, MAX_POINT_LIGHTS);
        for (int i = 0; i < count; i++) {
            result += calcPointLight(scene.pointLights[i], norm, input.frag_pos, viewDir, diffTexture, specTexture, i);
        }
        result *= pc.color.rgb;
    }

    output.color = float4(result, pc.color.a);
    float3 clamped = min(result, float3(10.0, 10.0, 10.0));
    float brightness = dot(clamped, float3(0.2126, 0.7152, 0.0722));
    output.brightColor = (brightness > 1.0) ? float4(clamped, 1.0) : float4(0.0, 0.0, 0.0, 1.0);
    return output;
}
