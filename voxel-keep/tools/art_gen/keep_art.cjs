// Original pixel scenery and UI atlas. Run with Node and @napi-rs/canvas.
// Integer scanlines preserve a single texel grid in the menu and reflections.
'use strict';
const fs = require('node:fs'), path = require('node:path');
const {createCanvas} = require(require.resolve('@napi-rs/canvas', {paths: [
  __dirname, path.join(require('node:os').homedir(), '.cache/codex-runtimes/codex-primary-runtime/dependencies/node')
]}));
const root = path.resolve(__dirname, '../../game/assets');
let seed = 64951, c;
const rand = () => (seed = (Math.imul(seed,1664525) + 1013904223) >>> 0) / 4294967296;
const int = (a,b) => a + Math.floor(rand()*(b-a+1));
const pick = a => a[int(0,a.length-1)];
function page(w,h) {
  c = createCanvas(w,h).getContext('2d');
  c.imageSmoothingEnabled = false;
}
function save(where) {
  const file = path.join(root,where+'.png');
  fs.mkdirSync(path.dirname(file),{recursive:true});
  fs.writeFileSync(file,c.canvas.toBuffer('image/png'));
}
function box(x,y,w,h,col,alpha=1) {
  c.globalAlpha=alpha; c.fillStyle=col; c.fillRect(Math.round(x),Math.round(y),Math.round(w),Math.round(h)); c.globalAlpha=1;
}
const dot=(x,y,col,a)=>box(x,y,1,1,col,a);
function line(x,y,u,v,col,w=1,a=1) {
  const n=Math.max(1,Math.ceil(Math.max(Math.abs(u-x),Math.abs(v-y))));
  for(let i=0;i<=n;i++)box(x+(u-x)*i/n,y+(v-y)*i/n,w,w,col,a);
}
function oval(x,y,w,h,col,alpha=1) {
  for(let j=-h;j<=h;j++) {
    let l=Math.round(w*Math.sqrt(1-j*j/(h+.35)**2));
    box(x-l,y+j,2*l+1,1,col,alpha);
  }
}
function glow(x,y,r,col,a) {
  let grad=c.createRadialGradient(x,y,0,x,y,r);
  for(const [t,s] of [[0,'ff'],[.33,'88'],[1,'00']])grad.addColorStop(t,col+s);
  c.globalCompositeOperation='lighter';box(x-r,y-r,r*2,r*2,grad,a);c.globalCompositeOperation='source-over';
}
function pine(x,y,h,col){
  for(let n=0;n<h;n++){
    let w=Math.floor((n+1)*.2*(1+(n%5)*.11));
    box(x-w,y-h+n,2*w+1,1,col);
  }
}
function tower(x,y,w,col,side){
  let a=Math.floor(w/2), left=x-a;
  box(left,y,w,177-y,col);box(left,y,Math.ceil(w*.33),174-y,side);
  box(left-1,y,w+2,4,col);box(left-1,y,w+2,1,'#4892a0',.45);
  const h=Math.round(w*1.65);
  for(let j=0;j<=h;j++){
    const m=Math.floor(Math.pow(j/h,1.55)*(a+2));
    box(x-m,y-h+j,2*m+1,1,col);
    if(m>1)box(x-m,y-h+j,Math.ceil(m*.7),1,side);
  }
}
function evening() {
  page(480,270);
  const sky=c.createLinearGradient(0,0,0,270);
  ['#050c25','#142051','#393978','#95598b','#fa9678','#ffcb8a','#9d5c80','#432d61','#100e2c'].forEach((col,i)=>sky.addColorStop(i/8,col));
  box(0,0,480,270,sky);
  for(let i=0;i<350;i++){
    const x=int(0,479),y=int(0,117);
    const col=pick(['#eaf8ff','#e3d7ff','#fff0ba']);
    dot(x,y,col,.24+rand()*.62);
    if(i%27===0){box(x-1,y,3,1,col,.65);box(x,y-1,1,3,col,.8);glow(x,y,5,'#66c3ff',.48)}
  }
  // A harvest moon behind the battlements.
  glow(393,88,97,'#ff9261',.36); glow(393,88,65,'#e58a50',.4);
  oval(393,88,37,37,'#ffcd91');oval(393,87,36,36,'#ffebb8');
  for(let y=83;y<122;y+=3){
    let r=Math.floor(Math.sqrt(36**2-(y-87)**2));box(393-r,y,r*2,1,'#ffb66f',(y-83)/74);
  }
  // Wide horizontal banks of layered peach-lit clouds.
  for(let i=0;i<42;i++){
    let x=int(-46,455),y=int(54,178),w=int(23,94);
    if(x<410&&x>324&&y<95)continue;
    for(let j=0;j<9;j++){
      let xx=x+int(0,w),yy=y-int(0,3);
      box(xx,yy,int(9,42),int(1,3),'#ffe4c3',.07);
      if(j%3===1)box(xx,y+1,int(4,27),1,'#ffcf99',.30);
    }
  }
  for(let j=0;j<4;j++){
    const base=150+j*28,col=['#81507b','#51376b','#302454','#1a173d'][j];
    let x=-8,a=base;
    while(x<488){
      let n=int(10,42), b=base+int(-29,15);
      for(let m=0;m<n;m++){
        let y=Math.floor(a+(b-a)*m/n)+int(0,1);
        box(x+m,y,1,270-y,col);
        if(rand()<.29)pine(x+m,y+2,int(3,9),col);
        if(j===1 && rand()<.055)tower(x+m,y-8,int(4,9),col,col);
      }
      x+=n;a=b;
    }
    let fog=c.createLinearGradient(0,base-5,0,base+25);
    fog.addColorStop(0,'#dd8c9200');fog.addColorStop(1,'#e798a567');
    box(0,base-5,480,100,fog);
  }
  for(let i=0;i<7;i++){
    const y=185+i*14,x=int(150,465);
    for(let j=0;j<40;j++)box(x+int(-100,100),y+int(-2,2),int(5,68),1,'#ffd6bc',.05);
  }
  for(let i=0;i<12;i++) {
    const x=225+i*19,y=int(201,246);
    box(x,y,7,270-y,'#1b1636');box(x-1,y,9,2,'#543155');
    if(i%3===2){dot(x+3,y+3,'#ffcf89');glow(x+3,y+3,6,'#ff792b',.63)}
  }
  for(let i=0;i<140;i++){
    const x=int(0,479), h=int(4,23)+Math.round((Math.abs(x-301)/105)**3*5);
    pine(x,270,h,'#0b0e28');
  }
  for(let s of [1,-1]){
    let edge=s===1?0:479;
    for(let i=0;i<32;i++)pine(edge+s*int(0,47),271,int(22,84),'#0c1029');
    for(let i=0;i<62;i++){
      let x=edge+s*i,y=230+Math.floor(i*.65);
      line(x,y,x+s*3,y-int(4,14),'#1a1b39');
      if(rand()>.82){box(x,y-7,2,2,'#ffc672');glow(x,y-7,6,'#ed5237',.47)}
    }
  }
  let shade=c.createLinearGradient(0,0,258,0);
  shade.addColorStop(0,'#070c28ed');shade.addColorStop(.62,'#100f3266');shade.addColorStop(1,'#180c2500');
  box(0,0,258,270,shade);
  save('ui/evening');
}
function standard(){
  page(174,270);
  const cloth=c.createLinearGradient(0,0,0,261);
  for(let [t,col] of [[0,'#3c1736'],[.13,'#8a2841'],[.36,'#782341'],[.64,'#571939'],[.98,'#291534']])cloth.addColorStop(t,col);
  for(let x=0;x<174;x++){
    const d=Math.min(x,173-x);
    const h=260-Math.round(d*.32);
    box(x+4,0,1,h+5,'#140f28',.48);
    box(x,0,1,h,cloth);
    box(x,0,1,h,'#160f26',.07*(1+Math.cos(x*.124))+(d<12?.20:0));
    if(d===2||d===6)box(x,0,1,h-(d===2?2:6),'#d79658',d===2?.84:.46);
    if(d>2)dot(x,h-3,'#dd9963',.9);
    if(d>6)dot(x,h-7,'#da8b61',.62);
    if(d===0)box(x,0,1,h,'#351331');
    if(d===1)box(x,0,1,h,'#f1b469');
    if(d===4)for(let y=12;y<249;y+=16)box(x,y,1,3,'#ffc777');
    for(let y=0;y<h;y++)if((x+y)%5===0)dot(x,y,'#f07a62',.04);
  }
  for(let side of [1,-1]){
    const x=87,d=side;
    for(let i=0;i<7;i++){
      let u=x+(9+i*3)*d,v=22-Math.round(i*i*.17);
      line(u,v,u+3*d,v-1,'#df905e');
      line(u,v-1,u+d,v-4,'#ffce81');
      line(u+d,v+1,u+d*3,v+2,'#db9462');
    }
    for(let row of [88,200]){
      box(side===1?94:27,row,53,1,'#e39e64',.62);
      box(side===1?101:41,row+2,32,1,'#c98258',.41);
      for(let j=-2;j<=2;j++)box(87+j,row-2+Math.abs(j),1,5-2*Math.abs(j),'#ffdc8a');
    }
  }
  for(let j=0;j<16;j++){
    let h=10+Math.round(4*Math.sin(j*Math.PI/7.5)**2);
    box(79+j,h,1,21-h,'#e79c50');
    box(79+j,h,1,2,'#ffe5a2');
  }
  box(80,22,14,1,'#ffdb83');box(86,13,2,6,'#8c2743');box(85,15,4,2,'#8c2743');
  save('ui/royal_standard');
  page(134,22);
  for(let x=0;x<134;x++){
    let inset=Math.min(1,Math.min(x,133-x)/12);
    let e=Math.round((1-inset)*10);
    box(x,e,1,22-2*e,'#ec8b4b',.29*inset);
    dot(x,e,'#ffd16f',inset*.76);dot(x,21-e,'#ffc375',inset*.76);
  }
  save('ui/frame_selection');
  page(19,9);
  box(0,4,5,1,'#ffe793');box(4,0,2,9,'#ce7540');box(4,1,1,7,'#ffdd81');
  box(6,3,11,3,'#ffd876');box(7,3,10,1,'#fff9d4');box(7,5,9,1,'#d48343');
  box(16,4,3,1,'#ffe7ad');box(3,3,3,3,'#ffe69f');dot(4,4,'#c24246');box(0,3,2,3,'#ffcd64');
  save('ui/sword_cursor');
}
evening();standard();

