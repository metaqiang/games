// Fast start: no title gate, autoplay, network dependency, or account prompt.
(() => {
  'use strict';
  const $=id=>document.getElementById(id);
  const cv=$('scene'),ctx=cv.getContext('2d',{alpha:false}),controls=$('controls');
  const R=Rules;
  let storage;
  try {storage=window.localStorage;} catch (_) {}
  const run=new Voyage(Book,storage);
  const kit=new Image(),logo=$('boot');
  kit.src='./kitten.png';
  const mouse=matchMedia('(pointer:fine)').matches;
  const ui={run,logo,mouse,modal:run.won?'win':'',demo:null,toast:'',chapter:0,hover:'',pressed:''};
  const keys={ArrowLeft:'L',ArrowRight:'R',ArrowUp:'U',ArrowDown:'D',a:'L',d:'R',w:'U',s:'D',e:'E',q:'Q'};
  let width,height,dpr,safe,hits,swipe,anim,buttons='',stamp=0,clock=0,winAt=0,toastUntil=0;
  let waves=[];
  let walking=false,pending=[],tick=0,raf=0,dirty=true,shown=false,saveWarned=false;
  // Audio elements are constructed lazily in the first user gesture.
  let music=null,musicId=-1,started=false;
  const samples=new Map();
  function sound(name,vol=.38) {
    if(run.muted||TapBridge.paused||!started)return;
    if(!samples.has(name))samples.set(name,new Audio('./audio/'+name+(/^(blast|rewind)$/.test(name)?'.wav':'.mp3')));
    const f=samples.get(name);
    try {f.currentTime=0;f.volume=vol;f.play()?.catch(()=>{});} catch (_) {}
  }
  function soundtrack() {
    const id=Book.levels[run.index].island;
    if(musicId!==id || run.muted || TapBridge.paused || ui.modal==='pause') {
      music?.pause();samples.forEach(f=>f.pause());
    }
    if(!started || run.muted || TapBridge.paused || ui.modal==='pause')return;
    if(musicId!==id) {
      music=new Audio('./audio/isle_'+id+'.mp3');
      music.loop=true;music.volume=.23;musicId=id;
    }
    if(music.paused)music.play()?.catch(()=>{});
  }
  function gesture() {started=true;soundtrack();}
  function resize() {
    width=cv.clientWidth;height=cv.clientHeight;
    dpr=Math.min(2.5,devicePixelRatio||1,Math.sqrt(5250000/Math.max(1,width*height)));
    cv.width=Math.max(1,Math.round(width*dpr));cv.height=Math.max(1,Math.round(height*dpr));
    ctx.setTransform(dpr,0,0,dpr,0,0);
    const pad=getComputedStyle($('safe'));
    safe={top:parseFloat(pad.paddingTop)||0,bottom:parseFloat(pad.paddingBottom)||0,
      left:parseFloat(pad.paddingLeft)||0,right:parseFloat(pad.paddingRight)||0};
    try {
      const rect=globalThis.tap?.getMenuButtonBoundingClientRect?.();
      if(rect?.bottom>0&&rect.bottom<height*.3)safe.top=Math.max(safe.top,rect.bottom);
    } catch (_) {}
    buttons='';swipe=null;dirty=true;
  }
  function announce(str){$('status').textContent=str;}
  function title(){return '第 '+(run.index+1)+' 关 '+Book.levels[run.index].name_zh;}
  function toast(s,ms=1550){ui.toast=s;toastUntil=clock+ms;dirty=true;announce(s);}
  function panel(name) {
    ui.modal=name;ui.chapter=Math.floor(run.index/9);pending=[];swipe=null;dirty=true;
    ui.toast='';ui.pressed='';ui.hover='';
    soundtrack();
  }
  function open(n) {
    if(!run.open(n))return;
    anim=null;waves=[];winAt=0;ui.demo=null;
    // A preserved path can finish a revised puzzle earlier than before.
    ui.fresh=ui.improved=false;
    panel(run.won?'win':'');announce(title());sound('pick');
  }
  function animate(from,op) {
    const move=op?.moves?.find(v=>v.l===v.tl&&Math.abs(v.to-v.from)>1);
    const long=move&&Math.hypot(move.to%from.worlds[move.l].w-move.from%from.worlds[move.l].w,
      Math.floor(move.to/from.worlds[move.l].w)-Math.floor(move.from/from.worlds[move.l].w))>1;
    const ms=run.still?1:from.view!==op.state.view?245:op.warp?267:long?232:135;
    anim={from,op,ms,start:clock,fraction:0};
    if(op.auto&&!run.still)waves.push({start:clock+ms,frames:op.auto.frames});
    dirty=true;ui.toast='';
    if(op.blast)sound('blast');
    else if(op.auto)sound(op.auto.count>2?'wave2':'wave1',.59);
    else if(op.type!=='orbit')sound(op.moves?.length?'pick':'step',.32);
  }
  function move(key) {
    if(ui.modal||ui.demo||run.won)return;
    const from=run.state,record=run.best[run.index],op=run.play(key);
    if(op.error) {
      pending=[];sound('deny',.21);
      if(op.show_notice!==false && /高度|台阶|同高|走到岸上|金墙/.test(op.error))toast(op.error);
      return;
    }
    animate(from,op);
    if(run.won) {
      pending=[];winAt=clock+(run.still?190:950);
      ui.fresh=!record;ui.improved=record&&run.state.steps<record;
      announce('海灯已点亮，'+run.state.steps+' 步');
    } else announce(run.state.steps+' 步，剩余 '+R.remaining(run.state)+' 块火');
  }
  function stopWalking() {
    if(walking)pending=[];
    walking=false;
  }
  function queue(key){
    if(ui.modal||ui.demo||run.won||TapBridge.paused)return;
    stopWalking();
    if(pending.length||(anim&&clock<anim.start+anim.ms)){if(pending.length<4)pending.push(key);}
    else move(key);
  }
  function watch() {
    panel('');
    anim=null;waves=[];
    ui.demo={state:R.init(Book.levels[run.index]),index:0,hold:false,next:clock+850};
  }
  function demoStep(){
    const demo=ui.demo,sol=Book.levels[run.index].solution;
    if(demo.index>=sol.length)return;
    const from=demo.state;
    const op=R.command(from,R.toScreen(from,sol[demo.index]));
    if(op.error){act('exit');toast('演示已停止');return;}
    animate(from,op);demo.state=op.state;demo.index++;
    demo.next=clock+(op.auto?1150:780);
    if(demo.index===sol.length)demo.hold=true;
  }
  function act(id){
    if(TapBridge.paused||winAt)return;
    dirty=true;ui.pressed='';
    if(id==='close'){
      panel(run.won?'win':'');return;
    }
    if(id==='prev'||id==='next'){
      ui.chapter=Math.max(0,Math.min(8,ui.chapter+(id==='prev'?-1:1)));return;
    }
    if(id==='map'){panel('levels');return;}
    if(id.startsWith('level')){open(Number(id.slice(5)));return;}
    if(id==='advance'){open(run.next());return;}
    if(id==='pause'||id==='hint'){panel(id);return;}
    if(id==='demo'){watch();return;}
    if(id==='exit'){ui.demo=null;anim=null;waves=[];return;}
    if(id==='hold'&&ui.demo){
      if(ui.demo.index===Book.levels[run.index].solution.length)watch();
      else{ui.demo.hold=!ui.demo.hold;ui.demo.next=clock+340;}
      return;
    }
    if(id==='single'&&ui.demo){ui.demo.hold=true;demoStep();return;}
    if(id==='sound'){run.muted=!run.muted;run.save();soundtrack();return;}
    if(id==='motion'){run.still=!run.still;run.save();anim=null;waves=[];return;}
    if(ui.demo)return;
    if(id==='reset'){
      run.reset();winAt=0;anim=null;waves=[];panel('');sound('rewind');
      if(run.canUndo)toast('已重来，撤销可恢复上一次棋局',2400);
      else announce(title());
      return;
    }
    if(id==='undo'){
      pending=[];
      if(run.undo()){
        anim=null;waves=[];ui.toast='';sound('rewind');
        if(run.won)panel('win');
        announce('已撤销，'+run.state.steps+' 步');
      }
      return;
    }
    if(id==='Q'||id==='E')queue(id);
  }
  // Keep real controls for keyboard focus and WebView accessibility. They are
  // replaced only on a change of screen or available actions, never per frame.
  function syncButtons(list) {
    const hash=list.map(b=>b.id+b.label).join('|');
    if(hash===buttons)return;
    buttons=hash;ui.hover='';
    const focus=document.activeElement?.dataset?.action;
    controls.replaceChildren();
    for(const v of list){
      const b=document.createElement('button');
      b.type='button';b.dataset.action=v.id;b.setAttribute('aria-label',v.label);
      b.style.cssText='left:'+v.x+'px;top:'+v.y+'px;width:'+v.w+'px;height:'+v.h+'px';
      b.addEventListener('click',()=>{gesture();b.blur();act(v.id);});
      b.onpointerenter=e=>{if(e.pointerType==='mouse'){ui.hover=v.id;dirty=true;}};
      b.onpointerleave=()=>{ui.hover='';ui.pressed='';dirty=true;};
      b.onpointerdown=()=>{ui.pressed=v.id;dirty=true;};
      b.onpointerup=b.onpointercancel=()=>{ui.pressed='';dirty=true;};
      controls.appendChild(b);
      if(v.id===focus)b.focus({preventScroll:true});
    }
  }
  // Only walk through empty tiles on a distant tap. A push must be explicit
  // (adjacent tap, swipe or key). Never route a cat through a portal or a gate.
  function tap(x,y) {
    if(!hits||hits.layer!==run.state.layer||ui.modal||run.won||ui.demo)return;
    const state=run.state,m=state.worlds[state.layer],nearest=Board.pick(hits,x,y);
    if(nearest===m.p||nearest<0)return;
    const steps=[{i:m.p,path:''}],seen=new Set([m.p]);
    for(let j=0;j<steps.length;j++){
      const {i,path}=steps[j];
      for(let d=0;d<4;d++){
        const next=R.neighbor(m,i,d);
        if(next<0||seen.has(next))continue;
        const key=R.toScreen(state,'URDL'[d]);
        if(!path&&next===nearest){queue(key);return;}
        if(!R.free(m,next)||Math.abs(m.z[next]-m.z[i])>1||m.portals.includes(next))continue;
        if(next===nearest&&!pending.length){walking=true;pending=(path+key).split('');return;}
        seen.add(next);steps.push({i:next,path:path+key});
      }
    }
  }
  cv.addEventListener('pointerdown',e=>{
    if(!e.isPrimary||e.button!==0||TapBridge.paused||ui.modal||ui.demo||run.won)return;
    gesture();stopWalking();
    swipe={x:e.clientX,y:e.clientY,id:e.pointerId};
    cv.setPointerCapture?.(e.pointerId);
  });
  cv.addEventListener('pointercancel',()=>{swipe=null;});
  cv.addEventListener('pointerup',e=>{
    if(!swipe||e.pointerId!==swipe.id)return;
    const dx=e.clientX-swipe.x,dy=e.clientY-swipe.y;
    swipe=null;
    if(Math.max(Math.abs(dx),Math.abs(dy))<15)tap(e.clientX,e.clientY);
    else queue(Math.abs(dx)>Math.abs(dy)?dx>0?'R':'L':dy>0?'D':'U');
  });
  addEventListener('keydown',e=>{
    if(e.metaKey||e.ctrlKey||e.altKey||TapBridge.paused||e.key==='Tab')return;
    if((e.key==='Enter'||e.key===' ')&&e.target.tagName==='BUTTON')return;
    const k=e.key.length===1?e.key.toLowerCase():e.key;
    if(!keys[k]&&!['z','r','h','l',' ','Enter','Escape'].includes(k))return;
    e.preventDefault();if(e.repeat&&(!keys[k]||pending.length||k==='q'||k==='e'))return;
    gesture();
    if(ui.demo) {
      if(k==='Escape')act('exit');
      else if(k===' '||k==='Enter')act('hold');
      else if(k==='ArrowRight')act('single');
    } else if(ui.modal){
      if(k==='Escape')act(ui.modal==='win'?'map':'close');
      else if(k==='Enter'&&ui.modal==='win')act(run.next()<0?'map':'advance');
      // Enter follows the highlighted primary action. Revealing the whole
      // solution always requires choosing the demo button explicitly.
      else if(k==='Enter'&&(ui.modal==='hint'||ui.modal==='pause'))act('close');
      else if(ui.modal==='levels'&&['ArrowLeft','ArrowRight'].includes(k))act(k==='ArrowLeft'?'prev':'next');
    } else if(!run.won) {
      if(keys[k])queue(keys[k]);
      else if(k==='Escape')act('pause');
      else if(k==='l')act('map');
      else if(k==='h')act('hint');
      else if(k==='z')act('undo');
      else if(k==='r')act('reset');
    }
  });
  function renderBoard(g,time,island) {
    const {area,sw,sh,wide,short,statY}=Hud.layout(width,height,safe,ui.demo);
    const art={time,kit,clock,waves,win:!!winAt,island,still:run.still,winTime:winAt?1-(winAt-clock)/950:0};
    ui.inset=null;
    if(g.layer){
      // Keep the outside puzzle live while inside a moving courtyard.
      // The two views share orientation and light, only the room takes input.
      const y=safe.top+(short?54:sh>640?100:73);
      const available=statY-y-12;
      if(wide) {
        const w=sw*.43;
        ui.inset={x:safe.left+6,y:y+available*.11,w:w-10,h:available*.73,cap:sh*.084};
        Object.assign(area,{x:safe.left+w,y,w:sw-w-8,h:available,cap:sh*.205});
      } else {
        const h=available*.405;
        ui.inset={x:safe.left+sw*.13,y,w:sw*.74,h,cap:sh*.062};
        Object.assign(area,{y:y+h+23,h:available-h-23,cap:sw*.21});
      }
      const box=ui.inset;
      ctx.save();
      const dim=ctx.createRadialGradient(box.x+box.w/2,box.y+box.h/2,0,
        box.x+box.w/2,box.y+box.h/2,Math.max(box.w,box.h)*.82);
      dim.addColorStop(0,'#071930f7');dim.addColorStop(.63,'#071930ca');dim.addColorStop(1,'#07193000');
      ctx.fillStyle=dim;ctx.fillRect(0,0,width,height);
      ctx.restore();
      Board.paint(ctx,box,{...g,layer:0},{...art,inset:true,anim:anim&&anim.from.layer?anim:null});
    }
    hits=Board.paint(ctx,area,g,{...art,anim});
  }
  function frame(now) {
    raf=0;
    if(TapBridge.paused)return;
    clock+=stamp?Math.min(75,now-stamp):0;stamp=now;
    if(waves.length)waves=waves.filter(e=>clock-e.start<740);
    if(anim){
      anim.fraction=(clock-anim.start)/anim.ms;
      if(anim.fraction>=1 && (run.still||anim.fraction>(anim.op.blast?4.5:anim.op.auto?1+74/anim.ms:1)))anim=null;
      dirty=true;
    }
    if(!ui.modal){
      if(winAt&&clock>=winAt){winAt=0;panel('win');sound('win',.49);}
      else if(ui.demo&&!ui.demo.hold&&clock>=ui.demo.next)demoStep();
      else if(pending.length&&(!anim||anim.fraction>=1))move(pending.shift());
    }
    if(ui.toast&&clock>=toastUntil){ui.toast='';dirty=true;}
    if(!run.saveFailed)saveWarned=false;
    else if(!saveWarned&&!ui.modal&&!ui.demo&&!winAt){
      toast('无法保存到本机，关闭页面会丢失新进度',4000);
      saveWarned=true;
    }
    if(width>0&&height>0&&(dirty||(!run.still&&clock>=tick&&(!ui.modal||ui.modal==='win')))){
      const g=ui.demo?ui.demo.state:run.state;
      const time=run.still?0:clock/1000,island=Math.floor(run.index/9);
      Harbour.draw(ctx,width,height,time,island,run.still,safe.top,Hud.layout(width,height,safe,ui.demo).area,!!g.layer);
      renderBoard(g,time,island);
      syncButtons(Hud.paint(ctx,width,height,safe,{...ui,time,g}));
      if(!shown){logo.hidden=true;shown=true;}
      dirty=false;tick=clock+31;
    }
    raf=requestAnimationFrame(frame);
  }
  resize();
  addEventListener('resize',resize);
  window.visualViewport?.addEventListener('resize',resize);
  if(typeof ResizeObserver!=='undefined')new ResizeObserver(resize).observe(cv);
  Promise.all([kit.decode?.(),logo.decode?.(),document.fonts?.load('20px Harbor')])
    .catch(()=>{}).then(()=>{dirty=true;});
  globalThis.Sprout?.ready.then(()=>{dirty=true;});
  kit.onload=logo.onload=()=>{dirty=true;};
  document.fonts?.ready.then(()=>{dirty=true;});
  announce(title());
  TapBridge.onPauseChange(paused=>{
    swipe=null;pending=[];stamp=0;ui.pressed='';
    if(paused){cancelAnimationFrame(raf);raf=0;run.save();}
    else {resize();if(!raf)raf=requestAnimationFrame(frame);}
    soundtrack();
  });
})();
