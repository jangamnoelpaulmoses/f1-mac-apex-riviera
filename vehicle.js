/* Original 2026 single-seater family. All geometry is in metres, nose facing local +Z. */
(() => {
  'use strict'
  const T = THREE, V = T.Vector3, PI = Math.PI, TAU = 2 * PI
  const black = 0x090b10, carbon = 0x171a20, rim = 0x373b42, alloy = 0x9b9ca3, white = 0xffffff
  const PAINT = -1, ACCENT = -2, CAMERA = -3
  const entries=globalThis.grid26 || (typeof require==='function'?require('./tools/grid26.json'):null)
  const drivers=entries.map(e=>String(e.number))
  const clamp = x => Math.min(1,Math.max(0,x))
  const power = (x,p) => Math.sign(x)*Math.pow(Math.abs(x),p)
  const colors = new Map()
  function rgb(hex) {
    if (!colors.has(hex)) colors.set(hex, new T.Color(hex))
    return colors.get(hex)
  }

  // An atlas for the entire livery avoids extra passes for stickers, stripes and type.
  function livery(color,i) {
    const canvas = document.createElement('canvas'), c = canvas.getContext('2d')
    canvas.width = canvas.height = 2048
    c.scale(canvas.width/2048,canvas.height/2048)
    // Single texture set in all views. The grouped order matches grid26.json.
    // Reference for body colours and partners: FIA 2026 Monaco media kit.
    // These are hand-drawn interpretations with type and geometric marks.
    const entry=entries[i],pair=Math.floor(i/2),num=String(entry.number)
    // basecoat, secondary, piping, sidepod, cowl, upper rear plane,
    // rear plane background, forward wing and endplate sponsor
    const schemes=[
      ['#cb0b1b','#151519','#f5f3ed','UniCredit','CEVA','hp','#fafafa','UniCredit','RICHARD MILLE'],
      ['#ff7200','#101116','#ff9d27','Gemini','McLaren','McLaren','#111216','OKX','Mastercard'],
      ['#181b20','#0d1013','#00ddd2','PETRONAS','AMG','PETRONAS','#0e1115','INEOS','Microsoft'],
      ['#102358','#081331','#fc133c','ORACLE','Red Bull','ORACLE','#112755','Mobil 1','Ford'],
      ['#0c359f','#091431','#00aaf5','ATLASSIAN','KOMATSU','WILLIAMS','#0c122b','BARCLAYS','kraken'],
      ['#eeeef3','#1a3394','#e40e35','VISA','Racing Bulls','VISA','#14237e','Mobil 1','HUGO'],
      ['#007263','#102525','#bded20','aramco','HONDA','aramco','#006e61','BOSS','Cognizant'],
      ['#efefee','#151419','#e81527','HAAS','TOYOTA','HAAS','#16161b','TOYOTA','GR'],
      ['#b8babe','#131418','#fa1d0e','Revolut','Audi','Audi','#121418','NEXO','Castrol'],
      ['#0459bb','#0c1a3e','#ff99cb','BWT','ALPINE','BWT','#ff9ccc','MSC','eni'],
      ['#d9dbe1','#141416','#a4a4a5','Cadillac','TWG','Cadillac','#161719','IFS','Claro']
    ]
    const [red,ink,accent,partner,cowl,wing,back,front,end]=schemes[pair]
    const cream='#f6f4f2', textCol=[5,7,8,10].includes(pair)?ink:cream
    const team=entry.team, shadeBlack='#101319'
    function rect(x,y,w,h,f) {c.fillStyle=f;c.fillRect(x,y,w,h)}
    function poly(fill,...p) {
      c.fillStyle=fill;c.beginPath()
      for (let j=0;j<p.length;j+=2) c.lineTo(p[j],p[j+1])
      c.closePath();c.fill()
    }
    function label(str,x,y,w,h,fill=cream,italic=true,face=0) {
      c.save()
      c.font=['900 100px "Arial Black",Arial,sans-serif','bold 100px Arial,sans-serif',
        'bold 100px "Times New Roman",serif','100px Arial,sans-serif'][face]
      c.textAlign='center'
      c.translate(x,y); c.transform(w/c.measureText(str).width,0,italic?-.23*h/72:0,h/72,0,0)
      c.fillStyle=fill;c.fillText(str,0,0);c.restore()
    }
    function disc(x,y,r,fill) {
      c.beginPath();c.arc(x,y,r,0,TAU);c.fillStyle=fill;c.fill()
    }
    function decal(x,y,size,kind=pair,fill=cream){
      c.save();c.translate(x,y)
      const ratio=y<250&&x<1024 ? 1.47:y<500&&x<1024?1.12:1
      c.scale(size*ratio,size)
      switch(kind){
        case 0:// Yellow shield and tricolour
          poly('#181615',-40,-49,40,-49,38,9,31,26,0,52,-31,26,-38,9)
          poly('#ffce11',-36,-46,36,-46,34,9,28,24,0,47,-28,24,-34,9)
          rect(-35,-45,23,7,'#008950');rect(-12,-45,24,7,cream);rect(12,-45,23,7,'#cd1223')
          label('S F',0,26,54,13,'#18171a',true,2)
          label('Ferrari',0,-2,66,20,'#18171a',false,2)
          break
        case 1:
          disc(-24,0,39,'#ef2139');disc(24,0,39,'#ff9d00')
          c.beginPath();c.arc(-24,0,39,-.906,.906);c.arc(24,0,39,PI-.906,PI+.906)
          c.fillStyle='#fc5c06';c.fill();break
        case 2:
          c.lineWidth=4;c.strokeStyle=fill;c.beginPath();c.arc(0,0,47,0,TAU);c.stroke()
          for(let j=0;j<3;j++){poly(fill,-6,-4,0,-46,6,-4,0,6);c.rotate(TAU/3)}break
        case 3:case 5:
          disc(0,-7,45,'#ffc70b')
          poly('#d00629',-61,-9,-48,-4,-25,-19,0,-22,24,-14,37,-29,55,-23,65,-33,61,-18,70,-7,58,0,35,-4,50,8,54,15,45,15,22,2,-8,5,-24,13,-44,11,-56,23,-59,18,-46,3,-58,2)
          label('Red Bull',0,31,119,23,'#dc0d2c',false,0)
          break
        case 4:
          for(let s=0;s<2;s++)poly(fill,-63+s*51,-43,-39+s*51,-43,-27+s*51,2,-13+s*51,-43,12+s*51,-43,-13+s*51,40,-40+s*51,40);break
        case 6:
          for(let j=0;j<5;j++)poly(fill,-73+6*j,-37+8*j,73-6*j,-37+8*j,59-6*j,-31+8*j,-59+6*j,-31+8*j)
          label('ASTON MARTIN',0,24,90,14,fill,false,1);break
        case 7:
          rect(-58,-34,58,68,'#141418');rect(0,-34,58,68,'#ed1c24')
          label('GR',0,22,101,45,cream);break
        case 8:
          c.strokeStyle=fill;c.lineWidth=5
          for(let j=0;j<4;j++){c.beginPath();c.arc(-42+28*j,0,21,0,TAU);c.stroke()}break
        case 9:
          poly(fill,-55,40,20,-42,62,43,32,43,17,13,-18,13,4,-4,13,-4,9,-12);break
        case 10:
          for(let j=0;j<6;j++)rect(-55+j*7,-39+j*13,110-14*j,8,fill)
          break
        case 11:// Palm-sized scallop on the sidepod
          poly('#fbd921',-33,31,-53,-8,-46,-32,-25,-49,0,-53,25,-49,46,-32,53,-8,33,31,33,40,-33,40)
          c.strokeStyle='#d00d14';c.lineWidth=5;c.stroke()
          for(let j=-3;j<=3;j++)poly('#d00d14',j*11,Math.abs(j)*6-42,j*7+2,23,j*7-2,23)
          break
        case 12:
          disc(0,0,53,'#0872bd');label('hp',-1,26,87,62,cream,true,1);break
        case 13:
          for(let j=0;j<4;j++){rect(j%2*41-40,Math.floor(j/2)*41-40,37,37,['#f45028','#8bc53f','#01a4e7','#ffbd08'][j])}break
      }
      c.restore()
    }
    function panelLine(x,y,length) {
      rect(x,y,1.7,length,'#02030682');rect(x+1.7,y,1.1,length,'#f4f5ef67')
      for(const y1 of [y+9,y+length-10]){
        disc(x+8,y1,3.5,'#28292b');rect(x+6,y1-1,4,1,'#c6bfb3')
      }
    }
    rect(0,0,2048,2048,red)
    // The main partner spans the pod flank. Break up each silhouette with
    // flowing undercuts and diagonal sweeps specific to this constructor.
    switch(pair){
      case 0:
        poly(cream,0,0,1024,0,1024,30,815,26,690,5,0,5)
        decal(315,104,1.28,11);decal(763,103,1.12,12)
        label(partner,544,121,246,38,cream,true,1)
        label('V-Power',315,178,136,20,cream,true)
        label('RICHARD MILLE',755,174,148,16,cream,false,1)
        break
      case 1:
        poly(ink,0,0,1024,0,1024,146,711,53,299,53,0,165)
        poly(ink,0,78,460,72,718,86,1024,142,1024,246,0,246)
        poly(red,0,59,550,52,752,60,1024,145,726,89,437,79,0,128)
        decal(258,138,.68)
        label(partner,534,166,345,67,cream,false,3)
        label('OKX',792,154,112,41)
        break
      case 2:{
        const metal=c.createLinearGradient(0,0,0,137)
        metal.addColorStop(0,'#d9dbdd');metal.addColorStop(.7,'#787f86');metal.addColorStop(1,'#171819')
        poly(metal,0,4,997,1,814,39,385,44,0,88)
        poly(accent,0,72,741,36,1024,0,989,21,463,64,0,104)
        label(partner,523,162,515,72,cream,true,1)
        decal(173,127,.73);decal(863,115,.84,13)
        break
      }
      case 3:
        poly('#1751a7',0,16,1024,0,1024,44,563,25,0,71)
        poly(ink,0,120,235,151,641,176,1024,124,1024,256,0,256)
        label(partner,508,145,545,59,cream,false,3)
        label('Mobil 1',834,104,107,26)
        label('Ford',176,119,73,31,cream,true,2);break
      case 4:
        poly(ink,0,42,552,74,1024,22,1024,248,0,244)
        poly(accent,0,22,375,60,642,57,1024,11,1024,21,633,71,385,71,0,42)
        decal(201,127,.55)
        label(partner,529,149,460,52,cream,false,1)
        label('BARCLAYS',833,118,93,19,cream,false,2);break
      case 5:
        poly(ink,0,0,325,0,220,47,90,174,0,184)
        poly(ink,618,188,916,0,1024,0,1024,256,604,236)
        label(partner,395,157,321,99,ink,true)
        label('Cash App',663,110,172,35,ink,false,1)
        label('HUGO',835,156,87,24,cream,false,0)
        break
      case 6:
        poly(ink,0,7,1024,18,1024,36,557,17,0,26)
        label(partner,508,143,483,79,cream,false,1)
        label('BOSS',817,115,108,35,cream,false,0)
        label('coinbase',182,126,120,29,cream,false,1);break
      case 7:
        poly(ink,0,234,136,174,274,201,765,171,931,0,1024,0,1024,256,0,256)
        poly(accent,0,0,313,0,255,47,88,111,0,218)
        label(partner,489,150,474,88,ink);decal(854,113,.57);break
      case 8:
        poly(ink,0,0,665,0,1024,59,1024,256,94,256)
        poly(accent,0,18,172,225,637,235,218,202)
        poly(accent,693,0,1024,0,1024,81,971,71)
        label(partner,512,148,431,65,cream,false,1);decal(843,126,.92,8,accent);break
      case 9:
        poly(ink,0,49,498,19,1024,51,1024,256,0,245)
        poly(accent,0,15,688,47,850,113,1024,118,1024,147,541,190,0,153)
        label(partner,498,141,336,83,'#134a9d',true)
        label('Water Technology',497,165,238,16,'#134a9d',false,1)
        label('MSC',748,131,97,26,'#103576',false,2);break
      case 10:
        poly(ink,0,0,328,0,814,200,1024,144,1024,256,0,256)
        poly('#adb0b4',0,12,987,35,1024,151,841,171,0,107)
        label(partner,493,127,415,69,ink,true,2)
        label('Claro',785,112,107,34,ink,false,1)
        break
    }
    poly(shadeBlack,0,182,379,210,1024,176,1024,256,0,256)
    poly(accent,0,179,379,205,1024,171,1024,174,379,209,0,182)
    panelLine(91,30,139);panelLine(923,64,101)
    // Left and right faces use opposite UV traversal on the same sheet.
    const bubble=[0,2,8,10].includes(pair),base=bubble?'#efeff2':red
    rect(0,256,1024,256,base)
    poly(ink,0,256,1024,256,1024,278,811,284,525,314,0,281)
    poly(accent,0,282,525,313,811,287,1024,278,1024,282,818,292,525,320,0,288)
    if(pair===0)poly(red,0,462,323,467,501,422,597,282,1024,284,1024,512,0,512)
    if(pair===2||pair===8) {
      poly(ink,0,256,532,256,591,409,1024,452,1024,512,0,512)
      poly(accent,505,256,532,256,591,409,1024,452,1024,456,571,423)
    }
    if(pair===5||pair===10)poly(ink,0,256,301,256,511,377,576,512,0,512)
    if(pair===9)poly(accent,0,471,285,463,450,419,712,491,1024,463,1024,512,0,512)
    if(pair===3||pair===5)decal(296,381,1.6)
    else if(pair===0){decal(252,374,1.02,12);label(cowl,415,395,113,26,ink)}
    else if(pair===8)decal(305,371,2.3,8,accent)
    else if(pair===7)decal(325,381,1.52)
    else {
      label(cowl,296,387,255,45,cream,pair===2||pair===10,1)
      label(pair===6?'BOSS':entry.engine.toUpperCase(),296,421,168,18,cream,false,3)
    }
    panelLine(522,351,141)
    const digits=[2,5,7,8,10].includes(pair)?shadeBlack:cream
    const numW=num.length===1?93:164
    label(num,708,413,numW+5,95,pair===0?ink:accent)
    label(num,704,408,numW,92,digits)
    label(entry.model,701,436,118,15,digits,false,1)
    if(pair===0)decal(563,344,.66,0)
    // Rear wing outer face. The two actuated slats meet along the middle
    // of the same artwork in corner mode, leaving a narrow physical slot.
    rect(0,512,1024,256,back)
    rect(0,512,1024,9,red);rect(0,750,1024,7,accent)
    for(const side of [-1,1]){
      c.save();c.translate(512,512);c.scale(side,1)
      poly(red,465,8,483,128,437,253,512,253,512,8)
      poly(accent,451,8,472,128,426,253,436,253,482,128,461,8)
      c.restore()
    }
    if(pair===0){
      for(const x of [194,512,830])decal(x,637,1.89,12)
    }else if(pair===8)decal(512,636,3.17,8,accent)
    else {
      const letter=pair===9?'#124397':cream
      const word=wing.length>5?wing:wing.split('').join(' ')
      label(word,512,696,pair===9?511:730,116,letter,[1,2,7,9,10].includes(pair),pair===10?2:pair===3?3:1)
    }
    rect(0,768,1024,156,ink)
    decal(181,845,.91);decal(844,845,.91)
    label(pair===0?'Ferrari':partner,511,878,494,67,cream,pair===1,pair===0?2:0)
    rect(0,924,1024,100,'#161920')
    rect(0,927,1024,7,red);rect(0,936,1024,2,accent)
    for(const side of [-1,1]){
      label(team.toUpperCase(),512+side*302,991,238,27,'#cdc8ba',false,1)
      rect(511+side*457,951,11,55,red)
    }
    label(num,512,997,numW*.49,41,cream)
    // Nose with the primary badge, power unit identification and race number.
    rect(1024,1024,512,1024,red)
    for(const side of [-1,1]) {
      c.save();c.translate(1280,1024);c.scale(side,1)
      poly(ink,208,0,234,495,215,736,112,1024,256,1024,256,0)
      poly(accent,199,0,223,495,204,736,99,1024,109,1024,211,738,230,495,206,0)
      c.restore()
    }
    rect(1024,1024,512,184,ink)
    label(team.toUpperCase(),1280,1142,343,42,cream,false,1)
    label(entry.model,1280,1176,135,18,cream,false,3)
    rect(1024,1208,512,7,accent)
    label(num,1283,1504,numW*1.69,216,pair===0?ink:accent)
    label(num,1274,1494,numW*1.69,216,textCol)
    decal(1280,1634,1.49,pair,textCol)
    label(partner,1280,1786,272,51,textCol,false,1)
    decal(1280,1899,1,pair===0?11:pair,textCol)
    label(end,1280,1987,175,25,textCol)
    for(const y of [1232,1815])rect(1025,y,510,3,'#12151d75')
    rect(1536,1024,512,512,ink)
    poly(red,1536,1024,2048,1024,2048,1301,1536,1393)
    poly(accent,1536,1389,2048,1297,2048,1308,1536,1401)
    decal(1792,1156,1.64,pair===0?11:pair,textCol)
    label(partner,1792,1288,328,66,textCol,pair===1,1)
    label(end,1803,1461,285,45)
    for(let j=0;j<5;j++)rect(1690+j*46,1486,39,6,accent)
    // All racing seats use generic closed helmets and neutral visor shells.
    c.save(); c.translate(1536,1536)
    rect(0,0,512,256,'#f6f5f0')
    rect(0,83,512,12,red);rect(0,96,512,58,ink);rect(0,155,512,3,cream)
    rect(0,217,512,14,ink)
    c.restore()
    // Sewn-on markings follow the changing section of the glove. The tiny
    // swatches in the corner also supply the flat colours for the chassis.
    c.save();c.translate(1536,1792)
    rect(0,0,512,256,'#20232b')
    poly('#34373c',54,0,205,0,220,56,188,162,110,219,54,159)
    poly('#33343c',360,0,425,0,450,150,351,169,325,80)
    poly(red,350,0,492,0,492,184,386,184,346,135,365,67)
    poly(red,105,0,184,0,195,39,143,161,100,123)
    poly(cream,193,0,204,0,211,45,166,144,161,144,202,41)
    poly(cream,337,0,342,0,354,68,338,108,333,101,349,66)
    rect(0,177,512,79,'#14161a')
    rect(0,190,512,7,red);rect(0,200,512,2,cream)
    rect(0,241,512,15,red)
    for(let j=0;j<14;j++) {
      rect(180+4*j,56+j*6,3,3,'#101115')
      rect(353-3*j,85+j*6,3,3,'#65666c')
    }
    for(let j=0;j<512;j+=5)for(const y of [181,235])rect(j,y,3,2,'#4b4b4d')
    c.save();c.translate(256,84);c.scale(.62,.58)
    decal(0,0,.93)
    label(team.toUpperCase(),-6,73,128,15,cream)
    c.restore()
    label(entry.model,256,226,84,13,cream,false)
    // Perforated suede, panel seam piping and interrupted raised stitching.
    for (const sign of [-1,1])for(let j=0;j<32;j++){
      const x=256+sign*(81+7*Math.cos(j*.138))
      rect(x,j*5,1.5,5,'#080c0e');rect(x+sign*4,j*5,2,3,'#b1a491')
      for(let k=0;k<4;k++)rect(x+sign*(12+5*k),j*5+k%2*2,2,2,'#18191d97')
    }
    label(drivers[i],256,36,48,20,accent)
    rect(0,0,32,64,red);rect(32,0,32,64,accent);rect(64,0,32,64,'#fff')
    rect(96,0,32,64,i%2?'#deff18':'#12141a')
    c.restore()

    // Slick rubber. Speckle, tyre marbles and faint circumferential scrub lines.
    let seed = 1723+i*47021
    const random = () => (seed=(seed*16807)%2147483647)/2147483647
    // Small impact marks and pick-up from running offline. Keep the
    // pre-filtered livery readable when the camera is far from the car.
    for(const [x0,y0,w,h] of [[0,0,1024,1024],[1024,1024,512,1024],[1536,1024,512,512]]){
      for(let k=0;k<3430;k++){
        const x=x0+random()*w,y=y0+random()*h
        c.globalAlpha=random()*.35
        rect(x,y,1+random()*3,.8+random()*1.3,random()<.88?'#151818':'#e6e4cd')
      }
    }
    c.globalAlpha=1
    const shade=c.createLinearGradient(0,0,1024,0)
    for(const [x,col] of [[0,'#272729'],[.09,'#323236'],[.23,'#444441'],[.52,'#3a3938'],[.81,'#424140'],[.94,'#343437'],[1,'#262629']])shade.addColorStop(x,col)
    rect(0,1024,1024,1024,shade)
    for(let k=0;k<1280;k++) {
      const x=random()*1019,y=1024+random()*1024
      c.globalAlpha=random()*.12
      rect(x,y,random()*5,random()*700,random()>.40?'#080710':'#9e9b95')
    }
    // Dense scuffs and the rubber that rolls toward the shoulders under load.
    for(let j=0;j<11800;j++){
      const q=Math.pow(random(),1.6)*515,x=random()<.5?q:1024-q,y=random()*1024
      c.globalAlpha=random()*.38
      c.beginPath();c.moveTo(x,1024+y)
      const len=1+random()*16
      c.lineTo(x+(x<512?-1:1)*len*.32,1024+y+len)
      c.strokeStyle=random()<.57?'#090a0c':'#aaa398'
      c.lineWidth=.5+random()*3;c.stroke()
    }
    c.globalAlpha=1
    for(let k=0;k<380;k++){
      const shoulder=random()<.5,x=shoulder?random()*144:1024-random()*144,y=1024+random()*1024
      const w=2+random()*9,h=1+random()*4
      rect(x,y,w,h,'#131417a8');rect(x,y,w*.7,.8,'#746e62')
    }
    const res=canvas.width/2, data=c.getImageData(0,res,res,res)
    for(let j=0;j<data.data.length;j+=4) {
      const v=(random()-.5)*19
      for(let k=0;k<3;k++) data.data[j+k]+=v
    }
    c.putImageData(data,0,res)
    c.save();c.translate(1536,512)
    rect(-512,-512,1024,1024,'#313134')
    function ring(r,col,w,from=0,to=TAU) {
      c.beginPath();c.arc(0,0,r,from,to);c.lineWidth=w;c.strokeStyle=col;c.stroke()
    }
    const compound='#dddcd7'
    for(let j=0;j<24;j++) ring(306+random()*198,random()>.5?'#24252a':'#191a1f',random()*3)
    for(const r of [328,331,484,491]) ring(r,'#303138',2)
    ring(465,compound,7)
    ring(358,compound,3)
    for(let j=0;j<192;j++){
      ring(343,'#3c3d3e',14,j*TAU/192,j*TAU/192+.014)
      ring(484,'#333438',9,j*TAU/192,j*TAU/192+.011)
    }
    function arcLabel(str,angle,h,step,col) {
      c.save();c.rotate(angle-step*(str.length-1)/2)
      for(const ch of str) {
        if(ch!==' ') label(ch,0,-409+h/2,step*338,h,col,false)
        c.rotate(step)
      }
      c.restore()
    }
    for(let k=0;k<2;k++) {
      arcLabel('PIRELLI',PI*k,61,.139,compound)
      arcLabel('P ZERO',PI*k+.5*PI,48,.144,compound)
      arcLabel('720 R18',PI*k+.824,14,.034,'#6d685f')
      arcLabel('A78 23-03',PI*k-.85,17,.033,'#555453')
      ring(477,'#544f47',5,.87+PI*k,1+PI*k)
      for(let j=0;j<17;j++)ring(415,'#8a847c',27,-1.145+PI*k+j*.008,-1.142+PI*k+j*.008)
      for(let j=0;j<4;j++)ring(378+j*14,'#696665',4,2.282+PI*k,2.409+PI*k)
      ring(445,compound,6,.64+PI*k,.98+PI*k)
      ring(445,compound,6,2.12+PI*k,2.51+PI*k)
    }
    for(let j=0;j<3100;j++){
      const a=TAU*random()
      ring(345+random()*145,'#090b0c61',1+random()*3,a,a+random()*.022)
    }
    c.restore()
    // The unused interior of the tyre decal stores the steering display.
    // The Metal material draws live telemetry over the etched glass.
    c.save();c.translate(1280,384)
    rect(0,0,512,256,'#05070c')
    rect(15,12,482,33,'#1b2534')
    rect(17,52,160,146,'#0b1925')
    rect(331,52,166,146,'#0b1925')
    label(entry.model,87,36,100,15,'#ebf2ff',true,1)
    label('R A C E',256,36,108,15,'#a8cdd9',false)
    label('S Y S   O K',442,36,84,14,'#6ae3a5',false)
    label('ERS  %',96,183,76,17,'#9dbbd5',false,1)
    label('KM/H',413,183,66,17,'#a9c2ce',false,1)
    rect(27,68,143,3,'#496575');rect(340,68,143,3,'#496575')
    for(let k=0;k<=12;k++)rect(20+38.75*k,231,2,k%3===0?8:4,'#597073')
    rect(20,216,467,12,'#24313c')
    c.restore()
    // The lower and upper inboard sections store wing lettering and trim.
    rect(1344,654,384,78,ink)
    label(front,1536,710,266,37,cream)
    rect(1355,663,34,60,red);rect(1683,663,34,60,red)
    // Use the circular sidewall decal's unexposed centre for LCD glyphs
    // and mechanical switch markings, sharing mip levels with the livery.
    rect(1344,286,384,94,'#101317')
    for(let n=0;n<10;n++) label(String(n),1365+n*38,353,31,54,'#ffffff',false,1)
    for(let x=1344;x<1728;x+=5)rect(x,367,3,11,'#26272b')
    for(let k=0;k<6;k++) {
      const x=k<3?1247:1825, y=432+80*(k%3)
      rect(x-26,y-25,52,51,'#17191d')
      label(['P','N','R','+','−','B'][k],x,y+11,23,27,cream,false,1)
    }
    const map=new T.CanvasTexture(canvas)
    map.colorSpace=T.SRGBColorSpace;map.anisotropy=4
    return map
  }

  // Flatten static parts into one indexed buffer per surface finish and detail level.
  class Builder {
    constructor(level) {
      this.level=level
      this.high=level===0; this.near=level<2
      this.layers={}
      this.marker=0
    }
    layer(key = 'body') {
      if (this.level===2 && key!=='led') key='body'
      if (this.level===1 && key==='metal') key='carbon'
      return this.layers[key] ||= {p:[],uv:[],c:[],idx:[]}
    }
    vertex(layer,color,[x,y,z,u,v,k=1]) {
      if(u===undefined) {
        u=color===PAINT?1552:color===ACCENT?1584:color===CAMERA?1648:1616;v=1824
      }
      const col=rgb(color<0?white:color)
      layer.p.push(x,y,z);layer.uv.push(this.marker+u/2048,1-v/2048)
      layer.c.push(col.r*k,col.g*k,col.b*k)
    }
    grid(key,col,nu,nv,sample) {
      const g=this.layer(key), start=g.p.length/3
      for(let j=0;j<=nv;j++) for(let i=0;i<=nu;i++) {
        this.vertex(g,col,sample(i/nu,j/nv,i,j))
        if(i&&j) {
          const a=start+j*(nu+1)+i,b=a-1,c=a-(nu+1),d=c-1
          g.idx.push(d,b,a,d,a,c)
        }
      }
    }
    primitive(key,col,geometry) {
      const g=this.layer(key),start=g.p.length/3, p=geometry.attributes.position.array
      for(let i=0;i<p.length;i+=3) this.vertex(g,col,[p[i],p[i+1],p[i+2]])
      for(const j of geometry.index.array) g.idx.push(j+start)
    }
    box(key,col,x,y,z,w,h,d,rx=0,ry=0,rz=0) {
      const geo=new T.BoxGeometry(w,h,d)
      if(rx)geo.rotateX(rx)
      if(ry)geo.rotateY(ry)
      if(rz)geo.rotateZ(rz)
      this.primitive(key,col,geo.translate(x,y,z))
    }
    oval(key,col,x,y,z,w,h,d,rx=0,ry=0,rz=0) {
      const large=this.high && Math.max(w,h,d)>.042
      const geo=new T.SphereGeometry(1,large?20:10,large?12:6).scale(w,h,d)
      if(rx)geo.rotateX(rx)
      if(ry)geo.rotateY(ry)
      if(rz)geo.rotateZ(rz)
      this.primitive(key,col,geo.translate(x,y,z))
    }
    rod(key,col,a,b,r,ratio=1,n=8) {
      const start=new V(...a),end=new V(...b),axis=end.clone().sub(start)
      const g=new T.CylinderGeometry(r*ratio,r,axis.length(),n)
      const q=new T.Quaternion().setFromUnitVectors(new V(0,1,0),axis.normalize())
      this.primitive(key,col,g.applyQuaternion(q).translate(...start.lerp(end,.5).toArray()))
    }
    tube(key,col,points,r,n) {
      const path=new T.CatmullRomCurve3(points.map(v=>new V(...v)))
      this.primitive(key,col,new T.TubeGeometry(path,n,r,this.high?9:5))
    }
    // Sections [z, lateral centre, half width, bottom, top, lateral slope].
    loft(key,col,rows,exponent=.6,n=null,paint=null) {
      n ||= this.high?32:this.near?16:8
      this.grid(key,col,n,rows.length-1,(u,v,i,j)=>{
        const [z,x,r,b,t,slope=0]=rows[j],a=u*TAU-PI
        const yf=(1+power(Math.cos(a),exponent))*.5
        const y=b+(t-b)*yf,xx=x+power(Math.sin(a),exponent)*r+slope*(yf-.5)
        const [tx,ty]=paint?paint(xx,y,z,a,yf,r):[]
        return [xx,y,z,tx,ty,.64+.36*Math.min(1,yf*2)]
      })
    }
    build() {
      const out={}
      for(const [key,g] of Object.entries(this.layers)){
        const geo=new T.BufferGeometry()
        geo.setAttribute('position',new T.Float32BufferAttribute(g.p,3))
        geo.setAttribute('uv',new T.Float32BufferAttribute(g.uv,2))
        geo.setAttribute('color',new T.Float32BufferAttribute(g.c,3))
        geo.setIndex(g.idx);geo.computeVertexNormals();geo.computeBoundingSphere()
        out[key]=geo
      }
      return out
    }
  }

  function body(b) {
    const {high,near}=b
    // Narrow flat floor, keel, survival cell and tapered nose.
    b.loft('carbon',black,[
      [-2.24,0,.52,.19,.235],[-2.11,0,.53,.135,.20],[-1.72,0,.54,.068,.151],
      [-1.34,0,.65,.057,.126],[-1.17,0,.853,.056,.112],[-.16,0,.876,.055,.105],
      [.44,0,.864,.056,.12],[.70,0,.805,.06,.184],[.89,0,.29,.064,.245],
      [1.23,0,.186,.088,.21],[1.29,0,.001,.16,.165]
    ],.25,near?16:8)
    b.loft('body',PAINT,[
      [-2.24,0,.04,.325,.42],[-1.92,0,.16,.19,.5],[-1.5,0,.25,.13,.52],
      [-.7,0,.364,.09,.60],[-.25,0,.38,.09,.73],[.35,0,.355,.10,.623],
      [.78,0,.298,.125,.665],[1.15,0,.206,.185,.48],[1.69,0,.114,.32,.42],
      [1.71,0,.04,.35,.39]
    ],.56)
    b.marker=16
    b.loft('body',white,[
      [.58,0,.28,.55,.66],[.645,0,.31,.49,.711],[.73,0,.308,.45,.75],
      [.84,0,.296,.418,.763],[.97,0,.286,.36,.751],[1.12,0,.266,.312,.715],
      [1.31,0,.226,.286,.66],[1.62,0,.188,.244,.56],[1.91,0,.166,.211,.47],
      [2.16,0,.15,.175,.397],[2.4,0,.131,.146,.328],[2.58,0,.112,.132,.277],
      [2.69,0,.099,.126,.226],[2.735,0,.082,.125,.183],[2.76,0,.057,.127,.147],
      [2.765,0,.01,.133,.141]
    ],.65,high?40:near?20:8,(x,y,z,a,h,w)=>[1280+252*clamp((x/w+1)*.5)*2-252,1031+1007*clamp((z-.67)/2.08)])
    if(near) {
      b.loft('carbon',black,[
        [1.03,0,.244,.22,.33],[1.29,0,.212,.19,.319],[1.69,0,.162,.177,.281],
        [2.18,0,.136,.117,.233],[2.62,0,.092,.09,.171],[2.748,0,.036,.11,.146]
      ],.59,16)
    }
    for(const s of [-1,1]) {
      b.marker=14
      // Undercut sidepods and overhanging inlet lips.
      b.loft('carbon',carbon,[
        [-1.63,.214*s,.115,.101,.241],[-1.30,.302*s,.158,.088,.292],
        [-.92,.338*s,.19,.092,.352,.061*s],[-.54,.35*s,.229,.091,.396,.114*s],
        [-.12,.351*s,.282,.095,.432,.133*s],[.24,.362*s,.259,.102,.491,.146*s],
        [.397,.36*s,.206,.103,.497,.103*s],[.53,.34*s,.135,.116,.380,.04*s],
        [.707,.288*s,.057,.14,.263]
      ],.59,near?16:8)
      const pod=[
        [-1.703,.20,.024,.171,.228],[-1.55,.244,.143,.133,.269],[-1.32,.294,.198,.126,.335],
        [-1.112,.36,.241,.13,.425,.073],[-.87,.425,.277,.157,.532,.114],
        [-.66,.47,.29,.175,.601,.115],[-.421,.48,.304,.196,.667,.121],
        [-.21,.48,.311,.224,.706,.125],[.04,.473,.307,.254,.723,.146],
        [.238,.478,.305,.296,.714,.15],[.362,.518,.27,.357,.698,.103],
        [.43,.535,.248,.437,.685,.071],[.45,.544,.226,.508,.671,.052],
        [.452,.548,.168,.58,.602,.052]
      ].map(([z,x,r,l,h,k=0])=>[z,s*x,r,l,h,s*k])
      b.loft('body',white,pod,.65,high?36:near?20:8,(x,y,z,a,h,w)=>{
        const t=clamp((z+1.19)/1.63)
        return [6+1012*(s>0?1-t:t),5+246*clamp((s*a-.50)/2.22)]
      })
      b.loft('carbon',black,[
        [.405,.55*s,.234,.448,.662,.048*s],[.452,.55*s,.242,.475,.654,.045*s],
        [.488,.54*s,.213,.504,.656,.075*s],[.502,.54*s,.19,.532,.642,.10*s],
        [.504,.54*s,.11,.57,.601,.05*s]
      ],.51,near?20:8)
      b.loft('body',PAINT,[
        [.23,.567*s,.216,.642,.70],[.38,.564*s,.247,.646,.695],
        [.486,.562*s,.247,.638,.675],[.575,.551*s,.221,.634,.651],
        [.617,.521*s,.144,.632,.64]
      ],.59,near?20:8)
      if(!near) continue
      for(let k=0;k<3;k++) b.rod('carbon',rim,[(.4+k*.14)*s,.515,.48],[(.443+k*.14)*s,.645,.499],.005)
      b.marker=0
      b.tube('carbon',black,[[s*.35,.116,.77],[s*.764,.135,.60],[s*.87,.111,.48],[s*.867,.106,.17],[s*.852,.096,-.84],[s*.847,.096,-1.12]],.018,15)
      for(let k=0;k<3;k++){
        b.loft('carbon',carbon,[
          [.008,s*(.74+k*.066),.009,.08,.122],[.362,s*(.67+k*.077),.009,.073,.17+k*.02],
          [.618,s*(.59+k*.089),.008,.111,.255+k*.044],[.712,s*(.54+k*.10),.005,.146,.245+k*.04]
        ],.37,8)
      }
      if(high){
        for(let k=0;k<4;k++) b.box('carbon',black,(.818-k*.006)*s,.128,-.665-k*.112,.115,.012,.088,-.224,s*.433)
        b.marker=14
        // Louvres sit on the descending surface of the radiator shoulders.
        // Evaluate that surface on the same cross-sections for a flush fit.
        for(let k=0;k<9;k++) {
          const z=-.063-k*.064
          function slot(u,v) {
            const a=(u-.5)*.99, axial=z+.017*Math.sin(v*PI)+.018*a-.026*v
            const j=pod.findIndex(row=>row[0]>=axial),r=pod[j-1]
            const [_,centre,w,lo,hi,bias]=r.map((x,m)=>T.MathUtils.lerp(x,pod[j][m],(axial-r[0])/(pod[j][0]-r[0])))
            const h=.5+.5*power(Math.cos(a),.65)
            return [centre+s*power(Math.sin(a),.65)*w+bias*(h-.5),lo+(hi-lo)*h+.006,axial]
          }
          b.grid('carbon',black,12,3,slot)
          b.grid('carbon',rim,12,2,(u,v)=>{
            const [x,y,w]=slot(u,.7+v*.3)
            return [x,y+.008*Math.sin(u*PI)*(1-v),w-.012*v]
          })
        }
        b.marker=0
        // The little fences on the floor lead into the rear-tyre wake.
        for(let k=0;k<3;k++)b.loft('carbon',carbon,[
          [-1.19,s*(.694+.058*k),.004,.093,.168],[-1.053,s*(.701+.074*k),.005,.095,.152],
          [-.89,s*(.765+.059*k),.004,.095,.128],[-.735,s*(.795+.051*k),.002,.095,.104]
        ],.5,6)
        // Flush quick-release fasteners along the monocoque.
        for(const [x,y,z] of [[.212,.7,.763],[.178,.668,1.1],[.155,.59,1.388],[.126,.467,1.807]])
          b.oval('metal',alloy,x*s,y,z,.011,.008,.011)
      }
    }
    b.marker=15
    // Power unit cover and central fin behind the air intake.
    b.loft('body',white,[
      [-2.13,0,.03,.326,.54],[-1.97,0,.075,.305,.635],[-1.68,0,.14,.256,.739],
      [-1.33,0,.212,.218,.842],[-1.02,0,.28,.258,.965],[-.786,0,.299,.293,1.042],
      [-.536,0,.31,.392,1.118],[-.366,0,.297,.507,1.147],[-.235,0,.273,.643,1.151],
      [-.16,0,.239,.724,1.133],[-.134,0,.161,.888,1.07],[-.125,0,.09,.906,.97]
    ],.93,high?40:near?18:8,(x,y,z,a,h,w)=>{
      const t=clamp((z+1.89)/1.67)
      return [6+1012*(a>0?1-t:t),260+248*clamp((1-h)*1.35)]
    })
    b.loft('body',PAINT,[
      [-1.88,0,.009,.53,.734],[-1.793,0,.01,.539,.861],[-1.14,0,.016,.678,.99],
      [-.64,0,.021,.741,1.095],[-.357,0,.031,.773,1.144]
    ],.19,8)
    b.marker=0
    if(near) {
      b.loft('carbon',carbon,[
        [-.32,0,.196,.917,1.143],[-.153,0,.205,.938,1.169],[-.103,0,.182,.954,1.167],
        [-.083,0,.146,.982,1.154],[-.082,0,.133,1.003,1.111]
      ],.72,24)
      b.oval('carbon',0x050509,0,1.062,-.083,.165,.085,.014)
      b.box('carbon',rim,0,1.066,-.067,.011,.173,.012)
      // Fair the overhead camera into a damped carbon housing. The three
      // exposed lenses face in different directions on the gantry.
      b.loft('carbon',black,[[-.34,0,.016,1.139,1.202],[-.28,0,.028,1.14,1.21],[-.213,0,.011,1.14,1.189]],.5,8)
      b.rod('carbon',rim,[-.124,1.202,-.282],[.124,1.202,-.282],.024,1,14)
      for(const side of [-1,1]){
        b.rod('body',CAMERA,[.023*side,1.202,-.282],[.114*side,1.202,-.282],.025,1,14)
        b.rod('carbon',black,[.124*side,1.202,-.282],[.129*side,1.202,-.282],.02,.82,12)
        b.rod('metal',0x19242c,[.129*side,1.202,-.282],[.131*side,1.202,-.282],.011,1,12)
        b.rod('carbon',black,[0,1.202,-.282],[0,1.202,-.282+side*.035],.018,1,12)
        b.rod('metal',0x1a2331,[0,1.202,-.282+side*.035],[0,1.202,-.282+side*.038],.011,1,12)
      }
    }
  }

  function raceHelmet(b) {
    const a=b.high?60:20, h=b.high?30:12
    b.grid('helmet',white,a,h,(u,v)=>{
      const theta=(u-.5)*TAU, phi=v*PI
      const f=Math.sin(phi),co=Math.cos(theta)
      const extension=Math.max(0,co)*.022*clamp((v-.5)*8)
      return [.153*f*Math.sin(theta),.89+.176*Math.cos(phi),.115+co*.18*f+extension,
              1540+504*u,1539+249*v,.53+.47*clamp((.87-v)*3)]
    })
    // Wraparound iridescent visor and moulded chin bar.
    for(let pass=0;pass<2;pass++){
      b.grid('helmet',pass?0x175571:black,b.high?32:12,5,(u,v)=>{
        const angle=(u-.5)*(pass?2.88:3.12),co=Math.cos(angle),sx=Math.sin(angle)
        const cy=.891+co*.018, y=cy+(v-.5)*(pass?.072:.089)*(.6+.4*co)
        const r=Math.sqrt(1-Math.pow((y-.89)/.176,2))+.024+pass*.012
        return [sx*.153*r,y,.115+co*.18*r,undefined,undefined,.26+Math.pow(v,3)*1.6]
      })
    }
    if (!b.high)return
    for(const s of [-1,1]){
      b.rod('helmet',rim,[.149*s,.896,.143],[.16*s,.896,.143],.019,1,16)
      b.rod('helmet',alloy,[.16*s,.896,.143],[.163*s,.896,.143],.008,1,6)
      b.tube('helmet',inkLid,[[s*.024,.84,.301],[s*.063,.84,.29],[s*.091,.85,.268]],.005,8)
      b.oval('helmet',black,s*.049,1.049,.151,.017,.012,.036,.16)
      b.oval('helmet',inkLid,s*.063,.987,.238,.027,.007,.02,.72)
    }
    b.oval('helmet',0x0d1219,0,.827,.298,.035,.014,.009)
    for(let i=-2;i<=2;i++)b.box('helmet',rim,i*.009,.827,.31,.003,.022,.003)
  }
  const inkLid=0x17181b

  function drivingArm(b,s) {
    const key='steering'
    // Side-to-side weight transfer is applied to this continuous forearm by
    // the vertex shader. The knuckles stay locked to the rotating grip.
    const arm=[
      // depth, offset, radius, lower and upper limits, fold rotation
      [.172,.161,.054,.507,.618,0],[.219,.162,.057,.535,.657,.001],
      [.26,.166,.056,.563,.674,.003],[.299,.172,.054,.585,.688,.007],
      [.316,.176,.056,.588,.7,.009],[.323,.177,.052,.602,.698,.01],
      [.331,.178,.055,.602,.711,.009],[.344,.179,.052,.61,.709,.005],
      [.357,.177,.051,.618,.72,.001],[.367,.176,.052,.624,.721,-.003],
      [.375,.175,.047,.628,.722,-.004],[.382,.174,.046,.636,.724,-.004],
      [.396,.171,.043,.646,.734,0]
    ]
    b.grid(key,PAINT,32,arm.length-1,(u,v,i,j)=>{
      const [z,x,r,lo,hi,bias]=arm[j],a=TAU*u-PI
      const fold=.003*Math.cos(5*a+v*4)+.0015*Math.sin(8*a-v*3)
      const t=(Math.cos(a)+1)*.5
      return [s*(x+(r+fold)*Math.sin(a)),lo+(hi-lo)*t+fold*Math.cos(a),z+bias*Math.sin(a),undefined,undefined,
        (.38+.49*t)*([5,7,10].includes(j)?.71:1)]
    })
    // One connected gauntlet, palm and back of hand. A slight diagonal bias
    // across the base of the fingers follows the sloping knuckle line.
    const palm=[
      [.369,.176,.042,.637,.711,0],[.376,.175,.053,.625,.729,.001],
      [.382,.174,.052,.632,.731,.001],[.39,.173,.048,.639,.732,0],
      [.395,.172,.048,.641,.734,0],[.402,.171,.045,.647,.735,-.002],
      [.408,.171,.045,.651,.741,-.003],[.415,.17,.043,.656,.744,-.003],
      [.423,.169,.044,.659,.75,-.004],[.43,.168,.04,.666,.75,-.004],
      [.438,.167,.036,.671,.752,-.003],[.452,.166,.036,.679,.763,-.003],
      [.464,.166,.038,.682,.773,0],[.478,.165,.04,.69,.787,.002],
      [.49,.164,.04,.695,.795,.003],[.501,.164,.037,.701,.802,.004],
      [.514,.165,.035,.705,.804,.006],[.525,.168,.028,.706,.805,.006],
      [.536,.173,.023,.71,.803,.006],[.547,.177,.017,.714,.797,.005],
      [.555,.18,.009,.721,.789,.005],[.56,.18,.002,.72,.782,.005]
    ]
    b.grid(key,white,40,palm.length-1,(u,v,i,j)=>{
      const [z,x,r,lo,hi,bias]=palm[j],a=TAU*(u-.5)-.25
      const q=power(Math.cos(a),.87),h=(q+1)*.5
      const knuckle=Math.cos(9*PI*h)*clamp((z-.47)*22)
      const ripple=.0014*Math.sin(5*a+v*5)+.0007*Math.sin(8*a+v*5)+.002*knuckle
      const tx=1539+506*(s<0?u:1-u)
      const ty=1796+246*clamp((.529-z)/.157)
      const fold=[3,5,7,9].includes(j)?.79:1
      return [s*(x+(r+ripple)*power(Math.sin(a),.85)+q*bias),lo+(hi-lo)*h+ripple*q,
        z,tx,ty,(.52+.46*h)*fold]
    })

    // Tapered finger segments built on the local tangent. The inner curve
    // flattens against the grip and the outer seam follows each bend.
    function finger(path,radii,thumb) {
      const curve=new T.CatmullRomCurve3(path.map(p=>new V(...p)))
      const n=18
      const rings=Array.from({length:n+1},(_,j)=>{
        const t=j/n,k=Math.min(path.length-2,Math.floor(t*(path.length-1)))
        const r=radii[k]+(radii[k+1]-radii[k])*(t*(path.length-1)-k)
        const p=curve.getPoint(t),dir=curve.getTangent(t)
        const side=dir.clone().cross(thumb?new V(0,0,1):new V(0,1,0)).normalize()
        const normal=side.clone().cross(dir)
        return [p,side,normal,r]
      })
      const point=(a,j,extra=0)=>{
        const [p,side,normal,r]=rings[j]
        const h=Math.sin(a),w=Math.cos(a),pt=p.clone()
        pt.addScaledVector(side,(r+extra)*power(w,.83))
        pt.addScaledVector(normal,(r*.91+extra)*power(h,.83))
        return [s*pt.x,pt.y,pt.z]
      }
      b.grid(key,thumb?0x282c34:0x2c3038,14,n,(u,v,i,j)=>
        [...point(TAU*u,j),undefined,undefined,.74+.26*Math.sin(v*PI)])
      const seam=(col,angle,d,j0,j1)=>b.grid(key,col,2,j1-j0,(u,v,i,j)=>
        point(angle+d*(u-.5),j+j0,.00037))
      if(thumb) {
        seam(PAINT,-1.91,.43,3,16)
        seam(0xf1ebdd,-1.46,.13,4,15)
      } else {
        seam(PAINT,3.34,.61,2,14)
        seam(0xc4c4b9,2.88,.12,2,12)
      }
    }
    for(let j=0;j<4;j++) {
      const x=.174-.002*j,y=.79-.022*j,r=[.0122,.0124,.0118,.0108][j]
      finger([[x-.003,y,.508],[x+.009,y+.001,.528],[x+.013,y,.548],
        [x+.009,y-.002,.568],[x-.004,y-.004,.581],[x-.021,y-.005,.587],
        [x-.033,y-.006,.581],[x-.038,y-.006,.571],[x-.038,y-.006,.565]],
        [r*.93,r,r,r*.94,r*.9,r*.87,r*.84,r*.67,.0001],false)
    }
    finger([[.158,.705,.476],[.15,.732,.478],[.142,.751,.481],[.135,.766,.49],
      [.13,.778,.505],[.126,.785,.516],[.124,.79,.521],[.123,.792,.526]],
      [.021,.023,.021,.018,.0155,.014,.01,.0002],true)
  }

  function steeringAssembly(b) {
    const key='steering'
    // A shallow machined bezel around a tilted, live-instrument LCD.
    const z=y=>.539-(y-.755)*.14
    b.box(key,carbon,0,.755,.569,.274,.152,.044,-.14)
    b.grid(key,white,1,1,(u,v)=>[(.5-u)*.265,.824-v*.135,.536+.019*v,1346+379*u,368+8*v])
    b.box(key,rim,0,.766,.547,.193,.104,.009,-.14)
    b.box(key,black,0,.766,.543,.19,.101,.009,-.14)
    b.grid(key,white,1,1,(u,v)=>{
      const y=.812-.091*v
      return [(.5-u)*.18,y,z(y)-.004,(2+u)*2048,v*2048]
    })
    b.box(key,black,0,.825,.542,.199,.017,.019)
    for(let j=0;j<15;j++) {
      const x=(7-j)*.0124
      b.rod(key,0x363937,[x,.825,.534],[x,.825,.529],.0056,1,10)
      b.grid(key,white,10,1,(u,v)=>{
        const a=u*TAU,dx=v*Math.cos(a),dy=v*Math.sin(a)
        return [x+.00462*dx,.825+.00462*dy,.5285,(4+(j+.5-.49*dx)/15)*2048,(.5-.49*dy)*2048]
      })
    }
    function rotary(x,y,r,color) {
      const z0=z(y)-.003
      b.rod(key,black,[x,y,z0+.018],[x,y,z0],r*1.35,1,24)
      b.rod(key,color,[x,y,z0],[x,y,z0-.006],r*1.19,.92,24)
      b.rod(key,0x303645,[x,y,z0-.006],[x,y,z0-.022],r,.77,16)
      for(let j=0;j<12;j++) {
        const a=j*PI/6
        b.box(key,j===0?color:0xa3a6b0,x+r*1.21*Math.sin(a),y+r*1.21*Math.cos(a),z0-.003,.0013,.003,.002,0,0,-a)
      }
      // Small knurled ribs catch sunlight at different steering angles.
      for(let j=0;j<9;j++){
        const a=j*TAU/9
        b.box(key,0x161a20,x+r*.855*Math.sin(a),y+r*.855*Math.cos(a),z0-.014,.0014,.0016,.012,0,0,-a)
      }
      const index=(Math.round(37*x)+1)*PI/6
      b.box(key,creamMark,x+r*.34*Math.sin(index),y+r*.34*Math.cos(index),z0-.022,.0022,r*.72,.002,0,0,-index)
    }
    const creamMark=0xd4d6cd
    const switchColors=[0x60d8c8,0xe84127,0xfde345,0x5b7adc,0xed5824,0x7bd46d]
    for(const s of [-1,1]){
      // Outer handles, shifter paddles, status buttons and coated selector caps.
      b.tube(key,carbon,[[s*.101,.82,.566],[s*.154,.811,.564],[s*.155,.739,.557],[s*.144,.687,.567],[s*.095,.69,.571]],.018,17)
      b.box(key,rim,s*.142,.75,.602,.055,.108,.006,0,s*.16)
      for(let j=0;j<3;j++){
        const x=(.113-j*.002)*s,y=.81-.031*j,z0=z(y)
        b.rod(key,rim,[x,y,z0+.014],[x,y,z0-.008],.012,.87,18)
        const col=switchColors[j+(s>0?3:0)]
        b.rod(key,col,[x,y,z0-.008],[x,y,z0-.014],.008,.9,18)
        b.grid(key,white,18,1,(u,v)=>{
          const dx=Math.cos(u*TAU)*v,dy=Math.sin(u*TAU)*v
          return [x-.00575*dx,y-.00575*dy,z0-.0143,(s>0?1825:1247)+dx*20,432+80*j+dy*20]
        })
      }
      rotary(.102*s,.71,.011,s>0?0xff3368:0x49e2f1)
      for(let j=0;j<2;j++){
        const x=s*.095,y=.81-.088*j,z1=z(y)
        b.rod(key,alloy,[x,y,z1+.005],[x,y,z1-.006],.003,1,6)
      }
      for(const j of [-1,1]){
        const x=.074*s,y=.825+j*.002
        b.rod(key,0x616163,[x,y,.541],[x,y,.537],.002,1,6)
      }
      b.rod(key,0x32373e,[s*.128,.819,.55],[s*.128,.819,.526],.004,1,10)
      b.rod(key,0xbcc0c3,[s*.128,.819,.526],[s*.128,.819,.525],.0023,1,6)
      drivingArm(b,s)
    }
    for(let j=-1;j<=1;j++)rotary(j*.054,.696,.014,[0xf43627,0xffc831,0x369ffa][j+1])
  }

  function cockpit(b) {
    const {high,near}=b
    b.oval('carbon',black,0,.603,.205,.278,.052,.392)
    if(!near) {
      b.oval('body',0xeeece3,0,.881,.12,.15,.167,.179,-.091)
      b.oval('metal',0x1d222c,0,.902,.15,.156,.064,.155,-.05)
      return
    }
    raceHelmet(b)
    for(const s of [-1,1]){
      b.loft('body',PAINT,[
        [-.276,s*.181,.1,.615,.957],[-.19,.19*s,.142,.606,.917],
        [-.053,.236*s,.104,.612,.86],[.101,s*.268,.079,.608,.82],
        [.278,s*.293,.063,.58,.769],[.589,s*.24,.08,.562,.736],[.749,s*.235,.069,.592,.72]
      ],.67,14)
      b.rod('carbon',black,[s*.218,.791,.238],[s*.268,.741,.56],.027)
      // Thin carbon frames with inset live glass. Both sides point inwards
      // towards the eyepoint, so the full aperture is visible from the seat.
      const mz=.747
      b.rod('carbon',black,[.256*s,.711,.563],[.597*s,.842,mz+.068],.017,.63)
      b.rod('carbon',black,[.709*s,.644,.488],[.708*s,.814,mz+.030],.014,.72)
      b.loft('body',PAINT,[
        [mz,s*.654,.124,.804,.884],[mz+.022,s*.654,.134,.80,.887],
        [mz+.083,s*.644,.125,.81,.881],[mz+.115,s*.641,.09,.829,.865],
        [mz+.122,s*.644,.051,.837,.845]
      ],.53,18)
      // Extend the shell around the raked glass at the outer ends.
      b.grid('body',PAINT,32,4,(u,v)=>{
        const a=TAU*u,dx=(.122+.008*v)*power(Math.cos(a),.55)
        return [s*.651+dx,.843+(.039+.003*v)*power(Math.sin(a),.55),
          mz-.013-.18*s*dx+(.058+.18*s*dx)*v]
      })
      b.box('carbon',black,.651*s,.843,mz-.013,.224,.068,.012,0,.18*s)
      b.grid('metal',white,10,4,(u,v)=>{
        const dx=(.5-u)*.215
        const base=s>0?6:8
        return [s*.651+dx,.8735-.061*v,mz-.024-s*dx*.18+dx*dx*.06,(base+u)*2048,v*2048]
      })
      if(high) {
        b.rod('carbon',rim,[.511*s,.893,mz+.022],[.783*s,.893,mz+.019],.008)
        b.rod('carbon',rim,[.782*s,.893,mz+.02],[.767*s,.842,mz+.02],.007)
        b.rod('carbon',rim,[.511*s,.893,mz+.02],[.54*s,.842,mz+.02],.007)
      }
    }
    // Protective halo clears the camera sight line.
    const rail=[[-.276,.795,-.069],[-.287,.956,-.036],[-.294,1.015,.048],[-.308,1.043,.221],[-.291,1.039,.424],[-.238,1.01,.551],[-.116,.978,.656],[0,.965,.688]]
    const path=rail.concat(rail.slice(0,-1).reverse().map(([x,y,z])=>[-x,y,z]))
    b.tube('carbon',carbon,path,.027,high?54:22)
    b.tube('carbon',black,[[0,.691,.812],[0,.804,.757],[0,.935,.70],[0,.966,.672]],.023,9)
    if(!high) return
    // Moulded inner tub and lateral padding, seen from the driver's eye.
    b.loft('carbon',0x0e1013,[
      [.201,0,.228,.515,.683],[.311,0,.249,.523,.675],
      [.535,0,.24,.534,.655],[.633,0,.22,.541,.684]
    ],.24,20)
    for (const s of [-1,1]){
      b.tube('carbon',carbon,[[s*.21,.743,.22],[s*.235,.744,.334],[s*.216,.744,.536],[s*.18,.735,.641]],.038,18)
      b.tube('carbon',rim,[[s*.184,.764,.238],[s*.213,.767,.356],[s*.195,.769,.521],[s*.169,.761,.636]],.002,12)
      // Trim, retention hooks and lashings around the cockpit padding.
      b.tube('carbon',0x242930,[[s*.22,.79,.244],[s*.242,.782,.356],[s*.24,.774,.429],[s*.209,.766,.556],[s*.198,.747,.63]],.0035,13)
      for(const [x,y,z] of [[.229,.781,.335],[.224,.781,.429],[.207,.78,.558]]) {
        b.rod('carbon',black,[s*x,y-.009,z],[s*x,y+.001,z],.01,.84,12)
        b.rod('metal',rim,[s*x,y+.001,z],[s*x,y+.002,z],.007,.86,14)
        b.rod('metal',alloy,[s*x,y+.002,z],[s*x,y+.003,z],.004,.94,6)
        b.rod('carbon',black,[s*x,y+.003,z],[s*x,y+.0035,z],.002,.9,6)
      }
      b.tube('carbon',black,[[s*.224,.74,.48],[s*.25,.757,.508],[s*.272,.77,.545],[s*.287,.766,.59]],.006,13)
      b.rod('metal',0x747375,[s*.253,.737,.565],[s*.277,.746,.576],.018,.81,10)
      b.rod('carbon',black,[s*.277,.746,.576],[s*.284,.749,.58],.012,.92,10)
    }
    b.tube('body',PAINT,path.map(([x,y,z])=>[x,y+.026,z]),.006,48)
    b.rod('body',ACCENT,[-.027,.992,.684],[.027,.992,.684],.006)
    // Bolt flange at the base of the halo and the forward facing sensor.
    b.loft('carbon',black,[[.699,0,.018,.728,.816],[.737,0,.033,.714,.806],[.817,0,.038,.691,.76],[.853,0,.021,.709,.744]],.6,10)
    b.rod('carbon',0x22262a,[0,.938,.717],[0,.938,.68],.012,1,12)
    b.rod('metal',0x253950,[0,.938,.68],[0,.938,.679],.009,.93,12)
    steeringAssembly(b)
    for(const [z,h] of [[.938,.123],[1.065,.094],[1.174,.116]]) {
      const y=.755-(z-.925)*.189
      b.rod('metal',rim,[0,y,z],[0,y+h,z-.021],.004,.65)
    }
  }

  function aero(b) {
    const {high,near}=b
    // 2026 front wing. One fixed mainplane and independently hinged slats.
    // UV motion groups 12 and 13 follow the active-aero linkage in Metal.
    for(let flap=0;flap<3;flap++) {
      b.marker=flap?11+flap:0
      function front(u,v) {
        const x=(u-.5)*1.766, t=Math.abs(x)/.883, guard=clamp((t-.86)*7.1)
        const arch=.044*Math.sin(t*PI)+.046*guard
        const root=clamp(t*3.8),crown=Math.sin(v*PI)
        const y=[.073,.134,.193][flap]+arch*(.49+root*.51)+(.038+.022*flap)*(1-v)+(.031-.007*flap)*crown
        const z=[2.653,2.512,2.399][flap]+[.307,.192,.16][flap]*v-.14*t*t+.052*guard
        return [x,y,z]
      }
      const col=flap===2?PAINT:flap===1?ACCENT:black
      b.grid(flap===2?'body':'carbon',col,near?36:14,high?6:3,(u,v)=>front(u,v))
      if(near){
        for(const side of [-1,1]){
          if(flap===1)b.grid('carbon',white,14,6,(u,v)=>{
            const [x,y,z]=front(.5+side*.261+(.5-u)*.316,v)
            return [x,y+.0035,z,1346+379*u,657+72*v]
          })
          if(high){
            const curve=Array.from({length:18},(_,k)=>front(.5+side*k/34,1))
            b.tube('carbon',flap===2?black:rim,curve,.0048,18)
          }
        }
        b.grid('carbon',carbon,36,3,(u,v)=>{
          const [x,y,z]=front(u,v)
          return [x,y-.012,z-.003]
        })
      }
    }
    b.marker=0
    // Separate the painted outer shell from its unpainted carbon inner
    // laminate so the graphics never show through reversed on the inside.
    function endplate(side,rows,exponent,paint){
      const segments=near?9:4
      for(const outside of [false,true]){
        const sample=(u,j)=>{
          const [z,centre,w,lo,hi]=rows[j],a=PI*u
          const h=.5+.5*power(Math.cos(a),exponent)
          const x=centre+side*(outside?1:-1)*w*power(Math.sin(a),exponent)
          const y=lo+(hi-lo)*h
          const [tx,ty]=outside?paint(y,z):[]
          return [x,y,z,tx,ty,.69+.31*clamp(h*2)]
        }
        b.grid(outside?'body':'carbon',outside?white:carbon,segments,rows.length-1,
          (u,v,i,j)=>sample(u,j))
        for(const j of [0,rows.length-1])b.grid('carbon',carbon,segments,1,(u,v)=>{
          const [x,y,z]=sample(u,j)
          return [v?x:rows[j][1],y,z]
        })
      }
    }
    for(const s of [-1,1]) {
      endplate(s,[
        [2.216,s*.882,.016,.049,.156],[2.288,s*.882,.023,.057,.298],
        [2.524,s*.882,.021,.069,.321],[2.707,s*.882,.019,.061,.219],
        [2.81,s*.882,.018,.049,.159],[2.836,s*.882,.017,.051,.091]
      ],.28,(y,z)=>[1792+491*clamp((2.645-z)/.407)*s-245.5*s,1032+490*clamp((.307-y)/.24)])
      if(near) {
        b.grid('carbon',carbon,14,3,(u,v)=>{
          const z=2.235+u*.56
          return [s*(.826+v*.073),.059+.029*(1-u)**2+.006*Math.sin(v*PI),z]
        })
        for(const x of [.34,.64,.86]) b.rod('carbon',black,[s*x,.102,2.716-.15*x*x],[s*x,.260,2.458-.15*x*x],.007)
        for(const [x,z,h] of [[.39,2.531,.087],[.442,2.548,.101],[.50,2.558,.11]]) b.box('carbon',black,x*s,h,z,.014,.091,.417,.08,.104*s)
      }
    }
    // Three distinct rear profiles, complete with lower surfaces, hinge
    // blocks and end caps. The beam wing has been deleted for 2026.
    // Reference pivots use the final wheelbase, after the 100 mm tail shift.
    for(let k=0;k<2;k++) {
      b.marker=10+k
      const profile=(u,v,inner=false)=>{
        const x=(u-.5)*1.134,tip=Math.pow(Math.abs(x)/.567,4)
        const y=.837+k*.110+.105*(1.-v)+.013*tip-.012*Math.sin(v*PI)
        const z=-2.412-.102*k-.109*(1.-v)+.011*(inner?1:0)
        return [x,y+(inner?.006:0),z]
      }
      for(const inner of [false,true])b.grid(inner?'carbon':'body',white,near?32:8,near?6:3,(u,v)=>{
        const [x,y,z]=profile(u,v,inner)
        const row=(1-k+v)*.5
        return inner?[x,y,z,10+1004*u,774+142*row]:
          [x,y,z,9+1006*(1-u),518+243*row,1-.13*row]
      })
      if(near)for(const edge of [0,1])b.grid('carbon',black,32,1,(u,v)=>profile(u,edge,v))
      for(const s of [-1,1]) {
        if(high)b.rod('metal',alloy,[.549*s,.841+k*.11,-2.411-k*.102],[.577*s,.841+k*.11,-2.411-k*.102],.007)
      }
    }
    b.marker=0
    b.grid('body',white,near?32:8,near?8:3,(u,v)=>{
      const x=(u-.5)*1.155,t=Math.pow(Math.abs(x)/.5775,4)
      return [x,.826-.022*v-.022*Math.sin(v*PI)+t*.014,-2.414+v*.281,7+1010*u,927+91*(1-v)]
    })
    if(near){
      b.grid('carbon',carbon,32,6,(u,v)=>{
        const x=(u-.5)*1.155,t=Math.pow(Math.abs(x)/.5775,4)
        return [x,.808-.022*v-.022*Math.sin(v*PI)+t*.014,-2.414+v*.281]
      })
      for(const s of [-1,1]){
        b.rod('carbon',rim,[.566*s,.837,-2.411],[.566*s,.947,-2.513],.009)
        b.rod('metal',alloy,[.566*s,.947,-2.513],[.566*s,.987,-2.393],.005)
      }
    }
    b.box('carbon',carbon,0,.85,-2.262,.04,.245,.076,.434)
    b.box('body',PAINT,0,.955,-2.235,.084,.056,.284,-.27)
    for(const s of [-1,1]) {
      b.loft('carbon',black,[
        [-2.33,s*.125,.008,.677,.798],[-2.26,s*.122,.012,.344,.81],
        [-2.19,s*.102,.016,.273,.79],[-2.13,s*.095,.013,.295,.65],[-2.08,s*.11,.008,.383,.467]
      ],.29,8)
      endplate(s,[
        [-2.634,s*.573,.013,.615,.974],[-2.61,s*.573,.016,.587,1.053],[-2.45,s*.575,.018,.563,1.051],
        [-2.291,s*.575,.019,.56,1.031],[-2.124,s*.577,.018,.595,.883],[-2.11,s*.575,.014,.665,.807]
      ],.31,(y,z)=>[1792+489*clamp((-2.162-z)/.452)*s-244.5*s,1031+488*clamp((1.041-y)/.454)])
      if(near) {
        b.tube('body',PAINT,[[s*.57,1.048,-2.616],[s*.573,1.046,-2.441],[s*.577,1.026,-2.298],[s*.577,.974,-2.227]],.012,10)
        b.tube('carbon',carbon,[[s*.561,1.044,-2.592],[s*.564,.943,-2.535],[s*.544,.821,-2.421],[s*.506,.806,-2.307]],.012,12)
        b.box('carbon',rim,s*.573,.763,-2.638,.028,.236,.013)
        for(let j=0;j<8;j++) b.box('led',white,s*.573,.67+j*.027,-2.646,.017,.019,.009)
        for(let j=0;j<3;j++) b.box('carbon',rim,s*.598,.606+j*.034,-2.189,.013,.01,.143,-.438)
        b.rod('metal',alloy,[s*.021,.949,-2.392],[s*.021,.998,-2.566],.008)
        if(high){
          for(const x of [.068,.49,.547]){
            b.rod('metal',rim,[s*x,.93,-2.486],[s*x,.93,-2.553],.011,.78,10)
            b.rod('metal',alloy,[s*x,.93,-2.55],[s*x,.93,-2.556],.005,.9,6)
          }
        }
      }
      // Upper and lower wishbone pairs with exposed steering links.
      for(const front of [false,true]){
        const z=front?1.84:-1.76,x=(front?.689:.59)*s, root=front?.09:.062
        for(const h of [.246,.458]){
          b.rod('carbon',carbon,[root*s,h*(front?.84:1),z+(front?.12:.278)],[x,h-.031,z],.024,1,near?7:4)
          b.rod('carbon',carbon,[root*s,h+.008,z-.37],[x,h-.031,z],.021,1,near?7:4)
        }
        if(near) {
          b.rod('carbon',carbon,[.12*s,.267,z-.176],[x,.473,z],.014)
          b.rod('carbon',black,[.086*s,.344,z+.179],[x,.372,z+.159],.015)
          b.rod('metal',rim,[0,.35,z],[x,.35,z],.027)
          b.box('carbon',carbon,x,.364,z,.049,.269,.217)
        }
      }
    }
    b.loft('carbon',black,[
      [-2.52,0,.069,.201,.415],[-2.469,0,.075,.188,.434],
      [-2.29,0,.113,.167,.446],[-2.17,0,.139,.15,.465],[-2.04,0,.165,.144,.451]
    ],.45,16)
    b.box('carbon',rim,0,.319,-2.515,.131,.197,.037)
    if(near) {
      // Diffuser strakes, heat-shield lip, exhaust and rain light.
      const pipe=[[-2.071,.489,.079,.61],[-2.304,.503,.077,.77],[-2.392,.517,.074,.97],
        [-2.449,.521,.074,.67],[-2.48,.523,.074,1.14],[-2.49,.524,.072,1.48],
        [-2.492,.524,.069,1.32],[-2.491,.524,.067,.56],[-2.465,.522,.067,.14],[-2.385,.516,.066,.028]]
      b.grid('metal',0x89745e,high?40:20,pipe.length-1,(u,v,i,j)=>{
        const [z,h,r,k]=pipe[j]
        return [r*Math.cos(u*TAU),h+r*Math.sin(u*TAU),z,undefined,undefined,k]
      })
      b.rod('carbon',0x050507,[0,.514,-2.383],[0,.516,-2.387],.068,1,20)
      if(high)for(const [z,y,col] of [[-2.39,.517,0x796c50],[-2.419,.519,0x535264],[-2.452,.522,0x796859]]){
        b.grid('metal',col,32,1,(u,v)=>[.075*Math.cos(u*TAU),y+.075*Math.sin(u*TAU),z+v*.007])
      }
      b.grid('carbon',carbon,32,8,(u,v)=>{
        const x=(u-.5)*1.097, t=Math.abs(x)/.5485
        return [x,.274-.126*v+.079*t**5+.019*Math.cos(x*16),-2.447+.569*v+.176*t**4,undefined,undefined,.22+.57*t]
      })
      for(let k=-4;k<=4;k++){
        const x=k*.13,t=Math.abs(k)/4
        b.loft('carbon',carbon,[
          [-2.454+.166*t**4,x,.005,.115+.03*t,.274+.078*t**5+.017*Math.cos(x*16)],
          [-2.37+.126*t**4,x*.992,.006,.071,.267+.061*t**5],
          [-2.18,x*.931,.008,.062,.249],[-1.93,x*.843,.007,.059,.162],[-1.67,x*.789,.005,.08,.122]
        ],.27,8)
      }
      for(const s of [-1,1]){
        b.rod('metal',0x545965,[s*.139,.388,-2.26],[s*.53,.395,-2.006],.014,.96)
        b.rod('metal',0x413a37,[s*.079,.436,-2.404],[s*.134,.436,-2.458],.022,.86,16)
        b.rod('carbon',black,[s*.134,.436,-2.456],[s*.134,.436,-2.462],.015,.95,16)
        b.tube('carbon',rim,[[s*.087,.316,-2.431],[s*.334,.314,-2.425],[s*.49,.371,-2.329],[s*.549,.412,-2.242]],.007,16)
      }
      b.box('carbon',0x16080a,0,.32,-2.54,.112,.175,.011)
      if(high)for(const s of [-1,1]) {
        b.rod('carbon',carbon,[s*.058,.40,-2.54],[s*.058,.24,-2.54],.007)
        for(const y of [.396,.243])b.rod('metal',alloy,[s*.052,y,-2.543],[s*.052,y,-2.547],.004,1,6)
        b.tube('metal',0x5d5b56,[[s*.115,.409,-2.366],[s*.216,.421,-2.293],[s*.349,.446,-2.228],[s*.506,.417,-2.089]],.009,11)
        b.tube('carbon',0x151b21,[[s*.123,.308,-2.401],[s*.221,.323,-2.38],[s*.398,.339,-2.306],[s*.527,.391,-2.177]],.012,11)
      }
      for(let x=-1;x<=1;x++) for(let y=-2;y<=2;y++)
        b.rod('led',white,[.033*x,.32+.032*y,-2.546],[.033*x,.32+.032*y,-2.554],.013,.94,8)
    } else b.box('led',white,0,.32,-2.545,.124,.181,.014)
  }

  function tyreGeometry(level,rear) {
    const b=new Builder(level), w=rear?.185:.14
    const segments=level===0?72:level===1?32:16
    const tread=level===0?[
      [-w+.016,.332],[-w+.020,.344],[-w+.036,.354],[-w+.049,.358],[-w+.067,.359],
      [0,.36],[w-.067,.359],[w-.049,.358],[w-.036,.354],[w-.020,.344],[w-.016,.332]
    ]:[[-w+.016,.332],[-w+.036,.357],[w-.036,.357],[w-.016,.332]]
    b.grid('rubber',white,segments,tread.length-1,(u,v,i,j)=>{
      const [x,r]=tread[j]
      return [x,r*Math.cos(u*TAU),r*Math.sin(u*TAU),5+1014*v,1031+1009*u]
    })
    for(const d of [-1,1]) {
      const profile=level===0?[
        [w-.01,.219],[w-.006,.236],[w,.255],[w,.280],[w-.004,.307],[w-.011,.324],[w-.016,.332]
      ]:[[w-.01,.219],[w,.276],[w-.016,.332]]
      b.grid('rubber',white,segments,profile.length-1,(u,v,i,j)=>{
        const [x,r]=profile[j],y=r*Math.cos(u*TAU),z=r*Math.sin(u*TAU)
        return [x*d,y,z,1536-z*1514*d,512-y*1514]
      })
    }
    function axle(key,col,x1,x2,r,ratio=1,count=segments){
      b.rod(key,col,[x1,0,0],[x2,0,0],r,ratio,count)
    }
    axle('rubber',black,-w+.009,w-(level===0?.047:.018),.231)
    if(level<2) {
      function hoop(key,col,x,r1,r2) {
        b.grid(key,col,segments,1,(u,v)=>{
          const r=r1+(r2-r1)*v
          return [x,Math.cos(u*TAU)*r,Math.sin(u*TAU)*r]
        })
      }
      if(level===0) {
        b.grid('rubber',0x34343a,segments,1,(u,v)=>[w-.046+.041*v,.210*Math.cos(TAU*u),.210*Math.sin(TAU*u)])
        axle('rubber',0x453f3d,w-.045,w-.043,.177)
        hoop('rubber',0x242326,w-.042,.125,.151)
      }else axle('rubber',carbon,w-.015,w-.009,.229)
      hoop('rubber',rim,w-.006,.211,.23)
      hoop('rubber',black,w-.006,.203,.211)
      hoop('rubber',PAINT,w-.006,.199,.203)
      axle('rubber',rim,w-.013,w+.012,.078,.8)
      axle('rubber',alloy,w+.012,w+.015,.044,1,12)
      axle('rubber',PAINT,w+.015,w+.022,.036,.97,12)
      axle('rubber',black,w+.022,w+.024,.024,.94,12)
      if(level===0) {
        hoop('rubber',0x171b1d,w-.012,.194,.206)
        hoop('rubber',0x969693,w+.014,.061,.065)
        for(let k=0;k<10;k++){
          const a=k*TAU/10,y=.055*Math.cos(a),z=.055*Math.sin(a)
          b.rod('rubber',0x484850,[w+.012,y,z],[w+.017,y,z],.005,.86,6)
        }
        // Open magnesium wheel. Split, twisted spokes run down to a
        // recessed brake bell and leave a genuine void between each pair.
        for(let k=0;k<10;k++){
          const angle=TAU*k/10
          for(const direction of [-1,1]){
            b.grid('rubber',0x505156,8,4,(u,v)=>{
              const a=TAU*u,r=.068+.149*v
              const split=.037+.162*v*v
              const phase=angle+direction*split+.012*v+(1.-.65*v)*.113*power(Math.sin(a),.61)
              const x=w-.003-.013*v+.012*Math.sin(PI*v)+.011*power(Math.cos(a),.61)
              return [x,r*Math.cos(phase),r*Math.sin(phase),undefined,undefined,.67+.29*Math.cos(a)]
            })
          }
          b.rod('rubber',0x86857f,[w-.007,.219*Math.cos(angle),.219*Math.sin(angle)],[w-.002,.219*Math.cos(angle),.219*Math.sin(angle)],.003,1,6)
        }
        hoop('rubber',0x69696c,w+.023,.024,.027)
        for(let j=0;j<6;j++) {
          const a=TAU*j/6,y=.041*Math.cos(a),z=.041*Math.sin(a)
          b.rod('rubber',black,[w+.014,y,z],[w+.017,y,z],.003,1,6)
        }
      }
    }
    return b.build()
  }

  let contact, shared
  function contactShadow() {
    if(contact) return contact.clone()
    const canvas=document.createElement('canvas')
    canvas.width=320;canvas.height=680
    const c=canvas.getContext('2d')
    c.translate(160,340)
    function patch(x,z,w,h,r,alpha,blur){
      c.filter='blur('+blur+'px)';c.fillStyle='rgba(0,0,0,'+alpha+')'
      c.beginPath();c.roundRect(100*(x-w/2),100*(z-h/2),100*w,100*h,r);c.fill()
    }
    patch(0,.02,1.32,5.13,47,.45,19)
    patch(0,-.43,1.66,3.26,23,.6,9)
    patch(0,-.26,1.13,3.65,16,.55,4)
    patch(0,2.46,1.82,.56,12,.64,8)
    patch(0,2.46,1.73,.376,10,.38,4)
    patch(0,1.78,.49,1.24,21,.4,8)
    for(const s of [-1,1]){
      for(const [x,z,w] of [[.76,-1.66,.37],[.81,1.74,.28]]) {
        patch(s*x,z,w+.072,.57,11,.53,9)
        patch(s*x,z,w,.31,5,.81,5)
        patch(s*x,z,w-.021,.178,4,.92,2)
      }
    }
    const map=new T.CanvasTexture(canvas)
    contact=new T.Mesh(new T.PlaneGeometry(3.2,6.8),new T.MeshBasicMaterial({
      map,transparent:true,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-1
    }))
    contact.position.y=.016;contact.rotation.x=-PI*.5
    return contact
  }
  // Offline directional visibility bake. Rasterise the assembled car including
  // wheel silhouettes into orthographic depth grids, then integrate unoccluded
  // directions on the chassis. The lighting is stored in existing vertex tint,
  // so the extra contact shadows cost no samples or passes while driving.
  function bakeOcclusion(model) {
    const parts=Object.values(model.chassis).map(g=>({
      p:g.attributes.position.array,n:g.attributes.normal.array,
      tint:g.attributes.color.array,index:g.index.array
    }))
    const chassisCount=parts.length
    for(const s of [-1,1])for(const rear of [false,true]){
      const g=(rear?model.rear:model.front).rubber||(rear?model.rear:model.front).body
      const p=g.attributes.position.array.slice()
      for(let i=0;i<p.length;i+=3){
        p[i]=s*(p[i]+(rear?.76:.81));p[i+1]+=.355
        p[i+2]=p[i+2]*s+(rear?-1.66:1.74)
      }
      parts.push({p,index:g.index.array})
    }
    for(const g of parts){
      g.proj=new Float32Array(g.p.length)
      if(g.tint)g.visible=new Float32Array(g.p.length/3)
    }
    const size=480,scale=size/6.36,passes=44
    const depth=new Float32Array(size*size)
    for(let pass=0;pass<passes;pass++){
      // Fibonacci sphere. Double-sided surfaces use the absolute projected
      // area, so thin elements and inward-wound surfaces still bake correctly.
      const h=(pass+.5)*2/passes-1,r=Math.sqrt(1-h*h)
      const a=pass*2.39996323,s=Math.sin(a),c=Math.cos(a),dx=s*r,dz=c*r
      depth.fill(-10)
      for(const {p,index,proj:q} of parts){
        for(let j=0;j<p.length;j+=3){
          const x=p[j],y=p[j+1]-.56,z=p[j+2]-.15
          q[j]=size*.5+scale*(x*c-z*s)
          q[j+1]=size*.5+scale*(y*r-h*(x*s+z*c))
          q[j+2]=x*dx+y*h+z*dz
        }
        for(let j=0;j<index.length;j+=3){
          const A=index[j]*3,B=index[j+1]*3,C=index[j+2]*3
          const x0=q[A],y0=q[A+1],z0=q[A+2]
          const bx=q[B]-x0,by=q[B+1]-y0,cx=q[C]-x0,cy=q[C+1]-y0
          const det=bx*cy-by*cx
          if(Math.abs(det)<.03)continue
          const ax=Math.ceil(Math.min(x0,q[B],q[C])),ex=Math.max(x0,q[B],q[C])
          const ay=Math.ceil(Math.min(y0,q[B+1],q[C+1])),ey=Math.max(y0,q[B+1],q[C+1])
          const bz=q[B+2]-z0,cz=q[C+2]-z0
          for(let y=ay;y<=ey;y++)for(let x=ax;x<=ex;x++){
            const u=((x-x0)*cy-(y-y0)*cx)/det
            const v=((y-y0)*bx-(x-x0)*by)/det
            if(u<0||v<0||u+v>1)continue
            const k=y*size+x
            depth[k]=Math.max(depth[k],z0+u*bz+v*cz)
          }
        }
      }
      for(let i=0;i<chassisCount;i++){
        const {proj:q,n,visible}=parts[i]
        for(let j=0;j<q.length;j+=3){
          const k=Math.round(q[j+1])*size+Math.round(q[j])
          const weight=Math.abs(n[j]*dx+n[j+1]*h+n[j+2]*dz)
          if(depth[k]-q[j+2]<.013/Math.max(.2,weight))visible[j/3]+=weight
        }
      }
    }
    for(let i=0;i<chassisCount;i++){
      const {visible,tint,index}=parts[i]
      // Edge-aware falloff with one mesh-neighbour smoothing iteration.
      const count=new Uint16Array(visible.length),sum=new Float32Array(visible.length)
      for(let j=0;j<index.length;j+=3){
        const a=index[j],b=index[j+1],c=index[j+2]
        count[a]++;count[b]++;count[c]++
        sum[a]+=visible[b]+visible[c]
        sum[b]+=visible[a]+visible[c]
        sum[c]+=visible[a]+visible[b]
      }
      for(let j=0;j<visible.length;j++) {
        const ambient=.43+.57*clamp((visible[j]*.43+.285*sum[j]/Math.max(1,count[j]))*4/passes)
        for(let k=0;k<3;k++)tint[j*3+k]*=ambient
      }
    }
  }
  function assemble(b) {
    body(b); cockpit(b); aero(b)
    // The centre section keeps the same driver eye and steering geometry.
    // Move the two axle stations 100 mm inwards and keep the wing sections
    // rigid outboard of the axles. The wheelbase is 3.40 m.
    for(const {p} of Object.values(b.layers))for(let k=2;k<p.length;k+=3){
      p[k]-=.10*clamp((p[k]-.967)/.69)
      p[k]+=.10*clamp((-p[k]-.508)/.86)
    }
    const model={chassis:b.build(),front:tyreGeometry(b.level,false),rear:tyreGeometry(b.level,true)}
    bakeOcclusion(model)
    return model
  }
  window.makeVehicle=function makeVehicle(color=0xf0280b,index=0) {
    shared ||= [0,1,2].map(level=>assemble(new Builder(level)))
    const root=new T.Group(),lod=new T.LOD()
    root.add(lod,contactShadow())
    root.name=entries[index].team+' '+entries[index].model+' • '+drivers[index]
    const map=livery(color,index)
    const finish=(metalness,roughness,envMapIntensity=1)=>new T.MeshStandardMaterial({
      metalness,roughness,envMapIntensity,map,vertexColors:true,side:T.DoubleSide
    })
    const mat={
      steering:finish(.018,.48,.67),helmet:finish(.13,.226,.97),body:finish(.061,.263,1.18),carbon:finish(.138,.436,.76),
      metal:finish(.68,.252,1.3),rubber:finish(.012,.74,.72),
      light:new T.MeshBasicMaterial({vertexColors:true,side:T.DoubleSide,toneMapped:false}),
      led:new T.MeshBasicMaterial({color:0xff1909,toneMapped:false})
    }
    function attach(group,geometries,level) {
      for(const [name,geo] of Object.entries(geometries)){
        const mesh=new T.Mesh(geo,mat[name])
        mesh.castShadow=name!=='led' && name!=='light' && level<2
        mesh.receiveShadow=mesh.castShadow
        mesh.name=name; mesh.matrixAutoUpdate=false
        group.add(mesh)
      }
    }
    const assemblies=[]
    for(const [level,geo] of shared.entries()) {
      const model=new T.Group(),chassis=new T.Group(),wheels=[]
      model.add(chassis)
      attach(chassis,geo.chassis,level)
      for (const side of [-1,1]) for(const front of [true,false]){
        const pivot=new T.Group(),rim=new T.Group()
        pivot.position.set(side*(front?.81:.76),.355,front?1.74:-1.66)
        pivot.rotation.y=side>0?0:PI
        attach(rim,front?geo.front:geo.rear,level)
        pivot.add(rim);model.add(pivot);wheels.push({side,front,rim,pivot})
      }
      lod.addLevel(model,[0,14,44][level],.05)
      assemblies.push({chassis,wheels})
    }
    let spin=0,tilt=0,roll=0
    root.userData.drive=function(speed=0,steer=0,brake=false,dt=0,time=0) {
      spin=(spin+speed*dt/.356)%TAU
      const speedFactor=clamp(Math.abs(speed)/20)
      const response=1-Math.exp(-Math.max(0,dt)*12)
      tilt+=(speedFactor*(brake?.012:-.001)-tilt)*response
      roll+=(steer*speedFactor*.016-roll)*response
      for(const {chassis,wheels} of assemblies){
        chassis.rotation.x=tilt;chassis.rotation.z=roll
        for(const {side,front,rim,pivot} of wheels) {
          rim.rotation.x=spin*side
          if(front)pivot.rotation.y=(side>0?0:PI)+steer*(.26-.166*speedFactor)
        }
      }
      if(brake)mat.led.color.setRGB(3,.072,.012)
      else if(speed>1 && (time+index*.07)%.5>.171)mat.led.color.setRGB(.174,.001,.002)
      else mat.led.color.setRGB(1,.018,.003)
    }
    return root
  }
})()