// 48 x 40 knight with a planted sword, fluttering scarf and hinged visor.
const ink='#09152d', s0='#293b63', s1='#527297', s2='#92b9d2', s3='#d9eced', white='#fff9da',
      gold='#ffc45c',sun='#fff3a1', bronze='#aa5939', red='#de374a', hot='#ff754f', dark='#852346',cyan='#77ffe5';
function armor(x,y,w,h,col,cut=1){
  box(x+cut,y,w-cut*2,h,col);box(x,y+cut,w,h-cut*2,col);
}
function knight(f) {
  page(48,40);
  const k=[0,1,1,0,-1,-1][f];
  // Brocade with a wind-driven split tip.
  for(let j=0;j<18;j++){
    let yy=25+Math.round(Math.sin(j*.35+f*Math.PI/3)*j/10)+Math.floor(j/5);
    const x=27+j,h=11-Math.floor(j*.33);
    box(x,yy-1,1,h+2,ink);box(x,yy,1,h,dark);box(x,yy,1,Math.floor(h*.64),red);
    if(j<10 || j%3===1)dot(x,yy,hot);
    if(j>12)box(x,yy+3,1,Math.floor((j-12)*.67),ink);
  }
  for(let x of [16,25]){
    armor(x,32,8,7,ink);box(x+1,33,6,4,s0);box(x+1,34,5,2,s2);box(x+1,34,2,1,s3);
    box(x+1,36,6,1,s1);
  }
  armor(15,23,18,12,ink,2);armor(16,24,16,10,s0,2);box(18,26,10,5,'#1782a1');box(19,26,3,4,'#52d6d0');
  box(18,31,9,2,bronze);box(22,31,3,2,gold);dot(23,31,sun);
  // Curved red crest and brass mount.
  for(let i=0;i<17;i++){
    let y=Math.round(2+.049*(i-6)**2+k*i/13);
    let h=i<3?6:Math.max(2,5-Math.floor(i/5));
    box(21+i,y-1,1,h+2,ink);box(21+i,y,1,h,dark);box(21+i,y,1,h-1,red);dot(21+i,y,hot);
  }
  box(20,6,7,3,ink);box(21,6,5,3,bronze);box(21,6,3,2,gold);
  armor(13,8,21,17,ink,4);armor(12,11,23,12,ink,2);
  armor(14,9,19,15,s1,3);armor(15,9,15,13,s2,3);armor(16,9,10,11,s3,2);
  box(16,11,4,2,white);box(18,10,4,1,white);box(14,14,18,2,s3);
  box(21,9,4,7,bronze);box(21,9,3,7,gold);box(21,10,1,5,sun);
  box(28,10,1,2,s3);box(30,12,1,2,s2);box(31,13,1,3,s2);
  armor(13,15,20,9,s0);armor(14,16,17,7,ink);box(15,16,15,1,'#142442');
  for(let x of [17,25]){
    box(x,18,3,3,'#19718b');box(x,17,2,f===5?1:4,cyan);dot(x,17,white);
    if(f===5)box(x,18,3,4,ink);
  }
  box(14,22,16,1,s1);box(16,22,8,1,s2);
  box(31,16,3,6,s1);box(32,17,2,3,bronze);box(32,17,2,2,gold);
  box(22,15,1,3,gold);box(21,15,3,2,sun);
  // Scarf.
  armor(15,23,18,4,dark);box(17,23,14,2,red);box(17,23,9,1,hot);box(18,25,7,1,red);
  armor(29,23,5,5,ink);armor(30,24,3,3,gold);dot(31,25,sun);
  // Sword, hilt and left glove.
  line(13,28,4,37,ink,3);line(15,29,6,38,ink,2);
  line(13,29,5,37,s2,2);line(12,29,5,36,white);line(14,30,7,37,'#4dd3da');dot(5,38,cyan);
  line(10,26,16,32,ink,2);line(10,26,16,32,gold);box(11,25,2,2,bronze);box(16,31,2,2,bronze);
  armor(12,24,7,6,ink);armor(13,25,5,4,s1);box(14,25,3,2,s3);dot(13,26,s2);box(14,28,3,1,s0);
  // Enamel kite shield.
  for(let j=0;j<13;j++){
    let w=j<2?3+j*2:Math.min(5,12-j);
    for(let i=-w;i<=w;i++){
      let edge=Math.abs(i)===w,trim=Math.abs(i)===w-1||j===1;
      dot(32+i,25+j,edge||j===0?ink:trim?i<=0?gold:bronze:i<0?'#256389':'#173558');
    }
  }
  line(32,28,32,33,sun);line(30,30,34,30,sun);box(31,29,3,3,gold);dot(32,30,cyan);
  dot(29,27,white);
}
for(let f=0;f<6;f++){
  knight(f);
  save('ui/knight_'+f);
}
knight(0);
const hero=c.canvas;
page(1024,1024);
function roundPlate(margin,col){
  const a=margin,r=195;
  for(let y=a;y<1024-a;y++){
    let dy=Math.max(r+a-y,y-1023+a+r,0);
    let x=a+r-Math.round(Math.sqrt(r*r-dy*dy));
    box(x,y,1024-x*2,1,col);
  }
}
roundPlate(70,'#07142d');roundPlate(84,'#3d899f');roundPlate(96,'#102b4a');
glow(520,482,392,'#177985',.85);
c.drawImage(hero,11,0,26,30,148,74,728,840);
save('ui/keep_icon');
// Nine-patch margins are six physical texels on every side.
for(let [name,panel,edge,highlight,depth] of [
  ['slate','#0a1830ec','#385570','#587d91','#040e23'],
  ['dialog','#0d1b36fc','#52b6b7','#abf4d9','#041027'],
  ['button','#10223ffc','#40607b','#587e90','#061326'],
  ['primary','#79efd4','#bdfff1','#fff7cb','#167882'],
  ['focus','#214463','#81ead7','#b4ffea','#06172c'],
  ['card','#152744','#395871','#547489','#060c20'],
  ['chosen','#183b4d','#72eaca','#ffebb7','#0e515f'],
  ['ember','#231c32f8','#af7048','#efbc76','#0c1026'],
  ['gauge','#314365','#314365','#435678','#293959'],
  ['stamina','#55dfd2','#55dfd2','#9affde','#1b9faa'],
  ['life','#ff5863','#ff5863','#ffb078','#b72458'],
  ['chain','#ffb354','#ffb354','#ffe486','#cf603d']
]){
  page(24,24);
  armor(0,1,24,23,depth,2);armor(0,0,24,22,edge,2);armor(2,2,20,18,panel,1);
  box(3,0,18,1,highlight);
  if(['chosen','dialog','ember','primary'].includes(name)){
    box(1,2,2,2,highlight);box(21,2,2,2,highlight);box(1,18,2,2,edge);box(21,18,2,2,edge);
  }
  save('ui/frame_'+name);
}
page(64,64);glow(32,32,32,'#ffffff',1);save('ui/halo');
