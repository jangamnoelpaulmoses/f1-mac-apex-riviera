// Offline asset compiler. No JS runtime or dependencies are included in the game.
const fs=require('node:fs'),path=require('node:path')
const {createCanvas}=require('@napi-rs/canvas')
process.chdir(path.join(__dirname,'..'))
const T=global.THREE=require('../three.js')
global.window=global
global.grid26=require("./grid26.json")
global.document={createElement:()=>createCanvas(1,1)}
for(const file of ['monza','track','world','circuit','vehicle'])require('../'+file+'.js')
const folder='assets/pack/'
global.variant=Number(process.argv[2]||0)
const prefix=variant?'c'+variant+'-':''
if(!process.argv[2]){
  const {execFileSync}=require('node:child_process')
  for(let i=0;i<4;i++)execFileSync(process.execPath,[__filename,String(i)],{stdio:'inherit'})
  process.exit(0)
}
const track=makeTrack(T),scene=new T.Scene()
const maps={sky:new T.Texture(),tarmac:new T.Texture(),norm:new T.Texture()}
const shared={T,...track,scene,maps,sunDir:new T.Vector3(-.65,.41,.72).normalize()}
const world=variant===3?require('./park.cjs')(shared):buildWorld(shared)
buildTrack(shared)
buildCircuit(shared)
fs.writeFileSync(folder+prefix+'track.bin',new Float32Array(track.points.flatMap(p=>[p.x,p.z])))
if(variant===3)fs.writeFileSync(folder+prefix+'verge.bin',new Float32Array(track.verge.flat()))
fs.writeFileSync(folder+prefix+'profile.bin',Buffer.concat([Buffer.from(new Float64Array([track.L]).buffer),
  Buffer.from(new Float32Array(track.profile.flat()).buffer)]))
console.log(prefix,track.L,Math.max(...track.profile.map(p=>p[0])))
const texIDs=new Map([[maps.tarmac,'tarmac.jpg']])
function texture(map,name) {
  if(!map)return ''
  if(map.userData.file){
    if(map.userData.file==="tifosi.png")texIDs.set(map,map.userData.file)
    return map.userData.file
  }
  if(texIDs.has(map))return texIDs.get(map)
  const sharedID=(name||'atlas'+texIDs.size)+'.png'
  const id=(sharedID==='atlas9.png'||(variant===3&&sharedID.startsWith('atlas')))?prefix+sharedID:sharedID
  texIDs.set(map,id)
  if(!variant || id!==sharedID)fs.writeFileSync(folder+id,map.image.toBuffer('image/png'))
  return id
}
texture(maps.wear,'wear')
const verts=[],indices=[],batches=[]
let head=0,base=0
function mesh(o,lod=-1,part=0) {
  const geo=o.geometry,mat=o.material
  const {position,normal,uv,color}=geo.attributes
  const count=o.isInstancedMesh?o.count:1
  const n=position.count,ni=geo.index?geo.index.count:n
  const v=new Float32Array(n*11*count),idx=new Uint32Array(ni*count)
  const b=new T.Box3,transform=new T.Matrix4,norm=new T.Matrix3
  const vec=new T.Vector3(),ic=new T.Color(),c=new T.Color()
  if(o.name==='steering')part=6
  const lights=o.name==='Start lights'
  const kind=o.name.endsWith(' • fan')?25:o.name.endsWith(' • spectators')?24:o.name==='Park verge'?22:o.name==='Lombardy woodland'?23:o.name.startsWith('Caution cloth')?21:o.name.endsWith(' • people')?14:o.name.endsWith(' • pennant')?15:
    o.name==='Harbour gulls'?16:o.name==='Moored yachts'?17:
    o.name==='Date palms'?18:o.name==='Stone pines and hedges'?19:o.name==='Port district'?20:lights?9:o.name==='Ridges'?6:o.name==='Circuit paint'?12:o.name==='Kerbing'?13:mat.map===maps.tarmac?2:mat.isShaderMaterial?5:
    mat.alphaTest>0?3:mat.transparent?(lod<0?4:7):mat.isMeshBasicMaterial?
    (mat.color.getHex()===0xff1909?8:1):mat.isMeshStandardMaterial?(lod<0?10:11):
    geo.attributes.position.count===1501*23?6:0
  for(let i=0;i<count;i++){
    if(o.isInstancedMesh){
      o.getMatrixAt(i,transform);transform.premultiply(o.matrixWorld)
      if(o.instanceColor)o.getColorAt(i,ic)
    }else if(lod<0 || part===5) transform.copy(o.matrixWorld)
    norm.getNormalMatrix(transform)
    let k=i*n*11
    for(let j=0;j<n;j++){
      vec.fromBufferAttribute(position,j).applyMatrix4(transform)
      b.expandByPoint(vec);vec.toArray(v,k);k+=3
      if(normal)vec.fromBufferAttribute(normal,j).applyNormalMatrix(norm);else vec.set(0,1,0)
      vec.toArray(v,k);k+=3
      v[k++]=lights?Math.floor(i/2)+1:uv?uv.getX(j):0
      v[k++]=uv?1-uv.getY(j):0
      if(color)c.fromBufferAttribute(color,j);else c.setRGB(1,1,1)
      if(mat.color)c.multiply(mat.color)
      c.multiply(ic);c.toArray(v,k);k+=3
    }
    for(let j=0;j<ni;j++)idx[i*ni+j]=base+i*n+(geo.index?geo.index.array[j]:j)
  }
  const center=b.getCenter(vec).toArray(),radius=b.getSize(vec).length()*.5
  batches.push({name:o.name,lod,part,kind,shadow:o.castShadow||(/Track walls/.test(o.name)&&kind===0)||o.name==='Raceway equipment • alloy',tex:kind===11?'car':texture(mat.map),
    rough:mat.roughness??.82,metal:mat.metalness??0,start:head,count:idx.length,center,radius})
  indices.push(Buffer.from(idx.buffer));verts.push(Buffer.from(v.buffer))
  head+=idx.length;base+=n*count
}
scene.updateMatrixWorld()
scene.traverse(o=>{if(o.isMesh&&o!==world.sky)mesh(o)})
const colors=grid26.map(x=>x.color)
for(const [i,color] of colors.entries()){
  const car=makeVehicle(color,i)
  const lod=car.children[0]
  texture(lod.levels[0].object.children[0].children.find(m=>m.material.map).material.map,'car'+i)
  if(i!==0)continue
  car.updateMatrixWorld()
  for(const [level,{object}] of lod.levels.entries()){
    for(const [part,group] of object.children.entries())group.traverse(o=>{if(o.isMesh)mesh(o,level,part)})
  }
  mesh(car.children[1],3,5)
}
console.log('vertices',base,'triangles',head/3,'draws',batches.length,'textures',texIDs.size)
fs.writeFileSync(folder+prefix+'vertices.bin',Buffer.concat(verts))
fs.writeFileSync(folder+prefix+'indices.bin',Buffer.concat(indices))
fs.writeFileSync(folder+prefix+'scene.json',JSON.stringify(batches))
