//
//  Onboarding.metal
//  Skrbla
//
//  Efekty úvodu: rázová vlna, když maskot dopadne, a záře kolem displeje, když Skrbla AI přemýšlí.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Jedna kruhová vlna od `center`. Obraz se na jejím hřebeni prohne a chytne světlo.
/// `share` je 0 při nárazu a 1, když vlna zmizí.
[[ stitchable ]] half4 onboardingShock(float2 position, SwiftUI::Layer layer, float4 bounds, float2 center, float share, float reach) {
    float2 away = position - center;
    float distance = max(length(away), 0.001);
    float rest = 1.0 - share;
    // Vyrazí rychle a ke kraji zpomalí, cestou se rozšíří a slábne.
    float front = reach * (1.0 - rest * rest * rest);
    float width = mix(26.0, 84.0, share);
    float place = (distance - front) / width;
    float crest = exp(-place * place);
    float power = rest * smoothstep(0.0, 0.08, share);

    float bend = 30.0 * power * crest * sin(place * 1.7);
    // Za hranou pozadí nic není, prohnutý obraz by tam ukázal černou.
    float2 from = clamp(position - away / distance * bend, bounds.xy + 1.0, bounds.xy + bounds.zw - 1.0);
    half4 color = layer.sample(from);
    float light = 0.24 * power * crest;
    float shade = 0.10 * power * exp(-(place + 1.5) * (place + 1.5));
    color.rgb += half3(light - shade) * color.a;
    return color;
}

static float glowHash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/// Šum, který po obvodu navazuje sám na sebe: po `period` krocích v `p.x` se opakuje.
static float glowNoise(float2 p, float period) {
    float2 i = floor(p);
    float2 f = p - i;
    f = f * f * (3.0 - 2.0 * f);
    float x0 = i.x - period * floor(i.x / period);
    float x1 = x0 + 1.0 < period ? x0 + 1.0 : 0.0;
    float a = mix(glowHash(float2(x0, i.y)), glowHash(float2(x1, i.y)), f.x);
    float b = mix(glowHash(float2(x0, i.y + 1.0)), glowHash(float2(x1, i.y + 1.0)), f.x);
    return mix(a, b, f.y);
}

/// Barevná záře po obvodu displeje. `strength` 0 nic, 1 naplno.
[[ stitchable ]] half4 onboardingGlow(float2 position, half4 color, float4 bounds, float time, float strength,
                                      half4 first, half4 second, half4 third, half4 fourth) {
    if (strength <= 0.001) { return half4(0.0h); }
    float2 middle = bounds.zw * 0.5;
    float2 p = position - bounds.xy - middle;
    // Jak daleko je bod od zaobleného okraje.
    float corner = 58.0;
    float2 q = abs(p) - (middle - corner);
    float edge = max(0.0, corner - length(max(q, 0.0)) - min(max(q.x, q.y), 0.0));

    float turn = atan2(p.y / middle.y, p.x / middle.x) / (2.0 * M_PI_F) + 0.5;
    float flow = glowNoise(float2(turn * 6.0 + time * 0.55, time * 0.6), 6.0);
    float swell = glowNoise(float2(turn * 4.0 - time * 0.4, time * 0.45 + 40.0), 4.0);

    float place = fract(turn + time * 0.09 + swell * 0.22) * 4.0;
    half4 tint = mix(first, second, half(smoothstep(0.0, 1.0, place)));
    tint = mix(tint, third, half(smoothstep(1.0, 2.0, place)));
    tint = mix(tint, fourth, half(smoothstep(2.0, 3.0, place)));
    tint = mix(tint, first, half(smoothstep(3.0, 4.0, place)));

    float reach = (12.0 + 46.0 * flow) * (0.35 + 0.65 * strength);
    float glow = exp(-edge / reach) * strength;
    // Tenká světlá linka úplně na kraji.
    float line = exp(-edge / 2.6) * strength;
    half alpha = half(min(1.0, glow + line * 0.5));
    half3 rgb = tint.rgb * half(glow) + mix(tint.rgb, half3(1.0h), 0.7h) * half(line * 0.5);
    return half4(min(rgb, half3(alpha)), alpha);
}
