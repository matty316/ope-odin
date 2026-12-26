#include <metal_stdlib>
using namespace metal;

struct Uniforms {
  float4x4 model;
  float4x4 vp;
};

struct vertex_out {
	float4 position [[position]];
};

vertex_out vertex vertex_main(uint vertex_id [[vertex_id]],
                              device const packed_float3* positions [[buffer(0)]],
                              constant Uniforms& uniforms [[buffer(1)]]) {
	vertex_out o;
	o.position = uniforms.vp * uniforms.model * float4(positions[vertex_id], 1.0);
	return o;
}

half4 fragment fragment_main(vertex_out in [[stage_in]]) {
	return half4(1.0, 0.5, 0.2, 1.0);
}
