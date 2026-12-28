#define MAX_POINT_LIGHTS 4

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
    float3 view_pos;
    int numOfPointLights;
    DirLight dirLight;
    PointLight pointLights[MAX_POINT_LIGHTS];
};

struct ObjectPushConstants {
    float4x4 model;
    float4x4 normal_mat;
    float4 color;
    float tiling;
    float shininess;
};

[[vk::binding(0, 0)]]
ConstantBuffer<SceneUBO> scene;

[[vk::binding(0, 1)]]
Sampler2D diffuseSampler;

[[vk::binding(1, 1)]]
Sampler2D specularSampler;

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
};

[shader("vertex")]
VSOutput vertMain(VSInput input) {
    VSOutput output;
    float4 worldPos = mul(pc.model, float4(input.in_pos, 1.0));
    output.frag_pos = worldPos.xyz;
    output.normal = mul(pc.normal_mat, float4(input.in_normal, 0.0)).xyz;
    output.uv = input.in_uv;
    output.pos = mul(scene.vp, worldPos);
    return output;
}

float3 calcDirLight(DirLight light, float3 normal, float3 viewDir, float3 diffTexture, float3 specTexture) {
    float3 lightDir = normalize(-light.direction);
    float diff = max(dot(normal, lightDir), 0.0);
    float3 halfwayDir = normalize(lightDir + viewDir);
    float spec = pow(max(dot(normal, halfwayDir), 0.0), pc.shininess);

    float3 ambient = light.ambient * diffTexture;
    float3 diffuse = light.diffuse * diff * diffTexture;
    float3 specular = light.specular * spec * specTexture;
    return ambient + diffuse + specular;
}

float3 calcPointLight(PointLight light, float3 normal, float3 fragPos, float3 viewDir, float3 diffTexture, float3 specTexture) {
    float3 lightDir = normalize(light.position - fragPos);
    float diff = max(dot(normal, lightDir), 0.0);
    float3 halfwayDir = normalize(lightDir + viewDir);
    float spec = pow(max(dot(normal, halfwayDir), 0.0), pc.shininess);

    float distance = length(light.position - fragPos);
    float attenuation = 1.0 / (light.attenuation.x + light.attenuation.y * distance +
        light.attenuation.z * (distance * distance));

    float3 ambient = light.ambient * diffTexture * attenuation;
    float3 diffuse = light.diffuse * diff * diffTexture * attenuation;
    float3 specular = light.specular * spec * specTexture * attenuation;
    return ambient + diffuse + specular;
}

[shader("fragment")]
float4 fragMain(VSOutput input) : SV_Target {
    float3 norm = normalize(input.normal);
    float3 viewDir = normalize(scene.view_pos - input.frag_pos);

    float3 diffTexture = diffuseSampler.Sample(input.uv * pc.tiling).rgb;
    float3 specTexture = specularSampler.Sample(input.uv * pc.tiling).rgb;

    float3 result = calcDirLight(scene.dirLight, norm, viewDir, diffTexture, specTexture);
    int count = min(scene.numOfPointLights, MAX_POINT_LIGHTS);
    for (int i = 0; i < count; i++) {
        result += calcPointLight(scene.pointLights[i], norm, input.frag_pos, viewDir, diffTexture, specTexture);
    }

    return float4(result, 1.0) * pc.color;
}
