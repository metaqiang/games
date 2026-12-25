'use strict';
// Build the three layers of each 360° panorama from the native cave atlas.
const fs = require('node:fs'), path = require('node:path'), os = require('node:os');
const {createCanvas, loadImage} = require(require.resolve('@napi-rs/canvas', {paths: [
  __dirname, path.join(os.homedir(), '.cache/codex-runtimes/codex-primary-runtime/dependencies/node')
]}));
const root = path.resolve(__dirname, '../game/assets/backdrops') + path.sep;
const output = process.argv[2] || root;
fs.mkdirSync(output, {recursive: true});
const layers=JSON.parse(fs.readFileSync(root+'layers.tres','utf8').split('metadata/layers = ')[1]);
const rgb=h=>h.slice(1).match(/../g).map(n=>parseInt(n,16)),mix=(a,b,t)=>a.map((v,i)=>Math.round(v+(b[i]-v)*t));
const css=(a,t=1)=>'rgba('+a.join(',')+','+t+')',cap=t=>Math.min(1,Math.max(0,t));
const ink=[5,6,23],navy=[10,13,34],gold=[255,193,116],blue=[101,184,255],pine=[123,252,173],violet=[193,123,250];
const W=2048,H=270,sky=1536,coast=1792,edge=2048,floor=213,pi=Math.PI;
function ring(i,atlas){
 const l=layers[i],p=l.pal.map(rgb),dark=mix(ink,p[0],.39);
 let seed=(43+i)*1347691;
 const R=()=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed/4294967296},r=(a,b)=>Math.floor(a+R()*(b+1-a)),pick=a=>a[r(0,a.length-1)];
 const image=createCanvas(W,H*3),g=image.getContext('2d');g.imageSmoothingEnabled=false;
 let c,w;
 function layer(width){w=width;c=createCanvas(width,H).getContext('2d');c.imageSmoothingEnabled=false}
 function save(n){g.drawImage(c.canvas,0,H*n)}
 function box(x,y,s,h,color,alpha=1){c.fillStyle=css(color,alpha);c.fillRect(Math.round(x),Math.round(y),Math.round(s),Math.round(h))}
 function dot(x,y,col,a){box(x,y,1,1,col,a)}
 function stroke(x,y,x2,y2,col,a=1,t=1){let n=Math.ceil(Math.max(Math.abs(y2-y),Math.abs(x2-x)));for(let k=0;k<=n;k++)box(x+(x2-x)*k/(n||1),y+(y2-y)*k/(n||1),t,t,col,a)}
 function glow(x,y,rgb,size,alpha=.42){const grad=c.createRadialGradient(x,y,0,x,y,size);grad.addColorStop(0,css(rgb,alpha));grad.addColorStop(.45,css(rgb,alpha*.35));grad.addColorStop(1,css(rgb,0));c.fillStyle=grad;c.fillRect(x-size,y-size,2*size,2*size)}
 function poly(points,col,a=1){
  const ys=points.map(v=>v[1]);
  for(let y=Math.floor(Math.min(...ys));y<=Math.ceil(Math.max(...ys));y++){
   const xs=[];
   for(let j=0;j<points.length;j++){
    const [x0,y0]=points[j],[x1,y1]=points[(j+1)%points.length];
    if((y0<=y&&y<y1)||(y1<=y&&y<y0))xs.push(Math.round(x0+(x1-x0)*(y-y0)/(y1-y0)));
   }
   xs.sort((a,b)=>a-b);for(let j=0;j+1<xs.length;j+=2)box(xs[j],y,xs[j+1]-xs[j],1,col,a);
  }
 }
 function source(key,x,y,flipped=false){
  const rect=l.boxes[key];c.save();c.translate(x,y);if(flipped)c.scale(-1,1);
  c.drawImage(atlas,...rect,0,0,rect[2],rect[3]);c.restore()
 }
 function beacon(x,y,col=p[3],a=.8,size=7){glow(x,y,col,size,a*.6);box(x-1,y-1,2,2,col,a);dot(x,y-1,[255,253,215],a)}
 function cloud(x,y,size,col,a){for(let j=0;j<11;j++)box(x+r(-size,size),y+r(-4,3),r(4,size),1,col,a*(.3+R()*.7))}
 function star(x,y,col,strength=.62){glow(x,y,col,4,.19);box(x-1,y,3,1,col,strength*.52);box(x,y-1,1,3,col,strength*.52);dot(x,y,col,strength)}
 function crystal(x,y,size,col,alpha=.8,lean=0){
  const hw=Math.round(size*.23),tip=[x+lean,y-size],tl=[x-hw+lean,y-size*.74],tr=[x+hw+lean,y-size*.66],base=[x,y];
  poly([tip,tl,base,tr],col,alpha*.42);poly([tip,tr,base],col,alpha*.44);stroke(...tip,...tl,col,alpha);stroke(...tip,...tr,col,alpha*.6);stroke(...tip,...base,col,alpha*.5);
 }
 function reflect(x,y,color,bright,width=18){for(let j=0;j<31;j++){let off=r(0,52),w=r(1,5);box(x+r(-width,width),y+off,w,1,color,bright*(1-off/59)*(.16+R()*.72))}}
 const tones=[p[2],mix(p[4],violet,.32),mix(p[2],pine,.3),mix(blue,p[3],.36)];
 const mids=tones.map((t,j)=>mix(p[1],t,j==0?.07:.21));
 const sun=[p[3],mix(p[4],gold,.35),mix(p[3],pine,.18),mix(p[3],blue,.26)];
 layer(sky);
 const originX=240;
 for(let x=0;x<sky;x++){
  const u=((x-originX)/384+4)%4,j=Math.floor(u),k=(j+1)%4,blend=(1-Math.cos(pi*(u%1)))*.5;
  const light=mix(mids[j],mids[k],blend);
  const grad=c.createLinearGradient(0,0,0,H);
  grad.addColorStop(0,css(mix(light,p[0],.67)));grad.addColorStop(.34,css(mix(light,p[0],.31)));grad.addColorStop(.784,css(mix(light,dark,.6)));grad.addColorStop(.789,css(mix(light,dark,.67)));grad.addColorStop(.790,css(mix(light,dark,.87)));grad.addColorStop(1,css(mix(light,dark,.96)));
  c.fillStyle=grad;c.fillRect(x,0,1,H);
 }
 for(let d=1;d<4;d++){
  const center=d*384+240,accent=sun[d];
  const eye=center+[0,112,-67,-117][d];
  glow(eye,68,tones[d],143,.27);
  glow(eye,59,accent,84,.14);
  for(let j=0;j<6;j++){
   const x=eye+r(-90,85),sx=r(1,22);poly([[x,0],[x+sx,0],[x+sx-72,166],[x-72,166]],sun[d],.02+R()*.027)
  }
  for(let j=0;j<9;j++)cloud(center+r(-165,164),r(50,135),r(11,34),accent,.064);
  for(let j=0;j<92;j++){
    const x=center+r(-191,191),y=r(27,142);
    if(j%12===1)star(x,y,pick([p[3],p[4]]),.35);else dot(x,y,pick([p[3],p[4]]),.15+R()*.32)
  }
 }
 const moonX=736,moonY=70,mr=25;
 glow(moonX,moonY,sun[1],56,.27);
 for(let y=-mr;y<=mr;y++)for(let x=-mr;x<=mr;x++){
   const dist=Math.hypot(x,y);
   if(dist>mr)continue;
   const cut=Math.hypot(x-9,y+8);
   const alpha=cut>24?(.48+R()*.05):.065;
   dot(moonX+x,moonY+y,sun[1],alpha);
 }
 cloud(moonX-16,moonY+20,18,sun[1],.20);cloud(moonX+4,moonY+21,13,sun[1],.22);
 const ax=1286,ay=78;
 glow(ax,ay,tones[3],52,.29);
 for(let q=0;q<360;q++){
  let rad=q/180*pi;
  if(q<279||q>318)dot(ax+Math.cos(rad)*31,ay+Math.sin(rad)*31,sun[3],.47);
  if(q%5)dot(ax+Math.cos(rad)*24,ay+Math.sin(rad)*24,sun[3],.24)
 }
 crystal(ax,ay+16,34,sun[3],.72);star(ax,ay-19,sun[3],.75);
 for(let k=0;k<8;k++)star(ax+31*Math.cos(k*pi/4),ay+31*Math.sin(k*pi/4),sun[3],.62);
 for(let j=0;j<3;j++){
  for(let x=0;x<sky;x++){
   const u=x/sky*2*pi;
   const f=Math.sin(u*(6+j)+i+j)*16+Math.cos(u*(13+j*3)+j)*8+Math.sin(u*37+4*j)*4+Math.sin(u*57-i)*2;
   const peak=Math.round(141+j*24+f+r(-1,1));
   const col=mix(p[1],dark,.55+j*.17);
   box(x,peak,1,floor-peak,col);
   if(j===1&&R()<.3)box(x,peak-r(1,10),1,12,col)
  }
 }
 for(let j=0;j<1120;j++)box(r(0,sky-1),r(214,263),r(1,7),1,pick([p[2],p[4]]),.03+R()*.13);
 for(let j=1;j<4;j++)reflect([0,moonX,901,ax][j],214,sun[j],.34,20);
 // Preserve the original first angle and match its mountains at the seam.
 const panel=createCanvas(480,H),pc=panel.getContext('2d');
 pc.drawImage(atlas,...l.boxes.sky,0,0,480,H);pc.drawImage(atlas,...l.boxes.ridge,-11,0,597,H);
 for(let x=0;x<480;x++){c.globalAlpha=Math.min(1,x/37,(479-x)/37);c.drawImage(panel,x,0,1,H,x,0,1,H)}c.globalAlpha=1;
 save(0);
 layer(coast);
 const rock=mix(p[1],ink,.31),shale=mix(p[1],ink,.44),lead=mix(p[2],rock,.23);
 function cliff(x,y,w,h,color){
  box(x,y,w,h,color);box(x,y,w,1,lead,.48);box(x,y,1,h,p[2],.10);
  for(let k=0;k<w;k+=r(3,10))box(x+k,y+1,1,h-1,ink,.35);
 }
 function bank(x,y,s){
  let k=-s;
  while(k<s){
   const width=r(3,11),rise=Math.pow(Math.abs(k/s),1.72)*(floor-y),top=Math.min(212,Math.round(y+rise+r(-3,4)));
   cliff(x+k,top,width,floor-top,pick([rock,shale,rock]));
   if(R()>.77)box(x+k,top-2,width,2,p[2],.25);
   k+=width;
  }
 }
 function tower(x,y,s,n,accent){
  const t=y-n;box(x-s,t,s*2,n,rock);box(x-s+1,t,2,n,p[2],.10);box(x-s-2,t,s*2+4,3,ink);
  for(let z=0;z<s;z++)box(x-s+z,t-z*1.55,2*(s-z),2,rock);
  stroke(x-s-2,t,x,t-s*1.5,p[3],.38);box(x,t-s*1.5-11,1,12,shale);
  poly([[x+1,t-s*1.5-10],[x+8,t-s*1.5-8],[x+5,t-s*1.5-6],[x+1,t-s*1.5-6]],accent,.5);
  box(x-3,t+4,6,10,ink);box(x-1,t+6,2,6,accent,.72);glow(x,t+9,accent,10,.5);
  for(let k=19;k<n-2;k+=6)if(R()>.27)box(x+r(-s+2,s-2),t+k,1,3,accent,.44);
 }
 function branch(x,y,x1,y1,width,col){const n=Math.ceil(Math.hypot(x1-x,y1-y));for(let k=0;k<=n;k++){
   const ratio=k/n,t=Math.max(1,Math.round(width*(1-ratio*.71)));
   box(x+(x1-x)*ratio-t*.5,y+(y1-y)*ratio,t,t,col)
 }}
 function foliage(x,y,spread,col,alpha=1){
  for(let k=0;k<23;k++){
   const dx=r(-spread,spread),dy=r(-spread*.52,spread*.45);
   if(dx*dx+dy*dy*3>spread*spread)continue;
   const len=r(3,10);box(x+dx,y+dy,len,r(2,5),col,alpha);
   box(x+dx+2,y+dy-1,len*.55,1,p[2],.1);
   if(R()<.28)dot(x+dx,y+dy,p[3],.5)
  }
 }
 function tree(x,base,scale,accent){
   const tx=x+5,ty=base-47*scale;
   branch(x,base,x-4,base-26*scale,11*scale,rock);branch(x-4,base-21*scale,tx,ty-8,7*scale,rock);
   for(const [dx,dy] of [[-37,11],[35,4],[-23,-2],[20,-9],[-8,-17],[1,4],[42,16]]){
    let x1=tx+dx*scale,y1=ty+dy*scale;
    branch(x,ty+17*scale,x1,y1+4,4*scale,rock);
    branch(x1,y1+4,x1+Math.sign(dx)*9,y1-6,2,rock);
    foliage(x1,y1,18,mix(p[2],rock,.2));foliage(x1-1,y1-3,12,mix(accent,rock,.33),.55);
    if(dx>12||dx<-22){
     const ly=y1+r(16,31);
     box(x1,y1+2,1,ly-y1-1,rock);beacon(x1,ly,accent,.95,9);box(x1-1,ly-1,3,4,accent,.62)
    }
   }
 }
 // Eastern viaduct and belfry. Keep the middle opening dark behind the board.
 const b=448;
 for(const [x,y,s] of [[b+67,163,55],[b+394,157,66]])bank(x,y,s);
 for(let j=0;j<4;j++){
   const x=b+77+j*81;
   for(let k=0;k<81;k++){
    const run=(k-40)/39;
    const high=171+Math.round(39*(1-Math.sqrt(Math.max(0,1-run*run))));
    box(x+k,164,1,high-164,rock);dot(x+k,high,lead,.62);
   }
   box(x,162,81,2,shale);box(x,162,81,1,lead,.74);box(x,159,81,1,shale);
   for(let k=0;k<81;k+=6)box(x+k,159,1,3,shale);
   cliff(x-5,160,10,53,rock);beacon(x,158,sun[1],.55);
 }
 tower(b+86,164,10,51,sun[1]);tower(b+62,178,5,30,sun[1]);
 tower(b+409,161,9,49,sun[1]);tower(b+391,163,6,35,sun[1]);
 for(let x of [b+86,b+409])reflect(x,214,sun[1],.28);
 // Hanging gardens and the far falls.
 const o=896;
 bank(o+79,164,70);bank(o+391,139,64);
 tree(o+78,165,1.14,sun[2]);tree(o+400,142,.81,sun[2]);
 for(let x of [o+377,o+389,o+395]){
   const y=146+r(0,10);box(x,y,4,214-y,p[2],.23);box(x,y,1,213-y,p[3],.51);box(x-2,213,9,2,p[3],.37);glow(x,213,p[2],12,.22)
 }
 for(let x of [o+76,o+391])reflect(x,214,sun[2],.4);
 for(let x=o+60;x<o+442;x+=r(12,27))if(x<o+150||x>o+343)foliage(x,207,12,shale);
 // Western crystal grotto.
 const h=1344;
 bank(h+60,182,42);bank(h+390,166,58);
 for(let j=0;j<9;j++){
   const x=h+15+j*12;
   const base=r(174,209);const sz=j==3?68:r(13,49);
   crystal(x,base,sz,sun[3],r(4,8)/10,r(-12,8));glow(x,base-sz*.48,p[2],21,.10);
 }
 for(let j=0;j<4;j++){
   const x=h+342+j*17,y=118+r(-34,29);
   const w=r(7,14);cliff(x,y,w,213-y,pick([rock,shale]));
   crystal(x+w*.5,y,r(16,42),sun[3],.79);beacon(x+w*.5,y-5,sun[3],.68,7)
 }
 for(let x of [h+50,h+377])reflect(x,214,p[3],.37);
 for(let k=0;k<36;k++){
  const x=h+pick([54,385])+r(-54,54),y=r(78,157);
  if(k%3===1)crystal(x,y,r(4,8),p[3],.39);else dot(x,y,p[3],.53);
 }
 const reflected=createCanvas(coast,47),rc=reflected.getContext('2d');
 for(let y=0;y<47;y++)rc.drawImage(c.canvas,0,212-y,coast,1,r(-3,3),y,coast,1);
 for(let y=0;y<47;y++){c.globalAlpha=.32*(1-y/47);c.drawImage(reflected,0,y,coast,1,0,214+y,coast,1)}c.globalAlpha=1;
 for(const x of [-coast,0,coast]){
   source('shore0',x-42,0);source('shore1',x+522,0,true);
 }
 save(1);
 layer(edge);
 const fg=mix(ink,p[0],.18);
 function vine(x,y,len,accent){
  const drift=r(0,9);
  for(let j=0;j<len;j++){
   const xx=x+Math.round(Math.sin(j/8+drift)*1.6);box(xx,y+j,1+(j%11===0?1:0),1,fg);
   if(j%6===0)box(xx+(j%12?1:-2),y+j,2,2,mix(fg,p[2],.18))
  }
  if(R()<.38)beacon(x,y+len,accent,.68,6)
 }
 function arch(x,y,radius,mode){
  for(let j=-radius;j<=radius;j++){
   const mark=Math.abs(j/radius),drop=y*(1-mark*mark)+r(-1,1);
   box(x+j,0,1,drop,fg);if(j%3===0)box(x+j,0,1,drop,mix(fg,p[2],.12),.58);
   if(mode===2&&j%4===1)foliage(x+j,drop,8,fg);
   if(mode===3&&j%7===0)crystal(x+j,drop+r(11,25),r(16,29),mix(fg,p[2],.42),.78);
   if(mode!==3&&j%r(9,16)===0)vine(x+j,drop-3,r(7,35),sun[mode])
  }
 }
 function shore(x,y,radius,mode){
  for(let j=-radius;j<=radius;j++){
   const mark=Math.abs(j/radius),top=H-y*(1-mark*mark)+r(-1,1);
   box(x+j,top,1,H-top,fg);
   if(j%3===0)box(x+j,top-r(1,3),1,3,lead,.49);
   if(j%26===0&&mode===1){
    const h=r(6,19);box(x+j,top-h,1,h,rock);box(x+j-1,top-h-2,3,4,sun[1],.7);glow(x+j,top-h,sun[1],8,.29)
   }
   if(j%14===0&&mode===2)foliage(x+j,top-2,9,shale);
   if(j%15===0&&mode===3)crystal(x+j,top,r(6,21),mix(p[2],p[3],.24),.66,r(-4,5));
   if(j%37===0)beacon(x+j,top-5,sun[mode],.71);
  }
 }
 for(let j=1;j<=3;j++){
   const val=j*512;arch(val+9,22+j*5,101,j);arch(val+473,40-j*4,118,j);
   shore(val-21,70-j*6,128,j);shore(val+480,37+j*5,98,j);
 }
 for(let j=0;j<3;j++){
  const x=523+j*16,y=108+j*18,w=6;
  box(x,0,1,y,fg);box(x-3,y-2,w,9,fg);box(x-4,y-2,8,1,lead);
  box(x-1,y,2,5,sun[1],.72);glow(x,y+3,sun[1],13,.47);
 }
 for(let j=0;j<6;j++){vine(1100+j*6,0,r(38,88),sun[2]);vine(1442+j*5,0,r(31,72),sun[2])}
 for(let s of [-1,1])for(let j=0;j<4;j++){
  const x=(s>0?1029:1469)+s*j*7;
  branch(x,255,x+s*2,215-j*4,2,fg);box(x+s*2-1,214-j*4,3,3,p[3],.63);glow(x+s*2,215-j*4,p[3],7,.22)
 }
 for(let k=0;k<7;k++){
   const x=1554+k*8,len=r(23,80);
   stroke(x,0,x,len,fg);crystal(x,len+6,r(6,18),p[3],.71);glow(x,len,p[2],8,.22);
 }
 for(let x of [-edge,0,edge]){
  source('frame0',x-40,-40);source('frame1',x+520,-40,true)
 }
 save(2);
 return image
}
(async()=>{
 for(let i=0;i<10;i++){
  const sheet=await loadImage(root+'cave_0'+i+'.png');
  const image=ring(i,sheet),png=image.toBuffer('image/png');fs.writeFileSync(path.join(output,'ring_0'+i+'.png'),png);console.log(i,png.length)
 }
})();
