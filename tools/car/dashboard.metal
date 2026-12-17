#include <metal_stdlib>
using namespace metal;

// The wheel screen and shift lights are part of the 3D steering assembly.
// UV ranges 2..3, 4..5 select emissive glass and the LED rail respectively.
// The coordinates in the atlas are in logical units of 512 by 256.
inline float readoutBar(float2 p, float2 ext) {
    float2 delta=abs(p)-ext;
    float dist=length(max(delta,0.))+min(max(delta.x,delta.y),0.)-1.25;
    return 1.-smoothstep(-1.,1.,dist);
}
// The same anti-aliased type as the labels, stored inside the annular
// tyre UV island. Explicit derivatives avoid mip changes at digit boundaries.
inline float dashNumber(float2 d,int value,float scale,texture2d<half> decal) {
    constexpr sampler glyph(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
    float2 g=d/scale;
    float cell=g.x/38.+(value>99?1.:value>9?.5:0.);
    float index=floor(cell+.5);
    float2 loc=float2(38.*(cell-index),g.y);
    float lod=clamp(log2(max(.5,length(fwidth(g)))),0.,1.5);
    if(index<0.||index>(value>99?2:value>9?1:0)||abs(loc.y)>32.)return 0.;
    int fromRight=(value>99?2:value>9?1:0)-int(index);
    int digit=(value/(fromRight==2?100:fromRight==1?10:1))%10;
    float2 texel=float2(1365.+38.*float(digit),326.)+loc;
    return saturate((float(decal.sample(glyph,texel/2048.,level(lod)).r)-.008)*1.01);
}
inline half4 wheelDisplay(float2 uv,float4 state,texture2d<half> decal,float energy=1.) {
    if (uv.x>3.5) {
        float t=uv.x-4.;
        float lamp=floor(t*15.);
        float threshold=(lamp+1.)/15.;
        float lit=smoothstep(threshold-.02,threshold+.02,saturate((state.w-.50)*2.));
        float3 tint=lamp<5.?float3(.10,1.,.18):(lamp<10.?float3(1.,.033,.006):float3(.24,.41,1.));
        float lens=length((float2(fract(t*15.),uv.y)-.5)*2.);
        return half4(half3(mix(float3(.009,.011,.016)+tint*.051,tint*(1.4-.54*lens)+max(.0,.58-lens)*.61,lit)),1.);
    }
    constexpr sampler screen(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
    float2 p=(uv-float2(2.,0.))*float2(512.,256.);
    float3 c=float3(decal.sample(screen,(p+float2(1280.,384.))/2048.).rgb);
    float gear=dashNumber(p-float2(254.,127.),max(0,int(state.y+.5)),2.62,decal);
    float speed=dashNumber(p-float2(413.,117.),clamp(int(state.z+.5),0,999),1.2,decal);
    float charge=dashNumber(p-float2(97.,117.),clamp(int(energy*100.+.5),0,100),1.2,decal);
    c+=gear*float3(.83,.95,.77)+speed*float3(.8,.89,.95);
    c+=charge*(energy>.12?float3(.23,.85,.67):float3(.99,.29,.085));
    float bar=readoutBar(p-float2(254,222),float2(233,5));
    float level=saturate((p.x-21.)/466.);
    if (level<state.w && fract(level*33.)>.11)
        c+=bar*(level<.71?float3(.15,.73,.46):float3(.99,.13,.08));
    // The display sits beneath smoked, coated glass. Resolve the backlight
    // grid only when the close view has enough pixels to show the spacing.
    float grid=1.-smoothstep(.25,.8,fwidth(p.y));
    c*=.91+.037*grid*cos(p.y*3.14159);
    c+=float3(.005,.008,.012)*(1.1+.69*smoothstep(.04,.56,uv.x-2.-uv.y));
    return half4(half3(c),1.);
}

// Integrate the tyre stencils along the arc swept over the shutter interval.
// Body velocity alone misses a fast rotating wheel and aliases its lettering.
inline float3 tyreExposure(float2 uv,float3 centre,float angularSpeed,float shutter,texture2d<half> decal) {
    if (angularSpeed<5. || shutter<=0.) return centre;
    float2 q=uv-float2(.75,.25);
    // Constant-colour hub fasteners also pass the radius test. Their swatch
    // lives outside the sidewall chart and must not rotate across the gloves.
    if(abs(dot(q,q)-.044)>.020) return centre;
    float spread=min(.9,angularSpeed*.0032);
    // Nine taps spaced by a fixed angle, with a gradually wider mip footprint
    // between samples. Preserve the radial outline and the moulded shoulders.
    float lod=max(0.,log2(spread*27.));
    float2 dir=float2(cos(spread/9.),sin(spread/9.));
    float2x2 rotate=float2x2(dir,float2(-dir.y,dir.x));
    constexpr sampler tap(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
    float2 a=q,b=q;
    half3 col=half3(centre);
    for(int k=0;k<4;++k) {
        a=rotate*a;
        b=b*rotate;
        col+=decal.sample(tap,float2(.75,.25)+a,level(lod)).rgb;
        col+=decal.sample(tap,float2(.75,.25)+b,level(lod)).rgb;
    }
    return float3(col)*(1./9.);
}
