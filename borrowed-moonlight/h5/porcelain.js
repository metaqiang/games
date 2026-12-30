// Painter's version of the tabletop materials for devices without WebGL2.
// Coordinates are in tiles. The camera turns, but the key light stays above
// and to the right of the screen.
(() => {
  'use strict';
  const sections = new Map(), tiles = new Map(), seen = new Set();
  let palette;
  let yaw, pitch, co, si;
  function camera(a, tilt) {
    if (a === yaw && pitch === tilt) return;
    yaw = a; pitch = tilt; co = Math.cos(a); si = Math.sin(a);
    sections.clear(); tiles.clear(); seen.clear();
  }
  // Share the projected outlines between all pieces for this camera angle.
  function ring(r, b, cuts = 2) {
    const key = r * 1e6 + b * 100 + cuts;
    if (sections.has(key)) return sections.get(key);
    const points = [], k = r-b;
    for (let side=0;side<4;side++) for (let j=0;j<=cuts;j++) {
      const angle = (side+j/cuts)*Math.PI/2;
      const x = (side===0||side===3?k:-k)+b*Math.cos(angle);
      const y = (side<2?k:-k)+b*Math.sin(angle);
      points.push([co*x-si*y, pitch*(si*x+co*y)]);
    }
    sections.set(key, points);
    return points;
  }
  function paint(c, fill, stroke, width) {
    c.closePath();
    if(fill){c.fillStyle=fill;c.fill();}
    if(stroke){c.strokeStyle=stroke;c.lineWidth=width;c.stroke();}
  }
  function lid(c, points, y, fill, stroke, width) {
    c.beginPath();
    for(const p of points)c.lineTo(p[0],p[1]+y);
    paint(c,fill,stroke,width);
  }
  function gradient(c,x,y,u,v,...colors) {
    const g=c.createLinearGradient(x,y,u,v);
    for(let i=0;i<colors.length;i++)g.addColorStop(i/(colors.length-1),colors[i]);
    return g;
  }
  function quad(c,p,q,y,h,col) {
    c.beginPath();
    c.moveTo(p[0],p[1]+y);c.lineTo(q[0],q[1]+y);
    c.lineTo(q[0],q[1]+h);c.lineTo(p[0],p[1]+h);
    paint(c,col);
  }
  // Reuse the stonework only after seeing a tile a second time at the same
  // angle. During a turn, render the changing silhouette without allocating
  // a new canvas on every frame. The cache holds only the current island.
  function slab(c,opts) {
    const {a,tilt,rise,z,colors,i}=opts;
    camera(a,tilt);
    if(palette!==colors){tiles.clear();seen.clear();palette=colors;}
    const tone=((i*71)%23)%4;
    if(!seen.has(i)||!c.getTransform||(typeof document==='undefined'&&typeof OffscreenCanvas==='undefined')){
      seen.add(i);
      material(c,opts,tone);
      return;
    }
    const k=Math.max(64,Math.min(160,Math.ceil(Math.abs(c.getTransform().a)/32)*32));
    const key=[k,z,tone,rise].join('/');
    let tile=tiles.get(key);
    if(!tile){
      const w=k*1.5, h=Math.ceil(k*(1.5+z*rise));
      tile=typeof document==='undefined' ? new OffscreenCanvas(w,h) : document.createElement('canvas');
      tile.width=w;tile.height=h;
      const ink=tile.getContext('2d');
      if(!ink){material(c,opts,tone);return;}
      ink.scale(k,k);ink.translate(.75,.75);
      material(ink,opts,tone);
      tiles.set(key,tile);
    }
    c.drawImage(tile,-.75,-.75,1.5,tile.height/k);
  }
  function material(c,{rise,z,colors},tone) {
    const [hi,lo,side,deep]=colors, floor=z*rise;
    const shell=ring(.497,.054), wall=ring(.48,.065);
    c.save();
    // Recessed keel with lit strips between brass fasteners.
    lid(c,shell,floor+.158,'#0b1a32');
    for(let j=0;j<shell.length;j++){
      const p=shell[j],q=shell[(j+1)%shell.length],w=p[0]-q[0];
      if(w<=0)continue;
      quad(c,p,q,floor+.032,floor+.159,deep);
      if(w>.15) {
        const dx=q[0]-p[0],dy=q[1]-p[1];
        for (const u of [.02,.64]) {
          const edge=t=>[p[0]+dx*t,p[1]+dy*t];
          quad(c,edge(u),edge(u+.34),floor+.101,floor+.121,'#58c7cf');
          quad(c,edge(u),edge(u+.072),floor+.075,floor+.147,'#c29559');
        }
      }
    }
    lid(c,shell,floor+.045,deep);
    // A narrow dark joint separates the courses. Face-local lighting keeps
    // a tower readable as the board rotates through diagonal projections.
    if(z>0) {
      lid(c,wall,floor+.043,deep);
      for(let j=0;j<wall.length;j++) {
        const p=wall[j],q=wall[(j+1)%wall.length],w=p[0]-q[0];
        if(w<=0)continue;
        const y=(p[1]+q[1])/2;
        for(let s=0;s<z;s++){
          const u=s*rise+.043;
          const tone=w>.32?side:deep;
          quad(c,p,q,u,u+rise,gradient(c,0,y+u,0,y+u+rise,deep,tone,side,deep));
          quad(c,p,q,u+.056,u+rise-.041,w>.32?'#a9cfea24':'#08153725');
          quad(c,p,q,u+rise-.048,u+rise-.032,'#a0ceff42');
        }
      }
    }
    const rim=ring(.482,.053), top=ring(.444,.035);
    const bevel=gradient(c,-.08,-.4,.12,.4,hi,lo,side);
    lid(c,rim,.058,side,'#142340ad',.018);
    lid(c,rim,.018,bevel);
    const light=tone/3;
    const finish=gradient(c,.15,-.86+light*.23,-.22,.45+light*.16,hi,lo);
    lid(c,top,0,finish);
    if(z>0){
      const alpha=c.globalAlpha;
      c.globalAlpha=alpha*Math.min(.6,z*.157);
      lid(c,top,0,'#eafbff');
      c.globalAlpha=alpha;
    }
    lid(c,top,0,null,gradient(c,.04,-.37,-.08,.36,'#f6ffff86','#def8ff1e','#081e4133'),.017);
    c.restore();
  }
  // Local (u,v) maps onto a vertical side. The same enamel pattern then
  // moves with the box, including when neither side is facing the viewer.
  function windowPane(c,p,q,h,blue,t) {
    const dx=q[0]-p[0],dy=q[1]-p[1];
    function face(col,...uv) {
      c.beginPath();
      for(let i=0;i<uv.length;i+=2)
        c.lineTo(p[0]+uv[i]*dx,p[1]+uv[i]*dy+uv[i+1]*h);
      paint(c,col);
    }
    if(blue) {
      const split=.42;
      const sheen=c.createRadialGradient(p[0]+dx*.48,p[1]+dy*.48+.56*h,0,p[0]+dx*.48,p[1]+dy*.48+.56*h,.33);
      sheen.addColorStop(0,'#11f8f7bb');sheen.addColorStop(1,'#23cafa00');
      face(sheen,0,.24,1,.24,1,.88,0,.88);
      face('#0e305d5c',0,.12,split,.52,0,.9);
      face('#cbffff2b',0,.1,1,.1,split,.52);
      face('#04faff36',.2,.9,split,.52,.87,.9);
      face('#1b548e66',.8,.1,1,.1,1,.83,split,.52);
      face('#caffff4a',.03,.24,.07,.24,.39,.76,.35,.76);
      face('#caffff40',.5,.14,.524,.14,.94,.85,.916,.85);
      face('#8dfefc39',.21,.54,.71,.23,.38,.58,.28,.85);
    } else {
      const y=.5*(p[1]+q[1])+.67*h;
      const core=c.createRadialGradient(p[0]+dx*.5,y,0,p[0]+dx*.5,y,.44);
      core.addColorStop(0,'#ffdc58');core.addColorStop(.44,'#ff8c28');
      core.addColorStop(1,'#fb380d52');
      c.beginPath();c.moveTo(p[0],p[1]+.87*h);
      for(let j=0;j<11;j++) {
        const a=j/11,b=(j+1)/11;
        const flicker=.10*Math.sin(2.48*t+j*4.731);
        const v=Math.round((.37+Math.abs(j-5)*.064+flicker)*12)/12;
        c.lineTo(p[0]+a*dx,p[1]+a*dy+v*h);
        c.lineTo(p[0]+b*dx,p[1]+b*dy+v*h);
      }
      c.lineTo(q[0],q[1]+.87*h);paint(c,core);
      face('#ffe8849a',.38,.89,.38,.7,.46,.7,.46,.55,.55,.55,.55,.75,.64,.75,.64,.89);
      face('#ffdc8369',.13,.44,.2,.44,.2,.51,.13,.51);
      face('#ffdc8369',.64,.27,.71,.27,.71,.34,.64,.34);
    }
  }
  function box(c,{a,tilt,h,blue,time}) {
    camera(a,tilt);
    c.save();
    const cuts=blue?1:3;
    const bottom=ring(.441,blue?.15:.098,cuts),body=ring(.482,blue?.144:.113,cuts);
    const dark=blue?'#0c395a':'#691331',mid=blue?'#0aa3b5':'#de3830';
    const milk=blue?'#bffff9':'#ffdb86', edge=blue?'#78dfe2':'#ff8553';
    lid(c,bottom,h,dark);
    lid(c,bottom,h*.93,milk);
    lid(c,body,h*.874,dark);
    for(let j=0;j<body.length;j++){
      const p=body[j],q=body[(j+1)%body.length];
      const w=p[0]-q[0];
      if(w<=0)continue;
      const y=(p[1]+q[1])/2;
      const corner=j%(cuts+1)!==cuts;
      const isLit=p[1]>q[1];
      quad(c,p,q,h*.108,h*.88,gradient(c,0,y+h*.1,0,y+h*.91,
        edge,mid,blue?'#126781':'#ac222e',dark));
      if(corner || w<.14) {
        quad(c,p,q,h*.108,h*.86,isLit?'#fffbea4f':'#0f224539');
      } else {
        windowPane(c,p,q,h,blue,time);
      }
      quad(c,p,q,h*.862,h*.88,edge);
      if(corner&&isLit) {
        c.strokeStyle='#fcffff59';c.lineWidth=.014;
        c.beginPath();c.moveTo(p[0],p[1]+h*.26);c.lineTo(p[0],p[1]+h*.8);c.stroke();
      }
    }
    // Cut shoulders slope in toward a recessed, rim-lit icon plate.
    const shoulder=ring(.433,blue?.138:.078,cuts);
    const frame=ring(.384,blue?.119:.06,cuts);
    lid(c,body,.112*h,gradient(c,.16,-.4,-.08,.4,milk,edge,mid));
    lid(c,shoulder,.034*h,gradient(c,-.44,.07,.5,-.12,mid,edge,milk,edge), '#ffffff5b',.012);
    lid(c,frame,0,mid,milk,.026);
    lid(c,ring(.353,blue?.111:.05,cuts),0,gradient(c,-.11,-.37,.15,.31,
      blue?'#99ffff':'#ff9567',blue?'#19d4d9':'#ff4a30',blue?'#049eb1':'#cf302c'),dark+'69',.012);
    for(let j=0;j<frame.length;j+=cuts+1) {
      const p=frame[j],q=frame[j+cuts];
      const w=.017+.008*Math.sin(time*1.6+j);
      c.fillStyle='#fffde7';
      c.fillRect((p[0]+q[0])*.5-w,(p[1]+q[1])*.5-w,2*w,2*w);
    }
    c.restore();
  }
  globalThis.Porcelain={slab,box};
})();
