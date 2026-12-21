//
//  SignalWaves.metal
//  Skrbla
//
//  Světelné vlny přes celou šířku, od horního okraje dolů do ztracena.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Výška předlohy v násobcích šířky (9:16). Vlny drží proporce i na vyšším displeji.
constant float refHeight = 16.0 / 9.0;

static float grainHash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/// Plynulý náhodný šum v rozsahu -1…1.
static float smoothNoise(float2 p) {
    float2 i = floor(p);
    float2 f = p - i;
    f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = mix(grainHash(i), grainHash(i + float2(1, 0)), f.x);
    float b = mix(grainHash(i + float2(0, 1)), grainHash(i + float2(1, 1)), f.x);
    return mix(a, b, f.y) * 2.0 - 1.0;
}

/// Hladká rampa: základ → okraj → druhá → střední → čtvrtá → jádro.
static float3 waveRamp(float v, float3 base, float3 rim, float3 second,
                       float3 middle, float3 fourth, float3 core) {
    float3 c = mix(base, rim, smoothstep(0.0, 0.13, v));
    c = mix(c, second, smoothstep(0.12, 0.32, v));
    c = mix(c, middle, smoothstep(0.32, 0.52, v));
    c = mix(c, fourth, smoothstep(0.52, 0.72, v));
    return mix(c, core, smoothstep(0.72, 0.92, v));
}

[[ stitchable ]] half4 signalWaves(float2 position, half4 color, float4 bounds,
                                   float time, float opacity, float grain, float fullness,
                                   half4 base, half4 rim, half4 second,
                                   half4 middle, half4 fourth, half4 core) {
    float2 size = max(bounds.zw, 1.0);
    float2 p = position - bounds.xy;
    float unit = size.x * refHeight;
    float dx = p.x / size.x - 0.5;

    // Vlny tečou do stran; směr i rychlost se nahodile mění.
    float flowA = 5.0 * smoothNoise(float2(time * 0.13, 3.5));
    float flowB = 5.0 * smoothNoise(float2(time * 0.17, 19.5));
    float tilt = 0.20 * smoothNoise(float2(time * 0.15, 33.5));
    float swell = 0.75 + 0.25 * smoothNoise(float2(time * 0.21, 52.5));
    float wave = tilt * dx
               + 0.048 * swell * sin(dx * 6.6 + flowA)
               + 0.018 * sin(dx * 12.5 - flowB)
               + 0.014 * smoothNoise(float2(dx * 3.0 + 20.0, time * 0.30));

    // Pásy zároveň putují nahoru a dolů.
    float shift = 0.090 * smoothNoise(float2(time * 0.16, 11.5))
                + 0.018 * smoothNoise(float2(time * 0.50, 27.5));
    float bandPosition = (p.y / unit - wave - shift) / 0.0860;
    float band = 0.5 + 0.5 * cos(bandPosition * 2.0 * M_PI_F);

    // Světlá místa se přelévají po celé šířce.
    float glow = 0.85 + 0.50 * smoothNoise(float2(dx * 2.4 + flowB * 0.35 + 60.0,
                                                  bandPosition * 0.55 + time * 0.22));

    // Syté u okraje, pod zůstatkem tlumené, vytrácejí se u řady tlačítek.
    // S fullness 1 se nevytratí a jdou až dolů.
    float depth = max(p.y / unit - 0.5 * wave, 0.0);
    float reach = 0.72 + 0.06 * smoothNoise(float2(time * 0.25, 44.5));
    float envelope = mix(1.0, 0.36, smoothstep(0.0, 0.20, depth))
                   * mix(1.0 - smoothstep(0.18, reach, depth), 1.0, fullness);
    float topValue = envelope * glow * mix(0.08, 1.0, band);

    // Zelená místa: dvě nezávisle plující pole, která se nahodile potkávají a mizí.
    float2 spot = float2(dx * 2.8, p.y / unit * 7.0);
    float patchA = smoothNoise(spot + float2(time * 0.16 + 80.0, 90.0 - time * 0.11));
    float patchB = smoothNoise(spot * 1.5 + float2(130.0 - time * 0.13, time * 0.19 + 70.0));
    float green = smoothstep(0.05, 0.60, patchA * 0.65 + patchB * 0.55);
    green *= band * mix(1.0 - smoothstep(0.32, reach, depth), 1.0, fullness);

    float value = saturate(topValue + 0.62 * green);
    float3 rgb = waveRamp(value, float3(base.rgb), float3(rim.rgb), float3(second.rgb),
                          float3(middle.rgb), float3(fourth.rgb), float3(core.rgb));

    // Krytí: za zůstatkem a tlačítkem rozpočtu ještě nižší.
    float cover = opacity * mix(1.0, 0.72, smoothstep(0.10, 0.24, depth));
    rgb = mix(float3(base.rgb), rgb, cover);

    rgb += (grainHash(floor(p * 1.5)) - 0.5) * grain;
    return half4(half3(saturate(rgb)), 1.0h) * color.a;
}

