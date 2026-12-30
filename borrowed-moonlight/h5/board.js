// Orthographic board. All distances in here are tile units, including the
// elevation of a hit. Only the rules engine decides what receives moonlight.
(() => {
  'use strict';
  const PI = Math.PI, quarter = PI / 2, tilt = .77, rise = .525;
  const mix = (a,b,u) => a+(b-a)*u;
  const ease = u => u*u*(3-2*u);
  const flame = ['     x   ','    xx   ','  x xxx  ',' xx xxx x',' xxxxxxxx','xxxxoxxxx','xxxoooxxx',' xxoooxx ','  xxxxx  '];
  const drop = ['    x    ','   xxx   ','   xxx   ','  xxxxx  ',' xxxxxxx ',' xxoxxxx ',' xxoxxxx ','  xxxxxx ','   xxxx  '];
  const palettes = [
    ['#86bce8','#497bb7','#254b86','#173057'], ['#cfbdf9','#7f77bd','#594982','#2c285e'],
    ['#f5d6a8','#a07d7a','#664966','#342e51'], ['#b3bcff','#6968bf','#474183','#2b2558'],
    ['#95d8df','#518fa0','#276277','#153d59'], ['#edbcda','#a1689b','#75467a','#44295e'],
    ['#9bdccf','#498e9e','#206274','#17364d'], ['#ffc2a2','#bb776e','#884757','#512c4a'],
    ['#d1eaff','#779dcb','#47688f','#22395d']
  ];
  const stones = [
    [.34,.50,.70],[.51,.43,.66],[.55,.46,.50],[.40,.42,.70],[.29,.54,.62],
    [.58,.38,.59],[.28,.55,.61],[.57,.39,.39],[.43,.58,.75]
  ];
  let c, t, a, co, si;
  function grad(x,y,X,Y,...cols) {
    const g = c.createLinearGradient(x,y,X,Y);
    cols.forEach((v,i)=>g.addColorStop(i/(cols.length-1),v));
    return g;
  }
  function glow(x,y,r,col) {
    const g = c.createRadialGradient(x,y,0,x,y,r);
    g.addColorStop(0,col); g.addColorStop(1,col.slice(0,7)+'00');
    c.fillStyle=g; c.fillRect(x-r,y-r,2*r,2*r);
  }
  function poly(pts,col,line,w) {
    c.beginPath(); for (let i=0;i<pts.length;i+=2) c.lineTo(pts[i],pts[i+1]);
    c.closePath();
    if(col){ c.fillStyle=col; c.fill(); }
    if(line){ c.strokeStyle=line; c.lineWidth=w; c.stroke(); }
  }
  function ring(x,y,rx,ry,col,w,outlineWidth) {
    c.beginPath(); c.ellipse(x,y,rx,ry,0,0,2*PI);
    if(outlineWidth){ c.fillStyle=col; c.fill(); col=w; w=outlineWidth; }
    if(w){ c.lineWidth=w; c.strokeStyle=col; c.stroke(); }
    else {c.fillStyle=col; c.fill();}
  }
  function plane(x=0,y=0,angle=a) {
    c.save(); c.translate(x,y); c.scale(1,tilt); c.rotate(angle);
  }
  function cut(r,b,col,line,w) {
    const k=r-b;
    poly([-k,-r,k,-r,r,-k,r,k,k,r,-k,r,-r,k,-r,-k], col,line,w);
  }
  function prism(r,b,h,top,left,right,edge,outline='#132944') {
    // Project a bevelled square into eight vertical facets, drawing visible
    // sides only. Unlike a sprite this silhouette changes throughout a turn.
    const k=r-b, v=[[-k,-r],[k,-r],[r,-k],[r,k],[k,r],[-k,r],[-r,k],[-r,-k]];
    const q=v.map(([x,y])=>[co*x-si*y,tilt*(si*x+co*y)]);
    for (let i=0;i<8;i++) {
      const [x,y]=q[i], [X,Y]=q[(i+1)%8];
      if(X>=x) continue;
      const col = (Y-y)>.001 && (Y-y)>.42*(x-X) ? left:right;
      poly([x,y,X,Y,X,Y+h,x,y+h],col,outline,.012);
    }
    plane(); cut(r,b,top,edge,.019); c.restore();
  }
  function floor(m,i,colors,view,gpu) {
    const [hi,lo,side,deep]=colors;
    const gap=m.gaps.includes(i), gold=m.trait==='ferry';
    if(gap && i!==m.bridge) {
      plane(); cut(.48,.06,'#0411298c','#487797',.023);
      for(const x of [-1,1]) for(const y of [-1,1]){
        c.fillStyle=gold?'#ffcf6c':'#71b5d9'; c.fillRect(x*.36-.079,y*.455-.027,.158,.054);
      }
      c.restore();return;
    }
    if(!gpu&&!gap)Porcelain.slab(c,{a,tilt,rise,z:m.z[i],colors,i});
    const ice=m.ice[i], active=ice&&Rules.canGlide(m,i,view), wet=m.c[i]===-1;
    const top=gap?'#27dbc6':active?'#68bcff':'#2c80a5';
    if(gap)prism(.487,.052,.18,top,side,deep,active?'#ddffff':hi+'c0');
    plane();
    if(!gpu&&(active||wet))cut(.452,.035,top,active?'#dcffff99':'#ecffff33',.014);
    if(active){
      poly([-.46,.15,.16,-.46,.34,-.46,-.46,.34],'#deffff60');
      poly([-.15,.47,.46,-.14,.46,-.06,-.07,.47],'#ecffffa0');
    }
    if(m.moon.includes(i)||gap&&gold) {
      ring(0,0,.23,.23,'#fff0a7'); ring(.079,-.06,.196,.196,active?'#79caff':gap?'#27dbc6':lo);
    } else if(wet){
      for(let n=0;n<2;n++) {
        const x=.13*Math.sin(i+t+n*3);
        c.fillStyle='#a6feff70';c.fillRect(x-.16,-.19+n*.31,.28,.032);
      }
    }
    if(gap) {
      c.fillStyle=gold?'#ffe990':'#ddffff';
      for(const x of [-.46,.4]) c.fillRect(x,-.42,.06,.84);
    }
    if(m.portals.includes(i)){
      c.save();
      glow(0,0,.78,'#a340ff9e');
      ring(0,0,.46,.46,'#493578');
      ring(0,0,.403,.403,grad(-.24,-.29,.21,.36,'#451f97','#a079f3','#efc1ff'));
      ring(0,0,.366,.366,'#9a53fc','#8351b9',.035);
      glow(0,0,.35,'#5521aac5');
      for(let j=0;j<3;j++){
        const k=(t*.46+j/3)%1;
        c.globalAlpha=k;
        ring(.035*Math.cos(t*3+k*7),.035*Math.sin(t*3+k*7),.062+.237*k,.061+.237*k,'#eedaff',.035);
      }
      c.globalAlpha=1;
      c.rotate(t*.32); c.fillStyle='#fff2ff';
      for(let j=0;j<4;j++){ c.fillRect(-.044,.366,.088,.079); c.rotate(quarter); }
      c.restore();
    }
    if(i===m.mirror) {
      c.rotate(PI/4); cut(.29,.05,'#ed90fb','#fff',.03);
      cut(.20,.03,'#50e6fb','#6f4cc2',.045);
    }
    c.restore();
  }
  function crystal(blue,small=false,solid=false) {
    const h=.925*rise;
    if(!solid)glow(0,-.1,.87,blue?'#26fff661':'#ff691f79');
    c.save();c.translate(0,-h);
    if(!solid)Porcelain.box(c,{a,tilt,rise,h,blue,time:t});
    if(!small){
      glow(0,0,.56,blue?'#83ffff59':'#ffde633d');
      plane(0,0,.215);
      const icon=blue?drop:flame;
      for(let y=0;y<icon.length;y++) for(let x=0;x<9;x++){
        const ch=icon[y][x]; if(ch===' ') continue;
        c.fillStyle=ch==='x'?'#fffff4':blue?'#68cfee':'#ffcf43';
        c.fillRect((x-4.5)*.06,(y-4.5)*.064,.067,.071);
      }
      c.restore();
      if(blue){
        const v=.5+.5*Math.cos(t*2.1);
        glimmer(-.276,-.224,.047*v,'#edffff');
        glimmer(.309,.192,.053*(1-v),'#edffff');
      }else{
        for(let n=0;n<2;n++){
          const k=(t*.74+n*.55)%1;
          c.fillStyle='#fff6be'; c.fillRect((n?1:-1)*(.23+Math.cos(t*3)*.072),-.21-k*.42,.05*(1-k),.06*(1-k));
        }
      }
    }
    c.restore();
  }
  function shadow(r=.44) {
    c.save(); c.translate(-.042,.126);c.scale(1,.64);
    glow(-.069,.068,1.41*r,'#08132dc1');
    ring(-.087,.109,r*.98,r*.76,'#08162e46');
    ring(.028,-.051,r*.8,r*.63,'#070f2d61');
    c.restore();
  }
  // The miniature is a second live view of the room. Keep its gates on the
  // same sides as the enlarged courtyard and align the skylight to its centre.
  function courtyard(g) {
    const m=g.worlds[1];
    glow(0,-.042,.74,'#ffba4d66');
    c.save();c.translate(0,-.131);
    prism(.472,.055,.144,'#785440','#714531','#492d3e','#ffde82','#49283c');
    plane(0,.095);cut(.464,.06,null,'#da8b38',.032);c.restore();
    const unit=.785/Math.max(m.w,m.h);
    const cells=positions(m,a);
    const order=m.c.map((_,i)=>i).sort((i,j)=>cells[i][2]-cells[j][2]);
    for(const i of order){
      if(m.c[i]===-2)continue;
      const [x,y]=cells[i],red=m.c[i]>0,blue=i===m.b;
      c.save();c.translate(x*unit,y*unit);
      plane(); cut(unit*.46,.006,m.c[i]===-1?'#73ddd3':'#ffdf9e');c.restore();
      if(red||blue){
        c.translate(0,-unit*.32);
        prism(unit*.44,.013,unit*.31,blue?'#45edea':'#ff4926','#e98d50',blue?'#438baf':'#bc3936','#ffbf6e','#904333');
        glimmer(0,-.006,unit*.19,'#ffffc0');
      }else if(i===m.p){
        ring(0,-.018,unit*.36,unit*.35,'#ffffff','#77718b',.01);
      }
      c.restore();
    }
    plane(0,-.032);
    for(let d=0;d<4;d++){
      const door=g.doors.includes(d);
      if(door){
        c.fillStyle='#251e36';c.fillRect(-.15,-.49,.30,.112);
        c.fillStyle='#ffeba5';c.fillRect(-.14,-.414,.28,.043);
        c.fillStyle='#aeffff';c.fillRect(-.094,-.478,.188,.026);
      }
      for(const [left,right] of (door?[[-.472,-.15],[.15,.472]]:[[-.472,.472]])){
        c.fillStyle='#99562e';c.fillRect(left,-.477,right-left,.107);
        c.fillStyle=grad(left,0,right,0,'#d79238','#fbe69e','#f1bf5a');
        c.fillRect(left,-.488,right-left,.077);
        c.fillStyle='#fff6ba';c.fillRect(left,-.489,right-left,.024);
        c.fillRect(left,-.487,.03,.089);
      }
      c.rotate(quarter);
    }
    c.restore();c.restore();
  }
  function bomb() {
    const energy=.46+.23*Math.sin(t*2.9);
    c.save();c.translate(0,-.326);
    prism(.387,.117,.329,grad(-.31,-.29,.32,.31,'#705274','#342a49','#17192e'),
      '#493559','#211834','#d89055','#191738');
    plane(0,.267);cut(.385,.12,null,'#be6347',.034);c.restore();
    plane();
    cut(.317,.098,null,'#ffaf5066',.025);
    ring(0,0,.247,.247,'#1c172d');ring(0,0,.214,.214,'#f49259',.021);
    for(let j=0;j<4;j++){
      c.fillStyle='#ffd683';c.fillRect(-.249,-.269,.047,.047);
      c.rotate(quarter);
    }
    c.fillStyle='#ffe197';c.fillRect(-.034,-.138,.068,.172);c.fillRect(-.034,.068,.068,.062);
    c.restore();
    poly([.09,-.23,.12,-.398,.247,-.44,.26,-.405,.18,-.362,.17,-.223],'#ec9769','#44213a',.019);
    glow(.24,-.435,.31+energy*.17,'#ff7225ce');
    glimmer(.24,-.44,.047+.068*energy,'#fff8a9');
    for(let n=0;n<3;n++){
      const u=(t*1.37+n*.347)%1;
      glimmer(.254+.167*u*Math.cos(n*2),-.446-.29*u,.033*(1-u),'#ffd593');
    }
    c.restore();
  }
  function kitten(img,moving,win) {
    const jump=win?Math.abs(Math.sin(t*6))*.25:moving*.13;
    const breathe=.016*Math.sin(t*3.3);
    const w=1.015, h=w+breathe;
    c.save();c.imageSmoothingEnabled=false;
    c.translate(0,-jump+.218);
    c.rotate(win?.13*Math.sin(t*6):moving*.075);
    glow(0,-.42,.84,'#ffffe764');
    if(img && img.width){
      c.drawImage(img,-w*.5,-h,w,h);
      if(t%4>3.86||win){
        for(const x of [-.21,.136]){
          c.fillStyle='#fff9ee';c.fillRect(x,-h*.645,.13,.175);
          c.fillStyle='#222442';c.fillRect(x,-h*.55,.13,.036);
        }
      }
    }
    c.restore();
  }
  // The bridge, receiver and shaft share the same grid plane as the physical
  // mesh. A ray that fades in midair has neither a footprint nor a bright tip.
  function landing(blue,trace,bridge=false) {
    c.save();
    const color=blue?'#92ffff':'#ffbd68';
    glow(0,0,.68,blue?'#08fef968':'#ff702a54');
    plane();
    cut(.446,.047,grad(-.26,-.42,.25,.46,...(blue?['#23cfc2a6','#18fff584','#4bfcef98']:
      ['#f55a2990','#ffa55291','#e8582188'])),color+'b5',.022);
    if(trace) {
      c.rotate(PI*.25);cut(.202,.028,null,'#f3fff7',.031);
      cut(.112,.02,'#c4ffff8e');
    }else{
      // Ripples die out inside the single receiver, never across its seam.
      cut(.432,.04);c.clip();
      for(let n=0;n<3;n++){
        const phase=(t*.38+n/3)%1,r=.055+.62*phase;
        c.globalAlpha=(1-phase)*.71;
        ring(0,0,r,r,color,.031);
      }
    }
    c.restore();
    if(bridge) {
      for(const x of [-.413,.413]){
        c.fillStyle='#f2ffff';c.fillRect(x-.013,-.45,.026,.9);
        for(const y of [-.431,.371]){c.fillStyle='#ffdc84';c.fillRect(x-.046,y,.092,.066);}
      }
    }
    c.restore();
  }
  function beam(p,q,blue,fade) {
    const [x,y]=p,[X,Y]=q, r=blue?'#55fff9':'#ff854b';
    const len=Math.hypot(X-x,Y-y);
    if(len<.03)return;
    c.save();c.translate(x,y);c.rotate(-Math.atan2(X-x,Y-y));
    // A feathered cone with a bright centre. Additive blending leaves raised
    // tiles and the specular highlights of a receiving crate legible.
    c.globalCompositeOperation='lighter';
    const g=grad(0,0,0,len,r+'02',r+'08',r+'09',fade?r+'03':r+'0a',fade?r+'00':r+'10');
    for(let n=0;n<10;n++){
      const w=.028+.034*n,b=w*(1.04+.14*Math.min(len,3));
      poly([-w,0,w,0,b,len,-b,len],g);
    }
    if(blue)for(let n=0;n<6;n++){
      const k=((t*.56+n*1.618+x+7)%1+1)%1,w=.014+.012*Math.sin(PI*k);
      c.globalAlpha=.61*Math.sin(k*PI);
      c.fillStyle='#cbffff';
      c.fillRect(.19*Math.sin(n*14.4+t*1.78),k*len,w,w*1.51);
    }
    c.restore();
  }
  function glimmer(x,y,s,ink) {
    c.fillStyle=ink;
    c.fillRect(x-s,y-s*.16,s*2,s*.32);
    c.fillRect(x-s*.14,y-s*1.28,s*.28,s*2.56);
  }
  function moonlight(cx,cy,bw,bh,top,memory){
    const X=cx+bw*.14,Y=top-.8,span=cy-Y+bh*.42;
    const tint=memory?'#b0a5ff':'#a0dcff',drift=.12*Math.sin(t*.45);
    if(span<1)return;
    c.save();c.globalCompositeOperation='lighter';
    const g=grad(X,Y,cx,Y+span,tint+'03',tint+'05',tint+'03',tint+'01',tint+'00');
    for(let i=0;i<11;i++){
      const r=.095+.102*i,w=1.65*r;
      poly([X+drift-r,Y,X+drift+r,Y,cx-.35+w,Y+span,cx-.35-w,Y+span],g);
    }
    for(let i=0;i<9;i++){
      const x=X+.97*Math.sin(i*5.1+t*.136),e=x-X+cx-.35;
      poly([x,Y,x+.099,Y,e+.26,Y+span,e,Y+span],g);
    }
    if(memory){
      const y=Y+span*.31;
      for(let i=0;i<3;i++)ring(X-.33,y+i*.138,.68-i*.103,.145-i*.025,'#d7c0fc87',.018);
    }
    glow(X-.1,Y+span*.24,1.5,tint+'16');
    for(let i=1;i<=32;i++){
      const k=(i*.371+t*.056)%1;
      const x=mix(X,cx-.35,k)+Math.sin(i*49.71)*(.89+i%6*.34)+.18*Math.sin(t*.57+i);
      const y=Y+k*span;
      c.globalAlpha=Math.pow(Math.sin(k*PI),2)*(.59+.37*Math.sin(2*t+i*185));
      if(i%6===1)glimmer(x,y,.045,'#fff4b9');
      else {c.fillStyle=i%3?'#dcffff':'#ffd98b';c.fillRect(x,y,.026,.026);}
    }
    c.restore();
  }
  function wash(x,y,i,blue) {
    c.save();c.translate(x,y+.43);
    c.globalCompositeOperation='lighter';
    const col=blue?'#32e1ff':'#ff814b';
    c.save();c.scale(.75,1.35);glow(0,.19,1.04,col+'25');c.restore();
    c.fillStyle=col;
    for(let j=0;j<19;j++){
      const f=j/18,h=.4+.22*Math.sin(j*14+i+t*1.53);
      c.globalAlpha=(.18+.09*Math.sin(j+t*5))*(1-f);
      c.fillRect(-h*.5+.12*Math.sin(j*4+t*2),f*1.36+.043*Math.sin(j*38+t*2.6),h,.025);
    }
    c.restore();
  }
  // Small tufts of sea thrift grow out of the outside seams of the quay.
  function bloom(i,x,y){
    c.save();c.translate(x,y);
    ring(-.027,.004,.121,.047,'#0922368c');
    for(let k=0;k<5;k++){
      const s=(k-2)*.041,h=.052+.079*Math.abs(Math.cos(i+2*k));
      c.fillStyle=k%2?'#316964':'#23505a';c.fillRect(s,-h,.043,h);
      c.fillStyle=k%2?'#92c987':'#5fa47d';c.fillRect(s,-h-.014,.044,.044);
    }
    if(i%3){
      c.translate(.019*Math.sin(i+t*1.8),-.129);
      c.fillStyle='#edf9de';c.fillRect(-.026,-.081,.052,.136);c.fillRect(-.065,-.035,.13,.054);
      c.fillStyle='#ffbd51';c.fillRect(-.023,-.034,.049,.045);
    }
    c.restore();
  }
  function splash(p,frames,layer,elapsed) {
    // Time the front of the wave in real milliseconds, including when the
    // move was a slower quarter turn. Follow the board if it turns again.
    const delay=Math.min(66,345/frames.length);
    for(let n=0;n<frames.length;n++){
      const frame=frames[n];
      if(frame.layer!==layer)continue;
      const k=(elapsed-n*delay)/380;
      if(k<0||k>=1)continue;
      for(const v of frame.waves){
        if(v.to<0||v.from<0||v.stack||v.shadow||v.mirror||v.echo)continue;
        const [x,y]=p[v.from],[X,Y]=p[v.to];
        if(Math.hypot(x-X,y-Y)>1.22)continue;
        c.save();c.globalAlpha=1-k;
        for(let j=0;j<4;j++){
          const f=Math.max(0,Math.min(1,k*3.4-j*.054));
          const dx=mix(x,X,f),dy=mix(y,Y,f)-1.2*f*(1-f);
          ring(dx,dy,.089-j*.011,.082-j*.012,j?'#34d7e5':'#d5ffff');
        }
        c.restore();
      }
      for(const item of frame.changes){
        const [x,y]=p[item.i];c.save();c.translate(x,y);
        c.globalAlpha=1-k;
        glow(0,-.09,.92,'#69ffffbd');
        ring(0,0,.16+k*.56,.11+k*.37,'#afffff',.042*(1-k)+.009);
        for(let j=0;j<9;j++){
          const angle=j*2.4+item.i,dist=(.45+.09*(j%4))*Math.sqrt(k);
          const X=Math.cos(angle)*dist,Y=Math.sin(angle)*dist*.63-(1.55+.35*(j%3))*k*(1-k);
          if(j%3===0)glimmer(X,Y,.081*(1-k),'#fff5b2');
          else ring(X,Y,.035,.06*(1.18-k),j%2?'#e5ffff':'#60edff');
        }
        c.restore();
      }
    }
  }
  function positions(m,angle) {
    const cos=Math.cos(angle),sin=Math.sin(angle);
    return m.c.map((v,i)=>{
      const x=i%m.w-m.w/2+.5,y=Math.floor(i/m.w)-m.h/2+.5;
      return [x*cos-y*sin,(x*sin+y*cos)*tilt-m.z[i]*rise,(x*sin+y*cos)*tilt];
    });
  }
  function bounds(m,points) {
    let l=Infinity,r=-Infinity,u=Infinity,b=-Infinity;
    for(let i=0;i<m.c.length;i++){
      if(m.c[i]===-2)continue;
      const [x,y,d]=points[i]; l=Math.min(l,x);r=Math.max(r,x);
      u=Math.min(u,y);b=Math.max(b,d);
    }
    return [(l+r)/2,(u+b-.15)/2,r-l+1.5,b-u+2.02];
  }
  function paint(ctx,area,g,options) {
    c=ctx; t=options.time;
    const {anim,kit,win,island}=options, l=g.layer;
    const warp=anim?.op?.warp,entering=warp&&anim.fraction<.55;
    const u=anim?ease(Math.min(1,anim.fraction/(warp?.55:1))):1;
    const old=anim?anim.from:g;
    const base=.215;
    const turn=((old.view-g.view+5)%4-1)*quarter;
    a=base-g.view*quarter-turn*(1-u);
    co=Math.cos(a);si=Math.sin(a);
    // Preserve incoming crates until they have reached their new positions.
    // Briefly show the actual contact before a wave removes the receiving
    // surface. Keep static beams lit during ordinary walking animations.
    const touching=anim?.op?.arrived && (anim.fraction-1)*anim.ms<72;
    const shown=entering?warp.transit:touching?anim.op.arrived:g;
    const lit=u===1 || anim?.op?.type==='walk';
    const m=shown.worlds[l], prev=old.worlds[l], outer=g.worlds[0];
    const p=positions(m,a), [cx,cy,bw,bh]=bounds(m,p);
    const scale=Math.min(area.w/bw,area.h/bh,area.cap);
    const offX=area.x+area.w/2-cx*scale, offY=area.y+area.h/2-cy*scale;
    const colors=palettes[island], light=Rules.light(shown);
    const order=p.map((_,i)=>i).filter(i=>m.c[i]!==-2).sort((i,j)=>p[i][2]-p[j][2]);
    const hit=[];
    c.save();c.translate(offX,offY);c.scale(scale,scale);
    if(old.layer!==l && u<1) {
      const zoom=.88+.12*u;
      c.translate(cx,cy);c.scale(zoom,zoom);c.translate(-cx,-cy);
      c.globalAlpha=.42+.58*u;
    }
    for(const i of order) {
      const [x,,d]=p[i];
      if(m.gaps.includes(i))continue;
      glow(x-.12,d+.46,1.45,'#02102d88');
      plane(x-.09,d+.33);cut(.52,.057,'#020f207a');c.restore();
      if(i===m.b||m.c[i]>0)wash(x,d,i,i===m.b);
      if(i%2===0) {c.fillStyle='#65f4ff37';c.fillRect(x-.26,d+.89+Math.sin(t+i)*.037,.52,.028);}
    }
    const targets=l?light.windows.map(v=>({...v,j:v.dst})):light.rays;
    // Use one interpolation for the mesh, its screen-space sigil and contact shadow.
    function origin(i) {
      if(u>=1||l!==old.layer)return i;
      const mv=anim.op?.moves?.find(v=>v.l===l&&v.tl===l&&v.to===i);
      const start=i===m.p?prev.p:i===m.b?prev.b:i===m.gold?prev.gold:i===m.bomb?prev.bomb:mv?mv.from:i;
      return start>=0?start:i;
    }
    const objects=[];
    for(const i of order)if(i===m.b||m.c[i]>0){
      const j=origin(i);
      objects.push({i,blue:i===m.b,x:mix(j%m.w,i%m.w,u)-m.w/2+.5,
        y:mix(Math.floor(j/m.w),Math.floor(i/m.w),u)-m.h/2+.5,z:mix(m.z[j],m.z[i],u)});
    }
    const gpu=globalThis.Tabletop?.draw(c,{m,order,objects,a,cx,cy,bw,bh,scale,tilt,rise,
      color:stones[island],time:t,view:g.view,inner:l===1,moving:u<1&&anim?.op?.type!=='walk'}) || false;
    // A decal on a low slab must disappear *behind* a foreground box.
    // Project the upper silhouette of each nearer, taller solid. Clip each
    // separately so two overlapping silhouettes cannot cancel each other.
    function occlude(i,X=0,Y=0,high=0,cat=false) {
      const [x,y,depth]=p[i];
      for(const j of order){
        const [x2,y2,z2]=p[j];
        if(z2<=depth||Math.abs(x2-x)>1.37||m.gaps.includes(j))continue;
        const box=j===m.b||m.c[j]>0;
        const top=y2-(box?.925*rise:0);
        if(top>=y-high+1.04||(cat&&(!box||top<y-.14)))continue;
        const r=box?.468:.478,k=r-(box?.101:.045);
        const pts=[[-k,-r],[k,-r],[r,-k],[r,k],[k,r],[-k,r],[-r,k],[-r,-k]]
          .map(([u,v])=>[x2-X+co*u-si*v,top-Y+tilt*(si*u+co*v)]);
        c.beginPath();c.rect(-32,-32,64,64);
        let k0=0;
        for(let n=1;n<8;n++)if(pts[n][0]<pts[k0][0])k0=n;
        c.moveTo(pts[k0][0],z2-Y+.5);
        for(let n=0;n<8;n++){
          const [u,v]=pts[(k0+n)%8];
          c.lineTo(u,v);
          if(pts[(k0+n+1)%8][0]<=u){c.lineTo(u,z2-Y+.5);break;}
        }
        c.closePath();c.clip('evenodd');
      }
    }
    const actors=[];
    for(const i of order){
      const [x,y]=p[i];
      c.save(); c.translate(x,y);
      if(gpu&&(m.ice[i]||m.gaps.includes(i)||m.portals.includes(i)||i===m.mirror||
         m.c[i]===-1||m.trace.includes(i)||targets.some(r=>r.j===i)))occlude(i,x,y);
      if(!gpu||i!==m.b&&m.c[i]<=0)floor(m,i,colors,g.view,gpu);
      if(!l&&m.c[i]===0&&i!==m.p&&i!==m.b&&!m.ice[i]&&!m.portals.includes(i)&&
         i!==m.bomb&&i!==m.gold&&i!==m.mirror&&!m.gaps.includes(i)&&i%3!==1){
        for(let k=0;k<4;k++){
          const j=Rules.neighbor(m,i,k),o=Rules.neighbor(m,i,(k+1)%4);
          if((j<0||m.c[j]===-2)&&(o<0||m.c[o]===-2)){
            const theta=a-PI/4+k*quarter;
            bloom(i,.48*Math.cos(theta),.48*tilt*Math.sin(theta));break;
          }
        }
      }
      if(l && (!gpu||i!==m.b&&m.c[i]<=0)) {
        plane();
        for(let d=0;d<4;d++){
          if(Rules.neighbor(m,i,d)<0){
            const gate=g.gates[d]===i;
            // Gold sill and small landing lamps mark a real opening.
            c.fillStyle=gate?'#fff9bb':'#99612f';
            c.fillRect(-.5,-.523,1,gate?.041:.12);
            if(!gate){
              c.fillStyle=grad(-.46,0,.46,0,'#b98042','#ffdd82','#d49a4c');
              c.fillRect(-.498,-.55,.996,.093);
              c.fillStyle='#ffefa5';c.fillRect(-.49,-.549,.98,.021);
              c.fillStyle='#8c5729';c.fillRect(-.471,-.54,.031,.063);
            }
            if(gate) {
              const j=Rules.mouth(g,d);
              c.fillStyle=j<0||outer.c[j]===-2?'#173554':outer.c[j]>0?'#ff7050':j===outer.b?'#4ff9fc':'#ffdf91';
              c.fillRect(-.3,-.72,.6,.19);
              for(const x of [-.419,.419]){
                c.fillStyle='#7a512a';c.fillRect(x-.076,-.606,.152,.21);
                c.fillStyle='#fdf09c';c.fillRect(x-.067,-.632,.134,.143);
                c.fillStyle='#fffdd9';c.fillRect(x-.036,-.596,.072,.078);
                glow(x,-.52,.23,'#ffffa589');
              }
            }
          }
          c.rotate(quarter);
        }
        c.restore();
      }
      for(const r of targets) if(r.j===i && !r.top_hit && lit)landing(r.blue,false,i===m.bridge);
      if(m.trace.includes(i))landing(true,true);
      if(i===m.p || i===m.b || m.c[i]>0 || i===m.bomb || i===m.gold || (!l&&i===light.mirror) || i===m.echo) actors.push(i);
      c.restore();
      hit.push({i,x:offX+x*scale,y:offY+y*scale,depth:p[i][2],occupied:i===m.b||m.c[i]>0||i===m.bomb||i===m.gold});
    }
    if(!l && lit) {
      const src=i=>[p[i][0]-.04,p[i][1]+.124];
      for(const r of light.rays){
        const end=p[r.via?r.via.entrance:r.j];
        c.save();occlude(r.via?r.via.entrance:r.j);
        beam(src(r.i),[end[0],end[1]-(r.top_hit?.925*rise:0)],r.blue,false);
        c.restore();
        if(r.via){c.save();occlude(r.j);beam(src(r.via.exit),p[r.j],r.blue,false);c.restore();}
      }
      for(const r of light.blocked){
        const to=p[r.j];
        beam(src(r.i),[to[0]+Math.sin(base)*.45,to[2]-(m.z[r.i]-r.span)*rise-tilt*Math.cos(base)*.45],r.blue,true);
      }
      for(const r of light.air)beam(src(r.i),[p[r.i][0]-Math.sin(base)*r.span,p[r.i][1]+(tilt+rise)*r.span],r.blue,true);
      for(const r of light.windows)beam(src(r.src),p[m.gold],r.blue,false);
    }
    // Draw the pieces above the scenery: elevated terraces never erase a cat.
    for(const i of actors){
      const start=origin(i),x=mix(p[start][0],p[i][0],u),y=mix(p[start][1],p[i][1],u);
      c.save();c.translate(x,y);
      if(start===i)occlude(i,x,y,i===m.gold?.15:.925*rise,i===m.p);
      if(!l&&i===light.mirror){
        c.save();
        glow(0,-.16,.82,'#47faff65');
        c.translate(0,-.045-.034*Math.sin(2.1*t));c.globalAlpha=.58;
        crystal(true);
        plane(0,-.44);cut(.37,.079,null,'#d3ffff',.033);
        c.restore();c.restore();
      }
      if((!gpu&&(i===m.b||m.c[i]>0))||i===m.gold||i===m.bomb||i===m.p)shadow();
      if(i===m.b || m.c[i]>0) crystal(i===m.b,false,gpu);
      if(lit&&targets.some(r=>r.j===i&&r.top_hit)){
        c.save();c.translate(0,-.925*rise);c.scale(.8,.8);landing(m.c[i]>0,false);c.restore();
      }
      if(i===m.bomb)bomb();
      if(i===m.gold) {courtyard(g);if(light.windows.length){c.save();c.translate(0,-.14);c.scale(.23,.23);landing(light.windows[0].blue,false);c.restore();}}
      if(i===m.p){
        // Leave the courtyard's one-tile threshold visible above the ears.
        const door=!l&&g.doors.some(d=>Rules.mouth(g,d)===i);
        c.save();
        if(door){c.translate(0,.085);c.scale(.88,.88);}
        const face=Rules.toScreen(g,'URDL'[anim?.op?.d]||'D');
        if(!globalThis.Sprout?.draw(c,{time:t,walk:start!==i?u:0,win,face,still:options.still,
           push:!!anim?.op?.moves?.length,stride:g.steps,winTime:options.winTime}))
          kitten(kit,start!==i?Math.sin(PI*u):0,win);
        c.restore();
      }
      if(i===m.echo) {
        c.save();c.translate(i===m.p?.22:0,-.05+.042*Math.cos(t*2.7));
        c.globalAlpha=.83;glow(0,-.15,.55,'#26ffffcf');
        ring(0,-.199,.208,.244,grad(.13,-.38,-.067,.01,'#cbffff','#52f7fb','#279bcb'),'#ccffff',.017);
        poly([-.169,-.34,-.062,-.461,.061,-.58,.159,-.347],'#9affff');
        c.fillStyle='#174b72';c.fillRect(-.104,-.223,.045,.075);c.fillRect(.056,-.223,.045,.075);
        c.fillStyle='#f1ffff';c.fillRect(-.113,-.318,.055,.036);c.restore();
      }
      c.restore();
    }
    if(!l&&warp&&anim.fraction<1){
      for(const i of [warp.entrance,warp.exit]){
        const k=Math.max(0,Math.min(1,(anim.fraction-(i===warp.exit?.37:.09))*1.62));
        if(!k||k>=1)continue;
        const [x,y]=p[i];
        c.save();c.globalAlpha=Math.sin(PI*k);
        glow(x,y-.19,.83,'#c799ffcc');
        ring(x,y-k*.59,.39,.28,'#ffdeff',.031);
        for(let n=0;n<7;n++)glimmer(x+.32*Math.cos(2*n+t*5),y-.92*k+.15*Math.sin(2*n+t*5),.041,'#fff8ff');
        c.restore();
      }
    }
    if(!l&&!g.layer&&!options.inset)moonlight(cx,cy,bw,bh,-offY/scale,m.trait==='memory');
    if(anim?.op?.blast?.layer===l) {
      const blast=anim.op.blast,[x,y]=p[blast.target], k=Math.min(1,anim.fraction/3.5);
      c.save();c.globalAlpha=1-k;
      glow(x,y,.9+k*1.7,'#ffbe55fa');
      ring(x,y,.3+k*1.6,.22+k*1.21,'#ffdb81',.09*(1-k));
      for(const i of blast.area){
        const [X,Y]=p[i];glow(X,Y,.65,'#ff573b9a');
        c.fillStyle='#ffe8ac'; c.fillRect(X+.2*Math.sin(i),Y-1.6*k*(1-k),.1,.105);
      }
      c.restore();
    }
    for(const wave of options.waves||[])splash(p,wave.frames,l,options.clock-wave.start);
    c.restore();
    return {hit,scale,layer:l};
  }
  // A crystal can be tapped on its top sigil or at its foot. A single
  // midpoint target made the tile behind tall pieces steal the tap.
  function pick({hit,scale},x,y) {
    let nearest=-1,dist=.64;
    for(const cell of hit){
      const dx=(x-cell.x)/scale;
      let dy=(y-cell.y)/scale;
      if(cell.occupied)dy+=Math.max(0,Math.min(-dy,.925*rise));
      const d=Math.hypot(dx,dy/.84);
      if(d<dist){dist=d;nearest=cell.i;}
    }
    return nearest;
  }
  globalThis.Board={paint,pick};
})();
