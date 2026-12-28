struct ShadowPushConstants {
    float4x4 model;
    float4x4 vp;
    float3 light_pos;
    float far_plane;
};

[[vk::push_constant]]
ShadowPushConstants pc;

struct VSInput {
    [[vk::location(0)]] float3 in_pos : POSITION;
};

struct VSOutput {
    float4 pos : SV_Position;
    [[vk::location(0)]] float3 frag_pos : TEXCOORD0;
};

[shader("vertex")]
VSOutput vertMain(VSInput input) {
    VSOutput out;
    float4 worldPos = mul(pc.model, float4(input.in_pos, 1.0));
    out.frag_pos = worldPos.xyz;
    out.pos = mul(pc.vp, worldPos);
    return out;
}

[shader("fragment")]
float fragMain(VSOutput input) : SV_Depth {
    return length(input.frag_pos - pc.light_pos) / pc.far_plane;
}
