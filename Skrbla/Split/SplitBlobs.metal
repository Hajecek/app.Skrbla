//
//  SplitBlobs.metal
//  Skrbla
//
//  Bílé kapky, které se slévají a trhají. Každá je x, y, poloměr, protažení (2) a zvlnění (2).
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Hladké sjednocení kapek. `k` říká, na jakou dálku se přitáhnou.
static float blobDistance(float2 p, device const float *blobs, int count, float k) {
    float sum = 0.0;
    for (int i = 0; i + 6 < count; i += 7) {
        float2 q = p - float2(blobs[i], blobs[i + 1]);
        float radius = blobs[i + 2];
        float away = length(q);
        float2 u = q / max(away, 1e-3);
        // Obrys se mění podle úhlu: dvojitá vlna protahuje, trojitá dělá nepravidelnost.
        float wave = blobs[i + 3] * (u.x * u.x - u.y * u.y) + blobs[i + 4] * 2.0 * u.x * u.y
                   + blobs[i + 5] * u.x * (u.x * u.x - 3.0 * u.y * u.y) + blobs[i + 6] * u.y * (3.0 * u.x * u.x - u.y * u.y);
        float inside = min(away / max(radius, 1.0), 1.0);
        float d = away - radius * (1.0 + wave * inside * inside);
        sum += exp(-clamp(d / k, -60.0, 60.0));
    }
    return -k * log(max(sum, 1e-26));
}

[[ stitchable ]] half4 splitBlobs(float2 position, half4 color, float scale, float k,
                                  device const float *blobs, int count) {
    float d = blobDistance(position, blobs, count, k);
    if (d > 3.0) { return half4(0.0); }

    // Normála z rozdílu vzdáleností, spodní hrana je ve stínu.
    float2 normal = float2(blobDistance(position + float2(1, 0), blobs, count, k) - d,
                           blobDistance(position + float2(0, 1), blobs, count, k) - d);
    float alpha = saturate(0.5 - d / max(length(normal), 0.4) * scale);
    if (alpha <= 0.0) { return half4(0.0); }

    float edge = 1.0 - smoothstep(0.0, 30.0, -d);
    float shade = edge * edge * (0.05 + 0.09 * saturate(normal.y * 0.5 + 0.5));
    float3 white = float3(0.995, 0.995, 1.0) - shade * float3(1.0, 1.0, 0.94);
    return half4(half3(white) * half(alpha), half(alpha));
}
