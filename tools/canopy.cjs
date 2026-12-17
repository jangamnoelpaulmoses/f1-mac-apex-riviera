// Render four different silhouettes offline, using photographs of cut branches.
// The leaves are drawn at different depths in each crown. Tint encodes diffuse
// occlusion within leaf clusters. Sun/shadow and transmission are added in Metal.
const {createCanvas,loadImage}=require('@napi-rs/canvas')
const fs=require('node:fs')
;(async()=>{
  let state=4047
  const r=()=> (state=state*16807%2147483647)/2147483647
  const leaves=await Promise.all([10,17,30].map(k=>loadImage('assets/trees/leaf'+k+'.png')))
  // Bake resampled sprites once, keeping the source alpha on the small leaves.
  const samples=leaves.map((leaf,j)=>Array.from({length:9},(_,i)=>{
    const width=Math.ceil(80*leaf.width/leaf.height)
    const l=createCanvas(width,80),c=l.getContext('2d')
    c.imageSmoothingQuality='high'
    c.drawImage(leaf,0,0,width,80)
    c.globalCompositeOperation='source-atop'
    c.fillStyle=i>6?'rgba(223,209,123,'+((i-6)*.082)+')':'rgba(16,20,24,'+(.68*(6-i)/6)+')'
    c.fillRect(0,0,width,80)
    return l
  }))
  const size=1280
  const dest=createCanvas(size*2,size*2),ctx=dest.getContext('2d')
  for(let j=0;j<4;j++){
    const branches=[],clusters=[]
    const narrow=j===2,tall=j===1
    function twig(x,y,w,theta,len,k){
      const tipX=x+Math.sin(theta)*len*(narrow?.61:1),tipY=y-Math.cos(theta)*len
      const mx=(x+tipX)*.5+len*.22*(r()-.5),my=(y+tipY)*.5
      branches.push({x,y,w,mx,my,tipX,tipY})
      if(k<1 || (k==1&&r()<.24)){
        clusters.push({x:tipX,y:tipY,radius:36+r()*36,light:r()})
        return
      }
      const twist=k>3?.58:.85
      for(let s of [-1,1])twig(tipX,tipY,w*.65,theta*.81+s*(.16+twist*r()),len*(.67+.21*r()),k-1)
      if(r()<.51)twig(mx,my,w*.54,theta*.61+(r()-.5)*1.77,len*.77,k-1)
    }
    for(let level=0;level<9;level++){
      const y=996-level*74,theta=level%2?1:-1
      const radius=narrow?74:level>5?82:123
      twig(640,y,13,theta*(.58+r()*.79),radius,4)
    }
    twig(640,540,14,.17,94,4)
    let minX=606,maxX=690,minY=500
    for(const t of clusters){
      minX=Math.min(minX,t.x-t.radius*1.5);maxX=Math.max(maxX,t.x+t.radius*1.5);minY=Math.min(minY,t.y-t.radius*1.5)
    }
    ctx.save()
    ctx.translate(j%2*size+640,Math.floor(j/2)*size+1268)
    ctx.scale(598/Math.max(640-minX,maxX-640),1232/(1250-minY))
    ctx.translate(-640,-1250)
    ctx.lineCap='round'
    const stem=(x,y,w,mx,my,tipX,tipY)=>{
      ctx.beginPath();ctx.moveTo(x,y);ctx.quadraticCurveTo(mx,my,tipX,tipY)
      ctx.lineWidth=w;ctx.strokeStyle='#403b34';ctx.stroke()
      ctx.lineWidth=w*.37;ctx.strokeStyle='#625644';ctx.stroke()
    }
    for(let k=0;k<9;k++)stem(640,1250-k*100,42-3.4*k,635+12*r(),1200-k*100,640,1150-k*100)
    for(const {x,y,w,mx,my,tipX,tipY} of branches)stem(x,y,w,mx,my,tipX,tipY)
    for(let pass=0;pass<2;pass++)for(const {x,y,radius,light} of clusters){
      if(pass===1&&r()<.27)continue
      const shade=light*2.15+Math.max(0,1-y/1024)*2+pass*1.25
      const type=j==1?2:j==0?0:r()<.13?1:0
      const n=pass?34:52
      for(let l=0;l<n;l++){
        const a=r()*6.28,rad=Math.sqrt(r()),k=Math.min(8,Math.floor(shade+r()*2.65+Math.cos(a)*rad*1.2))
        const leaf=samples[type][Math.max(0,k)],h=(.23+r()*.54)*radius
        const w=h*(.43+r()*.31)
        ctx.save()
        ctx.translate(x+Math.sin(a)*rad*radius*.88,y-Math.cos(a)*rad*radius*(tall?.89:.7))
        ctx.rotate(a+(r()-.5)*1.82)
        ctx.drawImage(leaf,-w*.5,-h*.85,w,h);ctx.restore()
      }
    }
    ctx.restore()
  }
  fs.writeFileSync('assets/pack/canopy.png',dest.toBuffer('image/png'))
})().catch(e=>{console.error(e);process.exitCode=1})
