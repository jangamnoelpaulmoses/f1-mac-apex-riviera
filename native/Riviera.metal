#include <metal_stdlib>
using namespace metal;

// All lighting and camera effects operate in linear HDR. Geometry is in metres.
// The scene target's alpha holds signed linear depth (negative for moving cars).
struct Vertex { packed_float3 point, normal; packed_float2 uv; packed_float3 tint; };
struct View {
    float4x4 clip, light, farLight, previous;
    float4 eye, sun, right, up, forward, params, lens, viewport;
    float4 temporal;
    float4 weather, pavement, event, climate;
};
struct Object {
    float4x4 model;
    float4 material, animation, state, strike, aero;
};
struct Surface {
    float4 position [[position]];
    float3 p;
    half3 n;
    float2 uv;
    half3 tint;
};
inline float canopyLevel(float2 uv) {
    // The tall tree sheet has a shorter first row than the undergrowth.
    if(uv.x<1.)return 1.-fract(uv.y*2.);
    return uv.y<=565./1254. ? 1.-uv.y*(1254./565.):(1.-uv.y)*(1254./689.);
}
// The visible mesh, its reflection and the depth passes sample the same deformation.
inline float3 worldPoint(Vertex vertexData, constant Object &o, float time) {
    int kind=int(o.material.x);
    float3 p=vertexData.point;
    float2 uv=vertexData.uv;
    // UV integer tags mark articulated flaps and the three chassis
    // surfaces. Apply identical geometry to lighting, mirrors and shadows.
    if(kind==11 && uv.x>=10.) {
        int tag=int(uv.x);
        if(tag<=13) {
            float2 hinge = tag==10 ? float2(.837,-2.312):tag==11 ? float2(.947,-2.414):
                           tag==12 ? float2(.145,2.545):float2(.212,2.428);
            float a=-o.aero.w*(tag==10 ? .47:tag==11 ? .62:tag==12 ? .25:.31);
            float2 r=p.yz-hinge;
            p.yz=hinge+float2(cos(a)*r.x-sin(a)*r.y,sin(a)*r.x+cos(a)*r.y);
        } else if(tag==14) {
            p.x*=o.aero.x;
            p.y+=(o.aero.x-.985)*.80*smoothstep(0.,.6,p.y)*(1.-smoothstep(-.62,.48,p.z));
        } else if(tag==15) {
            p.x*=o.aero.y;
            p.y+=(o.aero.y-1.)*.39*smoothstep(.32,.9,p.y)*(1.-smoothstep(-1.1,-.35,p.z));
        } else if(tag==16) p.x*=mix(1.,o.aero.z,smoothstep(.99,2.15,p.z));
    }
    if(kind==25) {
        // Each group keeps its own motion phase and floor position.
        float id=floor(uv.x);
        float beat=sin(time*(1.26+.018*id)+id*5.75);
        float stand=smoothstep(.34,.93,sin(time*1.88+id*.78))*o.state.x;
        p.y+=.021*beat+stand*.197;
        p.xz+=float2(.032,.021)*beat;
    } else if(kind==24) {
        float id=floor(uv.x);
        float height=1.-fract(uv.y*2.);
        float reaction=saturate(o.state.x);
        float rhythm=time*(1.7+.23*fmod(id,5.))+id*3.62;
        float jump=max(0.,sin(rhythm*2.63)-.25);
        float upper=smoothstep(.19,.83,height);
        // Feet at rest, weight shift through the knees, a quick jump as
        // cars pass. Different phases avoid a synchronised crowd wave.
        p.y+=reaction*jump*jump*.154+upper*(.012+.032*reaction)*sin(rhythm);
        p.xz+=float2(sin(rhythm),cos(rhythm*.79))*upper*(.025+reaction*.047);
    } else if(kind==21) {
        p.x+=uv.x*.22*sin(time*5.8+uv.x*4.);
        p.y+=uv.x*(.31*cos(time*6.3)+.074*sin(time*12.+uv.x*5.));
    } else if(kind==14 || kind==15) {
        float action=o.state.x;
        p=venueMotion(p,uv,kind,time*(1.+o.state.y*.35));
        if(kind==14) {
            float effort=saturate(uv.y);
            if(o.state.w>1.5){
                // The tyre gun and mechanic pull back between bursts.
                float beat=sin(8.*time+p.z);
                p.x+=sign(p.x)*.076*beat*effort;
                p.y+=.047*cos(time*10.+p.z)*effort;
            } else {
                float breath=sin(uv.x+time*6.8);
                p.y+=action*effort*(o.state.w>.5?.145+.075*breath:-.071);
                p.x+=action*effort*.059*breath;
                p.z+=action*.15*saturate(uv.y-1.)*cos(uv.x+time*9.7);
            }
        }
    } else if(kind==11 && o.state.w==0. && (o.state.x>0. || o.state.y>0.)){
        float side=p.x>=0.?1.:-1.;
        float t=smoothstep(-.46,.46,p.x);
        float2 hit=mix(o.strike.xy,o.strike.zw,t);
        float broken=smoothstep(2.28,2.66,p.z)*smoothstep(.13,.74,abs(p.x))*hit.x;
        float tail=smoothstep(1.92,2.5,-p.z)*hit.y;
        p.z+=tail*.14-broken*.34;
        p.y+=broken*.23-tail*max(.0,p.y-.36)*.68;
        p.x-=side*(broken*.17+tail*.08*smoothstep(.12,.47,abs(p.x)));
    }
    else if(kind==16) {
        float2 delta=p.xz-float2(212.,522.);
        float angle=.085*time;
        float s=sin(angle),c=cos(angle);
        p.xz=float2(delta.x*c-delta.y*s,delta.x*s+delta.y*c)+float2(212.,522.);
        p.y+=1.15*sin(.87*time+uv.x)+.48*uv.y*sin(13.*time+uv.x)*smoothstep(.18,.63,sin(.68*time+uv.x));
    } else if(kind==17) {
        p.y+=.095*sin(1.55*time+uv.x);
        p.x+=.22*uv.y*sin(time*6.+uv.x);
    } else if(kind==23) {
        float branch=canopyLevel(uv);
        float wave=dot(p.xz,float2(.19,.057))+time*1.43;
        p.xz+=float2(.105,.068)*(sin(wave)+.41*sin(p.y*.86+wave*2.74))*branch*branch;
    } else if(kind==18 || kind==19) {
        float wind=dot(p.xz,float2(.077,.055))+time*1.85;
        float sway=(kind==18?.205*uv.x:.066*(1.-uv.y))*smoothstep(.7,4.,p.y);
        p.xz+=float2(1.,.46)*sway*(sin(wind)+.24*sin(wind*2.4+p.y*.63));
    } else if(kind==11 && abs(o.material.y-.48)<.001 && p.z<.48) {
        // The glove follows the grip. Gradually cancel wheel rotation toward the elbow.
        float a=-o.animation.x*(1.-smoothstep(.255,.48,p.z));
        float2 arm=p.xy-float2(0.,.755);
        p.xy=float2(arm.x*cos(a)-arm.y*sin(a),arm.x*sin(a)+arm.y*cos(a))+float2(0.,.755);
    }
    float3 result=(o.model*float4(p,1)).xyz;
    if(kind==11 && o.state.w>=1. && o.state.w<=4. && o.state.y>.5){
        float bottom=dot(result-o.model[3].xyz,float3(0,1,0));
        result.y+=.056*(1.-smoothstep(-.37,-.16,bottom));
        result.xz+=.035*o.model[0].xz*(1.-smoothstep(-.29,-.21,bottom));
    }
    return result;
}
vertex Surface geometry(uint id [[vertex_id]], const device Vertex *mesh [[buffer(0)]],
                        constant View &v [[buffer(1)]], constant Object &o [[buffer(2)]]) {
    Vertex a=mesh[id];
    float4 p=float4(worldPoint(a,o,v.eye.w),1);
    Surface out;
    out.position=v.clip*p;
    out.p=p.xyz;
    out.n=half3((o.model*float4(float3(a.normal),0)).xyz);
    out.uv=a.uv;
    if(o.material.x==11. && out.uv.x>=10.)out.uv.x=fract(out.uv.x);
    out.tint=half3(a.tint);
    return out;
}
vertex float4 castShadow(uint id [[vertex_id]], const device Vertex *mesh [[buffer(0)]],
                        constant View &v [[buffer(1)]], constant Object &o [[buffer(2)]]) {
    return v.light*float4(worldPoint(mesh[id],o,v.eye.w),1);
}
constexpr sampler repeatUV(coord::normalized,address::repeat,filter::linear,mip_filter::linear,max_anisotropy(4));
constexpr sampler atlas(coord::normalized,address::repeat,filter::linear,mip_filter::linear);
constexpr sampler depthSampler(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::less_equal);
constexpr sampler screenUV(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
constexpr sampler pointUV(coord::normalized,address::clamp_to_edge,filter::nearest);
struct Leaf { float4 pos [[position]];float2 uv; };
vertex Leaf leafVertex(uint id [[vertex_id]],const device Vertex *mesh [[buffer(0)]],constant View &v [[buffer(1)]], constant Object &o [[buffer(2)]]) {
    return {v.light*float4(worldPoint(mesh[id],o,v.eye.w),1.),float2(mesh[id].uv)};
}
fragment void leafDepth(Leaf s [[stage_in]], texture2d<half> leaves [[texture(0)]]) {
    if(leaves.sample(atlas,s.uv).a<.36h)discard_fragment();
}
float sunExposure(float3 p,float3 n,constant View &v,depth2d<float> map,depth2d<float> farMap) {
    float3 s=(v.light*float4(p+n*v.params.z*.00032,1)).xyz;
    float fade=smoothstep(.80,.995,max(abs(s.x),abs(s.y)));
    float nearLit=1.,farLit=1.;
    if(fade<1.){
        float2 uv=s.xy*float2(.5,-.5)+.5;
        float d=s.z-.000062;
        float2 t=float2(.62/map.get_width(),.62/map.get_height());
        nearLit=.25*(map.sample_compare(depthSampler,uv-t,d)+map.sample_compare(depthSampler,uv+t,d)
                    +map.sample_compare(depthSampler,uv+t*float2(1,-1),d)+map.sample_compare(depthSampler,uv+t*float2(-1,1),d));
    }
    if(fade>0.){
        s=(v.farLight*float4(p+n*.062,1)).xyz;
        if(max(abs(s.x),abs(s.y))<1.)farLit=farMap.sample_compare(depthSampler,s.xy*float2(.5,-.5)+.5,s.z-.00014);
    }
    return mix(nearLit,farLit,fade);
}
constant float3 sunColor=float3(1.,.713,.454);
constant float3 coolSky=float3(.255,.330,.46);
float3 atmosphere(float3 n, float3 sun, texture2d<half> panorama,constant View &v) {
    float u=.60+(atan2(n.z,n.x)-atan2(sun.z,sun.x))*.15915494;
    float h=max(n.y,-.042);
    float2 uv=float2(fract(u+v.climate.w),.955224-asin(clamp(h,-1.,1.))*.608);
    float3 base=float3(panorama.sample(atlas,uv,level(0.)).rgb);
    float fall=1.-smoothstep(-.025,.46,n.y);
    float3 tint=mix(float3(.61,.83,1.14),float3(1.53,1.09,.89),fall);
    float r=distance(n,normalize(float3(sun.x,v.weather.y,sun.z)));
    float3 c=pow(max(base,.001),float3(1.68))*tint*1.03;
    c+=float3(1.,.49,.175)*(.026/(.017+r)+.20*exp(-r*8.));
    c+=float3(1.,.81,.53)*(24.*(1.-smoothstep(.010,.011,r))+1.55*exp(-r*42.));
    float noon=smoothstep(.25,.71,v.weather.y);
    c=mix(c,float3(.25,.52,.96)+base*1.04,noon*smoothstep(.11,.23,r));
    c=mix(c,float3(.72,.53,.439),.48*(1.-smoothstep(-.03,.024,n.y)));
    float3 storm=float3(.34,.405,.48)*(.39+dot(base,float3(.30,.83,.16)))*(.76+fall*.36);
    c=mix(c,storm,saturate(v.weather.x*1.17));
    float3 dark=float3(.008,.024,.064)*(.32+base*.86)+float3(.109,.057,.032)*pow(fall,4.);
    return mix(c,dark,v.weather.z);
}
struct SkyV {float4 pos [[position]];float3 ray;};
vertex SkyV skyVertex(uint id [[vertex_id]],constant View &v [[buffer(1)]]) {
    float2 xy=float2(id==1?3:-1,id==2?3:-1);
    SkyV out;
    out.pos=float4(xy,0,1);
    out.ray=v.forward.xyz+v.right.xyz*(xy.x-v.params.x)*v.right.w+v.up.xyz*(xy.y-v.params.y)*v.up.w;
    return out;
}
fragment half4 skyFragment(SkyV in [[stage_in]],constant View &v [[buffer(1)]],
                           texture2d<half> sky [[texture(1)]],texture2d<half> midday [[texture(10)]],
                           texture2d<half> storm [[texture(11)]]) {
    float3 n=normalize(in.ray);
    float3 skyLight=atmosphere(n,v.sun.xyz,sky,v);
    float u=.601+(atan2(n.z,n.x)-atan2(v.sun.z,v.sun.x))*.15915494;
    float2 coord=float2(fract(u+v.climate.w*.22),.5-asin(max(-.009,n.y))*.31831);
    float brightness=smoothstep(.21,.67,v.weather.y);
    float3 clear=float3(midday.sample(atlas,coord,level(0.)).rgb);
    clear=pow(clear,float3(1.36))*2.14*float3(.83,.94,1.1);
    skyLight=mix(skyLight,clear,brightness);
    if(v.weather.x>0.) {
        float3 cloud=float3(storm.sample(atlas,coord,level(0.)).rgb);
        float3 heavy=mix(cloud*float3(.61,.76,.97),float3(.19,.235,.277),.13);
        skyLight=mix(skyLight,heavy,min(1.,v.weather.x*1.28)*(1.-v.weather.z));
    }
    return half4(half3(skyLight),2000.h);
}
float fresnel(float n) {
    float a=1.-saturate(n);return a*a*a*a*a;
}
float3 mist(float3 c, float dist, float3 viewDir,float3 sun,bool ridge,constant View &v) {
    float toward=saturate(dot(viewDir,sun));
    float3 haze=mix(float3(.19,.254,.32),float3(.70,.47,.29),pow(toward,3.));
    float amount=1.-exp(-dist*(ridge?.00065:.00093));
    haze=mix(haze,float3(.265,.314,.377),v.weather.x);
    haze=mix(haze,float3(.025,.035,.068),v.weather.z);
    amount+=(1.-amount)*(1.-exp(-dist*.0024*v.weather.x));
    return mix(c,haze,saturate(amount)) + sunColor*pow(toward,18.)*.16*min(dist/180.,1.)*(1.-v.weather.x)*(1.-v.weather.z);
}
// Shade overlapping leaves and distant spectators independently of the road
// and vehicle BRDF. Opaque geometry fills depth first, particularly important
// looking through the tree-lined chicanes where many crowns overlap.
fragment half4 cutoutShade(Surface in [[stage_in]],constant View &v [[buffer(1)]],
                        constant Object &o [[buffer(2)]],texture2d<half> tex [[texture(0)]],
                        depth2d<float> farMap [[texture(7)]]) {
    if(v.params.w==2 && dot(float4(in.p,1.),v.pavement)<.022)discard_fragment();
    half4 art=tex.sample(atlas,in.uv);
    if(art.a<.372h) discard_fragment();
    float3 ray=in.p-v.eye.xyz;
    float z=max(.01,dot(ray,v.forward.xyz)),dist=max(.001,length(ray));
    ray/=dist;
    float3 shadow=(v.farLight*float4(in.p+float3(0,.18,0),1)).xyz;
    float lit=farMap.sample_compare(depthSampler,shadow.xy*float2(.5,-.5)+.5,shadow.z-.00023);
    float3 rgb=float3(art.rgb*in.tint);
    float rain=v.weather.x,night=v.weather.z;
    float3 tint=mix(sunColor,float3(1.,.97,.915),smoothstep(.23,.57,v.weather.y));
    float3 direct=tint*(1.-night)*(1.-rain*.91);
    if(o.material.x==23.) {
        float h=canopyLevel(in.uv);
        float sunlit=smoothstep(.41,.69,h)*.19+.39+.23*pow(saturate(dot(ray,v.sun.xyz)),4.);
        float interior=1.-smoothstep(.48,.92,h);
        float3 skyBounce=float3(.23,.279,.342)*(.58+h*.36)*(1.-.72*night);
        rgb=mix(rgb,float3(dot(rgb,float3(.26,.65,.09))),.24);
        rgb*=skyBounce+direct*sunlit*(1.12+.54*lit)*(1.-.52*interior);
        rgb+=float3(.018,.019,.013)*lit*h*h*(1.-night);
    }else{
        float facing=abs(dot(float3(in.n),v.sun.xyz));
        float3 ambient=mix(float3(.246,.286,.355),float3(.34,.37,.42),night);
        rgb*=ambient+direct*(.27+lit*(.39+.53*facing));
    }
    return half4(half3(mist(rgb,dist,ray,v.sun.xyz,false,v)),half(z));
}
fragment half4 shade(Surface in [[stage_in]],constant View &v [[buffer(1)]],
                     constant Object &o [[buffer(2)]],texture2d<half> tex [[texture(0)]],
                     texture2d<half> sky [[texture(1)]],texture2d<half> grain [[texture(2)]],
                     texture2d<half> rubber [[texture(3)]],depth2d<float> shadows [[texture(4)]],
                     texturecube<half> reflections [[texture(5)]],texture2d<half> planar [[texture(6)]],
                     depth2d<float> farShadows [[texture(7)]],texture2d<half> asphalt [[texture(8)]],
                     texture2d<half> rear [[texture(9)]],
                     texture2d<half> trackTex [[texture(12)]],texture2d<half> trackN [[texture(13)]],
                     texture2d<half> trackR [[texture(14)]],texture2d<half> grass [[texture(15)]],
                     texture2d<half> gravel [[texture(16)]],texture2d<half> apron [[texture(17)]],
                     const device float *drying [[buffer(3)]]) {
    int kind=int(o.material.x);
    float3 p=in.p,delta=v.eye.xyz-p;
    float z=max(.01,dot(-delta,v.forward.xyz));
    if(v.params.w==2 && dot(float4(p,1.),v.pavement)<.022)discard_fragment();
    if(kind==11 && in.uv.x>5.9) {
        bool left=in.uv.x<7.5;
        float2 uv=in.uv-float2(left?6.:8.,0.);
        float2 coord=float2((left ? .99:.61)-uv.x*.6,uv.y);
        half3 glass=half3(.105,.159,.222);
        if(v.forward.w>.5 && dot(delta,delta)<6.25)
            glass=rear.sample(screenUV,coord).rgb*half3(.68,.8,.94)+half3(.012,.016,.021);
        else if(v.params.w>.5) {
            float3 dir=normalize(float3(o.model[2].xyz*(-1.)+float3(0.,.11,0.)));
            glass=reflections.sample(screenUV,dir,level(1.7)).rgb*.76h;
        }
        float2 edge=abs(2.*uv-1.);
        return half4(glass*half(1.-.68*smoothstep(.89,1.,max(edge.x,edge.y))),half(-z));
    }
    if(kind==11 && in.uv.x>1.9) {
        half4 dash=wheelDisplay(in.uv,o.animation,tex,o.state.z);
        return half4(dash.rgb,half(-z));
    }
    float len=max(length(delta),.0001);
    float3 eye=delta/len;
    float3 n=normalize(float3(in.n)+float3(0,.00001,0));
    if(dot(n,eye)<0.)n=-n;
    float3 light=v.sun.xyz;
    float height=saturate(.5+n.y*.5);
    float3 amb=mix(float3(.098,.093,.092),coolSky,height);
    float3 base=float3(in.tint);
    float cover=kind==6 ? 1.:sunExposure(p,n,v,shadows,farShadows);
    float rain=v.weather.x,night=v.weather.z;
    float warm=1.-smoothstep(.23,.57,v.weather.y);
    float3 key=mix(float3(1.02,.968,.89),sunColor,warm)*(2.43*cover);
    key*=(1.-.93*rain)*(1.-night);
    amb=mix(amb,amb.bbb*float3(.75,.84,.93),rain);
    amb=mix(amb,float3(.022,.044,.092)+float3(.065,.066,.075)*height,night);
    // Warm bounce from pavement onto downward-facing panels.
    amb+=float3(.048,.037,.025)*(1.-height)*cover*(1.-night);
    if(night>.001 && kind!=6 && kind!=20) {
        float flood=.22+.37*height*height;
        amb+=night*float3(.79,.85,1.)*flood;
    }
    float ndl=saturate(dot(n,light)),ndv=saturate(dot(n,eye));
    float3 H=normalize(light+eye);
    float ndh=saturate(dot(n,H));
    if(kind==22){
        float2 uv=p.xz;
        float x=abs(in.uv.x),d=1.-in.uv.y;
        float soil=float(grass.sample(atlas,uv*.039).r);
        float3 turf=float3(grass.sample(repeatUV,uv*.29).rgb)*float3(.44,.72,.45);
        turf*=.48+soil*2.+.076*cos(d*.81);
        float3 stone=float3(gravel.sample(repeatUV,uv*.341).rgb)*float3(.44,.407,.36);
        stone*=.62+soil*1.46;
        float aggregate=float(apron.sample(repeatUV,uv*.48).g);
        float3 tarmac=float3(.94,.96,1.02)*aggregate*(1.16+soil*.81);
        float3 shoulder=mix(turf,stone,smoothstep(.13,.76,base.g+.58*(soil-.17)));
        float3 surface=mix(shoulder,tarmac,max(base.b,1.-smoothstep(9.67,9.71,x)));
        float q=d*(2414.*v.climate.x);
        float striping=step(.5,fract(q*.5));
        float3 paint=mix(float3(.31,.018,.016),float3(.52,.53,.525),striping);
        if(x>8.48)paint=float3(.018,.133,.068);
        float seam=1.-smoothstep(.456,.5,abs(fract(q)-.5));
        paint*=.66+.34*seam;
        float grime=saturate(.76+5.*(aggregate-.048)+soil*.51);
        float edge=smoothstep(7.15,7.31,x)*(1.-smoothstep(8.32,8.55,x));
        float chips=float(asphalt.sample(atlas,uv*.243).g);
        float scuffs=float(rubber.sample(repeatUV,float2(x*.08,d*.013)).r);
        float heel=x+.41*sin(d*.121)+.023*d;
        float contact=1.-smoothstep(.05,.31,abs(fract(heel/1.87+.17)-.5));
        float brushing=saturate(.8+.23*sin(31.*x+19.*chips)+.51*sin(.56*d+3.*soil));
        float rubbering=grime*(1.-.56*edge*contact*brushing)*(.37+.64*scuffs);
        rubbering*=.51+.49*smoothstep(.022,.063,chips);
        // Shallow cast-in ribs catch highlights along the rumble strip.
        float rib=fract(q*11.);
        float relief=(1.-smoothstep(.0,.19,rib))*(1.-smoothstep(.04,.38,fwidth(q)));
        paint*=1.-.25*relief*edge;
        paint=mix(tarmac,paint,smoothstep(.08,.64,rubbering))*rubbering;
        float curb=base.r*(1.-smoothstep(9.61,9.7,x));
        base=mix(surface,paint,curb);
        base*=amb+key*ndl;
        base*=1.-.42*v.lens.y;
        base+=fresnel(ndv)*float3(.015,.019,.021)*(.64+v.lens.y)*(.25+.75*cover);
    } else if(kind==2 || kind==12 || kind==13) {
        // A damp top layer catches low-angle light. The worn racing line holds
        // less water than the rough edges and the transverse concrete joins.
        float2 road=float2(in.uv.x,1.-in.uv.y);
        // Use a world-space aggregate so the stone size remains constant
        // through tight chicanes. Only rubber and repairs follow the ribbon.
        float2 uv=p.xz*.477;
        float2 stoneUV=uv+float2(.241,.042);
        float scan=float(trackTex.sample(repeatUV,stoneUV).g);
        float roughness=float(trackR.sample(atlas,stoneUV).r);
        float detail=float(asphalt.sample(repeatUV,uv).r);
        float dirt=float(asphalt.sample(atlas,road*float2(.061,.044)).r);
        float mottling=float(asphalt.sample(atlas,road*float2(.132,.084)).r);
        float2 g=float2(trackN.sample(atlas,stoneUV).rg)-.5;
        float2 g2=float2(grain.sample(atlas,uv*.092).rg)-.5;
        float2 g3=float2(grain.sample(atlas,uv*.019).rg)-.5;
        float2 traces=float2(road.x*.0416667+.5,road.y*round(.0152/v.climate.x)*v.climate.x);
        float wear=float(rubber.sample(repeatUV,traces).r);
        float x=abs(road.x);
        float side=abs(road.x-base.x);
        float band=1.-smoothstep(.17,1.15,abs(side-.93));
        float polish=band*base.y;
        float paving=float(apron.sample(atlas,road*float2(.092,.056)).r);
        float wet=v.lens.y*saturate(.48+(dirt-.060)*11.+(mottling-.050)*6.5+smoothstep(4.,8.,x)*.26);
        float sector=fract(road.y*v.climate.x)*512.;
        int row=int(sector)%512, next=(row+1)%512;
        float lane=clamp(road.x+11.5,.0,22.9999);
        int bin=int(lane);
        float2 a=float2(drying[24*row+bin],drying[24*row+bin+1]);
        float2 b=float2(drying[24*next+bin],drying[24*next+bin+1]);
        float2 tracks=mix(a,b,fract(sector));
        float cleared=max(.0,mix(tracks.x,tracks.y,fract(lane))-v.climate.y);
        float pool=max(0.,sin(road.y*.137+road.x*.38)+cos(road.y*.051-road.x*.64)-1.1);
        wet=clamp(wet*(.84+.016*x-cleared)+.45*pool*v.lens.y,0.,1.57);
        float micro=clamp(detail*12.3,.28,1.52);
        if(night>.001){
            float cell=(road.y+135.)/53.;
            float along=(fract(cell+.5)-.5)*53.;
            float across=road.x-11.42*(cos(round(cell)*3.1415926)>0.?1.:-1.);
            float3 beam=normalize(float3(-across,10.5,-along));
            float attenuation=165./(110.+across*across+along*along);
            amb+=float3(.94,.968,1.)*attenuation*night;

            amb+=night*.25*attenuation*saturate(beam.y);
            float streak=pow(saturate(1.-abs(across)*.073),6.)*wet;
            amb+=night*float3(.48,.59,.76)*streak*attenuation;
        }
        if(kind==2) {
            float density=clamp(.019+detail*.42+scan*1.19,.024,.157);
            float joint=abs(fract((road.x+.15*g3.x)*.279+.47)-.5);
            float seam=1.-smoothstep(.0004,max(.002,fwidth(road.x)*.25),joint);
            float patch=saturate(.38+(paving-.054)*5.+(dirt-.066)*5.6);
            float tar=1.-.33*seam*(.3+.7*patch);
            float laneDirt=1.-.32*polish-.105*(1.-smoothstep(.75,2.4,side))*base.y;
            // Tyre marbles accumulate away from the line. Faded saw cuts
            // split the resurfaced portions into offset transversal strips.
            float edgeGrain=smoothstep(4.27,6.91,x);
            laneDirt*=1.-edgeGrain*max(0.,.57-wear);
            float across=abs(fract((road.y+road.x*.16+.067*g2.x)*.0227)-.5);
            float cut=1.-smoothstep(.0001,.00055+fwidth(across)*.44,across);
            laneDirt*=1.-.31*cut*(.3+.7*patch);
            float repairs=smoothstep(.02,.21,fract(road.x*.279+.47));
            laneDirt*=.924+.077*repairs+.26*(paving-.052);
            density*=tar*laneDirt*(.85+.33*patch)*(.41+.59*wear*wear);
            base=float3(.975,.988,1.)*density*(.98-.44*wet);
        }else{
            float chalk=clamp(.45+detail*7.9,.19,1.08);
            base*=chalk*(.23+.74*wear)*(.59+2.46*dirt);
            base=mix(float3(.037),base,smoothstep(.023,.054,detail));
            if(kind==13){
                float join=abs(fract(road.y*(1192.*v.climate.x))-0.5)*2.;
                float r=1.-smoothstep(0.958,1.,join);
                base*=.29+.69*r;
                base*=.61+.36*smoothstep(7.17,7.36,x);
                base*=.93+.07*sin(road.y*55.);
            }
        }
        float3 N=normalize(n+float3(g.x,0.,g.y)*.47+float3(g2.x,0.,g2.y)*.086);
        float graze=fresnel(ndv);
        float lobe=saturate(dot(N,H));
        float glint=saturate((.81-roughness)*9.+.52);
        float sunspot=(pow(lobe,27.)*.032+pow(lobe,206.)*.084)*(.53+glint);
        float3 daylight=amb+key*ndl;
        base=base*daylight + key*sunspot*micro*(.65+wet*1.62)*wear;
        float3 reflection=float3(.20,.26,.34);
        if(v.lens.y>.02 && v.params.w==1 && planar.get_width()>1){
            float2 screen=in.position.xy/v.viewport.zw;
            float2 rough=g*.061+g2*.064+g3*.044;
            screen+=rough*float2(.23,1.)*(.81+min(.85,len*.025));
            float spread=clamp(2.77-wet*1.19+len*.017,1.,4.);
            reflection=float3(planar.sample(screenUV,screen,level(spread)).rgb);
            float strength=min(.79,(.11+graze*.69)*wet*(.36+micro*.67))*(1.-smoothstep(28.,95.,len));
            base=mix(base,reflection,strength);
        }
        float grazing=graze*wear*(.38+.62*cover)*(1.-night*.74);
        base+=float3(.029,.035,.041)*grazing*(.75+.44*glint);
        base*=1.-.78*smoothstep(10.4,12.,x);
    } else if(kind==5){
        float2 swell=p.xz*float2(.052,.077)+float2(v.eye.w*.09,v.eye.w*.063);
        float2 wind=float2(grain.sample(atlas,swell*.023,level(2.)).rg)-.5;
        float2 ripples=float2(grain.sample(atlas,swell*.168,level(1.8)).rg)-.5;
        float2 slope=wind*.35+ripples*.275;
        float3 wave=normalize(float3(slope.x,1.,slope.y));
        float3 ray=reflect(-eye,wave);
        float glare=dot(ray,normalize(float3(light.x,v.weather.y,light.z)));
        float3 water=float3(.008,.055,.086);
        float3 coast=float3(.16,.24,.30);
        if(v.params.w>.5)coast=float3(reflections.sample(screenUV,ray,level(1.35)).rgb);
        base=mix(water,coast,.21+.29*fresnel(abs(dot(eye,wave))));
        base+=float3(.014,.044,.065)*saturate(.5+wind.x*4.);
        base+=float3(1.,.63,.27)*(1.-night)*(1.-rain)*(pow(saturate(glare),167.)*.25+pow(saturate(glare),3900.)*2.8);
    } else {
        float4 map=float4(1.);
        if(o.material.w>.5)map=float4(tex.sample(repeatUV,in.uv));
        if(kind==11 && o.state.w>0.5 && o.state.w<4.5) {
            // Recolour the sidewall stencils independently of the livery.
            float3 local=(p-o.model[3].xyz)*float3x3(o.model[0].xyz,o.model[1].xyz,o.model[2].xyz);
            float radial=length(local.yz);
            if(radial>.225 && radial<.331)map.rgb=tyreExposure(in.uv,map.rgb,abs(o.animation.y),v.lens.z,tex);
            if(radial>.225 && radial<.331 && map.r>.085){
                float3 ink=o.state.x<1.5?float3(1.,.074,.022):o.state.x<2.5 ? float3(.96,.922,.87):float3(.025,.318,1.);
                map.rgb=mix(map.rgb,ink*map.r,smoothstep(.1,.33,map.r));
            }
            if(radial>.333 && o.state.x>2.5) {
                float angle=atan2(local.y,local.z);
                float tread=abs(fract((angle*5.41+abs(local.x)*3.5))-.5);
                float groove=abs(fract(local.x*14.)-.5);
                float visibility=1.-smoothstep(2.,14.,len);
                map.rgb*=1.-.68*visibility*(1.-smoothstep(.016,.095,min(groove,tread)));
            }
        }
        if(kind==7)return half4(0,0,0,half(map.a*.98));
        if(kind==4)return half4(half3(map.rgb)*.65h,half(map.a*.75));
        if(kind==9)return (in.uv.x<=v.sun.w)?half4(9.,.12,.03,half(z)):half4(.024,.003,.001,half(z));
        if(kind==8)return half4(half3(7.6,.075,.004)*half(o.animation.x*o.animation.x),half(-z));
        base*=map.rgb;
        if(kind==1)base*=2.4+night*3.2;
        else if(kind==21)base=float3(1.33,.791,.013)*(.86+.12*sin(v.eye.w*9.+in.uv.x*5.));
        else if(kind==6) {
            base*=amb+sunColor*ndl*1.26*(1.-night)*(1.-.71*rain);
        } else {
            float metal=o.material.z,rough=o.material.y;
            float3 diffuse=base*(amb+key*ndl);
            if(kind==20) {
                // Only the blue-grey glazing catches moving sky reflections.
                float2 pane=fract(in.uv*float2(8.,12.));
                float seam=1.-smoothstep(.76,.85,pane.y);
                float glazing=seam*smoothstep(.005,.058,map.b-map.r*.81);
                float3 ray=reflect(-eye,n);
                float3 gloss=atmosphere(ray,light,sky,v);
                float2 window=floor(in.uv*float2(8.,12.));
                float lit=fract(52.982*fract(dot(window,float2(.06711056,.00583715))));
                float angle=.073+.19*fresnel(ndv);
                base=mix(diffuse,min(gloss,float3(2.8)),angle*glazing);
                base+=night*glazing*smoothstep(.48,.57,lit)*mix(float3(1.,.50,.16),float3(.51,.76,1.),pow(lit,7.));
                base+=float3(.25,.12,.04)*smoothstep(.25,.58,map.r)*(1.-smoothstep(.08,.16,map.b))*seam;
            } else if(kind==14) {
                float wrap=.18+.82*saturate(dot(n,light)*.7+.3);
                base*=amb*1.19+key*wrap*.86;
                base+=float3(.036,.03,.023)*fresnel(ndv)*cover;
            } else if(kind==15) {
                base*=amb+sunColor*(.32+cover*(.45+.69*abs(dot(n,light))));
            } else if(kind==10 || kind==11) {
                float3 r=reflect(-eye,n);
                float3 env;
                if(v.params.w>.5)env=float3(reflections.sample(screenUV,r,level(rough*5.6)).rgb);
                else env=r.y>0?atmosphere(r,light,sky,v):float3(.051);
                float3 f0=mix(float3(.037),base,metal);
                float3 f=f0+(1.-f0)*fresnel(ndv);
                float a2=pow(max(.14,rough),4.);
                float b=ndh*ndh*(a2-1.)+1.;
                float spec=min(64.,a2/(3.14159*b*b));
                float coat=kind==11 && rough<.3 ? .022:0.;
                float reflectivity=kind==10 ? 1.08:rough>.465 ? .24:rough>.35 ? .48:.88;
                if(kind==11){
                    // Finite area of the sky and ground horizon, attenuated
                    // toward the footwell and concave underbody.
                    float visibility=mix(.31,1.,smoothstep(-.35,.34,r.y));
                    float bounce=saturate(p.y-o.model[3].y+.16);
                    env*=mix(visibility,1.,bounce);
                    env=env/(1.+env*.114);
                    spec*=.74;
                }
                base=diffuse*(1.-metal*.55)+(f+coat)*(env*reflectivity+key*spec*ndl*(rough>.64?.21:.55));
                if(kind==11) {
                    // The surrounding pit walls and the sky fill the dark side of the car.
                    float3 fill=mix(float3(.085,.097,.117),float3(.19,.21,.24),v.lens.x);
                    base+=float3(in.tint.rgb)*map.rgb*fill*(1.-ndl*cover*.78);
                    float ao=mix(.42,1.,smoothstep(.04,.55,p.y-o.model[3].y+(o.state.w>=1.?.355:.0)));
                    if(rough>.65)base*=1.+o.state.z*.21;
                    if(night>.01){
                        float sparkle=pow(saturate(reflect(-eye,n).y),16.);
                        base+=float3(.78,.88,1.)*night*pow(1.-rough,2.)*(.055+.62*sparkle);
                    }
                    if(o.state.y>.05 && o.state.w==0. && abs(n.y)<.82){
                        float3 local=(p-o.model[3].xyz)*float3x3(o.model[0].xyz,o.model[1].xyz,o.model[2].xyz);
                        float2 hit=mix(o.strike.xy,o.strike.zw,smoothstep(-.36,.36,local.x));
                        float scrape=smoothstep(.47,.79,abs(local.x))*mix(hit.y,hit.x,smoothstep(-1.,1.,local.z));
                        float scuff=float(asphalt.sample(atlas,local.zy*float2(.48,8.)).r);
                        base=mix(base,float3(.104,.099,.096),scrape*smoothstep(.04,.11,scuff));
                    }
                    base*=ao;
                    if(rough>.395 && rough<.52 && z<3.) {
                        // Fine woven cloth and carbon, fixed to local geometry.
                        float3 local=(p-o.model[3].xyz)*float3x3(o.model[0].xyz,o.model[1].xyz,o.model[2].xyz);
                        float2 st=float2(local.x+local.y+.47*local.z,local.x-local.y-.63*local.z);
                        st*=rough>.46?1880.:1170.;
                        float mask=saturate(1.-max(fwidth(st.x),fwidth(st.y))*.145);
                        float weave=sin(st.x)*sin(st.y);
                        base*=1.+.22*mask*weave;
                        base+=float3(.005,.006,.007)*mask*(1.+weave)*(.2+fresnel(ndv));
                    }
                    if(rough>.65){
                        base+=float3(.018,.019,.022)*fresnel(ndv);
                        float3 rotor=p-o.model[3].xyz;
                        float radius=length(rotor-o.model[0].xyz*dot(rotor,o.model[0].xyz));
                        float vent=smoothstep(.126,.179,radius)*(1.-smoothstep(.187,.211,radius));
                        base+=vent*float3(1.83,.172,.019)*pow(o.animation.x,3.);
                    }
                }
            }else {
                base=diffuse;
                if(v.climate.x>.00025&&p.y>=0. && p.y<1.55)base*=.45+.55*smoothstep(.0,.74,p.y);
                base+=key*.028*pow(ndh,25.)*ndl;
            }
        }
    }
    return half4(half3(mist(base,len,-eye,light,kind==6,v)),half(kind==11 ? -z:z));
}

// Quads move back from each contact patch. Their lifetime is in seconds
// so the plume extends as wheel speed increases, independent of frame rate.
struct Wake {
    float4x4 model;
    float4 state; // wheel speed, spray density, skid block load, seed
};
struct Droplet {
    float4 position [[position]];
    float2 q;
    half4 colour;
    float2 noise;
};
vertex Droplet wakeVertex(uint index [[vertex_id]], uint car [[instance_id]],
                          constant View &v [[buffer(1)]], constant Wake *cars [[buffer(3)]]) {
    constexpr float2 quad[]={float2(-1,-1),float2(-1,1),float2(1,-1),float2(1,-1),float2(-1,1),float2(1,1)};
    float2 q=quad[index%6];
    uint k=index/6;
    float4 state=cars[car].state;
    if(state.y< -2.5){
        float salt=float(k)+.31*float(car);
        float3 jitter=fract(sin(float3(3.44,16.17,41.4)*salt+2.11)*1937.04);
        float age=fract(v.eye.w*2.18+jitter.x);
        float side=(k%2==0)?1.:-1.;
        float lag=age*state.x*(.16+.21*jitter.y);
        float3 origin=float3(side*(.79+(jitter.z-.26)*age*1.86),.095+age*(.61+jitter.y*1.19),
            (state.w==1.?1.84:-1.76)-lag);
        float3 p=(cars[car].model*float4(origin,1.)).xyz;
        float dist=dot(p-v.eye.xyz,v.forward.xyz);
        float spread=.13+age*(.95+.56*jitter.z);
        p+=spread*(q.x*v.right.xyz*1.2+q.y*v.up.xyz);
        float opacity=state.z*.084*smoothstep(.005,.19,age)*(1.-smoothstep(.24,1.,age))*smoothstep(1.65,3.6,dist);
        half3 smoke=state.w==2.?half3(.39,.282,.17):half3(.437,.462,.473);
        smoke*=half(1.-.64*v.weather.z);
        return {v.clip*float4(p,1.),q,half4(smoke,half(opacity)),q*.062+jitter.xy+1.21+age*.052};
    }
    if(state.y< -1.5){
        float4 pos=v.clip*(cars[car].model*float4(q.x,0.,q.y,1.));
        return {pos,q,half4(.009h,.008h,.008h,half(state.x)),float2(-2.)};
    }
    if(state.y<0.){
        float3 point=cars[car].model[3].xyz;
        float3 p=point+(q.x*v.right.xyz*1.61+q.y*v.up.xyz)*state.x;
        float4 pos=v.clip*float4(p,1.);
        if(k!=0)pos=float4(0,0,-1,1);
        float radial=dot(q,q);
        return {pos,q,half4(half3(3.4,2.83,1.91),half(.13*state.z)),float2(-1.)};
    }
    if(state.x<0.){
        float3 part=float3(q.x*(.8+.16*q.y),q.x*q.y*.154,q.y*(1.61+.74*state.z))*(-state.x);
        float4 pos=v.clip*(cars[car].model*float4(part,1.));
        if(k>0)pos=float4(0,0,-1,1);
        float3 axis=cars[car].model[1].xyz;
        float highlight=abs(dot(axis,v.sun.xyz));
        float3 colour=mix(float3(.009,.009,.01),float3(.045,.049,.054),highlight);
        if(state.w<.5)colour+=float3(.136,.128,.109)*pow(highlight,7.);
        return {pos,q*.22,half4(half3(colour),half(1.-smoothstep(4.2,5.8,state.y))),float2(-1)};
    }
    float seed=float(k)+state.w;
    float3 jitter=fract(sin(float3(11.82,33.11,64.39)*seed)*float3(1481.61,1317.54,431.157));
    bool spark=k>=96;
    float span=spark?.162:.232;
    float age=fract(v.eye.w/span+jitter.x);
    float sec=age*span;
    float side=k%2==0?1.:-1.;
    float speed=state.x;
    float fade=1.-smoothstep(.17,1.,age);
    float3 p;
    half4 colour;
    if(spark) {
        float load=state.z*smoothstep(.03,.22,age)*fade;
        float lag=sec*speed*(.35+.47*jitter.z);
        p=float3(side*(.092+jitter.y*.19+age*jitter.x*.69),.028+sec*(1.8*jitter.z-5.*sec),-2.04-lag);
        p.z+=q.y*(.055+.19*jitter.y);
        p.x+=q.x*.006*side-q.y*side*.019;
        p.y+=q.y*.006*(.5-jitter.z);
        colour=half4(half3(12.,3.86,.47)*half(1.-age*.6),half(load));
    } else {
        float lag=speed*sec*(.34+.29*jitter.y);
        float radius=.136+age*(.49+.26*jitter.z);
        p=float3(side*(.73+.21*jitter.y+age*(jitter.z-.24)*1.08),.082+age*(.26+.68*jitter.y),-1.98-lag);
        p.y+=sin(sec*9.)*age*.13;
        float3 centre=(cars[car].model*float4(p,1.)).xyz;
        float dist=dot(centre-v.eye.xyz,v.forward.xyz);
        float haze=state.y*fade*smoothstep(.0,.1,age)*smoothstep(1.8,4.2,dist);
        float rim=pow(saturate(dot(v.forward.xyz,v.sun.xyz)),4.);
        colour=half4(half3(.34,.38,.44)+half3(.55,.31,.108)*half(rim),half(haze*.052));
        p.x+=q.x*radius;
        p.y+=q.y*radius*.81;
    }
    float4 loc=v.clip*(cars[car].model*float4(p,1.));
    if(colour.a<.0005h)loc=float4(0,0,-1,1);
    return {loc,q,colour,spark?float2(-1.):q*.067+jitter.xy+1.1+age*.057};
}
fragment half4 wakeFragment(Droplet a [[stage_in]],texture2d<half> grain [[texture(2)]]) {
    half4 c=a.colour;
    float shape=saturate(1.-dot(a.q,a.q));
    if(a.noise.x< -1.5) {
        float contour=abs(a.q.x);
        c.a*=half((1.-smoothstep(.65,1.,contour))*(.84+.16*cos(a.q.x*35.)));
    } else if(a.noise.x>=0.) {
        half g=grain.sample(atlas,a.noise,level(1.1)).g;
        c.a*=half(shape*shape)*clamp((g-.413h)*8.8h,.12h,1.86h);
    } else c.a*=half(shape);
    return c;
}

// Evaluate obscurance at half resolution. Opposed sample pairs reject flat
// ground and sloped bodywork while preserving gaps and suspension cavities.
fragment half4 indirect(SkyV in [[stage_in]],constant View &v [[buffer(1)]],
                       texture2d<half> source [[texture(0)]]) {
    float2 dim=v.viewport.zw;
    float2 uv=in.pos.xy*2./dim;
    half3 c=source.sample(screenUV,uv).rgb;
    float z=abs(float(source.sample(pointUV,uv).a));
    float ao=0.;
    if(z<110.){
        float angle=fract(dot(floor(in.pos.xy),float2(.75488,.56984)))*3.14159265;
        float2 dir=float2(cos(angle),sin(angle));
        float radius=clamp((dim.y/v.up.w)*.087/max(1.,z),3.,32.);
        for(int i=0;i<6;i++){
            float d=radius*(float(i)+1.)/6.;
            float2 offset=dir*d/dim;
            float dl=z-abs(float(source.sample(pointUV,uv-offset).a));
            float dr=z-abs(float(source.sample(pointUV,uv+offset).a));
            float r=max(.007,d*2.*z*v.up.w/dim.y);
            float2 pair=float2(dl,dr);
            float2 slope=pair*rsqrt(pair*pair+r*r);
            float2 attenuation=saturate(1.-abs(pair)/(.38+2.5*r));
            ao+=max(0.,dot(slope,attenuation)-.08);
            dir=float2(.36236*dir.x-.93204*dir.y,.93204*dir.x+.36236*dir.y);
        }
        ao*=1.-smoothstep(35.,110.,z);
    }
    return half4(min(half3(10.h),c),half(1.-min(.67,ao*.17)));
}
half3 film(half3 value) {
    // A soft shoulder with restrained chroma in bright reflections.
    half3 x=max(half3(0),value);
    half3 c=saturate((x*(2.51h*x+.03h))/(x*(2.43h*x+.59h)+.14h));
    half luma=dot(c,half3(.21h,.715h,.075h));
    // A digital cinema shoulder compresses coloured speculars before
    // display clipping while leaving the pigments in shade intact.
    half bright=max(c.x,max(c.y,c.z));
    half saturation=.946h-.105h*smoothstep(.72h,1.h,bright);
    return mix(half3(luma),c,saturation);
}
struct Motion { float4 origin; float4x4 clip; };
inline float noise2(float2 uv) {
    return fract(52.982*fract(dot(uv,float2(.06711056,.00583715))));
}
struct FilmOutput {half4 display [[color(0)]]; half4 history [[color(1)]];};
fragment FilmOutput showcase(SkyV in [[stage_in]],constant View &v [[buffer(1)]],
                        texture2d<half> source [[texture(0)]],texture2d<half> soft [[texture(1)]],texture2d<half> history [[texture(2)]], constant Motion *objects [[buffer(2)]]) {
    float2 dim=v.viewport.zw, uv=(in.pos.xy-v.viewport.xy)/dim;
    half4 center=source.sample(pointUV,uv);
    float z=abs(float(center.a));
    half3 c=center.rgb;
    half4 local=soft.sample(screenUV,uv,level(.7));
    half3 glow=soft.sample(screenUV,uv,level(3.6)).rgb;
    half3 broad=soft.sample(screenUV,uv,level(5.95)).rgb;
    float3 ray=normalize(in.ray);
    float3 lamp=normalize(float3(v.sun.x,v.weather.y,v.sun.z));
    float lampDist=length(ray-lamp);
    // Reproject world geometry and each moving chassis independently.
    // History is linear HDR before the moving shutter, rain, bloom or grain.
    float3 point=v.eye.xyz+in.ray*z;
    float4 prev=v.previous*float4(point,1.);
    if(center.a<0.h) {
        float best=22.;
        int match=-1;
        for(int j=0;j<int(v.temporal.y);j++){
            float3 delta=point-objects[j].origin.xyz;
            float dist=dot(delta,delta);
            if(dist<best){best=dist;match=j;}
        }
        if(match>=0)prev=objects[match].clip*float4(point,1.);
    }
    float2 priorUV=prev.xy/max(.05,prev.w)*float2(.5,-.5)+.5;
    float2 pixels=(priorUV-uv)*dim;
    if(v.temporal.x>.5 && prev.w>.01 && all(priorUV>0.) && all(priorUV<1.)) {
        // Reject disocclusions, object changes and sudden brightness changes.
        float2 prevTexel=(clamp(priorUV*dim,float2(.5),dim-.5)+v.viewport.xy)/
                         float2(history.get_width(),history.get_height());
        half4 old=history.sample(screenUV,prevTexel,level(0.));
        float error=abs(abs(float(old.a))-prev.w)/max(.12,prev.w);
        half confidence=half(1.-smoothstep(.027,.135,error));
        if((old.a<0.h)!=(center.a<0.h))confidence=0.h;
        float2 d=1./dim;
        half3 s1=source.sample(pointUV,uv+float2(0,d.y)).rgb;
        half3 s2=source.sample(pointUV,uv-float2(0,d.y)).rgb;
        half3 s3=source.sample(pointUV,uv+float2(d.x,0)).rgb;
        half3 s4=source.sample(pointUV,uv-float2(d.x,0)).rgb;
        half3 small=min(c,min(min(s1,s2),min(s3,s4)));
        half3 large=max(c,max(max(s1,s2),max(s3,s4)));
        half3 limited=clamp(old.rgb,small,large);
        half weight=confidence*half(.77-.46*smoothstep(1.,13.,length(pixels)));
        c=mix(c,limited,weight);
        // Soften only the high-contrast pixels that have no valid history.
        half range=dot(large-small,half3(.22,.66,.12));
        half edge=smoothstep(.043h,.24h,range)*(1.h-confidence);
        c=mix(c,(s1+s2+s3+s4)*.25h,edge*.17h);
    }
    FilmOutput result;
    result.history=half4(c,center.a);
    if(v.lens.x>.5){
        float blur=saturate(smoothstep(12.,26.,z)+.41*(1.-smoothstep(3.,6.3,z)));
        float radius=dim.y*.00435*blur;
        float lod=clamp(log2(max(1.,radius))-.97,0.,4.);
        if(blur>.03) {
            half3 circle=half3(0);
            for(int i=0;i<6;i++){
                float a=float(i)*1.0472;
                circle+=soft.sample(screenUV,uv+float2(cos(a),sin(a))*radius/dim,level(lod)).rgb;
            }
            c=mix(c,circle/6.h,half(saturate(blur*2.6)));
        }
    } else if(v.lens.z>0) {
        float2 shift=(priorUV-uv)*v.lens.z;
        float streak=length(shift*dim);
        if(streak>.85 && streak<dim.y*.28){
            shift*=min(1.,dim.y*.023/max(streak,1.));
            half weight=1.h;
            for(int i=0;i<4;i++){
                float2 texel=uv+shift*((float(i)-1.5)*.305);
                half4 p=source.sample(screenUV,texel);
                half valid=half((p.a>0.h)==(center.a>0.h) && abs(float(p.a)-z)<.16*z);
                c+=p.rgb*valid; weight+=valid;
            }
            c/=weight;
        }
    }
    c*=local.a;
    // Low-frequency reflected light at contact edges, constrained by the
    // local occlusion estimate to keep the sky and bright walls clean.
    c+=min(half3(.41h),glow)*(.17h*(1.h-local.a));
    float rain=v.weather.x;
    if(rain>.001 && v.lens.x<.5){
        float2 aspect=float2(dim.x/dim.y,1.);
        float2 flow=(uv-.5)*aspect;
        float2 wind=normalize(float2(.14,1.)+flow*v.lens.w*.029);
        float2 tc=float2(dot(flow,float2(wind.y,-wind.x)),dot(flow,wind));
        float2 cell=(tc-float2(.0,v.eye.w*1.71))*float2(413.,46.);
        float2 st=fract(cell)-.5;
        float v0=noise2(floor(cell));
        st.x+=.13*(v0-.6)*st.y;
        float streak=(1.-smoothstep(.006,.134,abs(st.x)))*(1.-smoothstep(.015,.22+.16*fract(v0*27.),abs(st.y)));
        c+=half3(.38,.431,.48)*half(streak*step(.925,v0)*rain*smoothstep(1.1,6.,z)*.17*fract(v0*16.7));
        if(v.weather.w==2. || v.weather.w==1.){
            float2 q=flow*float2(27.,25.);
            float t=v.eye.w*.44;
            float2 id=floor(q);
            float seed=noise2(id);
            float age=fract(t+seed*17.);
            float2 lens=fract(q)-float2(.2+.62*fract(seed*46.),.4+.19*fract(seed*14.));
            lens.y+=age*age*.27;
            float radius=(.047+.166*fract(seed*13.))*smoothstep(0.,.13,age);
            float edge=length(lens);
            if(seed>.69 && edge<radius){
                float strength=rain*mix(.07,.97,smoothstep(1.15,4.,z))*(1.-smoothstep(.57,1.,age))*(1.-smoothstep(.82,1.,edge/max(.001,radius)));
                half3 behind=source.sample(screenUV,uv-lens*.048/aspect,level(0.)).rgb;
                float bright=.25*pow(saturate(.59-dot(lens,float2(.26,.83))/radius),14.);
                c=mix(c,behind*.78h+half3(.83,.9,1.)*half(bright),half(.86*strength));
            }
        }
    }
    // Wide and narrow lens scatter, strongest around emissive panels and sky.
    c+=max(half3(0),glow-.44h)*.062h+max(half3(0),broad-.21h)*.044h;
    c+=half3(1.,.50,.20)*half(.018*(1.-rain)*(1.-v.weather.z)/(.083+lampDist)) * saturate(dot(broad,half3(.54,.69,.45)));
    float2 f=uv*2.-1.;
    float vignette=1.-(v.lens.x>.5?.165:.094)*dot(f,f);
    c=film(c*half(vignette)*half3(1.08,1.045,1.03));
    c=c*(.94h+c*.054h)+half3(.002,.0026,.0038);
    // Luminance-dependent sensor dither at display resolution.
    half grain=half(noise2(in.pos.xy+floor(v.eye.w*59.)*float2(.21,.77))-.5);
    c+=grain*(.0014h+.011h*sqrt(c.g));
    result.display=half4(c,1.h);
    return result;
}
