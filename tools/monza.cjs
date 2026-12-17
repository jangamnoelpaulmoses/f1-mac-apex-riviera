// Compare the geographic source, the offline spline and the shipped samples.
// Read-only. Run in tests/run-monza.sh or directly with node tools/monza.cjs.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict')
process.chdir(path.join(__dirname,'..'))
global.window=global
global.variant=3
const T=require('../three.js')
require('../monza.js')
require('../track.js')
const track=makeTrack(T)
const bytes=a=>Buffer.from(a.buffer)
const outputs={
  track:bytes(new Float32Array(track.points.flatMap(p=>[p.x,p.z]))),
  profile:Buffer.concat([bytes(new Float64Array([track.L])),bytes(new Float32Array(track.profile.flat()))]),
  verge:bytes(new Float32Array(track.verge.flat()))
}
for(const [file,data] of Object.entries(outputs)){
  const name='assets/pack/c3-'+file+'.bin'
  assert(data.equals(fs.readFileSync(name)),name+' disagrees with source. Rebuild via node tools/bake.cjs 3.')
}
// Independent great-circle conversion of the original trace into local metres.
// Compare to the closest segment, allowing for smoothing at the chicanes.
const raw=JSON.parse(fs.readFileSync('tools/it-1922.geojson')).features[0].geometry.coordinates
const rad=Math.PI/180, origin=raw[0], phi0=origin[1]*rad
const trace=raw.map(([lng,lat])=>{
  const lon=(lng-origin[0])*rad, phi=lat*rad
  const a=Math.sin((phi-phi0)*.5)**2+Math.cos(phi0)*Math.cos(phi)*Math.sin(lon*.5)**2
  const bearing=Math.atan2(Math.sin(lon)*Math.cos(phi),
    Math.cos(phi0)*Math.sin(phi)-Math.sin(phi0)*Math.cos(phi)*Math.cos(lon))
  const r=12742000*Math.asin(Math.sqrt(a))
  return new T.Vector3(-Math.sin(bearing)*r,0,Math.cos(bearing)*r)
})
const yaw=-Math.atan2(trace[2].x,trace[2].z), axis=new T.Vector3(0,1,0)
for(const v of trace)v.applyAxisAngle(axis,yaw)
const segments=trace.slice(1).map((p,i)=>new T.Line3(trace[i],p)), closest=new T.Vector3()
let sum=0, peak=0
for(const p of track.points){
  let e=Infinity
  for(const line of segments)e=Math.min(e,p.distanceToSquared(line.closestPointToPoint(p,true,closest)))
  sum+=e
  peak=Math.max(peak,Math.sqrt(e))
}
const rms=Math.sqrt(sum/track.points.length)
console.log('Source and baked samples agree. Lateral trace error (m) RMS '+rms.toFixed(2)+', max '+peak.toFixed(2))
assert(rms<6 && peak<15,'Monza line has drifted away from its geographic reference')
