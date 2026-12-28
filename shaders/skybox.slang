struct SkyboxPushConstants {
    float4x4 vp;
};

[[vk::binding(0, 0)]]
SamplerCube skybox;

[[vk::push_constant]]
SkyboxPushConstants pc;

struct VSInput {
    [[vk::location(0)]] float3 aPos : POSITION;
};

struct VSOutput {
    float4 pos : SV_Position;
    [[vk::location(0)]] float3 TexCoords : TEXCOORD0;
};

[shader("vertex")]
VSOutput vertMain(VSInput input) {
    VSOutput output;
    output.TexCoords = input.aPos;
    float4 pos = mul(pc.vp, float4(input.aPos, 1.0));
    output.pos = pos.xyww;
    return output;
}

[shader("fragment")]
float4 fragMain(VSOutput input) : SV_Target {
    return skybox.Sample(input.TexCoords);
}
