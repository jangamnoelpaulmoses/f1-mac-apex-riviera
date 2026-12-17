// Riviera circuit furniture. Animated crowds and flags use vertex attributes in venue.metal.
window.buildCircuit = function buildCircuit({ T, scene, at, dir, L, barrier }) {
  const park=window.variant===3
  const root = new T.Group()
  root.name = 'Riviera • circuit'
  scene.add(root)

  let seed = 71957
  const random = () => (seed = seed * 16807 % 2147483647) / 2147483647
  const pick = a => a[Math.floor(random() * a.length)]
  const V = T.Vector3
  const cream = '#fff8ed', lime = '#d4ff34', ink = '#111824'
  function canvas(w, h) {
    const el = document.createElement('canvas')
    el.width = w; el.height = h
    return el.getContext('2d')
  }
  function texture(ctx, aniso = 4) {
    const map = new T.CanvasTexture(ctx.canvas)
    map.colorSpace = T.SRGBColorSpace
    map.anisotropy = aniso
    return map
  }

  // Shared atlas. Text, logos and pit garage interiors are authored at close-up scale.
  const art = canvas(4096, 2048)
  function panel(x, y, w, h, bg, draw) {
    art.save()
    art.translate(x, y)
    art.beginPath(); art.rect(0, 0, w, h); art.clip()
    art.fillStyle = bg; art.fillRect(0, 0, w, h)
    draw(art, w, h); art.restore()
    return [(x+3)/4096, 1-(y+h-3)/2048, (x+w-3)/4096, 1-(y+3)/2048]
  }
  const label = (x, y, str, font, col = cream, w = 4000) => {
    art.fillStyle = col; art.textAlign = 'center'; art.textBaseline = 'middle'
    art.font = font; art.fillText(str, x, y, w)
  }
  function slash(x, y, w, h, color, n = 1) {
    art.fillStyle = color
    for (let i=0; i<n; i++, x+=w*1.35) {
      art.beginPath(); art.moveTo(x,y); art.lineTo(x+w,y)
      art.lineTo(x+w-h*.53,y+h); art.lineTo(x-h*.53,y+h); art.fill()
    }
  }
  const banners = []
  function banner(bg, draw) {
    const n = banners.length
    const uv = panel((n%4)*1024, Math.floor(n/4)*128, 1024, 128, bg, draw)
    art.save()
    art.translate((n%4)*1024, Math.floor(n/4)*128)
    const fade = art.createLinearGradient(0,0,0,128)
    fade.addColorStop(0,'#ffffff1d'); fade.addColorStop(.13,'#21171700')
    fade.addColorStop(.77,'#10081700'); fade.addColorStop(1,'#0809137f')
    art.fillStyle = fade; art.fillRect(0,0,1024,128)
    for (let k=0;k<1030;k+=256) {
      art.fillStyle='#0002'; art.fillRect(k-1,0,2,128)
      art.fillStyle='#fff4'; art.fillRect(k+1,0,1,128)
      for (let j of [10,118]) {
        art.fillStyle='#0005'; art.fillRect(k+8,j-2,4,4)
        art.fillStyle='#fff6'; art.fillRect(k+9,j-2,2,2)
      }
    }
    art.restore()
    banners.push(uv)
    return uv
  }
  const apex = banner(ink, () => {
    slash(243,25,22,78,lime,3)
    label(467,68,'APEX','italic 1000 96px Arial Black,Arial',cream,294)
    label(744,69,'R A C I N G','italic 900 27px Arial','#dbd8c7',160)
  })
  const venueName=['RIVIERA','MONT AZURE','CAP SOLEIL','MONZA'][window.variant||0]
  const riviera = banner(['#14354b','#23362a','#672434','#153931'][window.variant||0],() => {
    label(516,68,venueName.split('').join(' ')+'    G R A N D    P R I X','700 51px Arial',cream,862)
    for(let x of [45,978]) {
      for(let i of [-1,0,1]) {
        art.fillStyle=[park?'#138346':'#6cc0dc',cream,'#f14936'][i+1]; art.fillRect(x-18,60+i*13,36,9)
      }
    }
  })
  // Trackside lettering is typeset directly rather than extracted artwork.
  const pulse = banner('#dc2618', () => {
    for(const x of [0,512])label(x+255,68,'Emirates   FLY BETTER','bold 54px Georgia',cream,453)
  })
  const velo = banner('#f6ca13', () => {
    for(const x of [0,512]) label(x+256,69,'PIRELLI','italic 900 82px Arial Black,Arial','#c5241c',354)
  })
  const yacht = banner('#0c78a3', () => {
    for(const x of [0,512]) label(x+256,54,'aramco','bold 82px Arial','#faf8eb',371)
    art.fillStyle='#69b441';art.fillRect(0,109,1024,19)
  })
  const apexYellow = banner('#ffce0d', () => {
    for(const x of [0,512])label(x+256,67,'D H L','italic 1000 84px Arial','#ce171c',348)
  })
  const start = banner('#0a101c', () => {
    slash(53,0,6,128,lime,3); slash(1043,0,6,128,lime,3)
    slash(174,28,20,72,lime,3)
    label(403,70,'APEX','italic 1000 99px Arial Black,Arial',cream,306)
    slash(615,28,3,72,'#8a979b')
    label(773,69,venueName+' GP','italic 900 43px Arial',cream,272)
  })
  const club = banner('#151d2b', () => {
    label(512,69,venueName.split('').join(' ')+'   /   P A D D O C K    C L U B','bold 37px Arial',cream,931)
  })
  const stripes = banner('#c6c3b9', () => {
    for(let i=0;i<4;i++){art.fillStyle='#982721'; art.fillRect(i*256,0,128,128)}
  })
  const crest = banner('#19304a', () => {
    label(512,69,'M S C    C R U I S E S','bold 68px Georgia',cream)
  })
  // Pit bay artwork gives the garages visual depth behind their real columns and lintels.
  const garages = ['#de3723','#3284b8','#888c93','#ef921f'].map((c,i)=>panel(i*1024,384,1024,512,'#10131d',()=>{
    const g = art.createLinearGradient(0,0,0,512)
    g.addColorStop(0,'#050b15');g.addColorStop(.42,'#29354a');g.addColorStop(.6,'#414550')
    g.addColorStop(.84,'#86898d');g.addColorStop(1,'#676567')
    art.fillStyle=g;art.fillRect(0,0,1024,512)
    for (let q=0;q<17;q++) {
      art.fillStyle='#1a212e';art.fillRect(q*62,168,59,185)
      art.fillStyle='#5f6d73';art.fillRect(q*62+12,200,4,90)
      art.fillStyle='#a5a9b2';art.fillRect(q*62+18,222,6,52)
    }
    art.fillStyle=c; art.fillRect(0,149,1024,29)
    art.fillStyle='#151727'; art.fillRect(0,95,1024,52)
    label(512,123,['A P E X    /    R A C I N G','N O R D A    /    G P','P U L S A R    /    M O T O R S P O R T','V E L O R A    /    G P'][i],'900 italic 33px Arial',cream)
    art.shadowColor='#ffffffdb';art.shadowBlur=19
    for(let j=0;j<5;j++) {
      art.fillStyle='#fffcef';art.fillRect(0,12+j*18,1024,7-j)
    }
    art.shadowBlur=0
    for(let j=0;j<6;j++) {
      const x=random()*900,y=285+random()*56
      art.fillStyle='#0b1015';art.fillRect(x,y,95,89)
      for(let q=1;q<6;q++){art.fillStyle='#546375';art.fillRect(x+5,y+q*10,85,2)}
      art.fillStyle='#0b1015';art.fillRect(x+5,y-40,72,39)
      art.fillStyle='#005895';art.fillRect(x+9,y-36,64,30)
      for(let q=0;q<3;q++){art.fillStyle='#46b6da';art.fillRect(x+15,y-30+q*7,random()*45,3)}
    }
    for(let x of [23,877]) for (let j=0;j<4;j++) {
      art.fillStyle='#070912';art.fillRect(x,400-j*43,113,42)
      art.fillStyle='#292733';art.fillRect(x+24,402-j*43,48,35)
      art.fillStyle=c;art.fillRect(x+18,402-j*43,2,38)
    }
    for(let j=0;j<5;j++) {
      const x=135+random()*760,y=301+random()*46
      art.fillStyle='#07091555'
      art.beginPath();art.ellipse(x,y+95,46,7,0,0,Math.PI*2);art.fill()
      art.fillStyle='#0c121c';art.fillRect(x-18,y+31,14,61);art.fillRect(x+3,y+31,14,62)
      art.fillStyle='#111e2c';art.fillRect(x-19,y-16,37,58)
      art.fillStyle=c;art.fillRect(x-18,y-11,35,6);art.fillRect(x+12,y,6,34)
      art.fillStyle=cream;art.fillRect(x-12,y+1,19,3)
      art.fillStyle='#0c1015';art.beginPath();art.arc(x,y-24,13,0,Math.PI*2);art.fill()
      art.fillStyle='#ca9871';art.fillRect(x-6,y-27,13,9)
    }
    art.fillStyle='#070d1655'; art.fillRect(0,0,1024,512)
    art.fillStyle='#08091066';art.fillRect(0,464,1024,48)
  }))
  const markers = [150,100,50].map((n,i)=>panel(i*256,896,256,192,'#fffef3',()=>{
    art.lineWidth=11; art.strokeStyle=ink; art.strokeRect(4,4,248,184)
    label(128,105,n,'1000 118px Arial',ink,227)
  }))
  const grid=window.grid26
  const garageBoards=Array.from({length:11},(_,i)=>panel(768+i*230,992,230,96,ink,()=>{
    if(!grid)return
    const a=grid[2*i],b=grid[2*i+1]
    art.fillStyle='#'+a.color.toString(16).padStart(6,'0')
    art.fillRect(0,0,230,11)
    label(115,37,a.team.toUpperCase(),'900 33px Arial',cream,212)
    label(115,76,a.number+' '+a.code+'   /   '+b.number+' '+b.code,'bold 25px Arial',cream,208)
  }))
  const bayNumbers = Array.from({length:20}, (_,i) => panel(768+i*128,896,128,96,ink, ()=>{
    label(64,54,String(i+1).padStart(2,'0'),'italic 900 78px Arial')
  }))
  const fin = panel(3328,896,512,192,ink,()=>{
    slash(79,17,36,158,lime,3)
    label(310,106,'APEX','italic 1000 124px Arial',cream,289)
  })
  const flagArt = [ink, '#e43524', '#16506f'].map((c,i)=>panel(i*256,1088,256,256,c,()=>{
    art.fillStyle = i ? cream : lime; art.fillRect(0,215,256,15)
    slash(88,49,34,114,i ? cream : lime,3)
  }))
  const board = panel(768,1088,256,960,'#0d121d',()=>{
    label(128,66,'APEX','italic 1000 70px Arial',lime)
    label(128,122,'E  N  T  R  Y','bold 29px Arial')
    for(let i=0;i<10;i++) {
      const y=202+74*i
      art.fillStyle='#273241';art.fillRect(12,y-31,232,63)
      art.fillStyle=pick(['#fe6500','#c6ff1a','#ff3030','#00bdff']);art.fillRect(70,y-29,7,58)
      label(42,y+4,i+1,'bold 39px Arial',cream)
      label(161,y+4,grid ? grid[i].code : 'GP','bold 50px Arial')
    }
  })
  const glassUV = panel(1024,1088,1024,512,'#163143',()=>{
    // Gradients and lights in the suite interior remain visible through sky reflections.
    const g=art.createLinearGradient(0,0,0,512)
    g.addColorStop(0,'#0e141c');g.addColorStop(.18,'#28333e')
    g.addColorStop(.60,'#84909c');g.addColorStop(.66,'#47505b')
    g.addColorStop(.74,'#33302f');g.addColorStop(1,'#111b2f')
    art.fillStyle=g; art.fillRect(0,0,1024,512)
    for(let i=0;i<12;i++) {
      art.fillStyle=pick(['#ccccda14','#27181933','#fcf5c010'])
      art.fillRect(i*86,0,84,512)
      art.fillStyle='#fff1cc';art.fillRect(i*86+8,81,50,7)
      art.fillStyle='#ffc895';art.fillRect(i*86+11,147,63,5)
      art.fillStyle='#e0c198';art.fillRect(i*86+13,182,60,3)
      art.fillStyle='#101621a9';art.fillRect(i*86,0,2,512)
    }
    for(let j=0;j<40;j++){
      art.fillStyle='#070c175c'
      const x=1024*random(),y=202+random()*112
      art.beginPath();art.arc(x,y,14,0,Math.PI*2); art.fill()
      art.fillRect(x-19,y+10,38,73)
    }
    const ref=art.createLinearGradient(0,0,1024,314)
    ref.addColorStop(0,'#a3c3d123');ref.addColorStop(.24,'#071c3021');ref.addColorStop(.30,'#b5e4f329')
    ref.addColorStop(.46,'#fafbe706');ref.addColorStop(.68,'#17233038');ref.addColorStop(1,'#d8c4a635')
    art.fillStyle=ref;art.fillRect(0,0,1024,512)
    for(let y of [17,391,448]) {
      art.fillStyle='#1413198f';art.fillRect(0,y,1024,4)
      art.fillStyle='#e7f0fd5a';art.fillRect(0,y+4,1024,2)
    }
  })
  // The empty part of the venue atlas holds the actual materials. Keep six-pixel
  // gutters along the weathered faces to limit mip bleed at grazing angles.
  const fill = (x,y,w,h,c) => { art.fillStyle=c;art.fillRect(x,y,w,h) }
  function grad(x,y,w,h,...stops) {
    const g=art.createLinearGradient(x,y,x,y+h)
    for(const [u,c] of stops)g.addColorStop(u,c)
    fill(x,y,w,h,g)
  }
  function rivet(x,y,r) {
    for(const [dy,k,col] of [[1.3,1.25,'#171718bc'],[0,1,'#898888'],[-1,.65,'#dadbd6'],[0,.41,'#42474a']]) {
      art.fillStyle=col;art.beginPath();art.arc(x,y+dy,k*r,0,Math.PI*2);art.fill()
    }
  }
  function stain(w,h,n) {
    for(let i=0;i<n;i++){
      const x=random()*w,y=random()*h
      fill(x,y,.55+random()*6,.45+random()*2,pick(['#eae6db21','#f7f4ef12','#1b202324','#151b1d17']))
    }
    for(let i=0;i<w/7;i++){
      const x=random()*w,y=random()*h*.55
      fill(x,y,1+random()*8,random()*h*.4,'#140e0a0c')
    }
  }
  function wear(w,h) {
    // Scrapes from wheels and black rubber transfer near the car's shoulder.
    for(let i=0;i<9;i++){
      const x=(random()-.2)*w,y=h*(.26+random()*.63),len=35+random()*470
      art.save();art.translate(x,y);art.rotate(random()*.096-.057)
      for(let j=0;j<37;j++){
        fill((random()-.5)*len,(random()-.5)*14,random()*len*.9,.7+random()*1.6,
          pick(['#15151614','#1e1c1731','#4235281e','#fffff808']))
      }
      art.restore()
    }
  }
  function joints(w,h,spacing){
    for(let x=spacing;x<w;x+=spacing){
      fill(x-3,0,8,h,'#100f101f');fill(x-1,0,3,h,'#110e0d70')
      fill(x+3,0,2,h,'#ffffff40')
      for(let y of [16,h-18])for(let k of [-1,1])rivet(x+k*12,y,3)
    }
  }
  const castWall=panel(2048,1088,2048,192,'#b8afa4',(_,w,h)=>{
    grad(0,0,w,h,[0,'#b7b9b7'],[.04,'#dfdcd0'],[.08,'#96948e'],[.22,'#c5c1b8'],[.83,'#a9a59c'],[1,'#534e48'])
    for(let i=0;i<20;i++){
      const x=random()*w,y=random()*150
      const g=art.createRadialGradient(x,y,0,x,y,130)
      g.addColorStop(0,pick(['#352d2426','#d2cea62e','#473d3534']))
      g.addColorStop(1,'#89808000')
      fill(x-130,y-130,260,260,g)
    }
    stain(w,h,21500);wear(w,h);joints(w,h,512)
    for(let i=0;i<4;i++){
      for(let x of [77,434])for(let y of [43,138])rivet(x+i*512,y,4)
      label(460+i*512,71,'RIV  0'+(i+1),'bold 13px monospace','#272a2a8e')
      for(let k=0;k<3;k++)fill(i*512+87+k*108,168,55,12,'#27282b78')
    }
  })
  const armco=panel(2048,1280,2048,192,'#48515a',(_,w,h)=>{
    for(let y=0;y<h;y+=64){
      grad(0,y,w,64,[0,'#202326'],[.04,'#3b4146'],[.11,'#d8d4cd'],[.25,'#929597'],
        [.37,'#4e5359'],[.44,'#34393f'],[.49,'#515359'],[.59,'#c4c4c2'],[.69,'#a5a4a0'],
        [.81,'#66686d'],[.92,'#454951'],[1,'#262c32'])
      fill(0,y+7,w,1,'#e3e1db');fill(0,y+36,w,1,'#dad5c4')
      for(let x=0;x<w;x+=512){
        fill(x+32,y,2,63,'#181111aa');fill(x+34,y,3,63,'#dfdede8f')
        fill(x+48,y,5,63,'#27120324')
        for(let dx of [-10,13,268])for(let dy of [18,47])rivet(x+32+dx,y+dy,3.4)
        if(y===0){
          fill(x+57,8,21,9,'#23242a');fill(x+59,9,17,6,'#fbecd1')
        }
      }
    }
    stain(w,h,4900);wear(w,h)
  })
  const azur=panel(2048,1472,2048,192,'#17232a',(_,w,h)=>{
    grad(0,0,w,h,[0,'#686f70'],[.05,'#223342'],[.10,'#121c25'],[.68,'#233540'],[.95,'#10191e'],[1,'#05080a'])
    for(let k=0;k<13;k++){
      art.lineWidth=1.4;art.strokeStyle='#c4d1cb26';art.beginPath()
      for(let x=0;x<=w;x+=10){
        const y=154-k*7+26*Math.sin(x*.0041+k*.15)+6*Math.cos(x*.011+k*.08)
        art.lineTo(x,y)
      }
      art.stroke()
    }
    label(1003,96,'R  I  V  I  E  R  A','italic 700 85px Georgia','#b9b5a6')
    for(let x of [428,1555]) {
      slash(x,65,16,60,'#9d9b90',3)
    }
    stain(w,h,2800);joints(w,h,512)
  })
  const soffit=panel(2048,1664,1024,384,'#272d37',(_,w,h)=>{
    for(let i=0;i<64;i++){
      const x=i*16
      fill(x,0,16,h,pick(['#676b71','#71757b','#696e76']))
      fill(x,0,1.5,h,'#34383d');fill(x+1.5,0,1,h,'#8b919a')
    }
    for(let x=0;x<w;x+=128){
      fill(x,0,8,h,'#373f49');fill(x+8,0,2,h,'#9a9b9a')
    }
    grad(0,0,w,h,[0,'#17191ccc'],[.13,'#100e1000'],[.65,'#171a1e30'],[1,'#080a0fc7'])
  })
  const bank=panel(3072,1664,1024,144,'#11151b',()=>{
    for(let j=0;j<12;j++){
      const x=9+j*84
      fill(x,8,79,128,'#343d42');fill(x+3,12,73,121,'#090b0e')
      for(let k=0;k<10;k++)for(let m=0;m<6;m++) {
        const color=pick(['#ffe7bc','#ffe7bc','#fff4df','#c7bb98'])
        fill(x+8+m*11,14+k*12,9,10,color)
      }
    }
  })
  const fascia=panel(3072,1808,1024,240,'#737980',(_,w,h)=>{
    for (let x=0;x<w;x+=128) {
      fill(x,0,126,h,pick(['#c0c0bb','#c2c3bf','#c6c6c2']))
      fill(x+1,0,1.5,h,'#deddd8')
      for(let y of [23,120,216])for(let a of [11,116])rivet(x+a,y,1.7)
    }
    grad(0,0,w,h,[0,'#26211e88'],[.055,'#211d1a2a'],[.28,'#88888800'],[.76,'#30292400'],[.84,'#12141777'],[.87,'#faf2df57'],[.93,'#42393744'],[1,'#0e111677'])
    stain(w,h,3400)
  })
  const shutter=panel(1024,1600,1024,448,'#4b5663',(_,w,h)=>{
    for(let i=0;i<32;i++){
      const y=i*14
      fill(0,y,w,2,'#232b31');fill(0,y+2,w,2,'#899498')
    }
    for(let i=0;i<4;i++){
      fill(40+i*252,113,187,54,'#242a2e')
      fill(44+i*252,118,180,44,'#101d27')
      fill(50+i*252,123,96,3,'#ccd1cb')
    }
    grad(0,0,w,h,[0,'#01040ace'],[.33,'#01030837'],[.68,'#1415220a'],[1,'#0809119a'])
    stain(w,h,5907)
  })
  for (let i=0;i<banners.length;i++) {
    art.save()
    art.translate((i%4)*1024,Math.floor(i/4)*128)
    art.beginPath();art.rect(0,0,1024,128);art.clip()
    if(i!==6&&i!==7){
      wear(1024,128);stain(1024,128,1500)
      grad(0,0,1024,128,[0,'#0f101660'],[.16,'#17191f00'],[.67,'#231e1a13'],[1,'#090c124a'])
    }
    art.restore()
  }
  const atlas = texture(art, 8)

  // Spectators in terraced rows, with a cutout silhouette against the horizon.
  const crowd=new T.Texture()
  crowd.userData.file='tifosi.png'
  const supporters=new T.Texture(); supporters.userData.file='supporters.png'
  // UV intervals start at the spectator's knees and end just over their
  // tallest neighbour. Stagger and alternate blocks across all terraces.
  function seating(row,left=.002,right=.994) {
    const [top,bottom]=[[85,252],[300,510],[587,757],[838,1020]][row%4]
    return row>=4?[right,1-bottom/1024,left,1-top/1024]:[left,1-bottom/1024,right,1-top/1024]
  }
  const meshArt = canvas(256,256)
  for(let i=-256;i<=512;i+=32){
    for(let s of [-1,1]){
      meshArt.strokeStyle='#20252e';meshArt.lineWidth=1.65
      meshArt.beginPath();meshArt.moveTo(i,0);meshArt.lineTo(i+s*256,256);meshArt.stroke()
      meshArt.strokeStyle='#9a958883';meshArt.lineWidth=.69
      meshArt.beginPath();meshArt.moveTo(i+1,0);meshArt.lineTo(i+1+s*256,256);meshArt.stroke()
    }
  }
  const chain=texture(meshArt); chain.wrapS=chain.wrapT=T.RepeatWrapping

  // Group by material and location for frustum culling and one draw per batch.
  const mats = {
    alloy: new T.MeshLambertMaterial({vertexColors:true}),
    spectators: new T.MeshLambertMaterial({vertexColors:true,map:supporters,alphaTest:.38}),
    people: new T.MeshLambertMaterial({vertexColors:true}),
    pennant: new T.MeshLambertMaterial({vertexColors:true,map:atlas}),
    panels: new T.MeshLambertMaterial({vertexColors:true,map:atlas}),
    glass: new T.MeshStandardMaterial({vertexColors:true,map:atlas,roughness:.13,metalness:.39,envMapIntensity:1.15}),
    lighting: new T.MeshBasicMaterial({vertexColors:true,map:atlas}),
    light: new T.MeshBasicMaterial({vertexColors:true}),
    fan: new T.MeshBasicMaterial({vertexColors:true,map:crowd, alphaTest:.38}),
    fence: new T.MeshBasicMaterial({vertexColors:true,map:chain,transparent:true,opacity:.74,depthWrite:false,side:T.DoubleSide,forceSinglePass:true})
  }
  const full = [0,0,1,1]
  const colorCache = new Map()
  let batches = {}
  function quad(mat,a,b,c,d,shade=0xffffff,uv=full,lower=1,upper=1) {
    const batch=batches[mat] ||= {p:[],u:[],c:[],idx:[]}
    const base=batch.p.length/3
    let color=colorCache.get(shade)
    if (!color) {color=new T.Color(shade); colorCache.set(shade,color)}
    for(const pt of [a,b,c,d])batch.p.push(pt.x,pt.y,pt.z)
    for(const k of [lower,lower,upper,upper])batch.c.push(k*color.r,k*color.g,k*color.b)
    batch.u.push(uv[0],uv[1],uv[2],uv[1],uv[2],uv[3],uv[0],uv[3])
    batch.idx.push(base,base+1,base+2,base,base+2,base+3)
  }
  function commit(name,shadows) {
    for(const [key,b] of Object.entries(batches)){
      const geo = new T.BufferGeometry()
      geo.setAttribute('position',new T.Float32BufferAttribute(b.p,3))
      geo.setAttribute('color',new T.Float32BufferAttribute(b.c,3))
      geo.setAttribute('uv',new T.Float32BufferAttribute(b.u,2))
      geo.setIndex(b.idx)
      if(!mats[key].isMeshBasicMaterial)geo.computeVertexNormals()
      geo.computeBoundingSphere()
      const obj=new T.Mesh(geo,mats[key])
      obj.receiveShadow = !mats[key].isMeshBasicMaterial
      obj.castShadow = shadows && obj.receiveShadow
      obj.name = name+' • '+key
      root.add(obj)
    }
    batches={}
  }
  function pitFrame(d){
    const local=frame(d)
    if(!park)return local
    const mirror=(x,y,z)=>local(-x,y,z)
    mirror.flipped=true
    return mirror
  }
  function frame(d) {
    const p=at(d),v=dir(d)
    const left=barrier(d,1)-11.72,right=barrier(d,-1)-11.72
    return (x,y,z=0) => {
      if(park)x+=x>0?left*Math.min(1,x/12):-right*Math.min(1,-x/12)
      return new V(p.x+x*v.z+z*v.x,at(d+z,x,y).y,p.z-x*v.x+z*v.z)
    }
  }
  const steel=0x77818d, dark=0x202836, pale=0xeeeae1, light=0xffecc9
  function solid(p,c,w,h,l,x,y,z,mat='alloy') {
    const a=p(x-w/2,y-h/2,z-l/2),b=p(x+w/2,y-h/2,z-l/2)
    const e=p(x-w/2,y-h/2,z+l/2),f=p(x+w/2,y-h/2,z+l/2)
    const A=a.clone(),B=b.clone(),E=e.clone(),F=f.clone()
    A.y+=h;B.y+=h;E.y+=h;F.y+=h
    const shadow=mat==='light'?1:h>.25?.69:.88
    quad(mat,b,a,A,B,c,full,shadow,1);quad(mat,e,f,F,E,c,full,shadow,1)
    quad(mat,a,e,E,A,c,full,shadow,1);quad(mat,f,b,B,F,c,full,shadow,1)
    quad(mat,A,E,F,B,c);quad(mat,a,b,f,e,c,full,.47,.47)
  }
  // A square tube between arbitrary 3D anchor points.
  function tube(a,b,w,c=steel) {
    const f=b.clone().sub(a).normalize()
    const x=new V().crossVectors(f,Math.abs(f.y)<.88?new V(0,1,0):new V(0,0,1)).normalize().multiplyScalar(w/2)
    const y=new V().crossVectors(f,x)
    const ring=p=>[
      p.clone().add(x).add(y),p.clone().sub(x).add(y),
      p.clone().sub(x).sub(y),p.clone().add(x).sub(y)
    ]
    const A=ring(a),B=ring(b)
    for(let i=0;i<4;i++)quad('alloy',A[i],A[(i+1)%4],B[(i+1)%4],B[i],c)
  }
  function side(p,s,x,y,z,w,h,uv,col=0xffffff,mat='panels',ao=.9) {
    if(p.flipped)uv=[uv[2],uv[1],uv[0],uv[3]]
    const a=z-w*s/2,b=z+w*s/2
    quad(mat,p(s*x,y,a),p(s*x,y,b),p(s*x,y+h,b),p(s*x,y+h,a),col,uv,ao,1)
  }
  function front(p,x,y,z,w,h,uv,col=0xffffff) {
    if(p.flipped)uv=[uv[2],uv[1],uv[0],uv[3]]
    quad('panels',p(x+w/2,y,z),p(x-w/2,y,z),p(x-w/2,y+h,z),p(x+w/2,y+h,z),col,uv)
  }
  // Continuous curved crash walls. Reverse the UV direction for the opposite bank.
  const panels = [armco,riviera,castWall,armco,pulse,castWall,armco,crest,
    castWall,apex,armco,velo,castWall,yacht,armco,armco]
  const coast = d => !park && ((d>=320 && d<815) || (d>=1510 && d<1720))
  const walls = Math.ceil(L/10.5)
  const width=L/walls
  for(const s of [-1,1]) for(let j=0;j<walls;j++) {
    const d=j*width
    const seaside=s<0 && coast(d)
    const pit=d<166 || d>L-130
    const highFence = !seaside && (park ? (pit || d<845 || (d>1600&&d<2040) || (d>3420&&d<3920) || d>4640) : (pit || (d>=280 && d<328) || (d>515 && d<710) ||
      (d>810 && d<1160) || (d>1330 && d<1530) || (d>1720 && d<2010) ||
      (d>2110 && d<2360) || (d>2450 && d<2570) || d>2770))
    let design=panels[(Math.floor(j/3)+(s>0?5:0))%panels.length]
    if(pit)design=[apex,castWall,riviera,castWall,crest,castWall,apex,castWall,azur,castWall][(j+(s>0?0:3))%10]
    if(d>336&&d<532)design=seaside ? [armco,azur,armco,armco,azur,armco][j%6] : [apex,castWall,yacht,armco][Math.floor(j/2)%4]
    if((d>862&&d<919||d>1558&&d<1615||d>2328&&d<2360)&&s<0&&!seaside)design=stripes
    if(park&&!pit) {
      design=(d>450&&d<765||d>1680&&d<1930||d>3480&&d<3890||d>4730&&d<5210) ?
        [pulse,pulse,stripes,castWall,riviera,riviera][Math.floor(j/3)%6]:
        d>3100&&d<3400 ? castWall : j%28<4 ? (j%56<4?crest:velo):armco
    }
    const h=seaside ? .86 : park&&design===armco?.92:1.16
    const from=d+(s<0?width:0)
    for(let k=0;k<2;k++) {
      const a=from+s*k*width*.5,b=a+s*width*.5
      const pt=(t,x,y)=>at(t,s*(x+barrier(t,s)-11.72),y)
      const A=(x,y)=>pt(a,x,y), B=(x,y)=>pt(b,x,y)
      const mid=(design[0]+design[2])*.5
      const uv=[k?mid:design[0],design[1],k?design[2]:mid,design[3]]
      if(design===armco){
        // Three pressed steel profiles wrapping the bends. The joints and
        // reflector tabs share one continuous texture across both half-spans.
        const profile=[[0,12.01],[.20,11.937],[.43,12.0],[.68,11.935],[1,12.01]]
        const point=(fn,row,i)=>fn(profile[i][1],.04+(row+profile[i][0])*(h-.09)/3)
        const v=(row,i)=>design[1]+(design[3]-design[1])*(row+profile[i][0])/3
        for(let row=0;row<3;row++) for(let i=0;i<profile.length-1;i++) {
          const light=.52+.18*row
          quad('panels',point(A,row,i),point(B,row,i),point(B,row,i+1),point(A,row,i+1),
            0xf1f1f1,[uv[0],v(row,i),uv[2],v(row,i+1)],light,light+.09)
        }
      }else{
        const tint=design===castWall||design===azur ? 0xffffff : 0xe1e0dc
        quad('panels',A(11.95,.04),B(11.95,.04),B(11.95,h-.05),A(11.95,h-.05),tint,uv,.49,.97)
      }
      quad('alloy',A(11.94,-.12),B(11.94,-.12),B(11.94,.046),A(11.94,.046),0x2f343e)
      quad('alloy',A(11.945,h-.054),B(11.945,h-.054),B(11.945,h),A(11.945,h),0x848789,full,.53,1)
      quad('alloy',A(11.945,h),B(11.945,h),B(12.46,h),A(12.46,h),0x888988)
      quad('alloy',B(12.46,-.25),A(12.46,-.25),A(12.46,h),B(12.46,h),0x807f7b)
      if (!highFence) continue
      const top=pit&&(park?s<0:s>0)?2.8:3.9
      const tint=0x555e65
      const overhang=pit&&s>0 ? .26 : .59
      tube(A(12.25,h),A(12.25,top),.102,tint)
      tube(A(12.25,top),A(12.25-overhang,top+.56),.102,tint)
      tube(A(12.25,h),A(12.25,h+.21),.17,0x30343b)
      tube(A(12.25,top-.065),A(12.25,top+.013),.138,0x999386)
      quad('fence',A(12.23,h),B(12.23,h),B(12.23,top),A(12.23,top),0xffffff,[0,0,4,(top-h)*.77])
      quad('fence',A(12.23,top),B(12.23,top),B(12.23-overhang,top+.56),A(12.23-overhang,top+.56),0xffffff,[0,0,4,.5])
      for(let [x,y] of [[12.22,top],[12.22-overhang,top+.56],[12.22,1.68]]){
        quad('alloy',A(x,y-.025),B(x,y-.025),B(x,y+.025),A(x,y+.025),tint)
      }
    }
    if(j%62===61 || j===walls-1)commit('Track walls',false)
  }

  // Low glass paddock, cantilevered terraces, and closed service lane.
  function flag(p,x,y,z,i,size=1) {
    tube(p(x,y,z),p(x,y+4.8*size,z),.052,pale)
    const uv=flagArt[i%3]
    const point=(k,h)=>p(x+size*(.6*k+.13*Math.sin(k*8+i)*k), y+size*(2.96+h-.3*k+.09*k*Math.sin(k*8+i)), z-2.38*k*size)
    for(let j=0;j<16;j++){
      const a=j/16,b=(j+1)/16
      const u=uv[0]+(uv[2]-uv[0])*a,v=uv[0]+(uv[2]-uv[0])*b
      quad('pennant',point(a,0),point(b,0),point(b,1.63),point(a,1.63),0xffffff,[u,uv[1],v,uv[3]],.78+.18*Math.cos(a*8+i),1)
    }
  }
  for(let i=0;i<20;i++) {
    const p=pitFrame(-103+i*12)
    const team=Math.floor(i/2)%4
    const teamID=Math.max(0,Math.min(10,i-2))
    const tone=grid ? grid[teamID*2].color : 0xb32a20
    solid(p,0x343844,28,1,13.1,26.8,-.51,0)
    solid(p,pale,.11,.01,12,15,.01,0)
    solid(p,pale,.11,.01,12,20,.01,0)
    solid(p,dark,15,4.8,12,31,2.38,0)
    const closed = i<2||i===15||i>17
    side(p,1,23.45,.01,0,11.39,4.37,closed?shutter:garages[team],0xffffff,closed?'panels':'lighting',.66)
    solid(p,0x9fa4a7,1,4.9,.54,23.36,2.45,5.91)
    solid(p,0x3d454b,1.04,.84,.61,23.35,.42,5.91)
    solid(p,0x182231,.14,4.18,.096,22.79,2.12,5.68)
    solid(p,tone,.48,.47,12,22.93,4.51,0)
    solid(p,dark,.58,.21,12,22.9,4.84,0)
    if(!closed) {
      solid(p,light,.1,.043,11.5,22.67,4.28,0,'light')
      // Compressed air booms, tool trolleys and the two rigid hose lines.
      for(const k of [-1,1]){
        const z=k*2.82
        tube(p(23.08,3.89,z),p(19.76,3.89,z),.15,steel)
        tube(p(22.86,3.26,z),p(21.07,3.88,z),.086,dark)
        tube(p(19.76,3.89,z),p(19.76,2.97,z),.07,dark)
        tube(p(19.76,2.97,z),p(20.34,2.83,z+.33),.046,tone)
        solid(p,dark,.91,1.25,1.16,22.11,.7,k*4.38)
        solid(p,steel,.94,.08,1.17,22.11,1.36,k*4.38)
        solid(p,tone,.032,.31,1.16,21.65,1.03,k*4.38)
      }
    }
    side(p,1,22.59,3.73,5.14,1.27,.94,bayNumbers[i])

    solid(p,0x656c70,20,.52,12.12,28.83,5.16,0)
    side(p,1,18.819,4.89,0,12.09,.49,fascia,0xced0cf,'panels',.66)
    quad('panels',p(18.83,4.89,-6),p(18.83,4.89,6),p(23.32,4.89,6),p(23.32,4.89,-6),0x767a86,soffit,.92,.52)
    solid(p,0x20272d,.18,.16,12.18,18.84,5.4,0)
    solid(p,0x243443,16,3.64,12.15,30.22,7.12,0)
    side(p,1,22.17,5.41,0,12,3.43,glassUV,0xf6f6fa,'glass')
    for(let j=-5.9;j<6;j+=2){
      solid(p,0x474f56,.18,3.4,.077,22.1,7.12,j)
      solid(p,0x454a52,.066,1.1,.045,19.16,5.93,j)
    }
    solid(p,0x141d29,.31,.16,12.23,19.2,5.49,0)
    side(p,1,19.23,5.54,0,12.14,.56,glassUV,0xa8b7b9,'glass',.42)
    solid(p,0x93918a,.09,.042,12.22,19.16,6.47,0)
    const row=Math.floor(8*random())
    side(p,1,19.72,5.47,0,11.76,1.54,seating(row),0xc7bcc4,'fan')
    solid(p,0x969795,20.8,.49,12.2,28.35,9.12,0)
    quad('panels',p(17.96,8.862,-6),p(17.96,8.862,6),p(22.14,8.862,6),p(22.14,8.862,-6),0x888b96,soffit,1,.43)
    side(p,1,17.939,8.875,0,12.13,.49,fascia,0xc1c4c2)
    solid(p,light,.15,.056,11.82,18.08,8.841,0,'light')
    for(let k of [-3.95,0,3.95]){
      solid(p,0x3a4048,4.19,.11,.09,20.12,8.82,k)
      solid(p,light,2.11,.027,.046,20.3,8.755,k,'light')
    }
    solid(p,dark,.38,1.18,12,18.47,9.88,0)
    if(i%2)side(p,1,18.25,9.27,0,11.95,1.16,[club,riviera,apex,club][(i>>1)%4],0xdeddd4)
    else side(p,1,18.25,9.27,0,11.95,1.16,azur,0x99a5a3)
    solid(p,0x444f5b,12,2.43,12.13,30,10.56,0)
    side(p,1,23.96,9.34,0,12,2.52,glassUV,0xb4bfcd,'glass')
    solid(p,0xc5c4bf,18,.24,12.2,27.5,12.04,0)
    solid(p,dark,.14,.13,12.23,18.55,11.91,0)
    solid(p,steel,.18,2.91,.18,19.3,10.57,5.8)
    if(i%2===0)flag(p,19.75,12.16,5.73,i)
    if (i%4===0) {
      solid(p,dark,2.55,.98,7.66,14,.55,0)
      solid(p,0x959da1,2.97,.11,7.99,14,2.48,0)
      solid(p,0x232931,.12,.26,8.01,12.56,2.445,0)
      solid(p,tone,.068,.055,7.84,12.47,2.44,0)
      for(let k=-3;k<=3;k+=2){
        solid(p,steel,.081,1.94,.087,12.86,1.57,k+.81)
        solid(p,0x131924,.18,.56,1.12,13.04,1.63,k)
        solid(p,0x4b6a74,.035,.081,.99,12.93,1.84,k)
        tube(p(12.88,2.36,k+.81),p(13.54,2,k+.81),.08,steel)
      }
    }
  }
  // Box boards line up with the team's stationary service mark, regardless
  // of whether the circuit has the pit wall on the left or the right.
  for(let team=0;team<11;team++){
    const p=pitFrame(-80+8*team)
    solid(p,0x151d2a,.098,1.58,4.16,12.52,3.88,0)
    side(p,1,12.453,3.12,0,4.11,1.52,garageBoards[team])
    for(let k of [-1,1])tube(p(12.60,.87,k*1.9),p(12.6,4.67,k*1.9),.061,steel)
  }
  // Raised timing and race control box at the exit.
  {
    const p=pitFrame(144)
    solid(p,0x374654,14,16,18,27,8,0)
    for(let j=0;j<4;j++) {
      const y=3.8+j*3.34
      solid(p,pale,18,.38,19,26,y,0)
      side(p,1,19.96,y+.19,0,17.96,2.94,glassUV,0xeae8ec,'glass')
      front(p,27,y+.2,-9.03,13.95,2.95,glassUV)
    }
    solid(p,pale,20,.31,21,25.8,16.9,0)
    solid(p,dark,8,1.49,19,20,17.57,0)
    side(p,1,15.96,16.91,0,18.86,1.4,riviera)
    for(let i=-1;i<2;i++) {
      const x=27+3*i,h=i?4:7
      tube(p(x,17,3),p(x,17+h,3),.079,steel)
      solid(p,0xff3930,.18,.19,.18,x,17+h,3,'light')
    }
  }
  commit('Pit garages and hospitality',true)

  // Sloped spectator terraces with a thin cable-suspended roof.
  function terrace(d,s,n,roof) {
    if(window.variant && d>180 && n>1){
      for(let i=0;i<n;i++){
        const atBay=d+(i-(n-1)*.5)*26
        if(Math.abs(dir(atBay-12).dot(dir(atBay+12)))>.958)terrace(atBay,s,1,roof)
      }
      return
    }
    const p=frame(d)
    for(let i=0;i<n;i++) {
      const z=(i-(n-1)*.5)*23
      const base=16
      solid(p,0x363d43,14,1.91,22.99,s*(base+7),.94,z)
      side(p,s,base-.03,.33,z,22.87,1.41,i%2?azur:castWall,0x989ea3)
      solid(p,0x93979b,.33,.13,22.99,s*(base-.09),1.79,z)
      for(let j=-11;j<12;j+=2.75)tube(p(s*(base-.09),1.8,z+j),p(s*(base-.09),2.66,z+j),.041,steel)
      for(let j of [2.24,2.66])tube(p(s*(base-.09),j,z-11.49),p(s*(base-.09),j,z+11.49),.042,0xabb1af)
      for(let j=0;j<16;j++) {
        const x=base+j*.86,y=1.88+j*.43
        const row=Math.floor(random()*8)
        const lightness=roof?Math.max(.56,1.09-j*.048):.98
        const shirt=pick([0xf2eadf,0xf5efec,0xf9e8d7,0xf5f1e4])
        const tint=new T.Color(shirt).multiplyScalar(lightness).getHex()
        side(p,s,x,y-.38,z,22.96,.68,full,0x303544,'alloy',.37)
        // Three groups per section, each split into four curved bays.
        // Size the heads to match the standing row and let small groups
        // stand independently when a car or a flag comes past.
        for(let block=-1;block<=1;block++) {
          const variant=(row+(block+1)*(1+i%3)+j%2)%8
          const rise=variant%4===1?1.044:.836
          const from=seating(variant,.008+random()*.031,.993-random()*.028)
          const dz=z+block*7.22
          for(let group=0;group<4;group++){
            const centre=dz+1.78*(group-1.5)
            const bottom=y+.23+random()*.065
            const u0=from[0]+(from[2]-from[0])*(group*.25)
            const u1=from[0]+(from[2]-from[0])*((group+1)*.25)
            const id=1+Math.floor(random()*32)
            const front=x+.185+random()*.09
            for(let strip=0;strip<3;strip++){
              const a=strip/3,b=(strip+1)/3
              const atSeat=(t,h)=>p(s*(front+.078*Math.cos(t*6.28)),bottom+rise*h,centre+s*(t-.5)*1.808)
              quad('fan',atSeat(a,0),atSeat(b,0),atSeat(b,1),atSeat(a,1),tint,
                [id+u0+(u1-u0)*a,from[1],id+u0+(u1-u0)*b,from[3]],.49,.984)
            }
          }
        }
        // Local stair treads break up the continuous tiers between sections.
        for(const k of [-1,1]){
          const a=z+k*10.8,b=z+k*11.46
          quad('alloy',p(s*x,y+.16,a),p(s*x,y+.16,b),p(s*(x+.86),y+.16,b),p(s*(x+.86),y+.16,a),0x73747a,full,1,.42)
          quad('alloy',p(s*x,y+.11,a),p(s*x,y+.11,b),p(s*x,y+.16,b),p(s*x,y+.16,a),0xb29a5d)
        }
      }
      solid(p,0x464b55,.5,8.86,23,s*29.8,4.37,z)
      for (let k of [-1,1]) {
        const a=z+k*11.41
        tube(p(s*base,1.94,a),p(s*29.6,8.91,a),.29,0xb1adab)
        tube(p(s*base,2.72,a),p(s*29.6,9.73,a),.075,steel)
        for(let u=0;u<4;u++)tube(p(s*(base+u*3.56),1.98+u*1.8,a),p(s*(base+u*3.56),2.71+u*1.8,a),.056,steel)
        if(i===0&&k===-1||i===n-1&&k===1) {
          const A=p(s*base,1,a),B=p(s*29.7,1,a),C=p(s*29.7,8.79,a),D=p(s*base,1.9,a)
          quad('alloy',A,B,C,D,0x5c606a)
          tube(A,D,.076,steel);tube(B,C,.076,steel)
        }
      }
      if(!roof) {
        flag(p,s*29.5,8.76,z,i+1)
        continue
      }
      // Parabolic canopy: open toward the circuit, a bright foil edge above a dark soffit.
      const edge=(k,l,dy=0)=>p(s*(14.27+17.69*k),13.62-4.3*k+2.2*k*k+dy,z+l)
      for(let j=0;j<5;j++){
        const a=j/5,b=(j+1)/5
        // The Metal pipeline draws both sides. A second coplanar face would flicker.
        quad('panels',edge(a,-11.5),edge(a,11.5),edge(b,11.5),edge(b,-11.5),0x868d94,soffit,1-a*.35,1-b*.35)
        tube(edge(b,-11.5,-.09),edge(b,11.5,-.09),.108,0x414752)
        for (let k of [-11.24,-5.65,0,5.65]) {
          tube(edge(a,k,-.08),edge(b,k,-.08),.156,0x343946)
          if(k===-11.24||k===0){
            // Hollow lower chord and two triangular webs under the canopy.
            const middle=(a+b)*.5
            const offset=t=>-.36-Math.sin(t*Math.PI)*.54
            tube(edge(a,k,offset(a)),edge(b,k,offset(b)),.103,0x686e73)
            tube(edge(a,k,-.08),edge(middle,k,offset(middle)),.071,steel)
            tube(edge(b,k,-.08),edge(middle,k,offset(middle)),.071,steel)
          }
        }
      }
      solid(p,0xa9adb0,.5,.49,23,s*14.28,13.62,z)
      side(p,s,14.013,13.375,z,22.98,.49,fascia,0xb8bec5)
      solid(p,dark,.28,.31,23,s*14.51,13.22,z)
      solid(p,light,.114,.041,22.71,s*14.31,13.21,z,'light')
      for(let k of [-8.66,-2.87,2.87,8.66]){
        for(const a of [-1.15,1.15])tube(p(s*14.52,13.14,z+k+a),p(s*14.52,12.64,z+k+a),.066,steel)
        solid(p,0x0c1015,.71,.50,3.18,s*14.66,12.68,z+k)
        side(p,s,14.28,12.46,z+k,3.09,.435,bank,0xfff3d9,'lighting')
        quad('panels',p(s*14.3,12.415,z+k-1.56),p(s*14.3,12.415,z+k+1.56),
          p(s*14.97,12.415,z+k+1.56),p(s*14.97,12.415,z+k-1.56),0x62686a,soffit)
      }
      for(let k of [-11.3,.08]) {
        const anchor=p(s*31,17.31,z+k)
        tube(p(s*32,0,z+k),anchor,.32,pale)
        tube(anchor,edge(.04,k),.077,pale)
        tube(anchor,edge(.51,k),.061,pale)
        tube(anchor,p(s*36,.1,z+k),.06,steel)
        tube(p(s*31.7,7.5,z+k),edge(.46,k),.22,steel)
      }
      if(i%2===0)flag(p,s*30.99,17.27,z,i)
    }
    commit('Grandstand',true)
  }
  if(park){
    terrace(-55,1,6,true)
    terrace(88,1,6,true)
    terrace(532,1,5,false)
    terrace(750,-1,4,false)
    terrace(1760,-1,5,false)
    terrace(3580,-1,4,true)
    terrace(4805,1,5,false)
    terrace(5175,1,4,false)
    // The weathered bank of the historic oval crosses the straight to Ascari.
    const p=frame(3320)
    solid(p,0x716f68,49,1.76,14,0,7.39,0)
    solid(p,0x938b7d,53,.64,14.22,0,8.31,0)
    solid(p,0x685f55,48,1.52,.28,0,9.24,6.99)
    for(let k=-11;k<=11;k++) {
      solid(p,0x50504b,.16,.48,14.1,k*2,6.43,0)
      solid(p,0x616260,.094,1.6,.1,k*2,9.28,-7.05)
    }
    for(let s of [-1,1]){
      solid(p,0x9b948a,4.4,7.1,14.4,15.7*s,3.23,0)
      solid(p,0x676459,4.7,.78,14.8,15.71*s,6.19,0)
      for(let k=0;k<5;k++)solid(p,0x565851,.43,6.5,.53,13.55*s,3.1,k*3-6)
      solid(p,0x777770,45,.099,.1,0,9.95,s*7)
    }
    front(p,0,6.69,-7.09,27,1.68,riviera)
    commit('Historic banking',true)
  }else{
  terrace(-55,-1,6,true)
  terrace(88,-1,6,true)
  terrace(610,1,5,false)
  terrace(996,-1,4,true)
  terrace(1435,1,5,false)
  terrace(1920,1,4,true)
  terrace(2195,-1,5,false)
  }

  // Track-spanning gantries. The start light lenses share one tiny geometry.
  const lamps = new T.InstancedMesh(new T.CircleGeometry(.162,24),
    new T.MeshBasicMaterial({toneMapped:false}),10)
  const red=new T.Color(0xff261b),off=new T.Color(0x35111b)
  lamps.name='Start lights'
  root.add(lamps)
  for(const [d,brand] of park ? [[0,start],[284,riviera],[879,crest],[1550,pulse],[2080,apexYellow],[2735,riviera],[3520,velo],[4004,apex],[4490,pulse],[5370,riviera]] : [[0,start],[218,riviera],[697,velo],[1040,pulse],[1400,apexYellow],[1840,yacht],[2211,crest],[2712,apex]]) {
    const p=frame(d)
    for(const s of [-1,1]) {
      solid(p,dark,1.12,6.78,1.52,13.06*s,3.32,0)
      solid(p,steel,.19,6.21,.19,12.53*s,3.11,-.69)
      tube(p(s*12.74,4.3,0),p(s*10.2,6.72,0),.31,steel)
      solid(p,0xb8cb33,.1,1.99,.81,12.44*s,4.07,0)
    }
    solid(p,dark,27.15,3.19,1.13,0,8.06,0)
    front(p,0,6.55,-.59,26.94,3,brand)
    quad('panels',p(-13.47,6.55,.59),p(13.47,6.55,.59),p(13.47,9.55,.59),p(-13.47,9.55,.59),0xffffff,brand)
    solid(p,steel,27.29,.06,1.75,0,9.7,0)
    quad('panels',p(13.48,6.445,-.56),p(-13.48,6.445,-.56),p(-13.48,6.445,.56),p(13.48,6.445,.56),0x555967,soffit)
    for(let x of [-9.5,-5.4,5.4,9.5]){
      solid(p,0x0b0d10,2.9,.26,.45,x,6.34,-.38)
      quad('lighting',p(x+1.32,6.246,-.63),p(x-1.32,6.246,-.63),
        p(x-1.32,6.432,-.63),p(x+1.32,6.432,-.63),0xefe3cc,bank)
      solid(p,0xffe4c0,2.48,.023,.09,x,6.19,-.49,'light')
    }
    for(let y of [10.16,10.65])solid(p,steel,26.83,.046,.046,0,y,-.78)
    for(let i=-6;i<=6;i++)solid(p,steel,.053,.98,.053,i*2.2,10.17,-.78)
    if (d===0) {
      solid(p,dark,3.77,.94,.45,0,6.08,-.39)
      for(let k=-2;k<=2;k++) {
        solid(p,0x080b0e,.59,.93,.12,.685*k,6.08,-.66)
        for(let y of [5.89,6.27]) {
          const dummy=new T.Object3D()
          dummy.position.copy(p(-k*.685,y,-.74))
          dummy.lookAt(p(-k*.685,y,-1.74))
          dummy.updateMatrix()
          const idx=2*(k+2)+(y>6?1:0)
          lamps.setMatrixAt(idx,dummy.matrix)
          lamps.setColorAt(idx,off)
        }
      }
    }
    commit('Gantry',true)
  }
  {
    const p=pitFrame(52)
    solid(p,dark,1.75,17,1.75,14.3,8.5,0)
    solid(p,dark,3.59,13.67,3.59,14.3,10.35,0)
    front(p,14.3,3.62,-1.81,3.45,13.43,board)
    side(p,1,12.49,3.62,0,3.43,13.4,board)
    solid(p,0xadb462,3.65,.15,3.66,14.3,17.31,0)
    commit('Timing pylon',true)
  }
  const corners=park?[[619,1],[1110,1],[1827,-1],[2220,1],[2558,1],[3638,-1],[3828,-1],[4842,1]]:window.variant===1?[[410,-1],[553,1],[825,-1],[1166,1],[1500,-1],[1780,-1],[2040,-1],[2300,1],[2580,-1],[2860,1]]:
    window.variant===2?[[368,-1],[561,-1],[1117,-1],[1381,-1],[1642,1],[1943,-1],[2263,-1],[2486,-1],[2758,1]]:[[433,-1],[879,-1],[1114,1],[1310,1],[1579,-1],[1782,-1],[2072,1],[2317,-1],[2525,-1],[2810,1]]
  for(const [d,s] of corners) for(let k=0;k<3;k++){
    const t=d-153+50*k
    if(!park&&t>346&&t<515)continue
    // Mount the boards on the barrier, clear of the car and chase camera.
    const p=frame(t), x=s*(park?12.80:11.96)
    const h=2.95
    solid(p,steel,.085,h+1.15,.08,s*(park?12.68:12.09),(h+1.15)*.5,.118)
    for(const lift of [.16,1.06]) solid(p,steel,1.51,.055,.06,x,h+lift,.09)
    solid(p,dark,1.71,1.24,.12,x,h+.62,0)
    front(p,x,h,-.067,1.68,1.22,markers[k])
  }
  // Compact marshal shelters with tinted upper panels and amber beacons.
  function marshalPost(p,s) {
    side(p,s,14.39,2.66,0,4.11,1.23,glassUV,0xb1b4ba,'glass',.54)
    solid(p,0x454852,.063,1.38,.085,s*14.34,3.28,0)
    solid(p,0x252932,.12,.22,4.31,s*14.35,2.69,0)
    solid(p,0x292f39,.14,.12,4.86,s*14.13,3.88,0)
    solid(p,0x393d43,.31,.09,.31,s*14.66,4.19,1.86)
    solid(p,0xff9739,.19,.24,.19,s*14.66,4.36,1.86,'light')
    for(let z of [-1.99,1.99]){
      tube(p(s*14.39,2.51,z),p(s*14.39,3.94,z),.116,steel)
      tube(p(s*14.39,3.08,z),p(s*15.66,3.91,z),.068,dark)
      solid(p,0x24272b,.28,.57,.36,s*14.17,2.78,z)
      solid(p,0xe8d9be,.23,.14,.18,s*14.16,2.96,z-.13)
    }
    tube(p(s*15.57,4.1,-1.64),p(s*15.57,5.8,-1.64),.04,steel)
  }
  // Mobile camera cranes.
  for(let [i,[d,s]] of corners.entries()) {
    if(d>335&&d<520)continue
    if(coast(d))s=1
    const p=frame(d+18)
    solid(p,dark,3.1,2.51,4.44,16*s,1.27,0)
    solid(p,0xeb8523,3.71,.23,5.42,16*s,2.56,0)
    side(p,s,14.42,.92,0,4.27,1.32,fin)
    marshalPost(p,s)
    solid(p,pale,3.98,.14,5.57,16*s,4.02,0)
    if(i%2||park&&i===0)continue
    const yellow=0xdf8d24
    const x=23*s
    const crane=frame(d+34)
    solid(crane,yellow,2.81,1.86,6.61,x,1,0)
    solid(crane,dark,2.39,1.88,2.31,x,2.34,-1.82)
    tube(crane(x,1.82,0),crane(s*15,17.8,9),.56,yellow)
    tube(crane(x,2.2,0),crane(s*15,18.21,9),.065,dark)
    tube(crane(s*15,17.8,9),crane(s*9,14.7,17),.41,yellow)
    tube(crane(s*15,18.15,9),crane(s*9,15.04,17),.046,dark)
    tube(crane(x-s,2.12,0),crane(s*18,11.87,5.87),.18,steel)
    solid(crane,dark,1.87,1.22,1.7,s*9,14.6,17)
    solid(crane,0x18242c,.78,.64,1.64,s*8.9,15.47,16.98)
  }
  // Carbon lamp posts and raceway floodlights.
  for(let d=-135,i=0;d<L-135;d+=53,i++) {
    const s=i%2===0?1:-1

    const p=frame(d)
    tube(p(s*13.44,0,0),p(s*13.44,10.41,0),.138,0x444854)
    tube(p(s*13.44,10.41,0),p(s*11.79,10.78,0),.13,steel)
    solid(p,dark,.65,.69,2.54,s*11.76,10.81,0)
    for(let z of [-.85,0,.85])side(p,s,11.42,10.58,z,.75,.45,full,light,'light')
  }
  commit('Raceway equipment',false)
  // The first rank of people is built in the round. Each ring shares
  // vertices around its perimeter so uniforms and faces have curved normals.
  // UV.x identifies the motion phase, UV.y carries the upper-body weights.
  const faces=[0xd69065,0xf5bd97,0xa36847,0x704436,0xe1a17b,0xc2805b]
  const teams=[0xd53222,0x125ca1,0x313b49,0xf57c1e]
  const crowdKit=[0xf43323,0xe8dfca,0x1b2c43,0xfd9127,0x214c91,0xdd4234,0xf2ede2,0x105a63]
  const black=0x151823
  function person(frame,s,x,y,z,role,pose,kit) {
    const batch=batches.people ||= {p:[],u:[],c:[],idx:[]}
    const fan=role==='fan', official=role==='marshal', media=role==='media'
    const skin=pick(faces), boot=0x1c2027, pants=official?kit:pick([black,0x29394b,0x232932])
    const cap=official?pale:fan?pick(crowdKit):kit
    const slope=pose==='service'?0:.17+.88*random(),cs=Math.cos(slope),sn=Math.sin(slope)
    const scale=.927+random()*.136, build=.87+random()*.23, phase=random()*6.28
    const lean=(random()-.5)*.091, tilt=.015+random()*.087
    function vertex(local,color,ao,hand=0) {
      const [a,h,b]=local.toArray(), bend=Math.min(1,Math.max(0,(h-.82)*1.55))
      const lateral=a*build+lean*bend, forward=b+tilt*bend
      const pt=frame(s*(x-scale*(lateral*sn+forward*cs)),y+h*scale,z+scale*(lateral*cs-forward*sn))
      batch.p.push(pt.x,pt.y,pt.z)
      batch.u.push(phase,1-(hand?1+hand:bend))
      let c=colorCache.get(color)
      if(!c){c=new T.Color(color);colorCache.set(color,c)}
      batch.c.push(c.r*ao,c.g*ao,c.b*ao)
    }
    function loft(rows,n=6,axis=null,caps=3) {
      const r=axis?new V().crossVectors(axis,Math.abs(axis.z)>.94?new V(0,1,0):new V(0,0,1)).normalize():new V(1,0,0)
      const f=axis?new V().crossVectors(r,axis):new V(0,0,1)
      const start=batch.p.length/3
      for(let j=0;j<rows.length;j++) {
        const [a,h,b,w,d,col,ao=1,hand=0]=rows[j]
        for(let i=0;i<n;i++) {
          const angle=i*2*Math.PI/n
          vertex(new V(a,h,b).addScaledVector(r,w*Math.sin(angle)).addScaledVector(f,d*Math.cos(angle)),col,ao,hand)
          if(j===0)continue
          const g=start+j*n+i,k=start+j*n+(i+1)%n
          batch.idx.push(g-n,k-n,k,g-n,k,g)
        }
      }
      const end=start+(rows.length-1)*n
      // Skip both hidden end caps between adjacent segments of a limb.
      for(let i=1;i<n-1;i++){
        if(caps&1)batch.idx.push(start,start+i+1,start+i)
        if(caps&2)batch.idx.push(end,end+i,end+i+1)
      }
    }
    function limb(a,b,r,R,col,end=col,hand=0,h0=0,n=fan?4:5,caps=3) {
      const axis=new V().fromArray(b).sub(new V().fromArray(a)).normalize()
      loft([[...a,r,r,col,.81,h0],[...b,R,R,end,1,hand]],n,axis,caps)
    }
    function patch(a,h,b,w,t,col,weight=0) {
      const i=batch.p.length/3
      for(const [dx,dy] of [[-1,-1],[1,-1],[1,1],[-1,1]])vertex(new V(a+dx*w*.5,h+dy*t*.5,b),col,1,weight)
      batch.idx.push(i,i+1,i+2,i,i+2,i+3)
    }
    const step=.055+random()*.1
    for(const l of [-1,1]) {
      const hip=.092*l,ankle=(.134+random()*.09)*l
      loft([[ankle,.021,l*step+.058,.071,.149,boot,.37],[ankle,.112,l*step+.008,.076,.109,boot],
        [ankle,.135,l*step,.076,.087,pants,.66],[hip*1.41,.49,.05+l*step*.49,.09,.099,pants,.79],
        [hip,.89,-.02,.111,.118,pants]],fan?4:5,null,1)
    }
    loft([[0,.81,-.02,.19,.125,pants,.68],[0,.954,0,.178,.124,pants],
      [0,.978,0,.182,.128,black],[0,1.015,0,.185,.131,kit,.68],
      [0,1.16,0,.178,.12,kit,.84],[0,1.34,.008,.215,.144,kit],
      [0,1.426,0,.224,.109,kit,.89],[0,1.476,0,.101,.092,fan?kit:black,.68]],fan?6:8,null,2)
    limb([0,1.442,0],[0,1.55,.026],.075,.066,skin)
    // Jaw, cheekbones, brow and crown, with a peaked cap or helmet.
    loft([[0,1.5,.058,.054,.064,skin,.58],[0,1.572,.029,.086,.096,skin],
      [0,1.656,.014,.096,.113,skin,.86],[0,1.727,.01,.076,.092,0x32231d,.56]],fan?6:8,null,1)
    const hair=fan&&random()<.39
    const top=hair?pick([0x282020,0xb88650,0x47291f,black]):cap
    loft([[0,1.654,.014,.104,.121,top,.79],[0,1.726,0,.094,.113,top],
      [0,1.778,0,.052,.069,top]],fan?5:7,null,2)
    if(!hair)loft([[0,1.648,.116,.095,.094,black],[0,1.668,.112,.096,.092,top]],6)
    if(!fan||random()<.65){
      for(const l of [-1,1])limb([.009*l,1.611,.134],[.084*l,1.618,.087],.029,.022,0x172438,black,0,0,5)
      patch(0,1.618,.135,.039,.014,black)
    }else{
      for(const l of [-1,1])patch(.032*l,1.609,.13,.022,.011,black)
    }
    limb([0,1.607,.126],[0,1.577,.144],.011,.017,skin)
    patch(0,1.55,.127,.045,.007,0x78413b)
    if(fan){
      for(const l of [-1,1]){
        limb([l*.081,1.577,.029],[l*.096,1.613,.024],.017,.022,skin,skin,0,0,4)
        patch(.034*l,1.629,.126,.038,.006,0x362327)
      }
    }
    if(!fan){
      for(const l of [-1,1]) {
        limb([l*.088,1.592,.015],[l*.128,1.592,.015],.061,.051,black,official?0xf8ac27:0x383c47,0,0,7)
        limb([l*.111,1.611,.017],[l*.049,1.771,.011],.015,.018,black)
      }
      limb([-.123,1.56,.023],[-.052,1.543,.155],.008,.011,black)
      limb([-.055,1.543,.152],[-.029,1.543,.152],.017,.016,black)
      if(official||media){
        loft([[0,1.127,0,.19,.134,pale,.88],[0,1.177,0,.19,.134,pale]],8)
        for(const l of [-1,1])limb([l*.104,1.18,.092],[l*.127,1.426,.085],.018,.02,pale)
      }
      patch(-.076,1.328,.146,.071,.037,pale)
      patch(.074,1.333,.146,.058,.024,0xfbc439)
      patch(.074,1.299,.146,.061,.009,pale)
      patch(0,1.218,.145,.011,.385,black)
    } else if(random()<.63) {
      const stripe=(phase<2.8?0:.066)
      patch(stripe,1.326,.157,stripe?.073:.167,.039,kit===0xe8dfca?black:pale)
      patch(stripe,1.277,.154,stripe?.059:.102,.014,black)
    }
    const raised=pick([-1,1])
    for(const l of [-1,1]) {
      const up=pose==='cheer'||(pose==='wave'&&l===raised)
      const radio=pose==='radio'&&l===-1, photo=pose==='photo', crossed=pose==='cross'
      const shoulder=[l*.185,1.383,0]
      const elbow=pose==='service'?[l*.207,1.11,.16]:up?[l*.379,1.575,.043]:photo?[l*.234,1.325,.282]:
        radio?[l*.266,1.271,.22]:[l*.239,1.088,.091]
      const wrist=pose==='service'?[l*.092,.924,.39]:up?[l*.305,1.865,.124]:photo?[l*.091,1.572,l>0?.21:.33]:
        radio?[-.137,1.55,.064]:crossed?[-l*.094,1.205+l*.05,.192]:[l*.219,.839,.171]
      const hand=pose==='service'?[l*.076,.89,.49]:up?[l*.288,1.995,.141]:photo?[l*.049,1.619,wrist[2]]:
        radio?[-.115,1.606,.048]:crossed?[-l*.19,1.213+l*.05,.17]:[l*.208,.732,.176]
      const sleeve=shoulder.map((a,i)=>a*.33+elbow[i]*.67)
      limb(shoulder,sleeve,.093,.078,kit,kit,up?.06:0,0,fan?4:5,1)
      limb(sleeve,elbow,.075,.061,fan?skin:official?pale:black,fan?skin:kit,up?.11:0,up?.06:0,fan?4:5,0)
      limb(elbow,wrist,.067,.044,fan?skin:kit,fan?skin:kit,up?.81:0,up?.11:0,fan?4:5,1)
      const glove=fan||media?skin:black
      limb(wrist,hand,.045,up?.05:.038,glove,glove,up?1:0,up?.81:0,fan?4:5,2)
      if(up)limb([wrist[0],1.91,.126],[wrist[0]-l*.071,1.956,.117],.022,.015,glove,glove,.95,.88)
    }
    if(pose==='photo'){
      limb([0,1.609,.159],[0,1.609,.235],.113,.103,black,black,0,0,6)
      limb([0,1.609,.229],[0,1.609,.518],.059,.078,pale,pale,0,0,8)
      limb([0,1.609,.482],[0,1.609,.59],.083,.091,black,0x172233,0,0,8)
    }
  }
  // Team members at the strategy desks and out in front of open garages.
  // Neighbouring groups share a draw, keeping distant sections easy to cull.
  for(let i=0;i<20;i++){
    const p=pitFrame(-103+i*12), kit=grid ? grid[Math.min(10,Math.max(0,i-2))*2].color:teams[(i>>1)%4]
    if(i%4===0){
      for(let z of [-2.3,-.21,1.72])person(p,1,13.49,.53,z,'crew',pick(['radio','cross']),kit)
    }else if(i!==9&&i!==15&&i<18){
      const z=i===8?-2.6:random()*3-1.5
      for(let j=0;j<3;j++)person(p,1,12.87+random()*.46,.02,z+j*.91,'crew',
        pick(['radio','cross','rest','rest']),kit)
      for(let j=0;j<2;j++)person(p,1,20.46+random()*.96,.02,-1.12+j*1.88,'crew',
        pick(['radio','cross','rest']),kit)
    }
    if(i%5===4)commit('Race teams',true)
  }
  // Close spectators. Each has a shaped profile across the body, a
  // specific height, viewing angle and separate motion at the knees.
  // Atlas rectangles are measured in source pixels, with an inset for mips.
  const fans=[
    [58,17,242,513],[308,33,489,513],[517,4,759,513],
    [784,20,973,513],[1041,21,1267,513],[1296,1,1531,513],
    [36,521,211,1023],[278,536,492,1023],[552,520,736,1023],
    [783,532,987,1023],[1032,526,1251,1023],[1312,536,1504,1023]
  ]
  let bag=[]
  function supporter(p,s,x,y,z) {
    if(!bag.length)bag=fans.map((_,i)=>i)
    const id=bag.splice(Math.floor(random()*bag.length),1)[0]
    const [x0,y0,x1,y1]=fans[id]
    const h=1.63+random()*.22+(id===2||id===5?.13:0)
    const width=h*(x1-x0)/(y1-y0)*(.93+random()*.14)
    const phase=Math.floor(random()*53)+1
    const angle=.46+random()*.69,sa=Math.sin(angle),ca=Math.cos(angle)
    const mirror=random()<.5, light=.87+random()*.3
    const batch=batches.spectators ||= {p:[],u:[],c:[],idx:[]}
    for(let j=0;j<7;j++)for(let k=0;k<7;k++){
      const level=[0,.14,.33,.51,.69,.86,1][j]
      const lateral=(k-3)/6*width
      const depth=[.08,.047,.06,.125,.162,.094,.072][j]*Math.sqrt(Math.max(0,1-((k-3)/3)**2))
      const pt=p(s*(x-lateral*sa-depth*ca),y+h*level,z+lateral*ca-depth*sa)
      const v=batch.p.length/3
      batch.p.push(pt.x,pt.y,pt.z)
      batch.u.push(phase+(x0+(x1-x0)*(mirror?1-k/6:k/6))/1536,1-(y1-level*(y1-y0))/1024)
      const ao=light*(.53+.55*Math.min(1,level*1.76))
      batch.c.push(ao,ao*.99,ao*.97)
      if(j&&k)batch.idx.push(v-8,v-7,v,v-8,v,v-1)
    }
  }
  // Service-side viewing platforms stand behind the catch fencing.
  // These groups are set out along the curve, independent of the rear tiers.
  for(const [start,s,n] of park?[[-113,1,12],[11,1,15],[478,1,13],[705,-1,11],[1703,-1,13],[3530,-1,11],[4749,1,12],[5130,1,10]]:[[-113,-1,12],[11,-1,15],[557,1,13],[956,-1,10],
    [1383,1,13],[1879,1,10],[2143,-1,13]]) {
    for(let j=0;j<n;j++){
      const d=start+j*8
      if(corners.some(([t])=>Math.abs(d-t-18)<5)||[697,1040,1400,1840,2211].some(t=>Math.abs(d-t)<5))continue
      const p=frame(d)
      solid(p,0x373c43,1.63,.78,7.9,14.18*s,.38,0)
      for(let dz of [-3.84,-1.28,1.28,3.84])tube(p(13.38*s,.77,dz),p(13.38*s,1.77,dz),.041,steel)
      tube(p(13.38*s,1.77,-3.85),p(13.38*s,1.77,3.85),.047,pale)
      for(let k=0;k<9;k++){
        if(random()<.085)continue
        supporter(p,s,13.79+random()*.46,.77,-3.36+k*.828+random()*.14)
      }
      if(j%4===1)flag(p,s*13.47,.77,3.77,j,.78)
    }
    commit('Spectator platforms',true)
  }
  for(const [i,[d,sideSign]] of corners.entries()){
    const s=coast(d)?1:sideSign,p=frame(d+18)
    for(const dz of [-1.13,.08,1.31])person(p,s,13.02+random()*.39,0,dz,'marshal',
      pick(['radio','cross','rest']),0xfc6117)
    person(p,s,13.45,0,-3.35,'media','photo',0xc9df35)
    // Marshalling posts carry a dedicated signalling flag, distinct from
    // the decorative national pennants above the hospitality terraces.
    tube(p(s*13.02,1.22,0),p(s*12.77,2.74,0),.035,0xdedede)
    commit('Circuit officials',true)
    for(let j=0;j<10;j++){
      const x=j*.115
      const sheet=(u,y)=>p(s*12.8,2.18+y+u*.14,u)
      quad('alloy',sheet(x,0),sheet(x+.115,0),sheet(x+.115,.58),sheet(x,.58),0xffce23,[x,0,x+.115,1])
    }
    commit('Caution cloth',true)
  }
  // Photo apertures beside the marina and approach to the start line.
  for(const [d,s] of [[-49,-1],[36,1],[120,-1],[273,1],[369,-1],[481,-1],
    [742,1],[823,-1],[1196,-1],[1620,1],[1991,1],[2428,-1],[2683,1],[2867,-1]]) {
    if(park&&d<150)continue
    const p=frame(d)
    person(p,s,13.19,0,.69,'media','photo',0xe1e5d2)
    person(p,s,13.51,0,-.42,'marshal','radio',0xf85912)
    person(p,s,12.98,0,-1.55,'marshal','rest',0xfc6515)
    commit('Trackside media',true)
  }
  // A portable wheel crew, local to each car stopped in its service box.
  for(let s of [-1,1])for(let z of [1.74,-1.66]){
    const kneel=(x,y,t)=>new V(x+s*(.6-Math.min(.6,y*.78))*.24,
      y<.89?y*.47:y-.47,t+Math.max(0,.91-Math.abs(y-.44)*2)*.16)
    person(kneel,s,1.58,0,z,'crew','service',0xb72223)
    const local=(x,y,t)=>new V(x,y,t)
    solid(local,black,.33,.11,.12,1.186*s,.38,z)
    solid(local,0xf6c729,.14,.16,.17,1.28*s,.38,z)
  }
  commit('Wheel crew',true)
  let last=-1
  return {
    setLights(count) {
      if(last===count)return
      last=count
      for(let i=0;i<10;i++)lamps.setColorAt(i,i<2*count?red:off)
      lamps.instanceColor.needsUpdate=true
    }
  }
}
