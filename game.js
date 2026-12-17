const T=THREE,V=T.Vector3,scene=new T.Scene,cam=new T.PerspectiveCamera(60,1,.15,2600),gl=new T.WebGLRenderer({antialias:true}),$=id=>document.getElementById(id)
document.body.prepend(gl.domElement)
let seed=45,rand=()=> (seed=seed*16807%2147483647)/2147483647
const curve=new T.CatmullRomCurve3([[0,0,0],[0,0,300],[106,0,408],[370,0,350],[440,0,228],[255,0,88],[281,0,-75],[520,0,-252],[435,0,-414],[162,0,-365],[-72,0,-485],[-200,0,-354],[-152,0,-240],[-12,0,-163]].map(a=>new V(...a)),true)
curve.arcLengthDivisions=5000
const L=curve.getLength(),N=1600,mod=d=>(d%L+L)%L,points=Array.from({length:N},(_,i)=>curve.getPointAt(i/N))
function at(d,x=0,y=0){let f=mod(d)*N/L,i=Math.floor(f)%N,a=points[i],b=points[(i+1)%N],v=b.clone().sub(a).normalize();return a.clone().lerp(b,f%1).add(new V(v.z*x,y,-v.x*x))}
function dir(d){return at(d+3).sub(at(d-3)).normalize()}
scene.fog=new T.FogExp2(0xf7b891,.00165)
let sky=new T.Mesh(new T.SphereGeometry(1900,48,32),new T.ShaderMaterial({side:T.BackSide,vertexShader:'varying vec3 v;void main(){v=position;gl_Position=projectionMatrix*modelViewMatrix*vec4(position,1.);}',fragmentShader:`varying vec3 v;void main(){vec3 n=normalize(v);float s=distance(n,normalize(vec3(.4,.17,1.)));vec3 c=mix(vec3(1.,.69,.49),vec3(.15,.43,.72),smoothstep(.0,.56,n.y));gl_FragColor=vec4(c+vec3(1.,.76,.4)*(.12/max(.04,s)+1.-smoothstep(.055,.058,s)),1.);}`}))
scene.add(sky,new T.HemisphereLight(0xfffaff,0x89758b,1.85))
let sun=new T.DirectionalLight(0xffdfaa,2.35);sun.position.set(60,50,90);scene.add(sun)
let cube=new T.BoxGeometry(),mats={}
function mat(c){return mats[c]??=new T.MeshStandardMaterial({color:c,metalness:.19,roughness:.42})}
function box(parent,c,w,h,l,x,y,z,g=cube){let o=new T.Mesh(g,typeof c==='object'?c:mat(c));o.scale.set(w,h,l);o.position.set(x,y,z);parent.add(o);return o}
box(scene,0x71794c,3000,.1,3000,0,-.11,0)
function strip(a,b,y,c,step=0){
let verts=[],colors=[]
for(let i=0;i<N;i++){let color=new T.Color(step&&Math.floor(i/step)%2?0xffffff:c)
for(let [j,x] of [[i,a],[i,b],[i+1,b],[i,a],[i+1,b],[i+1,a]]){verts.push(...at(j*L/N,x,y).toArray());colors.push(...color.toArray())}}
let g=new T.BufferGeometry;g.setAttribute('position',new T.Float32BufferAttribute(verts,3));g.setAttribute('color',new T.Float32BufferAttribute(colors,3));g.computeVertexNormals();scene.add(new T.Mesh(g,new T.MeshLambertMaterial({vertexColors:true,side:T.DoubleSide})))}
strip(-9,9,0,0x333641)
for(let s of [-1,1]){strip(s*7,s*7.22,.012,0xffffff);strip(s*7.22,s*8.6,.01,0xe72530,2);strip(s*9,s*12,0,0x158b81);strip(s*3,s*3.65,.008,0x292c37)}
function batch(g,c,n,fn){let mesh=new T.InstancedMesh(g,mat(c),n),o=new T.Object3D;for(let i=0;i<n;i++){fn(o,i);o.updateMatrix();mesh.setMatrixAt(i,o.matrix)}scene.add(mesh)}
for(let s of [-1,1]){
batch(cube,0xced3db,800,(o,i)=>{let d=L*i/800;o.position.copy(at(d,s*12,.55));o.lookAt(o.position.clone().add(dir(d)));o.scale.set(.5,1.2,6)})
batch(new T.ConeGeometry(1,1,7),0x22493e,950,(o,i)=>{let h=4+rand()*13;o.position.copy(at(rand()*L,s*(18+rand()*36),h/2));o.scale.set(1+h*.09,h,1+h*.09)})
}
batch(new T.ConeGeometry(1,1,8),0x605876,85,(o,i)=>{o.position.set(180+980*Math.cos(i*5),-16,980*Math.sin(i*5));o.scale.set(180+rand()*140,110+rand()*330,220)})
function sign(str,bg,fg){let a=document.createElement('canvas');a.width=1024;a.height=128;let ctx=a.getContext('2d');ctx.fillStyle=bg;ctx.fillRect(0,0,1024,128);ctx.fillStyle=fg;ctx.font='italic 1000 104px Arial';ctx.textAlign='center';ctx.fillText(str,512,102);let map=new T.CanvasTexture(a);map.colorSpace=T.SRGBColorSpace;return new T.MeshBasicMaterial({map})}
let logo=sign('APEX    ///    GP','#101522','#c5fa38')
for(let d of [0,800,1600,2400]){let a=new T.Group;scene.add(a);a.position.copy(at(d));a.lookAt(at(d-2));for(let s of [-11,11])box(a,0x151922,1,7,1,s,3.5,0);box(a,logo,23,2.8,1,0,7,0)}
for(let i=0;i<28;i++)for(let j=0;j<3;j++)box(scene,(i+j)%2?0xffffff:0x111111,.5,.02,.5,i*.5-6.75,.02,j*.5)
for(let i=0;i<18;i++){let z=i*12-95;box(scene,0x242d40,12,6,12,20,3,z);box(scene,0x51748a,13,2,12,20,7,z);box(scene,0xffffff,16,.35,12,20,8,z);box(scene,0xc5fa38,.2,1,10,13.4,5,z)}
const black=0x12131a,tire=new T.CylinderGeometry(1,1,1,32),ball=new T.SphereGeometry(1,20,14)
function car(c,i){
let a=new T.Group;scene.add(a)
let part=(...p)=>box(a,...p)
part(black,1.85,.11,3.7,0,.15,-.15)
part(c,.48,.51,4.5,0,.43,.18)
part(c,.48,.84,1.22,0,.65,-.85,ball)
part(black,.43,.28,.68,0,.71,.22,ball)
part(0xffff40,.27,.31,.28,0,.97,.16,ball)
part(black,.28,.115,.29,0,1,.21,ball)
part(black,.34,.26,.45,0,1.36,-.65)
part(black,2.26,.12,.64,0,.18,2.25)
part(c,2.1,.1,.25,0,.29,2.1)
part(black,1.8,.19,.45,0,1.13,-2.04)
part(sign('A P E X','#10121a','#ffffff'),1.8,.24,.02,0,1.16,-2.28).rotation.y=Math.PI
part(new T.MeshBasicMaterial({color:0xff1020}),.2,.17,.08,0,.43,-2.05)
for(let s of [-1,1]){
part(c,.55,.4,1.37,s*.48,.48,-.36,ball)
part(black,.08,.76,.18,s*.32,.76,-2)
part(c,.07,.53,.65,s*.92,1.05,-2)
part(black,.075,.075,.84,s*.34,.99,.24)
part(c,.18,.12,.2,s*.76,.8,.76)
for(let z of [-1.57,1.58]){
part(black,1,.08,.16,s*.58,.39,z)
for(let [r,w,k,col] of [[.41,.45,.98,black],[.335,.46,.98,0xffb020],[.32,.47,.98,black],[.22,.48,.98,0x363944]])part(col,r,w,r,s*k,.41,z,tire).rotation.z=Math.PI/2}}
part(new T.MeshBasicMaterial({color:0x090812,transparent:true,opacity:.58}),1.31,.005,2.58,0,.045,0,ball)
return {a,i,c}}
let cars=[0xff2412,0x00bbff,0xff9900,0x25d67c,0x8844ee,0xffcc00,0xffffff,0x1155ff,0xff4499,0x12ffcc].map(car)
let players=0,keys={},time=0,paused=false,view=0,muted=false,audio,gain,osc,rank=0
let map=points.filter((_,i)=>i%10===0).map(p=>p.x+','+p.z).join(' ')
function reset(){rank=0;cars.forEach((r,i)=>Object.assign(r,{d:-10-7*((i+8)%10),x:i%2?-2.6:2.6,v:0,turn:0,finish:0,pos:0}))}
reset()
function start(n){
players=n;reset();paused=false;time=-3;keys={};$('menu').hidden=true
$('ui').innerHTML=cars.slice(0,n).map((r,i)=>`<div class="hud" style="left:${100*i/n}%;width:${100/n}%;border-left:${i*2}px solid black"><div></div><svg viewBox="-250 -540 830 1010"><polygon points="${map}" fill="none" stroke="white" stroke-width="14"/><circle r="32" fill="#c5fa38"/></svg><div class="speed"></div></div>`).join('')
if(!audio){audio=new AudioContext;gain=audio.createGain();gain.gain.value=0;gain.connect(audio.destination);osc=audio.createOscillator();osc.type='sawtooth';osc.connect(gain);osc.start()}audio.resume()}
onkeydown=e=>{keys[e.code]=true;if(e.repeat)return
switch(e.code){case 'KeyP':paused=!paused;break;case 'KeyC':view=(view+1)%3;break;case 'KeyM':muted=!muted;break;case 'KeyR':if(players)start(players);break;case 'Escape':players=0;reset();$('menu').hidden=false;$('ui').innerHTML='';break;case 'KeyF':document.fullscreenElement?document.exitFullscreen():document.documentElement.requestFullscreen();break}}
onkeyup=e=>keys[e.code]=false
onblur=()=>{keys={};if(players)paused=true}
function bend(d){let a=dir(d),b=dir(d+12);return (a.z*b.x-a.x*b.z)/12}
function tick(dt){
time+=dt;if(time<0)return
for(let r of cars){
if(r.finish)continue
let i=r.i,k=bend(r.d),v=r.v
if(i<players){
let [up,down,left,right]=(i?['ArrowUp','ArrowDown','ArrowLeft','ArrowRight']:['KeyW','KeyS','KeyA','KeyD']).map(a=>+!!keys[a])
r.turn+=((left-right)-r.turn)*dt*8
r.x+=dt*(r.turn*Math.min(v*.64,13)-k*v*v*.21)
v+=dt*(up*17-down*32-1.7-.00185*v*v-(Math.abs(r.x)>7?Math.min(20,v*.65):0)-Math.max(0,Math.abs(k)*v*v-37)*.45)
}else{
let b=Math.max(...[0,25,55,90].map(a=>Math.abs(bend(r.d+a))))
let target=Math.min(76-i,Math.sqrt(32/(b+.0001)))
v+=dt*(v<target?11-i*.33:-24)
r.x+=dt*((i%2?1:-1)*(2.4+Math.sin(r.d*.009+i))-r.x)*1.6}
if(Math.abs(r.x)>10.4){r.x=Math.sign(r.x)*10.39;v*=.93}
r.v=Math.max(0,Math.min(92,v));r.d+=dt*r.v/(1-k*r.x)
if(r.d>=3*L){r.finish=time;r.pos=++rank}}
for(let a of cars)for(let b of cars)if(a.i<b.i&&!a.finish&&!b.finish){
let diff=mod(a.d-b.d+L/2)-L/2
if(Math.abs(diff)<4.8&&Math.abs(a.x-b.x)<2.35){
let back=diff<0?a:b,front=back===a?b:a
back.v=Math.min(back.v,front.v*.95);let s=a.x>b.x?1:-1;a.x+=s*.09;b.x-=s*.09}}
}
let scale=1,last=performance.now(),avg=16
function size(){gl.setPixelRatio(Math.min(devicePixelRatio,Math.sqrt(9500000/(innerWidth*innerHeight)))*scale);gl.setSize(innerWidth,innerHeight)}
onresize=size;size()
function frame(now){
let ms=now-last;last=now
if(ms<100)avg+=.03*(ms-avg)
if(avg>22&&scale>.61){scale-=.1;size();avg=16}
if(players&&!paused){let t=Math.min(.08,ms/1000);while(t>0){let dt=Math.min(t,.008);tick(dt);t-=dt}}
for(let r of cars){r.a.position.copy(at(r.d,r.x));r.a.lookAt(at(r.d+2,r.x+r.turn*.15));r.a.visible=!r.finish||r.i<players}
let n=players||1,w=innerWidth/n,h=innerHeight
$('pause').textContent=!players?'':paused?'PAUSED':time<0?Math.ceil(-time):time<.8?'GO':''
if(audio){gain.gain.setTargetAtTime(players&&!paused&&!muted&&!cars[0].finish?.024:0,audio.currentTime,.03);osc.frequency.setTargetAtTime(68+cars[0].v*2+cars[0].v%12*8,audio.currentTime,.03)}
gl.setScissorTest(true)
for(let i=0;i<n;i++){
let r=cars[i],d=r.d,x=r.x
cam.aspect=w/h;cam.fov=players?Math.max(42,62-Math.max(0,w/h-1.8)*10)+r.v*.06:39
if(!players){cam.position.copy(at(d+5.8,x+4.8,1.7));cam.lookAt(at(d,x-2,.66))}
else{
let [dist,height]=[[7.7,2.75],[-1,1.37],[11,5]][view]
cam.position.copy(at(d-dist,x,height));cam.lookAt(at(d+12,x,view===1?1:1.05))
let el=$('ui').children[i],place=r.pos||1+cars.filter(a=>a.d>d).length
el.firstChild.innerHTML=`<small style="color:${i?'#58dcff':'#ff6844'}">DRIVER 0${i+1}</small> &nbsp; P${place} / 10 &nbsp; LAP ${Math.min(3,1+Math.floor(Math.max(0,d)/L))}/3 &nbsp; ${Math.max(0,r.finish||time).toFixed(2)}s`
el.lastChild.innerHTML=r.finish?'FINISHED · P'+place+' · R to replay':`<small>G${Math.min(8,1+Math.floor(r.v/12))}</small> <b>${Math.round(r.v*3.6)}</b> KM/H`
let dot=el.querySelector('circle');dot.setAttribute('cx',r.a.position.x);dot.setAttribute('cy',r.a.position.z)}
sky.position.copy(cam.position);cam.updateProjectionMatrix();gl.setViewport(i*w,0,w,h);gl.setScissor(i*w,0,w,h);gl.render(scene,cam)}
requestAnimationFrame(frame)}
requestAnimationFrame(frame)
