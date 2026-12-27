#include <metal_stdlib>
using namespace metal;

struct VertexUniforms {
  float4x4 model;
  float4x4 vp;
};

struct FragmentUniforms {
  float4 color;
  float tiling;
};

struct VertexIn {
    float3 position [[attribute(0)]];
    float2 uv       [[attribute(1)]];
};

struct vertex_out {
	float4 position [[position]];
	float2 uv;
};

vertex_out vertex vertex_main(VertexIn in [[stage_in]],
                              constant VertexUniforms& uniforms [[buffer(1)]]) {
	vertex_out out;
	out.position = uniforms.vp * uniforms.model * float4(in.position, 1.0);
	out.uv = in.uv;
	return out;
}

float4 fragment fragment_main(vertex_out in [[stage_in]],
                              texture2d<float> colorTexture [[texture(0)]],
                              constant FragmentUniforms& uniforms [[buffer(1)]]) {
  constexpr sampler textureSampler (mag_filter::linear,
                                    min_filter::linear,
                                    address::repeat);
  const float4 colorSample = colorTexture.sample(textureSampler, in.uv * uniforms.tiling);
	return colorSample * uniforms.color;
}
