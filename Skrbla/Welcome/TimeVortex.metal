//
//  TimeVortex.metal
//  Skrbla
//
//  Vír uvnitř stroje času, hladová díra ze startu a tunel, kterým se letí na přihlášení.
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

/// Spirála, která se stáčí do svítícího středu. `uv` má okraj na poloměru 1.
/// `spin` je natočení v otáčkách, `energy` 0 až 1 přidává jas.
static float3 vortexColor(float2 uv, float time, float spin, float energy) {
    float radius = length(uv);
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
    // Hvězdy, které vír vcucává.
    float star = step(0.986, vortexHash(floor(float2(twist * 60.0, depth * 14.0 - time * 5.0))));
    rgb += star * smoothstep(0.1, 0.5, radius) * 0.8;
    return rgb;
}

[[ stitchable ]] half4 timeVortex(float2 position, half4 color, float4 bounds,
                                  float time, float spin, float energy) {
    float2 uv = (position - bounds.xy) / max(bounds.zw, 1.0) * 2.0 - 1.0;
    float radius = length(uv);
    if (radius >= 1.0) { return half4(0.0h); }
    float3 rgb = vortexColor(uv, time, spin, energy);
    // Okraj padá do stínu obruče.
    rgb *= 1.0 - 0.75 * smoothstep(0.72, 1.0, radius);
    return half4(half3(saturate(rgb)), 1.0h) * color.a;
}

// MARK: - Díra

constant float3 inkColor = float3(0.118, 0.098, 0.192);
constant float3 neonCyan = float3(0.24, 0.96, 1.00);
constant float3 neonPink = float3(1.00, 0.31, 0.85);

/// Hladová díra. Plátno je 1,8krát větší než díra, kolem ní víří ramena.
/// `wobble` rozvlní okraj jako rosol, `hunger` prohloubí tmu v jícnu.
[[ stitchable ]] half4 hungryHole(float2 position, half4 color, float4 bounds,
                                  float time, float spin, float wobble, float hunger) {
    float2 uv = ((position - bounds.xy) / max(bounds.zw, 1.0) * 2.0 - 1.0) * 1.8;
    float soft = 3.6 / max(bounds.z, 1.0);
    float angle = atan2(uv.y, uv.x);
    float rim = 1.0 + wobble * (0.060 * sin(3.0 * angle + time * 7.0)
                                + 0.045 * sin(5.0 * angle - time * 11.0)
                                + 0.040 * sin(2.0 * angle + time * 5.0));
    float q = length(uv) / rim;

    if (q > 1.10) {
        // Ramena, která do díry padají. Ostré hrany, ať to sedí ke kresleným maskotům.
        float arm = fract(angle / (2.0 * M_PI_F) * 5.0 + log(q) * 2.2 - spin * 5.0);
        float width = 0.40 * (1.0 - smoothstep(1.05, 1.62, q));
        float edge = abs(arm - 0.5) * 2.0;
        float body = smoothstep(width + 0.05, width - 0.02, edge) * step(0.02, width);
        float3 tint = mix(float3(0.49, 0.36, 1.0), neonCyan, smoothstep(0.5, 0.0, edge / max(width, 0.01)));
        // U kraje plátna musí záře úplně zhasnout, jinak by byl vidět jeho čtverec.
        float glow = exp(-(q - 1.0) * 4.2) * 0.55 * smoothstep(1.70, 1.15, length(uv));
        float alpha = saturate(max(body * 0.95, glow));
        return half4(half3(mix(float3(0.49, 0.36, 1.0), tint, body) * alpha), half(alpha)) * color.a;
    }

    float2 inner = uv / rim;
    float3 rgb = vortexColor(inner * 1.04, time * 1.4, spin, 0.0);
    // Jícen: střed je černý a okraj svítí.
    float throat = smoothstep(0.02, 0.86, q);
    rgb = mix(rgb, rgb * throat * 1.35 + float3(0.02, 0.0, 0.05), hunger);
    float3 neon = mix(neonCyan, neonPink, 0.5 + 0.5 * sin(angle - time * 3.0));
    rgb = mix(rgb, neon * 1.1, smoothstep(0.90 - soft, 0.90 + soft, q));
    rgb = mix(rgb, float3(1.0), smoothstep(0.045, 0.0, abs(q - 0.95)) * 0.7);
    rgb = mix(rgb, inkColor, smoothstep(1.0 - soft, 1.0 + soft, q));
    float alpha = 1.0 - smoothstep(1.10 - soft * 2.0, 1.10, q);
    return half4(half3(saturate(rgb) * alpha), half(alpha)) * color.a;
}

