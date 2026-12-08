#include <metal_stdlib>
using namespace metal;

struct ParticleInstance {
    float2 position;
    float radius;
    float opacity;
};

struct FlakeOut {
    float4 position [[position]];
    float2 uv;
    float opacity;
};

float4 project(float2 point, constant float2 &viewport) {
    return float4(point.x / viewport.x * 2 - 1, 1 - point.y / viewport.y * 2, 0, 1);
}

vertex FlakeOut flakeVertex(uint id [[vertex_id]], uint instance [[instance_id]],
                            const device ParticleInstance *particles [[buffer(0)]],
                            constant float2 &viewport [[buffer(1)]]) {
    const float2 corners[6] = { {-1, -1}, {1, -1}, {-1, 1}, {1, -1}, {1, 1}, {-1, 1} };
    ParticleInstance p = particles[instance];
    float2 uv = corners[id];
    return { project(p.position + uv * (p.radius + 0.8), viewport), uv, p.opacity };
}

fragment half4 flakeFragment(FlakeOut in [[stage_in]]) {
    float distance = length(in.uv);
    half alpha = half((1 - smoothstep(0.20, 1.0, distance)) * in.opacity);
    return half4(half3(0.97, 0.985, 1.0) * alpha, alpha);
}
