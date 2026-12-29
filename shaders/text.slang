struct TextPushConstants {
    float2 screenSize;
};

[[vk::binding(0, 0)]]
Sampler2D fontAtlas;

[[vk::push_constant]]
TextPushConstants pc;

struct VSInput {
    [[vk::location(0)]] float2 aPos   : POSITION;
    [[vk::location(1)]] float2 aUV    : TEXCOORD0;
    [[vk::location(2)]] float4 aColor : COLOR0;
};

struct VSOutput {
    float4 pos : SV_Position;
    [[vk::location(0)]] float2 uv     : TEXCOORD0;
    [[vk::location(1)]] float4 vColor : COLOR0;
};

[shader("vertex")]
VSOutput vertMain(VSInput input) {
    VSOutput o;
    float2 ndc = (input.aPos / pc.screenSize) * 2.0 - 1.0;
    o.pos = float4(ndc.x, ndc.y, 0.0, 1.0);
    o.uv = input.aUV;
    o.vColor = input.aColor;
    return o;
}

[shader("fragment")]
float4 fragMain(VSOutput input) : SV_Target0 {
    float alpha = fontAtlas.Sample(input.uv).r * input.vColor.a;
    return float4(input.vColor.rgb, alpha);
}
