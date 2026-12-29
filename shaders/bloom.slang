struct BloomPushConstants {
    float filterRadius;
    float bloomIntensity;
    float exposure;
    int isFirstDownsample;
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

float3 karisAverage(float3 c) {
    float luma = dot(c, float3(0.2126, 0.7152, 0.0722)) * 0.25;
    return c / (1.0 + luma);
}

[shader("fragment")]
float4 fragDownsample(VSOutput input) : SV_Target0 {
    uint w, h;
    tex0.GetDimensions(w, h);
    float2 ts = 1.0 / float2(w, h);
    float2 uv = input.uv;

    float3 a = tex0.Sample(uv + ts * float2(-2,  2)).rgb;
    float3 b = tex0.Sample(uv + ts * float2( 0,  2)).rgb;
    float3 c = tex0.Sample(uv + ts * float2( 2,  2)).rgb;
    float3 d = tex0.Sample(uv + ts * float2(-2,  0)).rgb;
    float3 e = tex0.Sample(uv).rgb;
    float3 f = tex0.Sample(uv + ts * float2( 2,  0)).rgb;
    float3 g = tex0.Sample(uv + ts * float2(-2, -2)).rgb;
    float3 h_s = tex0.Sample(uv + ts * float2( 0, -2)).rgb;
    float3 i = tex0.Sample(uv + ts * float2( 2, -2)).rgb;

    float3 j = tex0.Sample(uv + ts * float2(-1,  1)).rgb;
    float3 k = tex0.Sample(uv + ts * float2( 1,  1)).rgb;
    float3 l = tex0.Sample(uv + ts * float2(-1, -1)).rgb;
    float3 m = tex0.Sample(uv + ts * float2( 1, -1)).rgb;

    float3 g0 = (a + b + d + e) * 0.25;
    float3 g1 = (b + c + e + f) * 0.25;
    float3 g2 = (d + e + g + h_s) * 0.25;
    float3 g3 = (e + f + h_s + i) * 0.25;
    float3 g4 = (j + k + l + m) * 0.25;

    float3 downsample;
    if (pc.isFirstDownsample != 0) {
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

[shader("fragment")]
float4 fragUpsample(VSOutput input) : SV_Target0 {
    uint texW, texH;
    tex0.GetDimensions(texW, texH);
    float2 r = (1.0 / float2(texW, texH)) * pc.filterRadius;
    float2 uv = input.uv;

    float3 a = tex0.Sample(uv + float2(-r.x,  r.y)).rgb;
    float3 b = tex0.Sample(uv + float2( 0.0,  r.y)).rgb;
    float3 c = tex0.Sample(uv + float2( r.x,  r.y)).rgb;
    float3 d = tex0.Sample(uv + float2(-r.x,  0.0)).rgb;
    float3 e = tex0.Sample(uv).rgb;
    float3 f = tex0.Sample(uv + float2( r.x,  0.0)).rgb;
    float3 g = tex0.Sample(uv + float2(-r.x, -r.y)).rgb;
    float3 h = tex0.Sample(uv + float2( 0.0, -r.y)).rgb;
    float3 i = tex0.Sample(uv + float2( r.x, -r.y)).rgb;

    float3 upsample = e * 4.0;
    upsample += (b + d + f + h) * 2.0;
    upsample += (a + c + g + i);
    upsample *= (1.0 / 16.0);

    return float4(upsample, 1.0);
}

[shader("fragment")]
float4 fragComposite(VSOutput input) : SV_Target0 {
    float3 hdrColor   = tex0.Sample(input.uv).rgb;
    float3 bloomColor = tex1.Sample(input.uv).rgb;

    hdrColor += bloomColor * pc.bloomIntensity;
    float3 mapped = float3(1.0, 1.0, 1.0) - exp(-hdrColor * pc.exposure);
    return float4(mapped, 1.0);
}
