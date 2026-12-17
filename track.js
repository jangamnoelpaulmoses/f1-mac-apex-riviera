// Distances are in metres. Positive offsets go to the driver's left.
window.makeTrack = function makeTrack(T) {
  const V=T.Vector3
  const variant=window.variant||0
  const layouts=[[[0,0,0],[0,0,300],[106,0,408],[370,0,350],
    [440,0,228],[255,0,88],[281,0,-75],[520,0,-252],[435,0,-414],[162,0,-365],
    [-72,0,-485],[-200,0,-354],[-152,0,-240],[-12,0,-163]],
    [[0,0,0],[0,0,290],[95,0,392],[258,0,316],[404,0,342],[469,0,182],
    [316,0,116],[174,0,142],[133,0,10],[245,0,-65],[392,0,-83],[479,0,-229],
    [401,0,-395],[283,0,-438],[162,0,-265],[-64,0,-386],[-226,0,-314],[-189,0,-194],[-12,0,-162]],
    [[0,0,0],[0,0,260],[86,0,363],[236,0,374],[381,0,251],[422,0,16],
    [498,0,-186],[435,0,-329],[270,0,-391],[185,0,-206],[112,0,-169],[57,0,-272],
    [-6,0,-448],[-191,0,-431],[-320,0,-257],[-232,0,-41],[-132,0,-123],[-12,0,-163]]]
  const N=6000, real=variant===3?window.monza(T,N):null
  let points,L
  if(real){({points,L}=real)}else{
    const curve=new T.CatmullRomCurve3(layouts[variant].map(a=>new V(...a)),true)
    curve.arcLengthDivisions=12000
    L=curve.getLength()
    points=Array.from({length:N},(_,i)=>curve.getPointAt(i/N))
  }
  const mod=d=>(d%L+L)%L
  const tangent=points.map((_,i)=>points[(i+1)%N].clone().sub(points[(i+N-1)%N]).normalize())
  const curvature=tangent.map((_,i)=>{
    const a=tangent[(i+N-6)%N],b=tangent[(i+6)%N]
    return (a.z*b.x-a.x*b.z)*N/(L*12)
  })
  function dir(d){
    const f=mod(d)*N/L,i=Math.floor(f)%N
    return tangent[i].clone().lerp(tangent[(i+1)%N],f%1).normalize()
  }
  function bend(d){
    const f=mod(d)*N/L,i=Math.floor(f)%N
    return T.MathUtils.lerp(curvature[i],curvature[(i+1)%N],f%1)
  }
  // Smooth crests: the road, camera, shadows and tyre contacts share the
  // very same longitudinal samples. Keep the pit lane flat.
  const hills=[[[1050,400,9],[2010,380,7],[2410,350,15]],
    [[490,295,6],[1170,500,31],[1630,330,15],[2280,465,22],[2670,275,10]],
    [[640,385,12],[1470,440,7],[2000,362,15],[2490,380,14]]][variant]
  const profile=points.map((_,i)=>{
    const d=i*L/N, fade=T.MathUtils.smoothstep(Math.min(d,L-d),155,260)
    if(real)return real.profile(d,bend)
    const hill=hills.reduce((z,[a,w,h])=>z+h*(1+Math.cos(Math.PI*Math.min(1,Math.abs(d-a)/w)))*.5,0)
    let bank=0
    for(let offset=-50;offset<=50;offset++)bank+=bend(d+offset)*(1+Math.cos(offset*Math.PI/50))/100
    return [fade*(hill+.88+.35*Math.sin(.018*d)+.08*Math.sin(.061*d)),
            -fade*(variant===1?.102:.064)*Math.tanh(76*bank)]
  })
  function at(d,x=0,y=0){
    const f=mod(d)*N/L,i=Math.floor(f)%N
    const v=points[i].clone().lerp(points[(i+1)%N],f%1)
    if(x){const n=dir(d); v.x+=n.z*x;v.z-=n.x*x}
    const a=profile[i],b=profile[(i+1)%N],t=f%1
    const sx=Math.max(-13,Math.min(13,x))
    v.y=y+(a[0]+a[1]*sx)*(1-t)+(b[0]+b[1]*sx)*t
    return v
  }
  const verge=real?.verge
  function sample(d,side,j,base){
    if(!verge)return base
    const f=mod(d)*N/L,i=Math.floor(f)%N,k=j+(side<0?1:0)
    return T.MathUtils.lerp(verge[i][k],verge[(i+1)%N][k],f%1)
  }
  const barrier=(d,s)=>sample(d,s,0,11.72)
  const kerb=(d,s)=>sample(d,s,2,1)
  const gravel=(d,s)=>sample(d,s,4,0)
  return {L,points,profile,at,dir,bend,mod,verge,barrier,kerb,gravel}
}