/// Tekuté oblouky, které se šíří z pravého horního rohu. Stejné světlo a zrno jako `signalWaves`, jiný vzorec.
[[ stitchable ]] half4 rippleWaves(float2 position, half4 color, float4 bounds,
                                   float time, float opacity, float grain,
                                   half4 base, half4 rim, half4 second,
                                   half4 middle, half4 fourth, half4 core) {
    float2 size = max(bounds.zw, 1.0);
    float2 p = position - bounds.xy;
    // Poměry drží i na šířku, kde by samotná šířka vzorec příliš zvětšila.
    float unit = min(size.x * refHeight, size.y);
    float2 uv = p / unit;
    float right = size.x / unit;

    // Zdroj oblouků pomalu pluje kolem rohu.
    float2 source = float2(right + 0.02 + 0.07 * smoothNoise(float2(time * 0.10, 7.5)),
                           -0.10 + 0.05 * smoothNoise(float2(time * 0.12, 23.5)));

    // Dvojí pokřivení prostoru: z pravidelných kruhů jsou rozlité tekuté tvary.
    float2 warp = float2(smoothNoise(uv * 2.6 + float2(time * 0.08, 41.0)),
                         smoothNoise(uv * 2.6 + float2(63.0, -time * 0.07)));
    float2 fine = float2(smoothNoise(uv * 4.6 + warp * 0.9 + float2(15.0, time * 0.11)),
                         smoothNoise(uv * 4.6 + warp * 0.9 + float2(-time * 0.09, 87.0)));
    float radius = length(uv + warp * 0.085 + fine * 0.026 - source);

    // Oblouky se šíří ven a s rostoucí vzdáleností se rozestupují.
    float ring = pow(radius, 0.82) / 0.128 - time * 0.055;
    float band = 0.5 + 0.5 * cos(ring * 2.0 * M_PI_F);
    band = pow(band, 1.35);

    float glow = 0.85 + 0.55 * smoothNoise(uv * 2.2 + float2(time * 0.13 + 30.0, ring * 0.25));

    // Syté nahoře, za částkou tlumené, pod klávesnicí už nic.
    float depth = uv.y + 0.05 * warp.x;
    float envelope = mix(1.0, 0.50, smoothstep(0.10, 0.34, depth))
                   * (1.0 - smoothstep(0.26, 0.66, depth));

    // Zlatá místa, která se nahodile rozsvěcejí na hřebenech.
    float ember = smoothstep(0.05, 0.65, smoothNoise(uv * 3.4 + float2(120.0 - time * 0.12, time * 0.10)));

    float value = saturate(envelope * (glow * mix(0.05, 0.72, band) + 0.42 * ember * band));
    float3 rgb = waveRamp(value, float3(base.rgb), float3(rim.rgb), float3(second.rgb),
                          float3(middle.rgb), float3(fourth.rgb), float3(core.rgb));
    rgb = mix(float3(base.rgb), rgb, opacity);

    rgb += (grainHash(floor(p * 1.5)) - 0.5) * grain;
    return half4(half3(saturate(rgb)), 1.0h) * color.a;
}
