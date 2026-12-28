struct BloomPushConstants {
    int horizontal;
    float bloomIntensity;
    float exposure;
    float _pad;
};

[[vk::binding(0, 0)]]
Sampler2D tex0;

[[vk::binding(1, 0)]]
Sampler2D tex1;

[[vk::push_constant]]
BloomPushConstants pc;

struct VSOutput {
    float4 pos : SV_Position;
    [[vk::location(0)]] float2 uv : TEXCOORD0;
};

[shader("vertex")]
VSOutput vertMain(uint id : SV_VertexID) {
    VSOutput output;
    output.uv = float2((id << 1) & 2, id & 2);
    output.pos = float4(output.uv * 2.0 - 1.0, 0.0, 1.0);
    return output;
}

static const float weights[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };

[shader("fragment")]
float4 fragBlur(VSOutput input) : SV_Target0 {
    uint w, h;
    tex0.GetDimensions(w, h);
    float2 texOffset = 2.5 / float2(w, h);

    float3 result = tex0.Sample(input.uv).rgb * weights[0];
    for (int i = 1; i < 5; ++i) {
        float2 offset = (pc.horizontal != 0)
            ? float2(texOffset.x * i, 0.0)
            : float2(0.0, texOffset.y * i);
        result += tex0.Sample(input.uv + offset).rgb * weights[i];
        result += tex0.Sample(input.uv - offset).rgb * weights[i];
    }
    return float4(result, 1.0);
}

[shader("fragment")]
float4 fragComposite(VSOutput input) : SV_Target0 {
    float3 hdrColor   = tex0.Sample(input.uv).rgb;
    float3 bloomColor = tex1.Sample(input.uv).rgb;

    hdrColor += bloomColor * pc.bloomIntensity;

    // Exposure tone mapping
    float3 mapped = float3(1.0, 1.0, 1.0) - exp(-hdrColor * pc.exposure);
    return float4(mapped, 1.0);
}
