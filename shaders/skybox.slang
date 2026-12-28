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
struct SkyboxFragOutput {
    float4 color       : SV_Target0;
    float4 brightColor : SV_Target1;
};

[shader("fragment")]
SkyboxFragOutput fragMain(VSOutput input) {
    SkyboxFragOutput output;
    output.color = skybox.Sample(input.TexCoords);
    output.brightColor = float4(0.0, 0.0, 0.0, 1.0);
    return output;
}
