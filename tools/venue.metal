#include <metal_stdlib>
using namespace metal;

// In a person batch UVs store a per-person phase and a blend weight.
// Grounded vertices stay fixed. A separate interval drives raised forearms.
inline float3 venueMotion(float3 p, float2 uv, int kind, float time) {
    if (kind == 14) {
        float sway = saturate(uv.y);
        float hand = saturate(uv.y-1.);
        float phase = uv.x + time*(1.7 + .12*uv.x);
        float a = sin(phase);
        float b = cos(phase*.84+uv.x);
        p += float3(.028*a, .013*b, .034*b)*sway;
        if (hand > 0.) {
            float wave = sin(phase*2.68);
            p += float3(.11*wave, -.036*wave*wave, .13*cos(phase*2.68+.4))*hand;
        }
    } else if (kind == 15) {
        // The three flag artworks occupy adjacent 256px cells in a 4K atlas.
        // Hold the hoist still while faster ripples propagate to the fly.
        float u = saturate((fract(uv.x*16.)*256.-3.)/250.);
        float wave = 9.*u - time*5.6 + dot(p.xz,float2(.11,.22)) + p.y*.37;
        float gust = sin(wave) + .33*sin(wave*2.6 + time);
        p += float3(.18*gust, .105*cos(wave*.83), .095*gust)*u;
    }
    return p;
}
