// An evening race on the Mediterranean. The panorama, sun disc and reflections
// share a world-space bearing across the showcase and both race cameras.
window.buildWorld = function buildWorld({T,scene,maps,at,dir,L,sunDir}) {
  const V=T.Vector3,tau=Math.PI*2
  let seed=8309
  const rand=()=> (seed=seed*16807%2147483647)/2147483647
  const pick=a=>a[Math.floor(rand()*a.length)]
  const skyMap=maps.sky
  skyMap.wrapS=T.RepeatWrapping
  skyMap.colorSpace=T.NoColorSpace
  scene.fog=new T.FogExp2(0xffdac0,.00195)
  const sky=new T.Mesh(new T.SphereGeometry(1950,64,32),new T.ShaderMaterial({
    side:T.BackSide,depthWrite:false,uniforms:{photo:{value:skyMap},sunDir:{value:sunDir}},
    vertexShader:`varying vec3 ray;
    void main(){ray=position;vec4 p=projectionMatrix*viewMatrix*vec4(position+cameraPosition,1.);gl_Position=p.xyww;}`,
    fragmentShader:`
    uniform sampler2D photo;uniform vec3 sunDir;varying vec3 ray;
    void main(){
      vec3 n=normalize(ray);
      float a=atan(n.z,n.x)-atan(sunDir.z,sunDir.x);
      vec2 uv=vec2(.600+a*.159155, .044776+asin(clamp(n.y,-1.,1.))*.608);
      vec3 base=texture2D(photo,uv).rgb;
      float fall=1.-smoothstep(-.02,.43,n.y);
      vec3 tint=mix(vec3(.69,.89,1.16),vec3(1.28,.83,.68),fall*.96);
      float r=length(n-normalize(vec3(sunDir.x,.102,sunDir.z)));
      vec3 c=pow(max(base,.001),vec3(2.65))*tint*1.12;
      c+=vec3(1.,.41,.125)*(.019/(.015+r)+.12*exp(-r*8.));
      c+=vec3(1.,.68,.31)*(18.*(1.-smoothstep(.013,.014,r))+1.35*exp(-r*34.));
      c=mix(c,vec3(1.,.62,.37),.25*(1.-smoothstep(-.025,.035,n.y)));
      gl_FragColor=vec4(c,1.);
      #include <tonemapping_fragment>
      #include <colorspace_fragment>
    }`
  }))
  sky.frustumCulled=false
  sky.renderOrder=100
  scene.add(sky)
  const sun=new T.DirectionalLight(0xffddaf,3.15)
  const hemi=new T.HemisphereLight(0xc7dcff,0xc4afa3,1.41)
  scene.add(hemi,sun,sun.target)
  sun.castShadow=true
  sun.shadow.mapSize.set(2048,2048)
  sun.shadow.bias=-.00016
  sun.shadow.normalBias=.018
  Object.assign(sun.shadow.camera,{left:-41,right:41,top:41,bottom:-41,near:2,far:240})
  sun.shadow.camera.updateProjectionMatrix()
  const fill=new T.DirectionalLight(0xcee9ff,.74)
  fill.position.set(3,2,-2);scene.add(fill)
  const uniformTime={value:0}
  const sea=new T.Mesh(new T.PlaneGeometry(3500,3500),new T.ShaderMaterial({
    uniforms:{sunDir:{value:sunDir},t:uniformTime,noise:{value:maps.norm}},
    vertexShader:`varying vec3 p;void main(){p=(modelMatrix*vec4(position,1.)).xyz;gl_Position=projectionMatrix*viewMatrix*vec4(p,1.);}`,
    fragmentShader:`varying vec3 p;uniform vec3 sunDir;uniform sampler2D noise;uniform float t;
    void main(){
      vec3 eye=normalize(p-cameraPosition);
      vec2 ripple=texture2D(noise,p.xz*vec2(.017,.038)+vec2(t*.018,0.)).rg-.5;
      float s=dot(normalize(eye+vec3(ripple.x,.13+ripple.y*.4,0.)),normalize(vec3(sunDir.x,.13,sunDir.z)));
      vec3 c=mix(vec3(.015,.123,.17),vec3(.32,.37,.42),.82*pow(1.-abs(eye.y),8.));
      c+=vec3(1.,.55,.23)*pow(max(0.,s),85.)*(.28+10.*max(0.,ripple.x));
      gl_FragColor=vec4(c,1.);
      #include <tonemapping_fragment>
      #include <colorspace_fragment>
    }`
  }))
  sea.rotation.x=-Math.PI/2;sea.position.y=-3.6;scene.add(sea)
  // Coastal foundation. The edge follows the track closely on the two quays.
  const coast=new T.Shape()
  for(let k=0;k<800;k++){
    const d=k/800*L
    const water=(d>280&&d<900)||(d>1480&&d<1740)
    const p=at(d,water?-14:-36)
    if(k)coast.lineTo(p.x,-p.z);else coast.moveTo(p.x,-p.z)
  }
  coast.closePath()
  const land=new T.Mesh(new T.ShapeGeometry(coast),new T.MeshLambertMaterial({color:0x706b51}))
  land.rotation.x=-Math.PI/2;land.position.y=-.065;land.receiveShadow=true;scene.add(land)
  // Two overlapping mountain chains. Warp the contours before evaluating
  // the smaller erosion channels to avoid radial bands and regular peaks.
  const mix=T.MathUtils.lerp,ramp=T.MathUtils.smoothstep
  function noise(u,v,period=0){
    const i=Math.floor(u),j=Math.floor(v)
    function hash(x,y) {
      if(period){x=(x%period+period)%period;y=(y%period+period)%period}
      let h=Math.imul(x,374761393)+Math.imul(y,668265263)
      h=Math.imul(h^(h>>>13),1274126177)
      return ((h^(h>>>16))>>>0)/4294967296
    }
    const a=ramp(u-i,0,1),b=ramp(v-j,0,1)
    return mix(mix(hash(i,j),hash(i+1,j),a),mix(hash(i,j+1),hash(i+1,j+1),a),b)
  }
  // Tileable mineral strata, with limestone chips and fissures at three scales.
  const stone=canvas(512,512),pixels=stone.createImageData(512,512)
  for(let j=0;j<512;j++)for(let i=0;i<512;i++){
    const u=i/512,v=j/512,s=noise(u*4,v*4,4),t=noise(u*16,v*16,16)
    const a=16*v+2.8*s+.47*t, b=(u+.04*s+.025*t)*32
    const seam=noise(b,a*2,32)
    const veins=1-ramp(Math.abs(seam-.53),.012,.092)
    const fracture=noise(u*64,v*64,64)+.52*noise(u*128,v*128,128)
    const crags=noise(b*.5,a,16)
    const gully=1-ramp(Math.abs(crags-.43),.025,.16)
    const ledge=Math.sin((a*.5+.36*seam)*tau)
    const l=106+44*s+85*t+58*fracture-75*veins+38*rand()-26*ledge-69*gully
    const k=(j*512+i)*4
    pixels.data[k]=l;pixels.data[k+1]=l;pixels.data[k+2]=l*(.95+.05*s);pixels.data[k+3]=255
  }
  stone.putImageData(pixels,0,0)
  const geo=new T.BufferGeometry(),p=[],idx=[],col=[],terrainUV=[],hillsites=[],hillTrees=[]
  const eased=(a,n,offset)=>noise(Math.cos(a)*n+offset,Math.sin(a)*n-offset)
  for(const far of [false,true]){
    const cols=far?960:1200,rows=far?10:27
    const start=p.length/3
    for(let j=0;j<=rows;j++){
      for(let i=0;i<=cols;i++){
        const f=i%cols/cols*tau, v=j/rows
        const a=f+(.014*Math.sin(v*4+f*7)+.01*Math.cos(f*13-v*2))
        const headland=1-ramp(Math.cos(a-2.01),.80,.978)
        const openSea=1-ramp(Math.cos(a+.06),.65,.98)
        const bays=Math.min(headland,openSea)
        const shoulder=eased(a,3,far?8:31)
        const ridge=eased(a,9,far?12:4)
        const fractures=eased(a,48,.3+v*.97)
        const base=far?912:578
        const r=base+(far?430:322)*v+78*shoulder+44*ridge+15*fractures
        const x=Math.cos(a)*r, z=Math.sin(a)*r
        const scar=noise(x/56+v*.64,z/71+v)
        const scree=noise(x*.091,z*.091)
        // Broad limestone escarpments above a gentler coastal shelf. Keep
        // the drainage channels deepest on the face, shallow at the crest.
        const peak=(far?166:68)+(far?214:131)*shoulder+(far?77:53)*ridge+11*fractures
        const shelf=.43+.22*eased(a,6,41)+.086*(scar-.5)
        const face=ramp(v,shelf-.13,shelf+.19)
        const slope=far?.74*v+.26*face:.49*v+.16*ramp(v,0,.25)+.35*face
        const channel=1-Math.abs(2*noise(x*.024+scar,z*.019+scar*.42)-1)
        const erosion=(scar-.5)*26+(scree-.5)*7+(fractures-.5)*20-11*channel
          +(far?18*noise(x*.032,z*.019)-12:0)
        const h=-15+bays*(slope*peak+erosion*(.17+.86*Math.sin(v*Math.PI)+(far?.41*v:0)))
        const wall=4*face*(1-face)
        const cliff=Math.max(1-ramp(h,-2,6),ramp(.59*wall+.34*v+.48*scar+.25*scree-.27*channel,.55,.83))
        const dark=new T.Color(far?0x364442:0x40522e)
        const rock=new T.Color(far?0x948473:0xb39e82)
        const c=dark.lerp(rock,cliff).multiplyScalar((1.24-.92*channel)*(.49+.53*fractures+.61*scree+.26*rand()))
        if(!far && i<cols && h>-.4 && (cliff<.65||h<5) && v<.81){
          const village=eased(a,12,8)+.25*scar+.19*noise(x*.013,z*.013)
          if(i%4===0 && j%2===0 && v<.46 && h>2 && h<78 && village>(a<2.5?.74:.99)){
            hillsites.push([130+x,z,a,h])
          }else if(scree+.24*scar>.61 && (a<2.5||i%3===0)){
            hillTrees.push([130+x,z,a,h,village>.68&&v<.49])
          }
        }
        p.push(130+x,h,z)
        terrainUV.push((far?85:61)*i/cols+scar*.13,(h+v*95)*.015)
        col.push(...c.toArray())
        const k=start+j*(cols+1)+i
        if(i<cols&&j<rows)idx.push(k,k+1,k+cols+1,k+1,k+cols+2,k+cols+1)
      }
    }
  }
  geo.setAttribute('position',new T.Float32BufferAttribute(p,3))
  geo.setAttribute('color',new T.Float32BufferAttribute(col,3))
  geo.setAttribute('uv',new T.Float32BufferAttribute(terrainUV,2))
  geo.setIndex(idx);geo.computeVertexNormals()
  const ridges=new T.Mesh(geo,new T.MeshLambertMaterial({map:texture(stone),side:T.DoubleSide,vertexColors:true}))
  ridges.name='Ridges';scene.add(ridges)
  function instance(geometry,mat,parts,shadow=false){
    const obj=new T.Object3D()
    const mesh=new T.InstancedMesh(geometry,mat,parts.length)
    parts.forEach(([x,y,z,w,h,l,rot,color,lean=0],i)=>{
      obj.rotation.set(0,rot,lean,'YXZ')
      obj.position.set(x,y,z);obj.scale.set(w,h,l);obj.updateMatrix()
      mesh.setMatrixAt(i,obj.matrix);mesh.setColorAt(i,new T.Color(color))
    })
    mesh.castShadow=shadow;scene.add(mesh)
    return mesh
  }
  function canvas(w,h){
    const a=document.createElement('canvas');a.width=w;a.height=h;return a.getContext('2d')
  }
  function texture(ctx){
    const map=new T.CanvasTexture(ctx.canvas)
    map.colorSpace=T.SRGBColorSpace;map.wrapS=map.wrapT=T.RepeatWrapping;map.anisotropy=4
    return map
  }
  // Three facade families. Window dimensions are in metres when mapped on the
  // building, so a 4-floor waterfront hotel and a 30-floor tower share scale.
  const cubes=[],blocks=[],footprints=[],quayTrees=[]
  const paints=['#dcc7a6','#dddfdf','#f4d0a4']
  for(let type=0;type<3;type++){
    const c=canvas(768,1152)
    const box=(x,y,w,h,tint)=>{ c.fillStyle=tint;c.fillRect(x,y,w,h) }
    const tint=paints[type]
    box(0,0,768,1152,tint)
    for(let j=0;j<12;j++){
      const y=j*96
      const south=type===2
      const pier=type===1?1:south?20:7
      const height=south?64:78
      const wallTop=south?14:2
      for(let x=0;x<768;x+=96){
        const left=x+pier, width=96-pier*2,top=y+wallTop
        const bright=rand()<.11
        const glass=pick(['#293541','#3b4754','#273039','#576572','#1a2733','#6b747e'])
        box(left-2,top-1,width+4,height+2,'#302e31')
        const reflection=c.createLinearGradient(left,top,left+12,top+height)
        reflection.addColorStop(0,bright?'#ffe792':'#aebdca')
        reflection.addColorStop(.40,bright?'#ffcc7f':glass)
        reflection.addColorStop(1,bright?'#e49b51':'#161d28')
        box(left,top,width,height,reflection)
        if(!south && rand()<.56){
          const cloth=pick(['#aca99ca6','#faf6c99e','#e1e4e443','#1c192789'])
          box(left,top,Math.floor(width*rand()*.8),height,cloth)
        }
        if(rand()<.22)box(left,top,width,height*(.15+rand()*.84),'#c9c9c6aa')
        box(left+1,top,1.8,height,'#f4faff99')
        box(x+46,top,3,height,'#151b21')
        box(x+49,top,1,height,'#b5bcbd')
        if(south){
          box(left-14,top,10,height,pick(['#384e46','#5c7065','#8c7463']))
          box(left+width+4,top,10,height,'#3c574f')
          box(left-5,top+height,width+10,4,'#fbdfc4')
          box(left-4,top+height+4,width+9,4,'#725b47')
          if(rand()<.23){
            box(left-4,top,width+7,9,pick(['#a94428','#cca771','#915a3a']))
            box(left,top+9,width,7,'#23171477')
          }
        }else if(type===0){
          box(x,y+53,96,28,'#607584ab')
          box(x,y+53,96,3,'#c9d5d9')
          box(x+5,y+54,2,27,'#273745')
          box(x+90,y+54,2,27,'#273745')
          box(x+6,y+57,84,1,'#faffff55')
          if(x%192===0)box(x-1,y,6,83,'#a89d90')
          if(rand()<.25){
            box(x+11,y+70,29,10,'#876451')
            for(let i=0;i<20;i++){
              box(x+9+rand()*30,y+60+rand()*11,6,5,pick(['#405027','#617049','#273023']))
            }
          }
        }
      }
      if(!south) {
        box(0,y+80,768,15,type===0?'#eedcc7':'#40515e')
        box(0,y+81,768,3,'#fff8e799')
        box(0,y+94,768,2,'#473739')
      }
      const ao=c.createLinearGradient(0,y,0,y+28)
      ao.addColorStop(0,'#131524b5');ao.addColorStop(.48,'#13152444');ao.addColorStop(1,'#13152400')
      box(0,y,768,28,ao)
    }
    blocks.push({vertices:[],colors:[],uv:[],indices:[],map:texture(c)})
  }
  const course=Array.from({length:600},(_,k)=>at(k*L/600))
  const clearOfTrack=(x,z,r)=>!course.some(q=>(q.x-x)**2+(q.z-z)**2<(r+16)**2)
  function tower(x,z,h,w,rot,type,near=false,base=0){
    const l=w*(.62+rand()*.26),rd=Math.hypot(w,l)*.5
    if(!clearOfTrack(x,z,rd+4) || footprints.some(t=>(x-t.x)**2+(z-t.z)**2<(.87*(rd+t.rd))**2))return
    const {vertices,colors,uv,indices}=blocks[type]
    const f=Math.max(2,Math.round(h/3.24))
    const top=base+f*3.24
    const cs=Math.cos(rot), sn=Math.sin(rot)
    const pt=(a,b)=>[x+a*cs+b*sn,z+b*cs-a*sn]
    function slab(a,y,b,ww,hh,ll,color){
      const [xx,zz]=pt(a,b)
      cubes.push([xx,y,zz,ww,hh,ll,rot,color])
    }
    footprints.push({x,z,rd})
    // Continuous piles and a stone podium tie the apartments to the waterfront.
    slab(0,(base-5.8)*.5,0,w+6.4,base+5.8,l+6.4,0x595454)
    slab(0,base+.05,0,w+6.7,.39,l+6.7,0x93897b)
    const color=new T.Color(type===2?
      pick([0xf6d3b7,0xfff6dc,0xc6b8ac,0xe6ae89,0xecc6a1,0xf4e9cd,0xfffefd]):
      pick([0xfff7fb,0xc6d4e8,0xe0e3e9,0xfaf1e3,0xdfdfdf,0xe7dacb]))
    const rounding=type===1 || (type===0 && near && rand()<.56) ? .18 : 0
    const contour=[]
    for(let k=0;k<4;k++){
      const sx=k==0||k==3?1:-1,sz=k<2?1:-1,r=rounding*l
      const steps=r===0?0:near?3:1
      for(let i=0;i<=steps;i++){
        const a=(k+i/Math.max(1,steps))*Math.PI*.5
        contour.push(pt(sx*(w*.5-r)+r*Math.cos(a),sz*(l*.5-r)+r*Math.sin(a)))
      }
    }
    let u=Math.floor(rand()*8)/8
    for(let j=0;j<contour.length;j++){
      const [x1,z1]=contour[j],[x2,z2]=contour[(j+1)%contour.length]
      const n=vertices.length/3,v=u+Math.hypot(x2-x1,z2-z1)/23
      vertices.push(x1,base,z1,x1,top,z1,x2,top,z2,x2,base,z2)
      indices.push(n,n+1,n+2,n,n+2,n+3)
      const tint=rand()*.08+.92
      const skyTint=type===2?1:1.15
      for(const b of [.30,.98,.98,.30]){
        colors.push(color.r*b*tint,color.g*b*tint,color.b*b*tint*(b>.5?skyTint:1))
      }
      uv.push(u,0,u,f/12,v,f/12,v,0)
      u=v
    }
    const roof=type===2?pick([0x995d48,0xc07757,0xb67557]):0xc8c3b7
    slab(0,top,0,w+.32,.51,l+.32,roof)
    if(near && type===0 && !rounding){
      for(let k=1;k<=f;k++){
        const y=base+k*3.24-.29
        slab(0,y,0,w+1.72,.22,l+1.72,0xd8ccc0)
        slab(0,y+.32,0,w+1.48,.42,l+1.48,0x48525c)
      }
    }
    if(near && type===1){
      for(const s of [-1,1]) slab(s*w*.32,(base+top)*.5,0,.37,top-base+.22,l+.55,0x777e7f)
    }
    // Distinct balcony depths, shopfront canopies and cornices read in
    // parallax on the near facades around the tighter city corners.
    if((near || (x>475 && z<0 && z>-435 && base===0)) && type===2){
      slab(0,top-.4,0,w+.91,.24,l+.91,0xe5c9a9)
      const awning=[0x1e494e,0xd6bb88,0x8c4938,0x486254][Math.floor(noise(x,z)*4)]
      for(const s of [-1,1]){
        slab(s*(w*.5+.82),base+3.11,0,1.72,.38,l*.91,awning)
        slab(s*(w*.5+1.68),base+2.91,0,.12,.23,l*.91,awning)
        for(let k=2;k<f;k+=near?2:3){
          const y=base+k*3.24+.07
          const span=l*(.43+.38*noise(x+k,z))
          slab(s*(w*.5+.45),y,0,1.04,.24,span,0xffe3bd)
          slab(s*(w*.5+.91),y+.51,0,.12,.76,span,0x4b4843)
          slab(s*(w*.5+.91),y+.93,0,.15,.1,span,0xd6bd9a)
        }
      }
    }
    if(type!==2){
      slab(0,top+1.2,0,w*.61,2.1,l*.55,0x6d6a6a)
      slab(0,top+2.36,0,w*.64,.29,l*.59,0xd1cbc3)
      if(near) {
        slab(-w*.12,top+3,0,2.7,1.48,2.27,0x9d9891)
        slab(w*.17,top+2.84,0,2,1.23,2,0xc4c2b3)
      }
    }else slab(0,top+.48,0,w*.74,.78,l*.66,roof)
    if(rand()<.31)slab(0,top+3.55,0,.132,7.08,.132,0x4a4b50)
  }
  // Blocks step up the slopes. A low hotel district along the final corners
  // gives way to curved apartment towers above the back straight.
  for(let d=25;d<L;d+=27+rand()*14){
    if((d>215&&d<905)||(d>1430&&d<1805))continue
    const t=at(d,-(58+rand()*20)),v=dir(d)
    const modern=d>=935&&d<1475||d>=1840&&d<2160
    const h=modern?35+rand()**2*57:12+rand()**2*31
    tower(t.x,t.z,h,17+rand()*14,Math.atan2(v.x,v.z),modern?(rand()<.63?0:1):2,true)
  }
  for(let d=190;d<2830;d+=31+rand()*21){
    if((d>386&&d<710)||(d>1200&&d<1420)||(d>2365&&d<2580))continue
    const t=at(d,53+rand()*29),v=dir(d)
    const high=d>1680&&d<2260
    tower(t.x,t.z,high?28+rand()*38:12+rand()*18,16+rand()*15,Math.atan2(v.x,v.z),high?Math.floor(rand()*2):rand()<.37?0:2,true)
  }
  for(let j=0;j<4;j++)for(let i=0;i<125;i++){
    const a=(i+rand()*.37)/125*tau
    if(a>.02&&a<2.31)continue
    const r=542+48*j+rand()*16
    const type=rand()<.5?2:rand()<.67?0:1
    const height=type===2?10+rand()*18:21+rand()**3*95
    const floor=Math.max(0,j-1)*mix(2,12,ramp(a,2.38,2.87))
    tower(130+Math.cos(a)*r,Math.sin(a)*r,height,16+rand()*19,a+rand()*.24,type,false,floor)
  }
  // Pale villas built into the foothills, on stone retaining walls that
  // penetrate the hillside to avoid daylight beneath the valley side.
  for(const [x,z,a,h] of hillsites){
    tower(x,z,6+rand()*7,9+rand()*6,.5*Math.PI-a+rand()*.28-.14,2,false,Math.max(0,h-1.5))
  }
  for(const block of blocks){
    const geom=new T.BufferGeometry()
    geom.setAttribute('position',new T.Float32BufferAttribute(block.vertices,3))
    geom.setAttribute('uv',new T.Float32BufferAttribute(block.uv,2))
    geom.setAttribute('color',new T.Float32BufferAttribute(block.colors,3))
    geom.setIndex(block.indices);geom.computeVertexNormals()
    const city=new T.Mesh(geom,new T.MeshLambertMaterial({map:block.map,vertexColors:true}))
    city.name='Port district';scene.add(city)
  }
  // The promenade above the east basin follows the hotel quarter. Plant
  // trees along its seaward rim, leaving the water open towards the circuit.
  for(let i=0;i<=48;i++){
    const a=-.78+i*.016,cs=Math.cos(a),sn=Math.sin(a)
    const block=(r,y,w,h,d,tint)=>cubes.push([130+cs*r,y,sn*r,w,h,d,-a,tint])
    const rim=506+Math.max(0,32-i*2.3)
    block((648+rim)*.5,-2.1,648-rim,4.17,11.3,0x6c6966)
    block(rim+4.7,.03,10,.44,8.75,0xb8ac98)
    if(i%2===0)block(rim+2,.68,.96,.98,1.2,0x7e776c)
    const x=130+cs*(rim+6),z=sn*(rim+6)
    if(i%5!==0)quayTrees.push([x,z,i,footprints.some(t=>Math.hypot(x-t.x,z-t.z)<t.rd+2.9)])
  }
  instance(new T.BoxGeometry(),new T.MeshLambertMaterial(),cubes)
  // Waterline sections describe the hulls and the raked glass of the cabins.
  // All yachts share one batch, including railings, deck hardware and rigging.
  const marina = {p:[],c:[],i:[],uv:[]}
  const porcelain=0xf2eee8, pearl=0xe1e3e1, steel=0xb1bfca, lens=0x102034
  const hull=[[0,0],[.012,.67],[.047,.88],[.13,.98],[.41,1],[.56,.992],[.69,.927],[.81,.743],[.917,.406],[1,0]]
  const cabin=[[0,0],[.011,.58],[.032,.85],[.074,.969],[.17,1],[.47,1],[.71,.97],[.84,.913],[.935,.76],[.98,.449],[1,0]]
  function yacht(cx,cz,yaw,scale,tone,sail=false,hero=false,underSail=false) {
    const sin=Math.sin(yaw)*scale,cos=Math.cos(yaw)*scale
    const {p,c,i}=marina
    const phase=tau*noise(cx,cz)
    function vertex(v,col,flag=0) {
      const [x,y,z]=v
      p.push(cx+x*cos+z*sin,-3.6+y*scale,cz+z*cos-x*sin)
      c.push(col.r,col.g,col.b)
      marina.uv.push(phase,1-flag)
    }
    function surface(n,m,point) {
      const k=p.length/3
      for(let y=0;y<=m;y++) for(let x=0;x<=n;x++) {
        vertex(...point(x,y))
        if(x*y) {
          const a=k+y*(n+1)+x,b=a-1
          i.push(a,b,b-n-1,a,b-n-1,a-n-1)
        }
      }
    }
    const sides=[1,-1]
    function beam(a,b,r,tint=steel,r2=r){
      const start=new V(...a),end=new V(...b),axis=end.clone().sub(start).normalize()
      const basis=new V(Math.abs(axis.x)<.9?1:0,0,Math.abs(axis.x)<.9?0:1)
      const v=basis.cross(axis).normalize(),u=axis.clone().cross(v)
      const color=new T.Color(tint)
      surface(4,1,(k,j)=>{
        const pt=j?end.clone():start.clone(), ang=k*tau/4
        const radius=j?r2:r
        pt.addScaledVector(v,radius*Math.cos(ang)).addScaledVector(u,radius*Math.sin(ang))
        return [pt.toArray(),color]
      })
    }
    function dome(x,y,z,r,h,tint=porcelain){
      const color=new T.Color(tint)
      surface(10,5,(k,j)=>{
        const a=k*tau/10, b=(j/5-.5)*Math.PI
        return [[x+r*Math.cos(b)*Math.cos(a),y+h*Math.sin(b),z+r*Math.cos(b)*Math.sin(a)],color]
      })
    }
    // Height, transom, bow, half-beam, rise toward the bow, paint.
    function shell(profile,rows) {
      for(const side of sides){
        surface(profile.length-1,rows.length-1,(k,j)=>{
          const [u,w]=profile[k], [height,a,b,r,lift,color]=rows[j]
          return [[side*w*r,height+u**4*lift,a+u*(b-a)],new T.Color(color)]
        })
      }
    }
    function rail(profile,a,b,r,y,rise=0){
      for(const s of sides){
        const pts = profile.map(([u,w])=>[w*r*s,y+rise*u**4,a+(b-a)*u])
        for(let j=1;j<pts.length;j++) {
          const A=pts[j-1],B=pts[j]
          beam(A,B,.058,porcelain)
          const n=hero?Math.max(1,Math.round((B[2]-A[2])/2.6)):1
          for(let k=0;k<n;k++) {
            const x=A[0]+(B[0]-A[0])*k/n, z=A[2]+(B[2]-A[2])*k/n, h=A[1]+(B[1]-A[1])*k/n
            beam([x,h-.94,z],[x,h,z],.034,steel)
          }
        }
      }
    }
    function pennant(x,y,z){
      for (const row of [0,1,2]) {
        const tint=new T.Color([0x133b69,0xfff7e5,0xee3834][row])
        surface(6,1,(k,j)=>[[x+.26*Math.sin(1.5*k),y-(row+j)*.29-k*.078,z-k*.32],tint,k/6])
      }
    }
    if(sail) {
      shell(hull,[[-.36,-17,16,2.2,.3,tone],[.13,-17.6,18,2.93,.52,tone],
        [1.76,-18,18.5,3.53,.88,tone],[1.83,-18,18.5,3.53,.9,porcelain],
        [2,-18,18.6,3.61,.9,porcelain],[2,-17.6,18.3,0,.9,0xcfaa77]])
      shell(cabin,[[2,-10,7,2.03,0,pearl],[2.52,-9,6,2.01,0,lens],
        [3.1,-8.7,4.9,1.73,0,lens],[3.26,-8.9,4.5,1.92,0,porcelain],[3.4,-8.8,4,0,0,pearl]])
      if(!underSail)rail(hull,-17.8,18.55,3.5,2.82,.9)
      beam([0,2,2],[0,32,2],.195,steel,.097)
      beam([0,4.6,2],[0,5.24,-12],.31,pearl)
      for(const z of [18.4,-17.9]) beam([0,z>0?2.9:2,z],[0,31.3,2],.036,lens)
      for(const h of [11,18.2,24.5]){
        const w=(37-h)*.107
        beam([-w,h,2],[w,h,2],.087,pearl)
        for(const side of sides){
          beam([side*w,h,2],[side*(w+.7),h-7.2,2],.03,lens)
          beam([side*w,h,2],[0,31.4,2],.032,lens)
        }
      }
      pennant(0,31.98,2)
      if(underSail){
        // A curved mainsail and a light jib, with narrow seams following
        // the taper of the leech and a coloured stripe below the head.
        for(const f of [-1,1])surface(6,12,(u,v)=>{
          const t=v/12,s=u/6
          const height=(f<0?5:3.2)+25.5*t
          const z=2+f*(1-t)*s*(f<0?13.5:15.2)
          const belly=Math.sin(s*Math.PI)*2.7*(1-t)
          const tint=v===8?tone:f<0?0xfff9e9:0xe5ebef
          return [[belly,height,z],new T.Color(tint).multiplyScalar(.72+.28*s)]
        })
      }
      return
    }
    shell(hull,[
      [-.7,-19.5,18,3.61,.16,lens],[.27,-20.6,21,4.32,.27,lens],
      [.37,-20.63,21.15,4.36,.31,pearl],[.5,-20.66,21.2,4.39,.35,tone],
      [1.81,-20.9,22.21,4.91,.6,tone],[3.39,-21,22.84,5.17,.98,tone],
      [3.51,-21.02,22.93,5.18,1.04,steel],[3.61,-21.06,23,5.24,1.07,porcelain],
      [4,-21.1,23.22,5.29,1.12,porcelain],[4,-21,22.98,4.93,1.12,0xc79c71],
      [4,-20.9,22.9,0,1.12,0xb88d69]
    ])
    rail(hull,-20.9,22.94,5.2,4.89,1.09)
    // Teak swim platform and the three stepped terraces.
    shell(cabin,[[.52,-23,-18.1,3.59,0,steel],[.86,-23.4,-18,3.78,0,porcelain],[.9,-23.4,-18,0,0,0xcc9666]])
    for(const s of sides) {
      for(let j=0;j<9;j++) {
        const z=-13+j*2.4
        const x=s*(5.02-.17*Math.max(0,Math.abs(z)-4)/7)
        beam([x,2.72,z],[x,2.72,z+1.85],.37,lens,.34)
      }
    }
    function deck(y,a,b,r) {
      const top=y+2.12
      shell(cabin,[
        [y,a,b,r,0,lens],[y+.23,a,b-.34,r+.025,0,0x303338],
        [y+1.23,a+.16,b-1.8,r-.19,0,0x3d5265],
        [top-.28,a+.22,b-2.52,r-.32,0,0x203347],[top,a+.23,b-2.91,r-.353,0,lens]
      ])
      shell(cabin,[
        [top-.09,a-3.1,b-2.48,r+.32,0,0x9da2a6],[top+.11,a-3.48,b-2.31,r+.46,0,porcelain],
        [top+.39,a-3.47,b-2.27,r+.45,0,porcelain],[top+.58,a-2.94,b-2.12,r+.27,0,pearl],
        [top+.67,a-2.93,b-2.12,0,0,0xbfa18d]
      ])
      for(const s of sides) {
        // Slender mullions and flared supports at the trailing edge of each level.
        for(let j=0;j<=8;j++) {
          const z=a+1.27+j*(b-a-5.03)/8
          const taper=.12*Math.max(0,z-b+7)
          beam([(r-taper)*s,y,z],[(r-.326-taper)*s,top,z-.58],.074,lens)
        }
        beam([s*(r-.22),y,a-2.4],[s*(r-.28),top,a-2.92],.116,steel)
        beam([s*r,y,a+1],[s*(r-.08),top,a-.91],.45,porcelain,.33)
        beam([s*r,y,b-6],[s*(r-.42),top,b-8.2],.315,porcelain,.18)
      }
      if(hero)rail(cabin,a-3.36,b-2.33,r+.32,top+1.44)
    }
    deck(4,-15.9,14.1,4.57)
    deck(6.76,-11.89,10.16,3.91)
    shell(cabin,[
      [9.48,-7.82,6.5,3.1,0,pearl],[9.97,-7.8,6.15,3.08,0,lens],
      [10.76,-7.7,4.6,2.88,0,0x34516a],[11.11,-7.58,4.34,2.7,0,lens],
      [11.23,-9.91,4.52,3.61,0,pearl],[11.46,-9.83,4.49,3.52,0,porcelain],
      [11.49,-8.54,4,0,0,pearl]
    ])
    // Radar arch, satcom domes, navigation aerials and ensign.
    for(const s of sides){
      beam([s*1.37,11.34,-.82],[s*.65,14.35,-3.74],.43,pearl,.34)
      beam([s*1.5,11.35,-5.65],[s*1.5,12.27,-5.7],.34,steel)
      dome(s*1.5,12.58,-5.7,.855,.893)
      beam([s*1.28,11.45,2],[s*1.28,13.5,1.67],.063,steel,.036)
      dome(s*1.82,11.81,1.51,.44,.493)
    }
    beam([0,11.4,-2],[0,17.05,-3.8],.33,lens,.124)
    beam([-2.95,14.17,-3.6],[2.95,14.17,-3.6],.162,porcelain)
    beam([0,15,-4.87],[0,15,-1.37],.23,pearl)
    dome(0,15.24,-2.05,.62,.4)
    beam([0,16.14,-3.49],[0,18.58,-3.7],.055,steel,.028)
    beam([0,3.9,-20.91],[0,7.32,-21.24],.079,steel)
    pennant(0,7.31,-21.24)
  }
  yacht(76,538,1.56,.89,0xf4f1e8,false,true)
  yacht(125,563,2.7,.66,0x203343,true)
  yacht(-18,542,-1.4,.73,0x26394c)
  yacht(30,456,.49,.56,0xe0e7e8,true)
  yacht(184,522,1.87,.85,0x222e43)
  yacht(223,476,.73,.71,0xf7f3ea)
  yacht(303,494,.64,.96,0x283448,true)
  yacht(372,476,2.46,1.14,0xe8e1d8)
  yacht(476,414,-.37,.87,0x2b3a4b)
  yacht(503,384,.61,.84,0xd3e2e5,true)
  yacht(527,-158,2.36,.72,0x183c4e,true)
  yacht(575,-200,2.11,.86,0xe9ece9)
  yacht(558,-247,.38,.64,0x7f3035,true)
  yacht(597,247,-.27,.82,0x42647d,true,false,true)
  yacht(634,202,-.61,.71,0x752f25,true,false,true)
  yacht(550,109,.89,.64,0x204054,true,false,true)
  const vessels=new T.BufferGeometry()
  vessels.setAttribute('position',new T.Float32BufferAttribute(marina.p,3))
  vessels.setAttribute('color',new T.Float32BufferAttribute(marina.c,3))
  vessels.setAttribute('uv',new T.Float32BufferAttribute(marina.uv,2))
  vessels.setIndex(marina.i)
  vessels.computeVertexNormals()
  const boats=new T.Mesh(vessels,new T.MeshLambertMaterial({vertexColors:true,side:T.DoubleSide}))
  boats.name='Moored yachts';scene.add(boats)
  // Two loose groups of gulls bank over the anchorage. UV stores the
  // individual phase and the wing flex used by the native vertex shader.
  const gulls={p:[],uv:[],c:[],i:[]}
  for(let bird=0;bird<13;bird++){
    const angle=(bird<7?-.81:1.73)+.09*bird+.11*noise(bird,5)
    const cs=Math.cos(angle),sn=Math.sin(angle),radius=84+noise(bird,11)*33
    const height=22+noise(bird,7)*13, bank=.15-.28*noise(bird,9)
    const phase=tau*noise(bird,4),size=.93+noise(bird,1)*.28
    function point(span,y,forward,weight,tint){
      const d=radius+span*size,f=forward*size
      gulls.p.push(212+cs*d-sn*f,height+size*(y+bank*span),522+sn*d+cs*f)
      gulls.uv.push(phase,1-weight)
      gulls.c.push(...new T.Color(tint).toArray())
    }
    for(const s of [-1,1]){
      const wing=[[0,0,.15,-.17],[.28,.16,.17,-.12],[.49,.22,.135,-.12],[.69,.12,.02,-.18],[.87,.045,-.22,-.24]]
      for(const [x,y,front,back] of wing){
        const n=gulls.p.length/3
        for(const z of [front,back])point(s*x,y,z,x**1.5,x>.64?0x39404a:0xd7dde0)
        if(x)gulls.i.push(n-2,n-1,n,n,n-1,n+1)
      }
      const n=gulls.p.length/3
      point(0,.06,.39,0,0xe3dbcd)
      point(s*.083,.02,0,0,0xe4e5e7)
      point(0,-.1,0,0,0x9397a1)
      point(s*.12,.015,-.38,0,0xd7d7d5)
      gulls.i.push(n,n+1,n+2,n+1,n+2,n+3)
    }
  }
  const flight=new T.BufferGeometry()
  flight.setAttribute('position',new T.Float32BufferAttribute(gulls.p,3))
  flight.setAttribute('color',new T.Float32BufferAttribute(gulls.c,3))
  flight.setAttribute('uv',new T.Float32BufferAttribute(gulls.uv,2))
  flight.setIndex(gulls.i);flight.computeVertexNormals()
  const flock=new T.Mesh(flight,new T.MeshLambertMaterial({vertexColors:true,side:T.DoubleSide}))
  flock.name='Harbour gulls';scene.add(flock)
  // Palm leaves use a single feather-shaped cutout on curved, folded strips.
  // Their silhouettes and highlights change as the camera moves past the trunks.
  seed=5871
  const leaf=canvas(768,256)
  function paintLeaf(x,y,mx,my,ex,ey,r,col) {
    leaf.beginPath();leaf.moveTo(x-r,y)
    leaf.quadraticCurveTo(mx,my,ex,ey);leaf.quadraticCurveTo(mx+r*2.9,my,x+r,y)
    leaf.fillStyle=col;leaf.fill()
  }
  for(let s of [-1,1]) {
    for(let i=0;i<120;i++){
      const x=i*5.86+rand()*3,t=i/120
      const len=(.38+Math.sin(t*Math.PI)**.5*.62)*(.58+rand()*.39)
      const shade=pick(['#486138','#93a258','#778c4c','#596e38','#5a6630','#9f9a53','#65713c'])
      paintLeaf(x,128,x+len*28,128+s*85*len,x+len*(42+rand()*69),128+s*128*len,2.71,shade)
    }
  }
  paintLeaf(0,128,364,129,767,128,4.89,'#6f7040')
  const fronds={p:[],c:[],uv:[],i:[]}
  function canopy(x,y,z,w) {
    const offset=tau*rand()
    for(let k=0;k<15;k++){
      const phase=k*2.39996+offset, incline=k/14
      const dist=w*(.56+rand()*.40)*(1-.49*incline**3)
      const rise=.17+incline*1.13,fall=1.11-incline*.64+rand()*.25
      const dx=Math.cos(phase),dz=Math.sin(phase)
      const light=.50+.54*rand()+incline*.77
      for(let j=0;j<=4;j++){
        const t=j*.25, width=.044+.158*w, bend=dist*t
        const cy=y+dist*(rise*t-fall*t*t), n=fronds.p.length/3
        const c=light*(.42+.76*t)
        for(let side of [-1,0,1]){
          const s=side*width+.09*w*Math.sin(phase*3)*t*t
          const curl=.18*side*Math.sin(t*3+phase)*t
          fronds.p.push(x+dx*bend-dz*s,cy-Math.abs(side*width)*.67+curl,z+dz*bend+dx*s)
          fronds.c.push(c*(k<3?1.32:1),c*(k<3?.74:1),c)
          fronds.uv.push(.004+t*.992,.5+side*.491)
        }
        if(j>0)fronds.i.push(n-3,n-2,n,n,n-2,n+1,n-2,n-1,n+1,n+1,n-1,n+2)
      }
    }
  }
  const bark=canvas(128,512)
  for(let y=0;y<512;y+=8){
    bark.fillStyle=pick(['#775f50','#9f7b61','#8c6a54']);bark.fillRect(0,y,128,8)
    for(let i=0;i<35;i++){
      bark.fillStyle=pick(['#e9b57c88','#42251c66','#3d292855']);bark.fillRect(rand()*128,y+rand()*3,2+rand()*5,3+rand()*5)
    }
    bark.fillStyle='#32261d9a';bark.fillRect(0,y,128,1)
  }
  const trunks=[]
  const stand=(d,s)=>(d<165||d>L-138)||(s===1&&((d>535&&d<690)||(d>1350&&d<1510)||(d>1840&&d<2005)))||
      (s===-1&&((d>916&&d<1074)||(d>2108&&d<2270)))
  const shore=(d,s)=>s<0&&((d>280&&d<900)||(d>1480&&d<1740))
  for(let d=178;d<L-138;d+=10+rand()*21)for(const s of [-1,1]){
    if(stand(d,s)||shore(d,s)||rand()<.17)continue
    const side=at(d+rand()*4,s*(15.6+rand()*3.7))
    const h=6.3+rand()*7.8,rot=rand()*tau,lean=(rand()-.5)*.22
    const x=side.x-Math.sin(lean)*h*Math.cos(rot)
    const z=side.z+Math.sin(lean)*h*Math.sin(rot)
    trunks.push([(side.x+x)*.5,side.y+h*.5*Math.cos(lean)-.12,(side.z+z)*.5,1,h+.21,1,rot,0xe4d7c7,lean])
    canopy(x,side.y+h*Math.cos(lean)-.15,z,3.5+rand()*1.86)
  }
  for(const [x,z,i,blocked] of quayTrees)if(i%3===0&&!blocked){
    const y=8+rand()*6
    trunks.push([x,y*.5,z,1,y+.14,1,0,0xe4d7c7])
    canopy(x,y,z,3.7+rand())
  }
  const crown=new T.BufferGeometry()
  crown.setAttribute('position',new T.Float32BufferAttribute(fronds.p,3))
  crown.setAttribute('color',new T.Float32BufferAttribute(fronds.c,3))
  crown.setAttribute('uv',new T.Float32BufferAttribute(fronds.uv,2))
  crown.setIndex(fronds.i);crown.computeVertexNormals()
  const palms=new T.Mesh(crown,new T.MeshLambertMaterial({map:texture(leaf),vertexColors:true,alphaTest:.44,side:T.DoubleSide}))
  palms.name='Date palms';palms.castShadow=true;scene.add(palms)

  // Clustered Mediterranean stone pines, cypresses and roadside hedges.
  // Highly irregular alpha silhouettes are created once at asset-build time.
  seed=1867247159
  const grove=canvas(2048,1024)
  for(let type=0;type<4;type++){
    grove.save();grove.translate(type*512,0)
    grove.beginPath();grove.rect(4,8,504,1008);grove.clip()
    const cypress=type===1, umbrella=type===2
    const color=cypress?[54,73,58]:type===0?[76,96,59]:umbrella?[65,89,57]:[85,100,55]
    function tone(l){
      return 'rgb('+color.map(q=>Math.floor(q*l)).join(',')+')'
    }
    const clusters=[]
    const count=umbrella?106:132
    for(let i=0;i<count;i++){
      const z=rand(), theta=rand()*tau, r=Math.sqrt(rand())
      let cx=256+189*Math.sin(theta)*r,cy=482+356*Math.cos(theta)*r
      if(cypress) {
        cy=87+z*819
        cx=256+(rand()-.5)*(39+295*Math.sin(z*2.36)**.87)
      }else if(umbrella) {
        cy=260+132*Math.cos(theta)*r+.0017*(cx-256)**2
      }
      // Gaps between the main scaffold branches break up the skyline.
      const lobe=Math.sin(theta*5+.72)+.47*Math.cos(theta*8)
      if(!cypress){
        cx+=14*lobe*r;cy+=36*lobe*r
      }
      const radius=Math.min(23+rand()*49,Math.max(16,238-Math.abs(cx-256)))
      cy=Math.max(cy,radius*(umbrella?.91:1.64)+31)
      const light=.82+.61*rand()-.27*cy/1024-.29*cx/512
      clusters.push([cx,cy,radius,light])
      if(i%7===0&&type!==3){
        grove.strokeStyle=i%6===0?'#332620':'#503d31'
        grove.lineWidth=(1.1+rand()*3.9)*(umbrella?.72:1)
        grove.beginPath();grove.moveTo(256,umbrella?655:956)
        const fork=256+Math.sin(i*3.18)*31
        grove.quadraticCurveTo(fork,umbrella?491:788,cx,cy)
        grove.stroke()
      }
    }
    clusters.sort((a,b)=>b[1]-a[1])
    for(const [x,y,r,light] of clusters) {
      grove.fillStyle=tone(light*.45)
      grove.beginPath();grove.ellipse(x,y,r*.51,r*(umbrella?.52:.87),0,0,tau);grove.fill()
      for(let i=0;i<94;i++){
        const a=rand()*tau,rad=rand()**.58
        const xx=x+Math.cos(a)*rad*r,yy=y+Math.sin(a)*rad*r*(umbrella?.91:1.64)
        const shade=light*(.64+rand()*.77-Math.sin(a)*.30)
        grove.fillStyle=tone(shade)
        grove.beginPath();grove.ellipse(xx,yy,2+rand()*7,3+rand()*12,a,0,tau);grove.fill()
        for(let j=0;j<5;j++){
          grove.fillStyle=tone(shade*(.59+rand()*.94))
          const leafAngle=a+rand()-.5
          grove.beginPath()
          grove.ellipse(xx+rand()*26-13,yy+rand()*31-16,1.5+rand()*3,3+rand()*8,leafAngle,0,tau)
          grove.fill()
        }
      }
    }
    grove.restore()
  }
  const trees={p:[],c:[],uv:[],i:[]}
  function plant(x,z,type,height,width,floor=0){
    const phi=rand()*tau,tint=.66+rand()*.64
    const h=type===3?height*(.64+noise(x*.094,z*.094)*.41):height
    const warm=noise(x*.023,z*.037)
    if(type!==3)trunks.push([x,floor+h*.335-.2,z,type===1?.41:.88,h*.67+.35,.81,phi,0x8d817a])
    for(let j=0;j<3;j++) {
      const a=phi+j*Math.PI/3, dx=Math.cos(a)*width*.5,dz=Math.sin(a)*width*.5
      const k=trees.p.length/3
      // Two hinged halves share the trunk. Independent branch lengths
      // and inclination give the crown a different silhouette in each turn.
      for(let top of [0,1])for(let s of [-1,0,1]){
        const bend=Math.abs(s)*Math.sin(a*4.18)*.29
        const spread=.94+.18*Math.sin(a*2.1+s*4.9)
        const offset=s*spread
        const lift=.075*Math.cos(a*2+s*4)*Math.abs(s)
        const shade=tint*(top?1.02+lift*2:.23)
        trees.p.push(x+offset*dx-bend*dz,floor+h*top*(1+lift)-.17,z+offset*dz+bend*dx)
        trees.c.push(shade*(.72+warm*.63),shade,shade*(1.23-.57*warm))
        trees.uv.push((type+.5+s*.496*(j===1?-1:1))*.25,top*.996+.002)
      }
      for(let n=k;n<k+2;n++)trees.i.push(n,n+1,n+3,n+3,n+1,n+4)
    }
  }
  for(const [x,z,i,blocked] of quayTrees)if(i%3&&!blocked)plant(x,z,i%2?0:1,6+rand()*5,i%2?7:2.8)
  // Keep the circuit layout independent of optional waterfront planting.
  seed=1800552782
  for(let d=142;d<L-132;d+=5+rand()*7)for(let s of [-1,1]){
    if(shore(d,s))continue
    const back=stand(d,s)
    if(back&&s<0)continue
    const distance=back?43+rand()*7:19+rand()*12
    const tree=at(d,s*distance)
    const zone=noise(d*.011,s*4)
    const type=zone<.33?1:zone>.61?2:0
    const h=type===1?9+rand()*8:type===2?12+rand()*7:8+rand()*7
    if(rand()<.77&&clearOfTrack(tree.x,tree.z,window.variant===2?6:2)){
      plant(tree.x,tree.z,type,h,h*(type===1?.22:type===2?.89:.83),tree.y)
    }
    if(!back)for(let j=0;j<(zone<.4?1:3);j++){
      const q=at(d+j*3.1,s*(16+rand()*1.7))
      if(clearOfTrack(q.x,q.z,0))plant(q.x,q.z,3,2.9+rand()*2.7,4.1+rand()*3.1,q.y)
    }
  }
  // Hillside foliage is seen only from inside the circuit. A single
  // tangential card roots each crown at its sampled terrain vertex.
  for(const [x,z,a,y,garden] of hillTrees){
    if(garden&&footprints.some(t=>(t.x-x)**2+(t.z-z)**2<t.rd*t.rd))continue
    const type=garden&&rand()<.36?1:rand()<.5?0:3
    const h=type===1?8+rand()*7:4+rand()*10
    const w=type===1?h*.14:h*(.49+rand()*.37)
    const dx=Math.sin(a)*w,dz=-Math.cos(a)*w,k=trees.p.length/3
    const tint=.56+rand()*.73
    for(let top of [0,1])for(let s of [-1,1]){
      const shade=tint*(top?1.1:.15)
      trees.p.push(x+dx*s,y+h*(top-.29),z+dz*s)
      trees.c.push(shade,shade,shade)
      trees.uv.push((type+.5+s*.496)*.25,top*.996+.002)
    }
    trees.i.push(k,k+1,k+2,k+2,k+1,k+3)
  }
  const woods=new T.BufferGeometry()
  woods.setAttribute('position',new T.Float32BufferAttribute(trees.p,3))
  woods.setAttribute('color',new T.Float32BufferAttribute(trees.c,3))
  woods.setAttribute('uv',new T.Float32BufferAttribute(trees.uv,2))
  woods.setIndex(trees.i);woods.computeVertexNormals()
  const copse=new T.Mesh(woods,new T.MeshLambertMaterial({map:texture(grove),vertexColors:true,alphaTest:.40,side:T.DoubleSide}))
  copse.name='Stone pines and hedges';copse.castShadow=true;scene.add(copse)
  instance(new T.CylinderGeometry(.126,.249,1,7),new T.MeshLambertMaterial({map:texture(bark)}),trunks,true)
  return {sun,hemi,fill,uniformTime,sky}
}