window.buildTrack = function buildTrack({T,scene,at,L,bend,maps,sunDir,barrier,kerb,gravel}) {
  const park=window.variant===3
  // A macro layer overlays the small aggregate. It contains pickup, tire
  // streaks, patched seams and scattered flecks near the outside of the line.
  let seed=808
  const rand=()=> (seed=seed*16807%2147483647)/2147483647
  const canvas=document.createElement('canvas')
  canvas.width=1536;canvas.height=4096
  const ctx=canvas.getContext('2d')
  ctx.fillStyle='#fff';ctx.fillRect(0,0,1536,4096)
  for(let i=0;i<900;i++){
    const x=768+(rand()+rand()-1)*580,w=.8+rand()*24
    ctx.fillStyle='rgba(9,13,16,'+rand()*.033+')'
    ctx.fillRect(x,0,w,4096)
  }
  for(let i=0;i<55;i++){
    const x=370+rand()*820,y=rand()*4096,l=80+rand()*1200,d=(rand()-.5)*120
    const fade=ctx.createLinearGradient(0,y,0,y+l)
    fade.addColorStop(0,'#0000');fade.addColorStop(.3,'#02040821');fade.addColorStop(1,'#03070a00')
    ctx.strokeStyle=fade
    for(let s of [-1,1]){
      ctx.beginPath();ctx.moveTo(x+54*s,y)
      ctx.quadraticCurveTo(x+54*s,y+l*.4,x+54*s+d,y+l)
      ctx.lineWidth=13+rand()*7;ctx.stroke()
    }
  }
  for(let x of [242,543,1000,1310]){
    for(let k=0;k<4096;k+=3){
      ctx.fillStyle='rgba(22,22,20,'+rand()*.45+')'
      ctx.fillRect(x+Math.sin(k*.02)*.6,k,1+rand()*1.5,3)
    }
  }
  for(let i=0;i<16500;i++){
    const x=768+(rand()<.5?1:-1)*(210+Math.sqrt(rand())*355)
    ctx.fillStyle='rgba(6,9,12,'+rand()*.65+')'
    ctx.fillRect(x,rand()*4096,rand()*3,1+rand()*5)
  }
  // Worn braking lanes and feathered pickup outside the racing line.
  for(let i=0;i<340;i++){
    const side=rand()<.5?-1:1,x=768+side*(44+rand()*193),y=rand()*4096
    const w=.7+rand()*4
    ctx.fillStyle='rgba(2,4,8,'+(.045+rand()*.14)+')'
    ctx.fillRect(x,y,w,rand()*710)
  }
  for(let k=0;k<28;k++){
    const side=k%2?-1:1,x=768+side*(255+rand()*250),y=rand()*4096
    ctx.beginPath();ctx.moveTo(x,y)
    for(let i=0;i<8;i++)ctx.lineTo(x+rand()*11,y+rand()*54)
    ctx.strokeStyle='rgba(0,0,0,.38)';ctx.lineWidth=1;ctx.stroke()
  }
  const wear=new T.CanvasTexture(canvas)
  maps.wear=wear
  for(const map of [wear,maps.tarmac,maps.norm]){
    map.wrapS=map.wrapT=T.RepeatWrapping;map.anisotropy=4
  }
  const asphalt=new T.MeshLambertMaterial({map:maps.tarmac, color:0xffffff})
  asphalt.onBeforeCompile=shader=>{
    Object.assign(shader.uniforms,{wear:{value:wear}, grain:{value:maps.norm}, sunDir:{value:sunDir}})
    shader.fragmentShader='uniform sampler2D wear, grain; uniform vec3 sunDir;\n'+shader.fragmentShader
      .replace('#include <map_fragment>',`
        vec2 road=vMapUv;
        vec2 tex=road/3.5;
        vec3 detail=texture2D(map,tex).rgb;
        float rubber=texture2D(wear,road/vec2(24.,64.76)+vec2(.5,0.)).r;
        float patchValue=texture2D(map,road*.071).r;
        diffuseColor.rgb*=max(vec3(.014),detail*1.5-.024)*rubber*(.73+patchValue*5.);
        float edge=abs(road.x);
        diffuseColor.rgb*=1.-.69*smoothstep(10.7,12.,edge);
        diffuseColor.rgb*=1.-.18*smoothstep(11.5,12.,edge);
        vec3 eye=normalize(cameraPosition-vWorldPoint);
        vec3 n=texture2D(grain,tex).rgb*2.-1.;
        vec3 norm=normalize(vec3(n.x*.21,1.,n.y*.21));
        float spec=clamp(dot(norm,normalize(eye+sunDir)),0.,1.);
        float graze=pow(1.-max(0.,eye.y),5.);
        float gloss=pow(spec,48.)*.18+pow(spec,8.)*.03;
        `)
      .replace('#include <opaque_fragment>',`
        outgoingLight+=vec3(.5,.69,1.)*graze*.021*rubber*min(1.,detail.r*16.);
        outgoingLight+=vec3(1.,.61,.29)*gloss*(.15+reflectedLight.directDiffuse.r*30.)*rubber;
        #include <opaque_fragment>`)
    shader.vertexShader='varying vec3 vWorldPoint;\n'+shader.vertexShader.replace('#include <begin_vertex>','#include <begin_vertex>\nvWorldPoint=position;')
    shader.fragmentShader='varying vec3 vWorldPoint;\n'+shader.fragmentShader
  }
  function strip(a,b,y1,y2,count,material,paint){
    const pos=[],uv=[],idx=[],col=[]
    const reversed=a>b
    for(let i=0;i<=count;i++){
      const d=L*i/count
      for(let j=0;j<2;j++){
        const x=j?b:a
        pos.push(...at(d,x,j?y2:y1).toArray())
        if(material===asphalt){
          const line=Math.max(-3.9,Math.min(3.9,bend(d)*268-bend(d+71)*184-bend(d-80)*127))
          col.push(line,Math.min(1,Math.abs(bend(d+68))*109),1)
        }
        uv.push(x, d)
      }
      if(i<count) {
        const k=2*i
        idx.push(...(reversed?[k,k+1,k+2,k+1,k+3,k+2]:[k,k+2,k+1,k+1,k+2,k+3]))
      }
    }
    const g=new T.BufferGeometry()
    g.setAttribute('position',new T.Float32BufferAttribute(pos,3))
    g.setAttribute('uv',new T.Float32BufferAttribute(uv,2))
    if(material===asphalt)g.setAttribute('color',new T.Float32BufferAttribute(col,3))
    g.setIndex(idx)
    g.computeVertexNormals()
    let mesh
    if(paint){
      const geometry=g.toNonIndexed()
      for(let i=0;i<count;i++) for(let j=0;j<6;j++) col.push(...new T.Color(paint(i)).toArray())
      geometry.setAttribute('color',new T.Float32BufferAttribute(col,3))
      mesh=new T.Mesh(geometry,material);g.dispose()
    }else mesh=new T.Mesh(g,material)
    mesh.name=material===asphalt?'Road surface':material===edgeMat&&!paint?'Deck':material.side===T.DoubleSide?'Deck':paint?'Kerbing':'Circuit paint'
    mesh.receiveShadow=true
    scene.add(mesh)
  }
  // Longitudinal splits prevent twists in banked corners from exposing
  // cracks between the racing surface, paint and kerb strips.
  const span=park?[-7.15,-3.5,0,3.5,7.15]:[-12.6,-8.48,-7.15,0,7.15,8.48,12.6]
  for(let i=1;i<span.length;i++)strip(span[i-1],span[i],0,0,park?6000:3600,asphalt)
  const edgeMat=new T.MeshLambertMaterial({vertexColors:true})
  const white=new T.MeshLambertMaterial({color:0xede9de})
  const teal=new T.MeshLambertMaterial({color:0x2c6961})
  for(let s of [-1,1]){
    if(park){
      // The verge uses the same profiles as the four contact patches.
      // Colour channels carry kerb, gravel and pit apron weights.
      strip(s*6.98,s*7.15,.008,.008,6000,white)
      const pos=[],col=[],uv=[],idx=[]
      const width=9
      for(let i=0;i<=6000;i++){
        const d=L*i/6000,k=kerb(d,s),wall=barrier(d,s)
        const pit=1-T.MathUtils.smoothstep(Math.min(d,L-d),s<0?170:103,s<0?232:140)
        const apron=Math.max(pit,1-T.MathUtils.smoothstep(Math.abs(d-626),32,56))
        let j=0
        for(const [x,rise] of [[7.15,0],[7.30,.011],[7.94,.049],[8.32,.064],[8.48,0],[9.70,0],[(wall+9.7)/2,0],[wall+.45,0],[wall+3,-.18]]){
          const b=pos.length/3
          pos.push(...at(d,s*x,rise>0?rise*k:rise).toArray())
          uv.push(s*x,d)
          col.push(k,gravel(d,s),apron)
          if(i<6000&&j<width-1)idx.push(b,b+1,b+width,b+1,b+width+1,b+width)
          j++
        }
      }
      const geo=new T.BufferGeometry()
      for(const [key,data,n] of [['position',pos,3],['uv',uv,2],['color',col,3]])
        geo.setAttribute(key,new T.Float32BufferAttribute(data,n))
      geo.setIndex(idx);geo.computeVertexNormals()
      const verge=new T.Mesh(geo,edgeMat)
      verge.name='Park verge';scene.add(verge)
      continue
    }
    const deck=new T.MeshLambertMaterial({color:0x696865,side:T.DoubleSide})
    strip(s*12.5,s*16.5,-.06,-.20,840,deck)
    strip(s*16.5,s*16.52,-.2,-45,840,deck)
    strip(s*6.98,s*7.15,.009,.009,1800,white)
    for(const [x1,x2,y1,y2] of [[7.15,7.30,.006,.022],[7.30,7.94,.022,.049],[7.94,8.35,.049,.065]])strip(s*x1,s*x2,y1,y2,1192,edgeMat,i=>i%2?0xd2cbbe:0xbd272f)
    strip(s*8.35,s*8.48,.065,.009,1192,edgeMat,i=>i%2?0xaaa397:0xa31320)
    strip(s*8.48,s*9.7,.006,.006,1800,teal)
    strip(s*9.7,s*9.78,.01,.01,1800,white)
  }
  const vertices=[],colors=[],uv=[]
  function rect(d1,d2,x1,x2,color=0xe8e3d6){
    for(const [d,x] of [[d1,x1],[d2,x1],[d1,x2],[d1,x2],[d2,x1],[d2,x2]]){
      vertices.push(...at(d,x,.012).toArray());uv.push(x,d);colors.push(...new T.Color(color).toArray())
    }
  }
  for(let i=0;i<3;i++)for(let j=0;j<32;j++)rect(i*.436,i*.436+.436,j*.436-7,j*.436-6.564,(i+j)%2?0xe8e6df:0x191b1f)
  for(let i=0;i<22;i++){
    const d=-10-7*i+3.2,x=i%2?-2.6:2.6
    rect(d,d+.15,x-1.37,x+1.37)
    rect(d-.75,d,x-1.37,x-1.23);rect(d-.75,d,x+1.23,x+1.37)
    rect(d-1.3,d-1.17,x-1.45,x+1.45,0xf4bb29)
  }
  // Eleven stationary service boxes on the pit side of the start straight.
  for(let i=0;i<11;i++){
    const d=-80+8*i, x=park?-9.55:9.55
    for(const offset of [-1.42,1.42]){
      rect(d-2.6,d+2.63,x+offset-.04,x+offset+.04)
      rect(d+1.7,d+1.81,x+offset-.29,x+offset+.29,0xffcb3e)
    }
    rect(d+2.57,d+2.67,x-1.46,x+1.46)
  }
  const mark=park?-5.74:5.63
  for(let d=-140;d<180;d+=5)rect(d,d+2.55,mark,mark+.11)
  if(park){
    for(let d=-155;d<176;d+=2)rect(d,d+2,-7.59,-7.42)
    // Timing loops, faded survey marks and corner reference marks.
    for(let d of [8,490,1690,2010,2440,3460,4080,4670,5390]){
      for(let j of [-1.4,0,1.4])rect(d+j,d+j+.045,-6.95,6.95,0x4a4847)
      rect(d-2.8,d-2.63,-6.99,-6.54)
    }
    for(let j=0;j<16;j++)rect(576+2.1*j,576+2.1*j+.41,7.27,9.24,0xd8d7cc)
  }
  const grid=new T.BufferGeometry()
  grid.setAttribute('position',new T.Float32BufferAttribute(vertices,3))
  grid.setAttribute('color',new T.Float32BufferAttribute(colors,3))
  grid.setAttribute('uv',new T.Float32BufferAttribute(uv,2))
  const lines=new T.Mesh(grid,edgeMat)
  lines.name='Circuit paint'
  lines.receiveShadow=true;scene.add(lines)
}
