// Woodland around the northern Italian park. Sculpted foliage cards have
// radial vertex normals for canopy shading. The crossed crowns share a trunk.
module.exports=function buildPark({T,scene,at,dir,bend,barrier,L}){
  const map=new T.Texture()
  map.userData.file='canopy.png'
  const foliage=new T.MeshLambertMaterial({vertexColors:true,map,alphaTest:.39})
  const trees=new T.Texture()
  trees.userData.file='woodland.png'
  const mature=new T.MeshLambertMaterial({vertexColors:true,map:trees,alphaTest:.39})
  // Pixel bounds in the oak, maple, poplar and elm sheet. Unlike the
  // lower brush atlas its trees have different widths and crown heights.
  const frames=[[0,0,628,565],[629,0,1254,565],[165,565,444,1253],[546,581,1254,1253]]
  let seed=8331
  const rand=()=> (seed=seed*16807%2147483647)/2147483647
  const course=[]
  for(let d=0;d<L;d+=4)course.push([at(d),Math.max(barrier(d,1),barrier(d,-1))])
  const open=(x,z,w)=>!course.some(([q,r])=>(q.x-x)**2+(q.z-z)**2<(w+r)**2)
  // Continuous park floor, including the infield and both sides of the
  // underpass. Interpolate from nearby ribbon heights and taper into banks.
  const terrain=new T.BufferGeometry(),land=[],tex=[],rgb=[],faces=[]
  const m=200,nz=320
  for(let j=0;j<=nz;j++)for(let i=0;i<=m;i++){
    const x=i*9-1460,z=j*9-1100
    let best=1e10,height=0
    for(let k=0;k<course.length;k+=2){
      const q=course[k][0],d=(q.x-x)**2+(q.z-z)**2
      if(d<best){best=d;height=q.y}
    }
    const edge=T.MathUtils.smoothstep(Math.sqrt(best),32,123)
    const elevation=height-1.14+(Math.cos(x*.044)+Math.sin(z*.059)+.57*Math.sin(x*.09+z*.014))*edge*1.38
    land.push(x,elevation,z);tex.push(x/5,z/5)
    const shade=.36+edge*.081+rand()*.079
    rgb.push(shade*.79,shade,shade*.78)
    const k=j*(m+1)+i
    if(j<nz&&i<m)faces.push(k,k+m+1,k+1,k+1,k+m+1,k+m+2)
  }
  for(const [key,v,num] of [['position',land,3],['color',rgb,3],['uv',tex,2]])
    terrain.setAttribute(key,new T.Float32BufferAttribute(v,num))
  terrain.setIndex(faces);terrain.computeVertexNormals()
  const forestFloor=new T.Texture();forestFloor.userData.file='grass_ground.jpg'
  let ground=new T.Mesh(terrain,new T.MeshLambertMaterial({map:forestFloor,vertexColors:true}))
  ground.name='Park floor';scene.add(ground)
  const D=Math.ceil(L/200)
  for(let cell=0;cell<D;cell++){
    const buckets=[foliage,mature].map(material=>({p:[],n:[],c:[],uv:[],i:[],material}))
    function tree(x,y,z,h,w,id,angle,low) {
      const {p,n,c,uv,i}=buckets[low?0:1]
      // The most distant trees only need two crossed faces. Give the
      // broad deciduous crowns a little more width than poplars.
      if(!low && id!==2)w*=1.16
      const [u0,v0,u1,v1]=frames[id]
      const tilt=rand()*.088-.044,light=(low?.37:.74)+.51*rand(),tint=.68+rand()*.55
      for(let j=0;j<2;j++) {
        const a=angle+j*1.571,dx=Math.cos(a),dz=Math.sin(a),b=p.length/3
        const flip=rand()>.5?1:-1
        for(let k=0;k<3;k++)for(let s=-1;s<=1;s++){
          const level=[0,.57,1][k]
          const offset=s*w*.5+h*tilt*level,facet=Math.abs(s)*w*.18*level*(j%2?1:-1)
          p.push(x+dx*offset+dz*facet,y+level*h-2.35*(1.-level)-.32,z+dz*offset-dx*facet)
          // The repeat sampler ignores the extra U unit. In Metal this
          // marks the alternate sheet for the wind and sunlight gradient.
          if(!low)uv.push(1+(u0+(u1-u0)*(.5+flip*s*.5))/1254,1-(v1-level*(v1-v0))/1254)
          else uv.push(((id%2)+.5+flip*s*.495)*.5,1-((id>>1)+.996-.992*level)*.5)
          const ao=light*[.24,.64,1.06][k]*(.89+.2*rand())
          c.push(ao*tint,ao,ao*(1.72-.72*tint))
          n.push(s*dx-.09*dz,[.16,.7,1.34][k],s*dz+.09*dx)
        }
        for(let k=b;k<b+6;k+=3)for(let a=k;a<k+2;a++)i.push(a,a+1,a+3,a+1,a+4,a+3)
      }
    }
    for(let s of [-1,1]){
      const start=cell*L/D,end=(cell+1)*L/D
      for(let row=0;row<4;row++){
        for(let d=start+3*rand();d<end;d+=row===0?2.4+2*rand():5+7*rand()){
          const zone=d<230||d>L-262||Math.abs(d-610)<171||Math.abs(d-1830)<92||
                 Math.abs(d-3620)<109||Math.abs(d-4870)<174||Math.abs(d-5180)<144
          const under=Math.abs(d-3320)<43
          if(row<2&&(zone||under)&&row===1)continue
          if(row===1&&rand()<.21)continue
          const hedge=row===0
          const h=hedge?3.8+rand()*3.9:9+row*2.3+rand()*10
          const id=rand()*4|0
          const w=h*(hedge?1.26:id===2?.35+rand()*.23:.57+rand()*.39)
          const dist=barrier(d,s)+[4,10,24,48][row]+rand()*[3,7,17,24][row]+(zone?38:0)
          const q=at(d,s*dist)
          if(!open(q.x,q.z,w*(hedge?.47:.59)))continue
          if(!hedge && row>1 && rand()<.76)
            tree(q.x,q.y-1,q.z,5+rand()*7,12+rand()*7,rand()*4|0,rand()*3.14,true)
          tree(q.x,q.y,q.z,h,w,id,rand()*3.14,hedge)
        }
      }
    }
    for(const {p,n,c,uv,i,material} of buckets){
      if(!p.length)continue
      const geo=new T.BufferGeometry()
      for(const [key,v,m] of [['position',p,3],['normal',n,3],['color',c,3],['uv',uv,2]])
        geo.setAttribute(key,new T.Float32BufferAttribute(v,m))
      geo.setIndex(i)
      const mesh=new T.Mesh(geo,material)
      mesh.castShadow=true
      mesh.name='Lombardy woodland'
      scene.add(mesh)
    }
  }
  return {}
}
