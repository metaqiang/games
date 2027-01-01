// A static city and a small, independently animated pane of wet glass.
// No frame redraws the skyline, card table or quote chart.
(() => {
  'use strict';
  const field=document.getElementById('field');
  const glass=document.getElementById('rain');
  const c=field.getContext('2d',{alpha:false}), wet=glass.getContext('2d');
  if (!c || !wet) return;
  const tau=Math.PI*2;
  const bounds=selector=>document.querySelector(selector).getBoundingClientRect();
  const state=document.body.classList;
  let seed;
  const rand=()=>((seed=seed*16807%2147483647)/2147483647);
  function rect(x,y,w,h,color) {
    c.fillStyle=color;
    c.fillRect(x,y,w,h);
  }
  function wash(gradient,...stops) {
    for (const [t,color] of stops) gradient.addColorStop(t,color);
    return gradient;
  }
  function glow(x,y,r,color) {
    rect(x-r,y-r,2*r,2*r,wash(c.createRadialGradient(x,y,0,x,y,r),
      [0,color+'b5'],[.38,color+'3b'],[1,color+'00']));
  }
  function beacon(x,y,u) {
    glow(x,y,u*.046,'#f12c63');
    rect(x-u*.005,y-u*.008,Math.max(1.2,u*.01),Math.max(1.3,u*.012),'#ff7c81');
  }
  function office(x,y,w,bottom,layer) {
    const u=bottom, face=['#254465','#142f50','#0b1f38'][layer];
    const trim=['#345475','#244064','#193454'][layer];
    const side=['#213e60','#102644','#08172c'][layer];
    const floor=Math.max(2.15,u*(.023+layer*.006)), bay=floor*.72;
    rect(x,y,w,bottom-y,face);
    rect(x+w*.68,y,w*.32,bottom-y,side);
    rect(x,y,w,Math.max(1,u*.007),trim);
    for (let a=x+bay*.4;a<x+w-bay*.6;a+=bay) {
      rect(a,y,bay*.13,bottom-y,'#6586a519');
    }
    for (let z=y+floor*.58;z<bottom;z+=floor) {
      if (rand()<.22) continue;
      const warm=rand()<.4;
      const lights=warm?['#cebda9','#ffd59b']:['#7fbbeb','#b5ecff'];
      for (let a=x+bay*.39;a<x+w-bay*.55;a+=bay) {
        if (rand()>.33) continue;
        c.globalAlpha=(.3+.6*rand())*[.55,.86,1][layer];
        rect(a,z,Math.max(.8,bay*.58),floor*.47,lights[rand()<.42?0:1]);
      }
    }
    c.globalAlpha=1;
  }
  function blocks(w,h,focus,layer) {
    for (let x=-h*.09;x<w;) {
      const width=h*(.06+layer*.025+rand()*.15);
      const side=Math.min(1,Math.abs(x+width*.5-focus)/h);
      const y=h*(.57+.121*layer-.17*side+.1*rand());
      office(x,y,width,h,layer);
      if (rand()<.54) {
        rect(x+width*.18,y-width*.12,width*.43,width*.12,'#122944');
        if (layer && rand()>.35) beacon(x+width*.43,y-width*.13,h*.75);
      }
      x+=width+h*rand()*.042;
    }
  }
  function spire(x,h) {
    // Stepped limestone crown, floodlit ribs and a radio beacon.
    const w=h*.167;
    office(x-w*.5,h*.43,w,h,2);
    office(x-w*.64,h*.693,w*1.28,h,2);
    let y=h*.43;
    const lamp=wash(c.createLinearGradient(0,y-h*.15,0,y),
      [0,'#8eb1c8'],[.92,'#eefbff'],[1,'#82d3ff']);
    glow(x,y-h*.046,h*.13,'#9adbff');
    for (const [scale,height] of [[1,.073],[.73,.034],[.51,.031],[.33,.027],[.21,.049],[.11,.038]]) {
      const s=scale*w;
      y-=h*height;
      rect(x-s*.5,y,s,h*height,lamp);
      rect(x+s*.17,y,s*.33,h*height,'#21375599');
      for(let i=x-s*.49;i<x+s*.45;i+=Math.max(1.75,w*.095))
        rect(i,y,s*.044,h*height,'#142c4799');
      rect(x-s*.53,y,s*1.06,Math.max(.8,h*.006),'#0d223d');
    }
    rect(x-.5,h*.087,1.1,y-h*.087,'#b6dbed');
    beacon(x,h*.087,h);
  }
  function city(w,h,left,right,shade) {
    const gap=right-left, focus=left+gap*.48;
    const moonX=left+gap*.27, tower=left+gap*.71;
    const r=Math.min(h*.107,gap*.12);
    rect(0,0,w,h,wash(c.createLinearGradient(0,0,0,h),
      [0,'#06122d'],[.34,'#153b67'],[.74,'#396ca1'],[1,'#4688aa']));
    glow(moonX,h*.29,r*3.8,'#94c7ff');
    c.fillStyle='#c8f1ff';
    c.beginPath(); c.arc(moonX,h*.29,r,0,tau); c.fill();
    // Broken bands of low cloud, rendered once at layout time.
    for (let i=0;i<w/h*18;i++) {
      const x=rand()*w, y=(.18+.33*rand())*h;
      rect(x,y,h*(.14+rand()*.65),h*(.009+rand()*.014),'#5079a831');
    }
    blocks(w,h,focus,0);
    blocks(w,h,focus,1);
    if (gap>38) spire(tower,h);
    blocks(w,h,focus,2);
    rect(0,h*.62,w,h*.38,wash(c.createLinearGradient(0,h*.62,0,h),
      [0,'#487fbc00'],[.74,'#24537e57'],[1,'#11243fa0']));
    // Window posts and a shallow steel sill, kept clear of the moon and spire.
    const pitch=Math.max(h*.72,gap*.98);
    for (let x=focus-pitch*(Math.ceil(focus/pitch)+.5);x<w;x+=pitch) {
      rect(x,0,h*.049,h,'#030c1c');
      rect(x+h*.049,0,Math.max(1,h*.005),h,'#639ace99');
    }
    if (shade) {
      // Fade only behind text. The live chart does not share this texture.
      const a=Math.max(1,left), b=Math.min(w-1,right);
      rect(0,0,a,h,'#020c23d9');
      rect(a,0,(b-a)*.24,h,wash(c.createLinearGradient(a,0,a+(b-a)*.24,0),
        [0,'#020c23d9'],[1,'#020c2300']));
      rect(b,0,w-b,h,'#020c23d9');
      rect(b,0,-(b-a)*.21,h,wash(c.createLinearGradient(b,0,b-(b-a)*.21,0),
        [0,'#020c23d9'],[1,'#020c2300']));
    }
    rect(0,h-1.4,w,1.4,'#4678a0');
    rect(0,h,w,Math.max(3,h*.035),'#030c1c');
  }

  let width=0,height=0,drops=[],frame=0,next=0;
  function paintRain(t) {
    wet.clearRect(0,0,width,height);
    for (const drop of drops) {
      const {x,phase,speed,len,alpha,bead}=drop;
      const y=((phase+t*speed)%1)*(height+len);
      wet.globalAlpha=alpha;
      wet.beginPath();
      wet.moveTo(x,y-len); wet.lineTo(x+(bead?.25:-len*.105),y);
      wet.stroke();
      if (bead) wet.fillRect(x,y-1,1.1,1.4);
    }
    wet.globalAlpha=1;
  }
  function animate(now) {
    frame=requestAnimationFrame(animate);
    if (now<next) return;
    next=now+1000/25;
    paintRain(now*.001);
  }
  function motion() {
    if (frame) cancelAnimationFrame(frame);
    frame=next=0;
    if (document.hidden || state.contains('sleeping')) return;
    if (state.contains('still')) paintRain(1.7);
    else frame=requestAnimationFrame(animate);
  }
  let view='';
  function layout() {
    const w=field.clientWidth,h=field.clientHeight;
    if (!w || !h) return;
    const lobby=state.contains('lobby'), study=document.querySelector('#quiet .q-cover');
    const title=bounds('.brand'), account=bounds('#account');
    let left=title.left+Math.min(title.width,title.height*2.32);
    let right=Math.min(bounds('#menu').left,account.left>left?account.left:w);
    let base=title.bottom+Math.min(h*.008,6);
    if (lobby) {
      const sheet=bounds('#sheet');
      if (sheet.left>sheet.top && sheet.left>92) {
        left=0; right=sheet.left; base=h*.65;
      } else {
        base=Math.max(h*.18,sheet.top+2);
        left=w*.21; right=w*.79;
      }
    } else if (study) {
      const labels=Array.from(study.querySelectorAll(':scope > :not(button)'),el=>el.getBoundingClientRect());
      left=Math.max(...labels.map(rect=>rect.right)); right=bounds('.q-cover button').left;
      base=study.getBoundingClientRect().bottom;
    }
    if (right-left<30) { left=w*.5; right=w*.8; }
    const dpi=Math.min(devicePixelRatio||1,2,Math.sqrt(2350000/(w*h)));
    const key=[w,h,dpi,lobby,left,right,base].join(':');
    if (key===view) return;
    view=key;
    field.width=Math.ceil(dpi*w); field.height=Math.ceil(dpi*h);
    c.setTransform(dpi,0,0,dpi,0,0);
    seed=18980414;
    rect(0,0,w,h,wash(c.createLinearGradient(0,0,0,h),
      [0,'#061020'],[.35,'#102541'],[.7,'#0b1c35'],[1,'#040d1e']));
    // Reflected red and green desk lights below the order book.
    const edge=Math.min(w,h);
    for (const [x,color] of [[0,'#732e48'],[w,'#075058']]) {
      glow(x,h*.86,edge*.59,color);
      rect(x===0?2:w-3,base,1,h-base,'#95bde018');
    }
    city(w,base,left,right,!lobby);
    width=w; height=base;
    const scale=Math.min(dpi,Math.sqrt(370000/(w*base)));
    glass.width=Math.ceil(scale*w); glass.height=Math.ceil(scale*base);
    glass.style.height=base+'px';
    wet.setTransform(scale,0,0,scale,0,0);
    wet.strokeStyle='#aadeff'; wet.fillStyle='#d0f3ff';
    wet.lineWidth=Math.max(.64,1/scale);
    drops=[];
    for(let i=0;i<Math.min(530,w*.47);i++) {
      const x=rand()*w, bead=rand()<.22;
      const light=lobby || (x>left && x<right)?1:.39;
      drops.push({x,bead,phase:rand(),speed:bead?.028+rand()*.14:1.3+rand()*1.4,
        len:Math.min(base,160)*(bead?.011+rand()*.12:.025+rand()*.085),
        alpha:light*(bead?.16+rand()*.27:.12+rand()*.45)});
    }
    paintRain(1.7);
  }
  const studies=new MutationObserver(layout);
  const observer=new MutationObserver(()=>{
    studies.disconnect();
    const quiet=document.getElementById('quiet');
    if (quiet) studies.observe(quiet,{childList:true});
    layout();
    motion();
  });
  observer.observe(document.body,{attributes:true,attributeFilter:['class']});
  observer.observe(document.getElementById('sheet'),{childList:true});
  if (globalThis.ResizeObserver) {
    const sizes=new ResizeObserver(layout);
    for (const el of [field,document.querySelector('.brand'),document.getElementById('sheet')]) sizes.observe(el);
  } else addEventListener('resize',layout);
  document.addEventListener('visibilitychange',motion);
  layout();
  motion();
})();