/// Natáhne obsah vrstvy k díře jako žvýkačku a stočí ho dovnitř.
/// `pull` je, z jaké dálky se obsah dostane až do středu.
[[ stitchable ]] half4 holePull(float2 position, SwiftUI::Layer layer,
                                float2 center, float pull, float twist, float throat) {
    float2 d = position - center;
    float r = max(length(d), 0.001);
    float reach = pull * 1.10 + 40.0;
    float near = exp(-r / reach);
    float from = r + pull * near;
    float turn = twist * near * near;
    float2 way = d / r;
    float2 source = center + float2(way.x * cos(turn) - way.y * sin(turn), way.x * sin(turn) + way.y * cos(turn)) * from;
    half4 pixel = layer.sample(source);
    // V jícnu mizí ve tmě.
    float shade = smoothstep(0.0, throat, r);
    float hold = smoothstep(throat * 0.06, throat * 0.34, r);
    pixel.rgb = mix(half3(0.10h, 0.04h, 0.28h) * pixel.a, pixel.rgb, half(mix(0.25, 1.0, shade)));
    return pixel * half(mix(1.0, hold, saturate(pull / 60.0)));
}

// MARK: - Tunel

/// Tunel času přes celou obrazovku, vidět je jen do poloměru `radius` kolem středu.
/// `split` ho rozdělí na dvě doby: zlatou a neonovou, které se kolem sebe ovíjejí.
[[ stitchable ]] half4 timeTunnel(float2 position, half4 color, float4 bounds,
                                  float2 center, float radius, float time, float split) {
    float2 d = position - center;
    float r = length(d);
    float outline = clamp(radius * 0.09, 3.0, 12.0);
    if (r > radius + outline) { return half4(0.0h); }

    float full = length(bounds.zw) * 0.55;
    // Menší kruh ukazuje celý tunel zmenšený, takže zvětšování působí jako vlétnutí dovnitř.
    float q = r / min(radius, full);
    float depth = 0.34 / (q + 0.035);
    float angle = atan2(d.y, d.x);
    float twist = angle / (2.0 * M_PI_F) + depth * 0.055 - time * 0.12;
    float travel = depth + time * 3.4;

    float cloud = ringNoise(float2(twist * 8.0, travel * 1.1), 8.0);
    float streak = ringNoise(float2(twist * 46.0, travel * 0.42), 46.0);
    float bands = 0.5 + 0.5 * cos(travel * 3.4 + twist * 4.0 * M_PI_F);
    float light = cloud * 0.62 + bands * 0.34 + streak * 0.22;

    float3 coolDeep = float3(0.05, 0.03, 0.20), coolMid = float3(0.40, 0.18, 0.92), coolHigh = float3(0.24, 0.90, 1.00);
    float3 warmDeep = float3(0.20, 0.05, 0.10), warmMid = float3(0.90, 0.36, 0.14), warmHigh = float3(1.00, 0.84, 0.40);
    float era = smoothstep(-0.10, 0.10, sin(angle + depth * 0.9 - time * 2.2)) * split;
    // Barvy v plochách s ostrou hranou, jako v kresleném filmu.
    float cel = fwidth(light) + 0.012;
    float3 low = mix(coolDeep, warmDeep, era), mid = mix(coolMid, warmMid, era), high = mix(coolHigh, warmHigh, era);
    float3 rgb = mix(low, mix(low, mid, 0.5), smoothstep(-cel, cel, light - 0.36));
    rgb = mix(rgb, mid, smoothstep(-cel, cel, light - 0.52));
    rgb = mix(rgb, mix(mid, high, 0.45), smoothstep(-cel, cel, light - 0.68));
    rgb = mix(rgb, high, smoothstep(-cel, cel, light - 0.82));
    // Světelné čáry, které prolétají kolem.
    float dash = smoothstep(0.80, 0.93, streak) * smoothstep(0.35, 0.65, ringNoise(float2(twist * 46.0 + 7.0, travel * 1.6), 46.0));
    rgb += dash * smoothstep(0.10, 0.55, q) * 0.85;
    // Dálka tmavne, na konci svítí východ.
    rgb *= mix(0.22, 1.12, smoothstep(0.02, 0.55, q));
    rgb += mix(float3(0.62, 0.86, 1.0), float3(1.0, 0.95, 0.86), split) * exp(-q * 13.0) * 1.5;

    float edge = r - radius;
    float band = clamp(radius * 0.10, 3.0, 14.0);
    float3 neon = mix(neonCyan, neonPink, 0.5 + 0.5 * sin(angle - time * 3.0));
    rgb = mix(rgb, neon * 1.15, smoothstep(-band - 1.0, -band, edge));
    rgb = mix(rgb, inkColor, smoothstep(-0.8, 0.8, edge));
    float alpha = 1.0 - smoothstep(outline - 1.2, outline, edge);
    return half4(half3(saturate(rgb) * alpha), half(alpha)) * color.a;
}
