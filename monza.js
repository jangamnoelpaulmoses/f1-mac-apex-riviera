// WGS84 horizontal trace courtesy of Tomislav Bacinger. See assets/MIT-Monza.txt.
// Engineering approximations for banking, verge width and vertical profile.
// The xyz coordinates here are shared with the Swift simulation by bake.cjs.
window.monza = function monza(T, N){
  const fs = require('node:fs'), path=require('node:path')
  const feature = JSON.parse(fs.readFileSync(path.join(__dirname, 'tools/it-1922.geojson'))).features[0]
  const coordinates=feature.geometry.coordinates
  // Local tangent plane at the start line, rotated into forward +z and left +x.
  const [lon,lat]=coordinates[0], rad=Math.PI/180, e2=.00669437999014
  const w=Math.sqrt(1-e2*Math.sin(lat*rad)**2)
  const sx=6378137*rad*Math.cos(lat*rad)/w, sz=6378137*rad*(1-e2)/(w*w*w)
  const raw=coordinates.map(([lng,phi])=>new T.Vector3((lon-lng)*sx,0,(phi-lat)*sz))
  const rot=Math.atan2(raw[2].x,raw[2].z)
  for(const p of raw)p.applyAxisAngle(new T.Vector3(0,1,0),-rot)
  // Remove a few metres of digitisation noise on the grid and start straight.
  for(const p of raw)if(Math.abs(p.x)<8 && p.z>-315 && p.z<612)p.x=0
  raw[121].x=0
  raw[120].x=-1
  // The digitised first chicane spans just a handful of vertices. Intersect
  // two tangent arcs between the start and exit straights. Solve the common
  // radius from the measured cross-leg and the bearing of the exit straight.
  const crossZ=0.5*(raw[5].z+raw[7].z)
  const delta=raw[13].clone().sub(raw[12]).normalize()
  const gradient=delta.x/delta.z
  const radiusArc=(-raw[12].x+gradient*(raw[12].z-crossZ))/(1+delta.z+gradient*(1+delta.x))
  const fillet=[]
  for(let i=0;i<=40;i++){
    const a=i*Math.PI/80
    fillet.push(new T.Vector3(radiusArc*(Math.cos(a)-1),0,crossZ-radiusArc*(1-Math.sin(a))))
  }
  for(let i=1;i<=48;i++){
    const a=i*(Math.PI*.5+Math.asin(delta.x))/48
    fillet.push(new T.Vector3(-radiusArc*(1+Math.sin(a)),0,crossZ+radiusArc*(1-Math.cos(a))))
  }
  raw.splice(2,11,...fillet)
  // Sample at equal distances before smoothing so the 760 m straight and
  // the densely surveyed switchbacks have the same integration weight.
  function resample(line,n){
    const end=line.length-1, lengths=[0]
    for(let j=1;j<=end;j++)lengths.push(lengths[j-1]+line[j-1].distanceTo(line[j]))
    const length=lengths[end], out=[]
    for(let i=0,j=1;i<n;i++){
      const d=length*i/n
      while(lengths[j]<d)j++
      out.push(line[j-1].clone().lerp(line[j],(d-lengths[j-1])/(lengths[j]-lengths[j-1])))
    }
    return {line:out,length}
  }
  const oversample=N*4, {line,length}=resample(raw,oversample)
  // Convolution on the closed trace produces continuous curvature through
  // the chicanes, with enough inside radius for kerbing and the safety wall.
  function kernel(width){
    const sigma=width*oversample/length, radius=Math.ceil(4*sigma)
    const density=Array.from({length:radius*2+1},(_,j)=>Math.exp(-.5*((j-radius)/sigma)**2))
    const total=density.reduce((a,b)=>a+b)
    return {radius,weights:density.map(w=>w/total)}
  }
  // Blend between narrow and broad filters well clear of the braking zones.
  const regular=kernel(21),rettifilo=kernel(4.2),roggia=kernel(14)
  function filtered(i,{weights,radius}){
    let x=0,z=0
    for(let j=0;j<weights.length;j++){
      const v=line[(i+j+oversample-radius)%oversample]
      x+=v.x*weights[j];z+=v.z*weights[j]
    }
    return new T.Vector3(x,0,z)
  }
  const smooth=line.map((_,i)=>{
    const d=i*length/oversample
    if(d>490&&d<750){
      const blend=T.MathUtils.smoothstep(d,684,750)
      return filtered(i,rettifilo).lerp(filtered(i,regular),blend)
    }
    if(d>1640&&d<2100){
      const blend=T.MathUtils.smoothstep(d,1640,1740)*(1-T.MathUtils.smoothstep(d,1910,2100))
      return filtered(i,regular).lerp(filtered(i,roggia),blend)
    }
    return filtered(i,regular)
  })
  smooth.push(smooth[0])
  const samples=resample(smooth,N), L=feature.properties.length
  const points=samples.line.map(p=>p.multiplyScalar(L/samples.length))
  const ramp=T.MathUtils.smoothstep
  const zone=(d,a,b,c,e)=>ramp(d,a,b)*(1-ramp(d,c,e))
  // Metres relative to the grid. Reconstruct the 12.8 m relief, including
  // the dip under the old high-speed oval after Lesmo and the rise to Ascari.
  const control=[[0,0],[160,0],[620,2.4],[1200,6.1],[1840,8.8],[2210,9.8],
    [2530,9],[3000,3.9],[3320,-1.9],[3540,1.8],[3740,2.9],[4100,1.6],
    [4640,-1.8],[4940,-3],[5240,-2.2],[5610,0],[L,0]]
  function height(d){
    const j=control.findIndex(p=>p[0]>d)-1
    const [a,h]=control[j], [b,k]=control[j+1]
    function slope(i){
      if(i===0 || i===control.length-1)return 0
      const [x,y]=control[i], [u,v]=control[i-1], [r,s]=control[i+1]
      const l=(y-v)/(x-u), m=(s-y)/(r-x)
      return l*m>0?2*l*m/(l+m):0
    }
    const t=(d-a)/(b-a)
    return h+(k-h)*t*t*(3-2*t)+(b-a)*t*(1-t)*((1-t)*slope(j)-t*slope(j+1))
  }
  function profile(d,bend){
    let k=0
    for(let i=-34;i<=34;i++)k+=bend(d+i)*(1+Math.cos(i*Math.PI/34))/68
    const bank=-.042*Math.tanh(k*118)
    return [height(d),bank]
  }
  // Curves on both sides of every braking zone, expressed in metres along
  // the centreline. Only the outside of a corner has a wide gravel trap.
  const traps=[
    [1,391,551,575,651,16],[-1,626,701,773,906,11],
    [1,855,1080,1400,1570,8],
    [-1,1540,1778,1804,1860,15],[1,1830,1920,1970,2080,11],
    [1,2070,2190,2340,2440,16],[1,2430,2530,2640,2810,17],
    [-1,3400,3580,3640,3720,15],[1,3650,3725,3760,3830,10],
    [-1,3760,3860,3960,4130,14],[1,4550,4780,5060,5310,17]
  ]
  const kerbs=[
    [1,460,495,579,603],[-1,578,602,621,636],[1,633,648,680,700],[-1,680,710,805,835],
    [-1,939,980,1400,1445],[1,1180,1230,1500,1540],[-1,1610,1640,1780,1805],
    [1,1790,1810,1840,1851],[-1,1850,1867,1893,1915],[1,1890,1920,1990,2020],
    [-1,2140,2185,2290,2325],[1,2245,2280,2400,2430],[-1,2490,2520,2590,2610],
    [1,2570,2600,2720,2760],[-1,3490,3520,3595,3620],[1,3605,3630,3670,3700],
    [-1,3690,3720,3780,3800],[1,3790,3815,3875,3900],[-1,3840,3890,4015,4055],
    [1,4560,4590,4770,4810],[-1,4800,4840,5020,5070],[1,5080,5120,5300,5350]
  ]
  function edge(d,s){
    const base=zone(d,180,350,5390,5600)
    let width=11.72+base*(1.95+1.15*Math.sin(d*.015+s)*Math.cos(d*.003))
    let gravel=0,kerb=0
    for(const [side,a,b,c,e,extra] of traps){
      if(s!==side || d<a || d>e)continue
      const k=zone(d,a,b,c,e)
      width+=extra*k
      gravel=Math.max(gravel,k)
    }
    for(const [side,a,b,c,e] of kerbs)if(s===side && d>=a && d<=e)
      kerb=Math.max(kerb,zone(d,a,b,c,e))
    return [width,kerb,gravel]
  }
  const verge=points.map((_,i)=>{
    const d=L*i/N, l=edge(d,1), r=edge(d,-1)
    return [l[0],r[0],l[1],r[1],l[2],r[2]]
  })
  return {points,L,profile,verge}
}
