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
    sections.clear(); tiles.clear(); seen.clear(); projections.clear();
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
  // Board-space offsets to the nearest two luminous pieces. Do this per
  // stone, never per pixel. Both renderers use the interpolated world poses.
  function lamps(objects,m,i,h) {
    const x=i%m.w-m.w/2+.5,z=Math.floor(i/m.w)-m.h/2+.5;
    let a=null,b=null,r=3.4,s=3.4;
    for(const o of objects){
      const d=(o.x-x)**2+(o.y-z)**2+(o.z+.43-h)**2;
      if(d<r){b=a;s=r;a=o;r=d;}
      else if(d<s){b=o;s=d;}
    }
    const values=o=>o?[o.x-x,o.z+.43-h,o.y-z,(o.blue?-1:1)*(o.i+1)]:[0,0,0,0];
    return [...values(a),...values(b)];
  }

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
      quad(c,p,q,floor+.124,floor+.165,'#04162cbd');
      if(w>.15)quad(c,p,q,floor+.148,floor+.163,'#9ec6c956');
      if(w>.15) {
        const dx=q[0]-p[0],dy=q[1]-p[1];
        for (const u of [.02,.64]) {
          const edge=t=>[p[0]+dx*t,p[1]+dy*t];
          quad(c,edge(u),edge(u+.34),floor+.101,floor+.121,'#4e8492');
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
    const finish=gradient(c,.15,-.82+light*.25,-.22,.47+light*.16,hi,lo);
    lid(c,top,0,finish);
    if(z===0)lid(c,top,0,'#0422395d');
    if(z>0){
      const alpha=c.globalAlpha;
      c.globalAlpha=alpha*Math.min(.48,z*.131);
      lid(c,top,0,'#eafbff');
      c.globalAlpha=alpha;
    }
    lid(c,top,0,null,gradient(c,.04,-.37,-.08,.36,'#f6ffff86','#def8ff1e','#081e4133'),.017);
    // Keep the same chipped slate on the cached, software-rendered tiles.
    c.scale(1,pitch);c.rotate(yaw);
    for(let n=0;n<15;n++){
      const x=(((n*13+tone*11)%23)-12)/32;
      const y=(((n*5+tone*7)%23)-11)/32;
      c.fillStyle=n%3?'#d7f7ff12':'#0c203113';c.fillRect(x,y,(1+n%3)/32,1/32);
    }
    if(tone===2){
      c.beginPath();
      for(const [x,y] of [[-.44,.24],[-.34,.23],[-.29,.17],[-.21,.19],[-.19,.17]])c.lineTo(x,y);
      c.strokeStyle='#092a454c';c.lineWidth=.018;c.stroke();
    }
    if(z>0){
      c.fillStyle='#c8edff7a';
      c.fillRect(-.31,-.438,.4,.019);
    }
    c.restore();
  }

  // Uncached moisture and bounce paint are applied after the cached stone.
  // Clip the wash to each face, so it cannot cross a gap or mask a portal.
  function reflect(c,objects,m,i,t,rise) {
    const z=m.z[i],lights=lamps(objects,m,i,z);
    c.save();c.scale(1,pitch);c.rotate(yaw);
    c.beginPath();c.rect(-.45,-.45,.9,.9);c.clip();
    const band=Math.sin(i*13.4+t*.85);
    for(let k=0;k<4;k++){
      const u=(((19*i+7*k)%29)-14)/41;
      const v=(((21*i+3*k)%29)-14)/41;
      c.fillStyle=z?'#c9f8ff1e':'#c2e3f63a';
      c.fillRect(u+.05*band,v,.11+.07*Math.cos(i+k),.023);
    }
    for(let k=0;k<8;k+=4){
      const x=lights[k],y=lights[k+2],h=lights[k+1],id=lights[k+3];
      if(!id||h<=0)continue;
      const g=c.createRadialGradient(x,y,.07,x,y,1.29);
      const col=id>0?'#ff8441':'#50d5e9';
      g.addColorStop(0,col+'fa');g.addColorStop(.46,col+'ac');g.addColorStop(1,col+'00');
      c.globalAlpha=(id>0?.65+.095*Math.sin(t*6+id):.38)/Math.max(1,h*1.46);
      c.fillStyle=g;c.fillRect(-.47,-.47,.94,.94);
    }
    c.restore();
    if(!z)return;
    const wall=ring(.48,.065);
    for(let s=0;s<z;s++){
      const glow=lamps(objects,m,i,s+.4);
      for(let k=0;k<8;k+=4){
        const id=glow[k+3],x=glow[k],y=glow[k+2];
        if(!id)continue;
        for(let j=0;j<wall.length;j++){
          const p=wall[j],q=wall[(j+1)%wall.length];
          if(p[0]-q[0]<.2)continue;
          const dx=(p[0]+q[0])*.5,dy=(p[1]+q[1])*.5/pitch;
          if(dx*(co*x-si*y)+dy*(si*x+co*y)<.3)continue;
          const alpha=.51/(1+2.1*glow[k+1]**2);
          c.save();c.globalAlpha=alpha;
          const h=rise*(z-s-1)+.044;
          quad(c,p,q,h,h+rise,gradient(c,0,p[1]+h,0,p[1]+h+rise,
            '#15152d00',id>0?'#ff9343':'#54cdda','#142d4300'));
          c.restore();
        }
      }
    }
  }
  // One set of indexed sections supplies both the real WebGL mesh and the
  // projected low-power sprite. Lift the upper facets in this steep view so
  // each tip reads even on a 30 px cell. Gameplay and receivers stay at z=1.
  const finish = [
    [24,35,49],[79,60,54],[176,127,81],[226,187,123], // oxidised foot, copper
    [24,44,53],[42,69,74],[6,75,103],               // iron, patina
    [10,122,140],[33,187,196],[84,219,227],[189,253,249],
    [149,50,22],[221,82,23],[249,128,26],[255,182,46],[255,225,133]
  ];
  function fixture(blue){
    const faces=[],vertices=[];
    const point=(x,h,z)=>[x,h<=.15?h:.15+(h-.15)*1.51,z];
    function tri(p,q,r,mat){
      const x=q[0]-p[0],y=q[1]-p[1],z=q[2]-p[2];
      const a=r[0]-p[0],b=r[1]-p[1],d=r[2]-p[2];
      const n=[z*b-y*d,x*d-z*a,y*a-x*b],len=Math.hypot(...n);
      if(len<1e-7)return;
      for(let i=0;i<3;i++)n[i]/=len;
      const face={p,q,r,n,mat};
      faces.push(face);
      for(const v of [p,q,r])vertices.push(...v,...n,mat,0);
    }
    // Radius, vertical position, material of the incoming facet, twist, lean.
    function turn(sides,rows,x=0,z=0,angle=0){
      let prev;
      for(const [radius,h,paint,twist=0,dx=0,dz=0] of rows){
        const ring=[];
        for(let i=0;i<sides;i++){
          const a=angle+2*Math.PI*i/sides+twist;
          ring.push(point(x+dx+Math.cos(a)*radius,h,z+dz+Math.sin(a)*radius));
        }
        if(prev)for(let i=0;i<sides;i++){
          const j=(i+1)%sides;
          const col=t=>Array.isArray(paint)?paint[(2*i+t)%paint.length]:paint;
          tri(prev[i],prev[j],ring[j],col(0));
          tri(prev[i],ring[j],ring[i],col(1));
        }
        prev=ring;
      }
    }
    turn(8,[[.321,.003],[.382,.031,1],[.382,.055,0],[.374,.075,2],[.337,.085,1],
      [.368,.111,2],[.353,.124,3],[.30,.124,1],[.29,.127,blue?8:11],[0,.127,4]],0,0,Math.PI/8);
    if(blue){
      turn(6,[[0,.15],[.245,.36,[6,7,6,6,8,7],-.07],
        [.318,.555,[7,6,8,7,9,8,6,8,7,8,7,9],.06],
        [0,.985,[10,9,10,9,9,9,9,7,8,8,9,10],.14,.018,-.018]],0,0,.23);
    }else{
      turn(12,[[.192,.12],[.246,.163,2],[.309,.195,4],[.366,.27,5],
        [.386,.314,4],[.408,.33,2],[.408,.36,1],[.374,.374,3],[.312,.357,11],[0,.334,12]]);
      for(let i=0;i<4;i++){
        const a=(i+.5)*Math.PI/2,x=Math.cos(a),z=Math.sin(a);
        turn(4,[[.042,.118],[.053,.236,2,0,x*.035,z*.035],[.049,.371,3,0,x*.066,z*.066],
          [0,.445,2,0,x*.048,z*.048]],x*.316,z*.316,a);
      }
      // Three individual bent volumes. The centre of the flame has a
      // narrower bright throat, the copper claws remain visible at its foot.
      for(const s of [-1,1])turn(5,[[.085,.35],[.112,.494,13,.21,.036*s],
        [.063,s<0?.6:.667,[12,13,14,13],.44,.047*s],
        [0,s<0?.826:.883,12,.5,.129*s,-.013]],s*.16,s*.043);
      turn(7,[[.185,.35],[.199,.469,[13,14,15,14],.04],
        [.125,.634,[14,15,14,13,15,14],.3,-.025],
        [.061,.798,[14,13,14,12],.48,.069],
        [0,.995,13,.52,-.07,-.015]]);
    }
    return {faces,vertices:new Float32Array(vertices)};
  }
  const models=[fixture(false),fixture(true)];
  const projections=new Map();
  function projection(blue,a,tilt,rise){
    camera(a,tilt);
    if(projections.has(blue))return projections.get(blue);
    const faces=[],points=new Map();
    function vertex(v){
      if(points.has(v))return points.get(v);
      const x=co*v[0]-si*v[2],d=si*v[0]+co*v[2];
      const xy=[x,d*tilt-v[1]*rise,v[1]*tilt+d*rise];
      points.set(v,xy);return xy;
    }
    for(const face of models[Number(blue)].faces){
      const {n,mat}=face;
      const nx=co*n[0]-si*n[2],nz=si*n[0]+co*n[2];
      if(n[1]*tilt+nz*rise<-.001)continue;
      const v=[vertex(face.p),vertex(face.q),vertex(face.r)];
      const depth=v[0][2]+v[1][2]+v[2][2];
      const lit=Math.max(0,.47*nx+.81*n[1]-.28*nz);
      const value=mat<6?.58+.53*lit+.19*nz:mat<=10?.64+.25*lit-.24*nx:.98+.08*lit;
      const rgb=finish[mat].map(x=>Math.round(Math.min(255,x*value)));
      faces.push({v,depth,col:'rgb('+rgb.join(',')+')'});
    }
    faces.sort((a,b)=>a.depth-b.depth);
    // The upper silhouette clips only the actual prism and bowl in front
    // of a landing. The former square mask hid empty space around the tips.
    const edge=[];
    for(const p of [...points.values()].sort((a,b)=>a[0]-b[0]||b[1]-a[1])){
      while(edge.length>=2){
        const u=edge[edge.length-2],v=edge[edge.length-1];
        if((v[0]-u[0])*(p[1]-v[1])>(p[0]-v[0])*(v[1]-u[1]))break;
        edge.pop();
      }
      edge.push(p);
    }
    const view={faces,edge};
    projections.set(blue,view);return view;
  }
  function vessel(c,{a,tilt,rise,blue}){
    const view=projection(blue,a,tilt,rise);
    function draw(ctx){
      ctx.lineJoin='round';
      for(const {v,col} of view.faces){
        ctx.beginPath();ctx.moveTo(v[0][0],v[0][1]);
        ctx.lineTo(v[1][0],v[1][1]);ctx.lineTo(v[2][0],v[2][1]);
        // Seal coplanar seams on subpixel coverage.
        paint(ctx,col,col,.009);
      }
    }
    if(!c.getTransform||typeof document==='undefined'){draw(c);return;}
    // Allocate two small canvases only at rest. Never allocate mid-turn.
    if(Math.abs(Math.sin((a-.215)*2))>.0001){draw(c);return;}
    if(!view.image){
      const image=document.createElement('canvas');
      image.width=160;image.height=192;
      const pen=image.getContext('2d');
      if(!pen){draw(c);return;}
      pen.scale(144,144);pen.translate(80/144,125/144);draw(pen);
      view.image=image;
    }
    c.drawImage(view.image,-80/144,-125/144,160/144,192/144);
  }
  globalThis.Porcelain={slab,lamps,reflect,vessel,projection,models,finish};
})();
