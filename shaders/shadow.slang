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

[shader("vertex")]
float4 vertMain(VSInput input) : SV_Position {
    return mul(pc.vp, mul(pc.model, float4(input.in_pos, 1.0)));
}
