// One transparent WebGL2 stage, shared between the main board and the courtyard.
// Geometry comes from the Godot section loops, with instance transforms for
// individual courses. The light camera never rotates with the board.
(() => {
  'use strict';
  const vertex = `#version 300 es
  precision highp float;
  layout(location=0) in vec3 position;
  layout(location=1) in vec3 normal;
  layout(location=2) in vec2 finish;
  layout(location=3) in vec4 cell;
  layout(location=4) in vec4 detail;
  layout(location=5) in vec4 lampA;
  layout(location=6) in vec4 lampB;
  uniform vec2 yaw;
  uniform vec4 frame;
  uniform vec2 pitch;
  uniform bool sun;
  out vec3 local, world, N, projected;
  flat out vec2 cut;
  flat out vec4 info;
  flat out vec4 keyLamp,fillLamp;
  void main(){
    mat2 r=mat2(yaw.x,yaw.y,-yaw.y,yaw.x);
    vec3 q=position;
    q.y*=cell.w;
    world=cell.xyz+q;
    world.xz=r*world.xz;
    local=position;
    N=normal;
    N.xz=r*normal.xz;
    cut=finish;
    info=detail;
    keyLamp=lampA;
    fillLamp=lampB;
    // Project a vertical cell onto the moonlit water, depth increasing away
    // from the light. The map has room for the highest tower during a turn.
    projected=vec3((world.xz-vec2(-.27,.71)*world.y)/19.+.5,.79-world.y*.083);
    vec2 xy=vec2(world.x,pitch.x*world.z-pitch.y*world.y);
    gl_Position=sun ? vec4(projected*2.-1.,1.) :
      vec4((xy-frame.xy)*vec2(2.,-2.)/frame.zw,-dot(world.yz,pitch)*.069,1.);
  }`;
  const depthOnly = `#version 300 es
    precision highp float;
    void main(){}`;
  const fragment = `#version 300 es
  precision highp float;
  precision highp sampler2DShadow;
  in vec3 local,world,N,projected;
  flat in vec2 cut;
  flat in vec4 info;
  flat in vec4 keyLamp,fillLamp;
  uniform vec3 stone;
  uniform float time;
  uniform vec2 yaw;
  uniform sampler2DShadow depthMap;
  out vec4 color;
  const vec3 eye=vec3(0.,.81,.586);
  const vec3 sunDir=vec3(.215,.796,-.565);
  float hash(vec2 p){
    vec3 a=fract(p.xyx*vec3(.107,.113,.137));
    a+=dot(a,a.yzx+19.13);
    return fract((a.x+a.y)*a.z);
  }
  float visibility(){
    vec3 uv=projected;
    uv.z-=.0039;
    const vec2 d=vec2(.00138,.00063);
    return .25*(texture(depthMap,uv+vec3(d,0.))+texture(depthMap,uv-vec3(d,0.))
      +texture(depthMap,uv+vec3(d.y,-d.x,0.))+texture(depthMap,uv-vec3(d.y,-d.x,0.)));
  }
  float streak(float x,float w){return 1.-smoothstep(0.,w,abs(x));}
  // Short-range diffuse bounce and broken specular glints. Use the local
  // lamp vector for falloff, and its rotated direction for face lighting.
  vec3 bounce(vec4 lamp,float wet){
    if(lamp.w==0.)return vec3(0.);
    vec3 d=lamp.xyz-local;
    float q=dot(d,d);
    float att=1.-smoothstep(.05,2.14,q);
    d.xz=mat2(yaw.x,yaw.y,-yaw.y,yaw.x)*d.xz;
    d*=inversesqrt(q+.0001);
    float facing=max(0.,dot(N,d));
    float flash=max(0.,dot(reflect(-d,N),eye));
    float fire=step(0.,lamp.w);
    float phase=time*6.1+abs(lamp.w)*2.71;
    float pulse=1.+fire*(.09*sin(phase)+.05*sin(phase*2.1));
    vec3 tint=mix(vec3(.027,.46,.48),vec3(1.,.335,.046),fire);
    return tint*att*pulse*(facing*(.37+.18*wet)+.037+
      wet*(.63*pow(flash,8.)+.26*pow(flash,2.)));
  }
  vec3 mineral(float lit,float rim,float spec){
    // Slate is cool in shade, pale at altitude and slightly warm at the
    // waterline. The stone pore pattern stays attached to the turning model.
    vec2 uv=local.xz;
    float height=max(0.,world.y);
    float edge=max(abs(uv.x),abs(uv.y));
    vec2 p=world.xz+vec2(.27,-.71)*height;
    float fall=exp(-.088*dot(p-vec2(.25,-1.),p-vec2(.25,-1.)));
    float dapple=sin(p.x*1.73+p.y*.8+sin(p.y+time*.38)+time*.25);
    vec3 rock=mix(stone,vec3(.76,.86,.99),min(height*.18,.66));
    float seed=info.y;
    vec2 grain=floor(uv*40.)/40.;
    float grit=hash(grain*40.+seed*49.)-.5;
    float film=sin(grain.x*8.+seed*19.+sin(grain.y*4.3))+sin(grain.y*13.-seed*21.+grain.x*4.8);
    float wet=smoothstep(.05,1.12,film+.43*grit+.32-.27*height);
    float tide=1.-smoothstep(.06,1.64,height);
    if(info.x==1.) {
      float f=local.y;
      vec3 wall=rock*(.46+.23*max(N.z,0.)+.1*N.x);
      wall*=.85+.135*f+.09*lit;
      wall+=vec3(.08,.115,.17)*(1.-smoothstep(.28,.36,abs(f+.025)));
      if(cut.x==2.)wall*=.54;
      if(cut.x==4.)wall+=.065;
      wall*=1.-.28*tide;
      wall+=vec3(.028,.064,.093)*streak(f-.39,.032)*lit;
      return wall+rim*.025+.88*(bounce(keyLamp,.23)+bounce(fillLamp,.23));
    }
    if(info.x==2.) {
      vec3 keel=mix(vec3(.075,.111,.18),rock*.58,max(0.,N.y));
      float u=abs(uv.x)>abs(uv.y)?uv.y:uv.x;
      if(cut.x==2.)keel+=vec3(.025,.26,.30)*smoothstep(.09,.18,abs(u));
      if(abs(u)>.34 && abs(u)<.43)keel+=vec3(.39,.25,.091);
      float waterline=world.y+.286+.012*grit;
      keel*=.33+.66*smoothstep(-.01,.071,waterline);
      keel+=vec3(.27,.43,.49)*streak(waterline,.018)*smoothstep(-.45,.18,grit);
      return keel+.5*(bounce(keyLamp,.67)+bounce(fillLamp,.67));
    }
    if(info.x==5.)rock=vec3(.29,.71,.96);
    if(info.x==6.)rock=vec3(.83,.637,.366);
    if(info.x==8.)rock=vec3(.135,.46,.59);
    if(info.x==7.)rock=vec3(.19,.51,.70);
    // Quantise in local space. Mineral veins turn with the slab, while
    // glints catch the fixed moon as its angle changes against the stone.
    float light=.68+.30*fall+.038*dapple+.09*seed;
    if(info.x==0.)rock*=vec3(1.+.063*seed,1.,1.-.052*seed)*(1.-.24*tide);
    float facing=clamp(dot(N,sunDir),0.,1.);
    vec3 slab=rock*(.57+.46*facing)*light+vec3(.02,.037,.078);
    slab*=mix(vec3(.43,.52,.665),vec3(1.),lit);
    // Edge occlusion under adjoining courses and a hairline of wet polish.
    float polish=smoothstep(.399,.455,edge);
    slab*=1.-.17*polish;
    slab+=vec3(.118,.16,.18)*spec*lit*(.08+.92*fall);
    slab+=.025*grit + .015*dapple;
    float seam=grain.y+.24*grain.x+.047*grit+seed*.93;
    float vein=streak(fract(seam*3.7+.5)-.4,.082)*smoothstep(.11,.44,abs(grain.x));
    slab+=vec3(.022,.041,.052)*vein*lit;
    if(N.y<.98)slab+=vec3(.066,.094,.128)*facing*lit;
    slab+=vec3(.09,.16,.19)*streak(edge-.436,.016)*max(.0,-.68*uv.y-.28*uv.x)*lit;
    // Moon reflections skim the shallow water film on worn slate. Lower
    // stones drink more of the sky while high steps catch a silver edge.
    float glint=streak(film-.28+.05*sin(seed*50.+time),.18)
      *(.48+.52*sin(grain.y*11.+time*.83));
    float lip=streak(edge-.433,.022);
    if(info.x==0.){
      slab*=1.-.105*wet;
      slab+=vec3(.131,.167,.19)*(.39*wet+glint)*(.59+.47*tide)*(.57+.43*lit);
      slab+=vec3(.088,.12,.145)*lip*(1.-tide)*(.3+.8*lit);
      float chip=streak(grain.y+.31*grain.x-seed*.68+.04*sin(20.*grain.x),.022);
      slab*=1.-.19*chip*smoothstep(.19,.36,abs(grain.x))*step(.18,seed);
    }
    vec3 spill=bounce(keyLamp,wet)+bounce(fillLamp,wet);
    slab+=spill*(.84+.32*lip);
    // Narrow occlusion under the physical foot, independent of the rays.
    if(keyLamp.w!=0.&&abs(keyLamp.y-.43)<.21){
      float dist=length(uv-keyLamp.xz);
      slab*=.48+.52*smoothstep(.27,.43,dist);
    }
    if(info.x==8.){
      vec2 q=mat2(yaw.x,yaw.y,-yaw.y,yaw.x)*grain;
      float pool=1.-smoothstep(.31,.48,length(q*vec2(.94,1.26))+.08*grit);
      float gleam=step(.57,sin(24.*q.y+sin(q.x*5.+time)+time*.92));
      slab+=vec3(.1,.25,.28)*pool*(.45+gleam*.76)*(.55+.45*lit);
      slab+=vec3(.23,.3,.26)*pool*step(.37,grit)*gleam;
    }
    if(info.x==5. || info.x==7.){
      float stripe=streak(fract(uv.x+uv.y*.91+.12*sin(uv.y*7.+time*.7))-.32,.09);
      slab+=vec3(.1,.15,.14)*stripe+.09*fall;
    }
    return slab/(1.+.51*max(vec3(.0),slab-.81));
  }
  // The same fixed metal, glass and amber finishes as the low-power path.
  const vec3 finishes[16]=vec3[16](
    ${Porcelain.finish.map(rgb=>'vec3('+rgb.map(n=>(n/255).toFixed(4)).join(',')+')').join(',\n    ')}
  );
  vec3 vessel(float lit,float rim,float spec){
    vec3 pigment=finishes[int(cut.x)];
    float side=clamp(dot(N,vec3(.47,.81,-.28)),0.,1.);
    if(cut.x<6.) {
      vec3 metal=pigment*(.58+.53*side+.19*N.z);
      float facet=step(.62,side)*step(1.,cut.x);
      return metal*(.74+.17*lit)+vec3(.39,.25,.13)*(spec+.14*rim+.32*facet);
    }
    if(cut.x<11.) {
      vec3 facet=pigment*(.64+.25*side-.24*N.x);
      facet*=vec3(.62,.91,1.);
      facet+=vec3(.0,.0,.077);
      float vein=streak(local.x+.14*local.y-.23*local.z-.125,.019);
      return facet+vec3(.47,.47,.44)*(rim*.41+spec*.53+.52*vein);
    }
    float curl=sin(16.*local.x+2.7*sin(6.5*local.y-3.7*time)-7.3*time+info.y);
    float heat=.89-.67*smoothstep(.37,1.,local.y)-.37*rim+.09*curl-.47*length(local.xz);
    if(cut.x<12.)heat=.19+.12*curl;
    heat=floor(heat*7.+.5)/7.;
    vec3 body=mix(vec3(.84,.10,.018),vec3(1.,.4,.03),smoothstep(.02,.39,heat));
    body=mix(body,vec3(1.,.65,.13),smoothstep(.33,.63,heat));
    return mix(body,vec3(1.,.91,.61),smoothstep(.58,.8,heat));
  }
  void main() {
    float lit=visibility();
    float rim=pow(1.-clamp(dot(N,eye),0.,1.),2.5);
    float spec=pow(max(0.,dot(N,normalize(eye+sunDir))),28.);
    vec3 albedo=(info.x==3. || info.x==4.)?vessel(lit,rim,spec):mineral(lit,rim,spec);
    color=vec4(albedo,1.);
  }`;

  // The ring definitions are exported verbatim from tabletop_mesh.gd.
  function surface(rows,cuts){
    const verts=[];
    function ring([h,r,b]){
      const points=[];
      for(let i=0;i<4;i++)for(let k=0;k<=cuts;k++){
        const v=(i+k/cuts)*Math.PI/2,offset=r-b;
        points.push([(i===0||i===3?offset:-offset)+b*Math.cos(v),h,(i<2?offset:-offset)+b*Math.sin(v)]);
      }
      return points;
    }
    function normal(a,b,c){
      const [x,y,z]=b.map((u,i)=>u-a[i]), [X,Y,Z]=c.map((u,i)=>u-a[i]);
      const n=[Y*z-Z*y,Z*x-X*z,X*y-Y*x],len=Math.hypot(...n)||1;
      return n.map(v=>v/len);
    }
    function tri(a,b,c,band,shard=0){
      const n=normal(a,b,c);
      for(const v of [a,b,c])verts.push(...v,...n,band,shard);
    }
    let prev=ring(rows[0]);
    for(const row of rows.slice(1)){
      const rim=ring(row),band=row[3];
      for(let i=0;i<rim.length;i++){
        const j=(i+1)%rim.length,a=prev[i],b=prev[j],c=rim[j],d=rim[i];
        tri(a,b,c,band);tri(a,c,d,band);
      }
      prev=rim;
    }
    for(let i=0;i<prev.length;i++)tri([0,prev[i][1],0],prev[i],prev[(i+1)%prev.length],8);
    return new Float32Array(verts);
  }

  function make(gl){
    function shader(type,src){
      const sh=gl.createShader(type);
      gl.shaderSource(sh,src);gl.compileShader(sh);
      if(!gl.getShaderParameter(sh,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(sh));
      return sh;
    }
    const vs=shader(gl.VERTEX_SHADER,vertex);
    function program(fs){
      const p=gl.createProgram();
      gl.attachShader(p,vs);gl.attachShader(p,shader(gl.FRAGMENT_SHADER,fs));gl.linkProgram(p);
      if(!gl.getProgramParameter(p,gl.LINK_STATUS))throw new Error(gl.getProgramInfoLog(p));
      const locations={};
      for(const k of ['frame','yaw','pitch','sun','stone','depthMap','time'])locations[k]=gl.getUniformLocation(p,k);
      return {p,...locations};
    }
    const depth=program(depthOnly),main=program(fragment);
    function mesh(vertices){
      const vao=gl.createVertexArray();
      gl.bindVertexArray(vao);
      const attr=(index,n,offset,stride=32)=>{
        gl.enableVertexAttribArray(index);gl.vertexAttribPointer(index,n,gl.FLOAT,false,stride,offset);
      };
      gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer());
      gl.bufferData(gl.ARRAY_BUFFER,vertices,gl.STATIC_DRAW);
      attr(0,3,0);attr(1,3,12);attr(2,2,24);
      const instance=gl.createBuffer();
      gl.bindBuffer(gl.ARRAY_BUFFER,instance);
      attr(3,4,0,64);attr(4,4,16,64);attr(5,4,32,64);attr(6,4,48,64);
      for(let i=3;i<=6;i++)gl.vertexAttribDivisor(i,1);
      return {vao,instance,count:vertices.length/8,items:[]};
    }
    const {SLATE,BASALT}=Book.profiles;
    const slab=mesh(surface(SLATE,2)),column=mesh(surface(BASALT,3));
    const [fire,crystal]=Porcelain.models.map(model=>mesh(model.vertices));
    const hull=mesh(surface([[-.34,.426,.07,0],[-.27,.492,.07,0],[-.244,.5,.05,1],
        [-.212,.5,.05,2],[-.18,.5,.05,1],[-.112,.49,.05,1]],2));
    const batch=[slab,column,hull,crystal,fire];
    const shadow=gl.createTexture(),size=1024;
    gl.bindTexture(gl.TEXTURE_2D,shadow);
    gl.texStorage2D(gl.TEXTURE_2D,1,gl.DEPTH_COMPONENT24,size,size);
    for(const [key,value] of [[gl.TEXTURE_MIN_FILTER,gl.LINEAR],[gl.TEXTURE_MAG_FILTER,gl.LINEAR],
      [gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE],[gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE],
      [gl.TEXTURE_COMPARE_MODE,gl.COMPARE_REF_TO_TEXTURE],[gl.TEXTURE_COMPARE_FUNC,gl.LEQUAL]])
      gl.texParameteri(gl.TEXTURE_2D,key,value);
    const fbo=gl.createFramebuffer();
    gl.bindFramebuffer(gl.FRAMEBUFFER,fbo);
    gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.TEXTURE_2D,shadow,0);
    gl.drawBuffers([gl.NONE]);gl.readBuffer(gl.NONE);
    if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw new Error('No depth comparison attachment');
    gl.bindFramebuffer(gl.FRAMEBUFFER,null);
    gl.enable(gl.DEPTH_TEST);
    // Retain only the latest surface of each room. The water, sparks and
    // character keep their own frame rates. A moving block/turn bypasses the
    // cache so the shadow follows the silhouette every single frame.
    const rooms=[{},{}];
    // The two camera views share one set of instance buffers and depth map.
    // A material-only tick reuses both, as long as this immutable snapshot
    // still owns them. Drawing the other room or moving any piece evicts it.
    let shadowRoom=null,shadowView=-1,firstFrame=true;
    function upload({m,order,objects,view,inner}){
      for(const b of batch)b.items.length=0;
      const x=i=>i%m.w-m.w/2+.5,y=i=>Math.floor(i/m.w)-m.h/2+.5;
      for(const i of order){
        if(m.gaps.includes(i))continue;
        const X=x(i),Y=y(i),z=m.z[i],seed=((i*71)%23)/28-.4;
        const type=Rules.canGlide(m,i,view)?5:inner?6:m.moon.includes(i)?7:m.c[i]===-1?8:0;
        slab.items.push(X,z,Y,1,type,seed,0,0,...Porcelain.lamps(objects,m,i,z));
        hull.items.push(X,0,Y,1,2,seed,0,0,...Porcelain.lamps(objects,m,i,0));
        for(let level=0;level<z;level++)column.items.push(X,level+.4,Y,1.04,1,seed,0,0,
          ...Porcelain.lamps(objects,m,i,level+.4));
      }
      for(const o of objects)(o.blue?crystal:fire).items.push(o.x,o.z,o.y,1,o.blue?4:3,o.i*.36,0,0,0,0,0,0,0,0,0,0);
      for(const b of batch)if(b.items.length){
        gl.bindBuffer(gl.ARRAY_BUFFER,b.instance);gl.bufferData(gl.ARRAY_BUFFER,new Float32Array(b.items),gl.STREAM_DRAW);
      }
    }
    return function draw(ctx,scene){
      const {m,a,cx,cy,bw,bh,scale,tilt,rise,color,time,view,inner}=scene;
      const ratio=ctx.getTransform().a/scale;
      const border=.32;
      const width=bw+border*2,height=bh+border*2;
      // Bound the backing store on high-DPI phones. Never resize GPU surfaces
      // on individual frames of a turn or when alternating courtyard views.
      const k=Math.min(2048/width,2048/height,Math.sqrt(3100000/(width*height)),
        Math.max(54,scale*ratio*1.25));
      const W=Math.ceil(width*k),H=Math.ceil(height*k);
      const slot=rooms[+inner],tick=Math.floor(time*6);
      const paint=source=>ctx.drawImage(source,0,0,W,H,cx-width/2,cy-height/2,width,height);
      const stable=!scene.moving;
      if(stable && slot.m===m && slot.view===view && slot.tick===tick &&
         slot.image.width===W && slot.image.height===H){
        paint(slot.image);
        return true;
      }
      if(gl.canvas.width<W)gl.canvas.width=Math.ceil(W/128)*128;
      if(gl.canvas.height<H)gl.canvas.height=Math.ceil(H/128)*128;
      const top=gl.canvas.height-H;
      function pass(p,isSun){
        gl.useProgram(p.p);
        gl.uniform2f(p.yaw,Math.cos(a),Math.sin(a));gl.uniform2f(p.pitch,tilt,rise);
        gl.uniform1i(p.sun,+isSun);gl.uniform4f(p.frame,cx,cy,width,height);
        if(!isSun){
          gl.uniform3fv(p.stone,color);gl.uniform1f(p.time,time);gl.uniform1i(p.depthMap,0);
        }
        gl.clear(gl.DEPTH_BUFFER_BIT|(isSun?0:gl.COLOR_BUFFER_BIT));
        for(const b of batch)if(b.items.length&&!(isSun&&(b===fire||b===crystal))){
          gl.bindVertexArray(b.vao);
          gl.drawArraysInstanced(gl.TRIANGLES,0,b.count,b.items.length/16);
        }
      }
      if(!stable||shadowRoom!==m||shadowView!==view){
        upload(scene);
        gl.bindTexture(gl.TEXTURE_2D,null);
        gl.bindFramebuffer(gl.FRAMEBUFFER,fbo);gl.viewport(0,0,size,size);
        pass(depth,true);
        gl.bindFramebuffer(gl.FRAMEBUFFER,null);gl.bindTexture(gl.TEXTURE_2D,shadow);
        shadowRoom=stable?m:null;shadowView=view;
      }
      gl.viewport(0,0,W,H);pass(main,false);
      if(gl.isContextLost())return false;
      // A context and linked shaders are insufficient on a driver that
      // cannot draw this framebuffer. Check once before caching any image.
      if(firstFrame){
        firstFrame=false;
        if(gl.getError()!==gl.NO_ERROR)throw new Error('Incomplete tabletop draw');
      }
      if(stable){
        if(!slot.image){
          slot.image=document.createElement('canvas');
          slot.ctx=slot.image.getContext('2d');
        }
        if(slot.image.width!==W)slot.image.width=W;
        if(slot.image.height!==H)slot.image.height=H;
        slot.ctx.globalCompositeOperation='copy';
        slot.ctx.drawImage(gl.canvas,0,top,W,H,0,0,W,H);
        slot.tick=tick;slot.m=m;slot.view=view;
        paint(slot.image);
      }else ctx.drawImage(gl.canvas,0,top,W,H,cx-width/2,cy-height/2,width,height);
      return true;
    };
  }
  let gl,draw,disabled=false;
  globalThis.Tabletop={
    draw(ctx,scene){
      if(disabled||typeof WebGL2RenderingContext==='undefined'||!globalThis.Book?.profiles)return false;
      try{
        if(!gl){
          const canvas=document.createElement('canvas');
          canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();draw=null;this.refresh?.();});
          canvas.addEventListener('webglcontextrestored',()=>{draw=null;this.refresh?.();});
          gl=canvas.getContext('webgl2',{alpha:true,antialias:true,premultipliedAlpha:true,powerPreference:'low-power'});
          if(!gl){disabled=true;return false;}
        }
        if(gl.isContextLost())return false;
        if(!draw)draw=make(gl);
        return draw(ctx,scene);
      }catch(error){
        disabled=true;
        console.warn('Tabletop unavailable, switching to canvas.',error);
        return false;
      }
    }
  };
})();
