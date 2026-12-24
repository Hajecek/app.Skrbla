//
//  TimeVortex.metal
//  Skrbla
//
//  Vír uvnitř stroje času: spirála, která se stáčí do svítícího středu.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

static float vortexHash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/// Šum, který po obvodu navazuje: `p.x` je úhel s periodou `period`.
static float ringNoise(float2 p, float period) {
    float2 i = floor(p);
    float2 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    float x0 = i.x - period * floor(i.x / period);
    float x1 = (x0 + 1.0) - period * floor((x0 + 1.0) / period);
    float a = mix(vortexHash(float2(x0, i.y)), vortexHash(float2(x1, i.y)), f.x);
    float b = mix(vortexHash(float2(x0, i.y + 1.0)), vortexHash(float2(x1, i.y + 1.0)), f.x);
    return mix(a, b, f.y);
}

/// `spin` je natočení v otáčkách, `energy` 0 až 1 přidává jas.
[[ stitchable ]] half4 timeVortex(float2 position, half4 color, float4 bounds,
                                  float time, float spin, float energy) {
    float2 uv = (position - bounds.xy) / max(bounds.zw, 1.0) * 2.0 - 1.0;
    float radius = length(uv);
    if (radius >= 1.0) { return half4(0.0h); }

    float turn = atan2(uv.y, uv.x) / (2.0 * M_PI_F) + 0.5;
    // Směrem ke středu se spirála utahuje a prostor zrychluje.
    float depth = log(max(radius, 0.02));
    float twist = turn - spin - depth * 0.42;

    float arms = 0.5 + 0.5 * cos((twist * 3.0) * 2.0 * M_PI_F);
    float cloud = ringNoise(float2(twist * 9.0, depth * 3.2 - time * 1.3), 9.0);
    float fine = ringNoise(float2(twist * 27.0, depth * 7.0 - time * 2.4), 27.0);
    float light = arms * 0.55 + cloud * 0.6 + fine * 0.28;

    float3 deep = float3(0.05, 0.03, 0.17);
    float3 violet = float3(0.42, 0.20, 0.92);
    float3 cyan = float3(0.24, 0.90, 1.00);
    float3 gold = float3(1.00, 0.80, 0.34);

    float3 rgb = mix(deep, violet, smoothstep(0.30, 0.80, light));
    rgb = mix(rgb, cyan, smoothstep(0.72, 1.15, light) * 0.9);
    // Zlaté jiskry jako vzpomínka na minulost.
    rgb = mix(rgb, gold, smoothstep(0.80, 0.97, fine) * smoothstep(0.2, 0.7, radius) * 0.8);

    float core = exp(-radius * mix(7.0, 2.6, energy));
    rgb += mix(float3(0.75, 0.85, 1.0), float3(1.0), energy) * core * (0.75 + 1.1 * energy);
    rgb *= mix(0.95, 1.5, energy);
    // Okraj padá do stínu obruče.
    rgb *= 1.0 - 0.75 * smoothstep(0.72, 1.0, radius);
    // Hvězdy, které vír vcucává.
    float star = step(0.986, vortexHash(floor(float2(twist * 60.0, depth * 14.0 - time * 5.0))));
    rgb += star * smoothstep(0.1, 0.5, radius) * 0.8;

    return half4(half3(saturate(rgb)), 1.0h) * color.a;
}
