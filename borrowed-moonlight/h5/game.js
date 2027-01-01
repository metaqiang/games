// Fast start: no title gate, autoplay, network dependency, or account prompt.
(() => {
  'use strict';
  const $=id=>document.getElementById(id);
  const cv=$('scene'),ctx=cv.getContext('2d',{alpha:false}),controls=$('controls'),field=$('playfield');
  const R=Rules;
  let storage;
  try {storage=window.localStorage;} catch (_) {}
  const run=new Voyage(Book,storage);
  const {kit,logo,audio}=Warmup,boot=$('boot');
  const mouse=matchMedia('(pointer:fine)').matches;
  const ui={run,logo,mouse,modal:run.won?'win':'',demo:null,toast:'',chapter:Math.floor(run.index/9),hover:'',pressed:''};
  const keys={ArrowLeft:'L',ArrowRight:'R',ArrowUp:'U',ArrowDown:'D',a:'L',d:'R',w:'U',s:'D',e:'E',q:'Q'};
  let width,height,dpr,safe,hits,swipe,anim,buttons='',stamp=0,clock=0,winAt=0,toastUntil=0;
  let waves=[],playArea=null,fieldStyle='';
  let walking=false,pending=[],tick=0,raf=0,dirty=true,shown=false,saveWarned=false;
  let firstPaint=null,primed=false,visualsReady=false,mediaReady=false;
  // Refresh both paths on context changes even in reduced-motion mode.
  Tabletop.refresh=()=>{dirty=true;};
  // Preloading never starts playback. Only a real input unlocks the mixer.
  let music=null,musicId=-1,started=false;
  function sound(name,vol=.38) {
    if(run.muted||TapBridge.paused||!started)return;
    const f=audio.get(name);
    if(!f)return;
    try {f.currentTime=0;f.volume=vol;f.play()?.catch(()=>{});} catch (_) {}
  }
  function soundtrack() {
    const id=run.level.track??run.level.island;
    if(musicId!==id || run.muted || TapBridge.paused || ui.modal==='pause') {
      audio.forEach(f=>{if(!f.paused)f.pause();});
    }
    if(!started || run.muted || TapBridge.paused || ui.modal==='pause')return;
    if(musicId!==id) {
      music=audio.get('isle_'+id);
      if(!music)return;
      music.loop=true;music.volume=.23;musicId=id;
    }
    if(music.paused)music.play()?.catch(()=>{});
  }
  function gesture() {started=true;soundtrack();}
  function resize() {
    width=cv.clientWidth;height=cv.clientHeight;
    const low=(globalThis.navigator?.deviceMemory||8)<=3;
    dpr=Math.min(low?2.5:3.5,devicePixelRatio||1,Math.sqrt((low?5250000:8294400)/Math.max(1,width*height)));
    cv.width=Math.max(1,Math.round(width*dpr));cv.height=Math.max(1,Math.round(height*dpr));
    ctx.setTransform(dpr,0,0,dpr,0,0);
    const pad=getComputedStyle($('safe'));
    safe={top:parseFloat(pad.paddingTop)||0,bottom:parseFloat(pad.paddingBottom)||0,
      left:parseFloat(pad.paddingLeft)||0,right:parseFloat(pad.paddingRight)||0};
    try {
      const rect=globalThis.tap?.getMenuButtonBoundingClientRect?.();
      if(rect?.bottom>0&&rect.bottom<height*.3)safe.top=Math.max(safe.top,rect.bottom);
    } catch (_) {}
    buttons='';swipe=null;playArea=null;dirty=true;primed=false;
  }
  function announce(str){$('status').textContent=str;}
  function title(){return '第 '+(run.index+1)+' 关 '+run.level.name_zh;}
  function toast(s,ms=1550){ui.toast=s;toastUntil=clock+ms;dirty=true;announce(s);}
  // Lesson 04 is the first irreversible drop. Show one quiet signpost
  // per proven dead end, including one restored from a saved walk. Never
  // infer a trap from a low crystal, missing ray or unfamiliar position.
  let checkedState=null,stranded=false,signpostUntil=0;
  const signpost='点「提示」可回到分岔处';
  function checkCrossing(){
    if(checkedState!==run.state){
      checkedState=run.state;
      const stuck=run.index===3&&run.rescueDistance()>0;
      if(!stuck){ui.returnBadge=false;signpostUntil=0;}
      else if(!stranded){
        ui.returnBadge=true;signpostUntil=clock+4200;
        announce(signpost);
      }
      stranded=stuck;
    }
    if(signpostUntil&&clock>=signpostUntil){signpostUntil=0;dirty=true;}
  }
  function panel(name) {
    ui.modal=name;ui.chapter=Math.floor(run.index/9);stopWalking();pending=[];swipe=null;dirty=true;
    ui.detail=false;
    ui.rescue=name==='hint'&&!ui.demo?run.rescueDistance():0;
    if(name==='hint'){
      ui.returnBadge=false;signpostUntil=0;
      announce(run.level.nudge_zh||run.level.cue_zh);
    }
    ui.toast='';ui.pressed='';ui.hover='';
    soundtrack();
  }
  function open(n) {
    if(!run.open(n))return;
    stopWalking();anim=null;waves=[];winAt=0;ui.demo=null;ui.chain=null;
    checkedState=run.state;stranded=false;ui.returnBadge=false;signpostUntil=0;
    ui.fresh=ui.improved=false;
    panel('');announce(title());sound('pick');
  }
  function animate(from,op) {
    const move=op?.moves?.find(v=>v.l===v.tl&&Math.abs(v.to-v.from)>1);
    const long=move&&Math.hypot(move.to%from.worlds[move.l].w-move.from%from.worlds[move.l].w,
      Math.floor(move.to/from.worlds[move.l].w)-Math.floor(move.from/from.worlds[move.l].w))>1;
    const ms=run.still?1:from.view!==op.state.view?245:op.warp?267:long?232:135;
    const adjacent=op.auto?.frames.some(f=>f.waves.some(v=>{
      const room=op.arrived.worlds[f.layer];
      return !v.shadow&&!v.mirror&&!v.stack&&v.to>=0&&v.from===room.b&&
        room.z[v.from]===room.z[v.to]&&R.neighbor(room,v.from,v.d)===v.to;
    }));
    const contactMs=run.still?0:adjacent?(run.index===0?310:185):72;
    anim={from,op,ms,start:clock,fraction:0,contactMs,ready:clock+ms+(adjacent?contactMs:0)};
    if(op.auto&&!run.still)waves.push({start:clock+ms,frames:op.auto.frames,contactMs});
    dirty=true;ui.toast='';
    if(op.blast)sound('blast');
    else if(op.auto)sound(op.auto.count>2?'wave2':'wave1',.59);
    else if(op.type!=='orbit')sound(op.moves?.length?'pick':'step',.32);
  }
  function move(key) {
    if(ui.modal||ui.demo||run.won)return;
    const from=run.state,record=run.record,op=run.play(key);
    if(op.error) {
      stopWalking();pending=[];sound('deny',.21);
      if(op.show_notice!==false && /高度|台阶|同高|走到岸上|金墙/.test(op.error))toast(op.error);
      return;
    }
    animate(from,op);
    const cleared=R.remaining(from)-R.remaining(run.state);
    if(cleared)ui.chain=cleared>1?{cleared,until:clock+anim.ms+1250}:null;
    if(run.won) {
      stopWalking();pending=[];winAt=clock+(run.still?190:950);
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
    if(pending.length||(anim&&clock<anim.ready)){if(pending.length<4)pending.push(key);}
    else move(key);
  }
  function watch() {
    panel('');
    anim=null;waves=[];ui.chain=null;
    ui.demo={state:R.init(run.level),index:0,hold:false,next:clock+850};
  }
  function demoStep(){
    const demo=ui.demo,sol=run.level.solution;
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
      const last=run.visibleIslands-1;
      ui.chapter=Math.max(0,Math.min(last,ui.chapter+(id==='prev'?-1:1)));
      announce(Book.islands[ui.chapter]+'，'+Hud.condition(run,ui.chapter));return;
    }
    if(id==='map'){panel('atlas');announce('群岛总览');return;}
    if(id.startsWith('isle')){
      const chapter=Number(id.slice(4));
      if(ui.modal==='atlas'&&chapter>=0&&chapter<run.visibleIslands){
        panel('levels');ui.chapter=chapter;
        announce(Book.islands[chapter]+'，'+Hud.condition(run,chapter));
      }
      return;
    }
    if(id.startsWith('level')){open(Number(id.slice(5)));return;}
    if(id==='sail'){
      const destination=ui.chapter+1;
      if(run.unlocked(destination*9)){
        panel('levels');ui.chapter=destination;announce(Book.islands[destination]);
      }
      return;
    }
    if(id==='detail'&&ui.modal==='hint'&&run.level.hint_zh){
      ui.detail=!ui.detail;
      announce(ui.detail?'方向以开局为准。'+run.level.hint_zh:run.level.nudge_zh);
      return;
    }
    if(id==='advance'){open(run.next());return;}
    if(id==='pause'||id==='hint'){panel(id);return;}
    if(id==='rescue'){
      if(ui.modal==='hint'&&!ui.demo&&run.rescue(ui.rescue)){
        anim=null;waves=[];ui.chain=null;stopWalking();panel('');
        sound('rewind');announce('已回到分岔处，'+run.state.steps+' 步');
      }
      return;
    }
    if(id==='demo'){watch();return;}
    if(id==='exit'){stopWalking();pending=[];ui.demo=null;anim=null;waves=[];return;}
    if(id==='hold'&&ui.demo){
      if(ui.demo.index===run.level.solution.length)watch();
      else{ui.demo.hold=!ui.demo.hold;ui.demo.next=clock+340;}
      return;
    }
    if(id==='single'&&ui.demo){ui.demo.hold=true;demoStep();return;}
    if(id==='sound'){run.muted=!run.muted;run.save();soundtrack();return;}
    if(id==='motion'){run.still=!run.still;run.save();anim=null;waves=[];return;}
    if(ui.demo)return;
    if(id==='reset'){
      run.reset();stopWalking();pending=[];winAt=0;anim=null;waves=[];ui.chain=null;panel('');sound('rewind');
      if(run.canUndo)toast('已重来，撤销可恢复上一次棋局',2400);
      else announce(title());
      return;
    }
    if(id==='undo'){
      stopWalking();pending=[];
      if(run.undo()){
        anim=null;waves=[];ui.toast='';ui.chain=null;sound('rewind');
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
    const hash=list.map(b=>b.id+':'+b.label+':'+Math.round(b.x)+','+Math.round(b.y)+','+Math.round(b.w)+','+Math.round(b.h)).join('|');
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
    const guide=Hud.lesson(run,state,false);
    if(guide?.push&&nearest===R.neighbor(m,guide.tile,guide.push)){
      queue('URDL'[guide.push]);return;
    }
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
  // TapTap owns vertical scrolling outside the current board. On a fresh
  // first impression it also owns the centre until a tap or horizontal push.
  // Set touch-action on the target *before* contact so the WebView can pan.
  function syncPlayArea(){
    if(ui.modal||ui.demo||run.won||!hits.hit.length){
      field.hidden=true;playArea=null;return;
    }
    const xs=hits.hit.map(t=>t.x),ys=hits.hit.map(t=>t.y),s=hits.scale;
    const x=Math.max(safe.left,Math.min(...xs)-.72*s);
    const y=Math.max(safe.top,Math.min(...ys)-1.25*s);
    const right=Math.min(width-safe.right,Math.max(...xs)+.72*s);
    const bottom=Math.min(height-safe.bottom,Math.max(...ys)+.79*s);
    playArea={x,y,right,bottom};
    const passive=!started&&!run.index&&!run.solved&&!run.state.steps;
    if(field.hidden!==passive)field.hidden=passive;
    const style='left:'+x+'px;top:'+y+'px;width:'+(right-x)+'px;height:'+(bottom-y)+'px';
    if(style!==fieldStyle){field.style.cssText=style;fieldStyle=style;}
  }
  for(const target of [cv,field]){
    target.addEventListener('pointerdown',e=>{
      if(!e.isPrimary||e.button!==0||TapBridge.paused||!playArea)return;
      const {x,y,right,bottom}=playArea;
      if(e.clientX<x||e.clientY<y||e.clientX>right||e.clientY>bottom)return;
      swipe={x:e.clientX,y:e.clientY,id:e.pointerId,feed:!started&&field.hidden&&e.pointerType==='touch'};
      if(e.pointerType==='mouse')target.setPointerCapture?.(e.pointerId);
    });
    target.addEventListener('pointercancel',()=>{swipe=null;});
    target.addEventListener('pointerup',e=>{
      if(!swipe||e.pointerId!==swipe.id)return;
      const dx=e.clientX-swipe.x,dy=e.clientY-swipe.y,vertical=Math.abs(dy)>=Math.abs(dx);
      const feed=e.pointerType==='touch'&&vertical&&Math.abs(dy)>=15&&
        (swipe.feed||Math.abs(dy)>Math.max(116,height*.23));
      swipe=null;
      if(feed||TapBridge.paused||ui.modal||ui.demo||run.won)return;
      gesture();stopWalking();dirty=true;
      if(Math.max(Math.abs(dx),Math.abs(dy))<15)tap(e.clientX,e.clientY);
      else queue(vertical?dy>0?'D':'U':dx>0?'R':'L');
    });
  }
  addEventListener('keydown',e=>{
    if(!shown||e.metaKey||e.ctrlKey||e.altKey||TapBridge.paused||e.key==='Tab')return;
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
    const art={time,kit,teachShadow:!!run.level.teach_shadow,clock,waves,win:!!winAt,island,still:run.still,winTime:winAt?1-(winAt-clock)/950:0};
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
    ui.lesson=Hud.lesson(run,g,ui.demo);
    hits=Board.paint(ctx,area,g,{...art,anim,lesson:ui.lesson});
    ui.shadowSpan=hits.shadowSpan;
    if(shown)syncPlayArea();
  }
  function paint(g,time){
    const island=Math.floor(run.index/9);
    Harbour.draw(ctx,width,height,time,island,run.still,safe.top,Hud.layout(width,height,safe,ui.demo).area,!!g.layer,run.best);
    renderBoard(g,time,island);
    const notice=ui.toast||(signpostUntil&&!ui.demo?signpost:'');
    const actions=Hud.paint(ctx,width,height,safe,{...ui,time,g,toast:notice});
    if(shown)syncButtons(actions);
  }
  function prepare(now){
    // Give the studio mark a paint before compiling shaders. Render the
    // real first board behind it to populate textures, shadows and atlases.
    if(firstPaint===null){firstPaint=now;return false;}
    if(!(width>0&&height>0))return false;
    if(visualsReady&&!primed){paint(run.state,0);primed=true;}
    const fraction=Harbour.prime(width,height,safe.top,Hud.layout(width,height,safe).area);
    Warmup.painted(fraction);
    // A WebView can refuse media preloads before a gesture. Never strand
    // the player there. Late resources can still refresh the displayed scene.
    return primed&&fraction===1&&(mediaReady||now-firstPaint>=1800);
  }
  function frame(now) {
    raf=0;
    if(TapBridge.paused)return;
    if(!shown){
      if(!prepare(now)){raf=requestAnimationFrame(frame);return;}
      shown=true;dirty=true;
    }
    clock+=stamp?Math.min(75,now-stamp):0;stamp=now;
    if(waves.length)waves=waves.filter(e=>clock-e.start<710+e.contactMs);
    if(anim){
      anim.fraction=(clock-anim.start)/anim.ms;
      if(anim.fraction>=1 && (run.still||anim.fraction>(anim.op.blast?4.5:anim.op.auto?1+anim.contactMs/anim.ms:1)))anim=null;
      dirty=true;
    }
    if(!ui.modal){
      if(winAt&&clock>=winAt){winAt=0;panel('win');sound('win',.49);}
      else if(ui.demo&&!ui.demo.hold&&clock>=ui.demo.next)demoStep();
      else if(pending.length&&(!anim||clock>=anim.ready)){
        const next=pending.shift();
        if(!pending.length)walking=false;
        move(next);
      }
    }
    checkCrossing();
    if(ui.toast&&clock>=toastUntil){ui.toast='';dirty=true;}
    if(ui.chain&&clock>=ui.chain.until){ui.chain=null;dirty=true;}
    if(!run.saveFailed)saveWarned=false;
    else if(!saveWarned&&!ui.modal&&!ui.demo&&!winAt){
      toast('无法保存到本机，关闭页面会丢失新进度',4000);
      saveWarned=true;
    }
    if(width>0&&height>0&&(dirty||(!run.still&&clock>=tick&&(!ui.modal||ui.modal==='win')))){
      const g=ui.demo?ui.demo.state:run.state;
      paint(g,run.still?0:clock/1000);
      if(!boot.hidden){
        boot.hidden=true;announce(signpostUntil?title()+'。'+signpost:title());
        globalThis.performance?.mark('moonlight-ready');
      }
      dirty=false;tick=clock+31;
    }
    raf=requestAnimationFrame(frame);
  }
  resize();
  addEventListener('resize',resize);
  window.visualViewport?.addEventListener('resize',resize);
  if(typeof ResizeObserver!=='undefined')new ResizeObserver(resize).observe(cv);
  Warmup.visuals.then(()=>{visualsReady=true;});
  Warmup.ready.then(()=>{mediaReady=true;dirty=true;});
  for(const img of [kit,logo,Warmup.atlas])img.addEventListener?.('load',()=>{dirty=true;});
  document.fonts?.ready.then(()=>{dirty=true;});
  TapBridge.onPauseChange(paused=>{
    swipe=null;stopWalking();pending=[];stamp=0;ui.pressed='';
    if(paused){cancelAnimationFrame(raf);raf=0;if(shown)run.save();}
    else {resize();if(!raf)raf=requestAnimationFrame(frame);}
    soundtrack();
  });
})();
