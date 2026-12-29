#!/usr/bin/env node
'use strict';
// Run only against a trusted local copy of the standalone prototype. Never opens a real user profile.
// node tools/studio/web_check.cjs --html /path/to/trusted-prototype.html --mode playwright
// node tools/studio/web_check.cjs --html /path/to/trusted-prototype.html --mode canvas
const fs = require('node:fs'), path = require('node:path'), os = require('node:os');
const vm = require('node:vm'), assert = require('node:assert/strict');
const {values} = require('node:util').parseArgs({options:{
  html:{type:'string'},out:{type:'string'},help:{type:'boolean',short:'h'},
  mode:{type:'string',default:'playwright'},demo:{type:'string'}
}});
const usage = 'Usage: node '+path.basename(__filename)+' --html <trusted-local-file.html> [--mode playwright|canvas] [--out <new-directory>]';
if (values.help) { console.log(usage); process.exit(0); }
const input = values.html ?? values.demo;
if (!input?.trim()) { console.error(usage); process.exit(2); }
const file = path.resolve(input);
if (!/\.html?$/i.test(file) || !fs.statSync(file,{throwIfNoEntry:false})?.isFile()) {
  console.error('Expected a trusted, local HTML file: '+file);
  process.exit(2);
}
const mode = values.mode;
assert(['playwright','canvas'].includes(mode),'Use --mode playwright or --mode canvas');
const source = fs.readFileSync(file,'utf8');
const code = source.match(/<script id="game">([\s\S]*?)<\/script>/)?.[1];
assert(code && code.includes('function keyboardInput('),'Expected a compatible standalone Borrowed Moonlight prototype');
const out = values.out ? path.resolve(values.out) : fs.mkdtempSync(path.join(os.tmpdir(),'studio-web-'));
if (values.out) fs.mkdirSync(out,{mode:0o700});
console.log('Artifacts:',out);
const target = name => path.join(out,name);
const report = {mode,file,out,errors:[],frames:[],runs:[]};
const sizes = [[1152,720],[390,844]];
const keyName = {U:'ArrowUp',R:'ArrowRight',D:'ArrowDown',L:'ArrowLeft',Q:'q',E:'e'};
const saveKey = code.match(/const saveKey='([^']+)'/)?.[1];
const dep = module => require(require.resolve(module,{paths:[
  path.resolve(path.dirname(process.execPath),'..'),__dirname,process.cwd(),
  path.join(os.homedir(),'.cache/codex-runtimes/codex-primary-runtime/dependencies/node')
]}));

async function browserCheck(){
  const pw=dep('playwright');
  let browser;
  report.launchFailures=[];
  for(const channel of ['chromium','chrome','msedge']){
    try {
      browser=await pw.chromium.launch({channel,headless:true,chromiumSandbox:true,timeout:12000});
      report.browser=channel+' '+browser.version(); break;
    } catch(err){
      const message=err.message.split('\n');
      report.launchFailures.push([channel,message[0],message.find(s=>s.includes('process did exit'))?.trim()].filter(Boolean).join(' '));
    }
  }
  if(!browser)throw Error(report.launchFailures.join('\n')+'\nNo browser started. Use --mode canvas for a separate non-browser test.');
  try {
    for(const [width,height] of sizes){
      const context=await browser.newContext({viewport:{width,height},hasTouch:width<500,deviceScaleFactor:1,serviceWorkers:'block'});
      // Fulfill locally and block every other request. No public server, no system profile.
      const address='https://studio.invalid/prototype.html';
      await context.route('**/*',r=>r.request().url()===address
        ? r.fulfill({contentType:'text/html; charset=utf-8',body:source})
        : r.request().url().endsWith('/favicon.ico') ? r.fulfill({status:204}) : r.abort());
      await context.addInitScript(key=>localStorage.setItem(key,JSON.stringify({schema:8,record:{},bgm:false,sound:false,level:0})),saveKey);
      const page=await context.newPage();
      page.on('console',m=>{if(m.type()==='error')report.errors.push(m.text().slice(0,300))});
      page.on('pageerror',err=>report.errors.push(err.message.slice(0,300)));
      await page.goto(address);
      await page.locator('#play').waitFor({state:'visible'});
      async function snap(name){
        const image=width+'_'+name+'.png';
        await page.waitForTimeout(700);
        const colors=await page.locator('#play').evaluate(el=>{
          const rgba=el.getContext('2d').getImageData(0,0,el.width,el.height).data;
          const colors=new Set();
          for(let n=0;n<rgba.length;n+=4*101)colors.add(rgba[n]*65536+rgba[n+1]*256+rgba[n+2]);
          return colors.size;
        });
        await page.screenshot({path:target(image)});
        assert(colors>24,'Empty canvas at '+image);
        report.frames.push(image);
      }
      const key=async k=>{await page.keyboard.press(k);await page.waitForTimeout(580)};
      const waitSave=(property,expected)=>page.waitForFunction(([name,k,v])=>{
        const saved=JSON.parse(localStorage.getItem(name)||'{}');
        return (k==='level'?saved.level:saved.bests?.[k])===v;
      },[saveKey,property,expected],{timeout:12000});
      await snap('start');
      await key('ArrowRight');await key('z');
      await key('l');await key('q');await snap('island');
      await key('Enter');await waitSave('level',72);await snap('ice');
      for(const k of 'RRRR')await key(keyName[k]);
      await waitSave(72,4);await snap('win');
      report.runs.push({width,height,level:73,moves:4});
      await context.close();
    }
  } finally {await browser.close()}
}

function canvasCheck(){
  const {createCanvas}=dep('@napi-rs/canvas');
  report.limits='Native Canvas with mock DOM and in-memory saves. No browser, audio or GPU test.';
  for(const [width,height] of sizes){
    const events={},save=new Map([[saveKey,JSON.stringify({schema:8,record:{},bgm:false,sound:false})]]);
    const listen=(name,cb)=>{events[name]=cb};
    const make=(w=180,h=120)=>Object.assign(createCanvas(w,h),{
      getBoundingClientRect:()=>({left:0,top:0,width:w,height:h}),style:{setProperty(){}},
      focus(){},addEventListener:listen,setPointerCapture(){},setAttribute(){}
    });
    const cv=make(width,height),ctx=cv.getContext('2d');
    const host={
      document:{getElementById:()=>cv,createElement:()=>make(),createElementNS:()=>make(),
        body:{style:{}},documentElement:{requestFullscreen(){}},addEventListener(){}},
      localStorage:{getItem:k=>save.get(k),setItem:(k,v)=>save.set(k,v)},
      Audio:class{play(){}pause(){}},addEventListener:listen,requestAnimationFrame(){},
      devicePixelRatio:1,innerWidth:width,innerHeight:height,matchMedia:()=>({matches:false}),
      getComputedStyle:()=>({getPropertyValue:()=>'0px'}),performance,
      console:{log(){},warn(){},error:(...a)=>report.errors.push(String(a).slice(0,300))}
    };
    host.window=host;host.self=host;
    const close=code.lastIndexOf('})();');
    assert(close>0,'Expected embedded game closure');
    const hooks=`
      window.probe={
        start,levels,screen:()=>screen,level:()=>index+1,won:()=>st.win,
        state:()=>JSON.stringify(st.g),key:k=>dir.includes(k)?asScreen(st.g,dir.indexOf(k)):k,
        frame(){wallTime+=1200;if(!screen){time+=1200;update()}else pickerTime+=1200;render()},
        settle(){
          for(let p=0;busy||st.wakes.length;p++){
            if(p>700)throw Error('Animation timeout at '+(index+1));
            time+=50;wallTime+=50;update()
          }
        }
      };`;
    vm.runInNewContext(code.slice(0,close)+hooks+code.slice(close),host,{filename:file,displayErrors:false,timeout:15000});
    const g=host.probe;
    const key=k=>{events.keydown({key:k,preventDefault(){}});g.settle()};
    const settleFrame=()=>{g.frame();g.frame()};
    function snap(name){
      settleFrame();
      const image=width+'_'+name+'.png',pixels=ctx.getImageData(0,0,width,height).data;
      const rgb=new Set();
      for(let i=0;i<pixels.length;i+=404)rgb.add(pixels[i]*65536+pixels[i+1]*256+pixels[i+2]);
      assert(rgb.size>24,'Empty '+image);
      fs.writeFileSync(target(image),cv.toBuffer('image/png'));report.frames.push(image)
    }
    assert.equal(g.level(),1);snap('start');
    const original=g.state();
    for(const [event,dx] of [['pointerdown',0],['pointermove',66],['pointerup',82]]){
      events[event]({pointerId:1,button:0,clientX:width/2+dx,clientY:height/2,pointerType:'touch',preventDefault(){}})
    }
    g.settle();assert.notEqual(g.state(),original,'Swipe ignored');
    key('z');assert.equal(g.state(),original,'Swipe undo failed');
    key('l');settleFrame();assert.equal(g.screen(),'levels');key('q');snap('island');
    key('Enter');assert.equal(g.level(),73);snap('ice');
    const levels=width>500 ? g.levels.map((_,i)=>i) : [0,24,64,72,78,79];
    const sheet=createCanvas(4*288,Math.ceil(levels.length/4)*180),tiles=sheet.getContext('2d');
    let moves=0,undos=0;
    for(const [slot,i] of levels.entries()){
      g.start(i);settleFrame();
      if(width>500)tiles.drawImage(cv,slot%4*288,Math.floor(slot/4)*180,288,180);
      const before=g.state(),path=g.levels[i].solution;
      for(const k of path){key(keyName[g.key(k)]);moves++}
      assert(g.won(),'Replay failed at '+(i+1));
      if(i===72)snap('win');
      for(const k of path){key('z');undos++}
      assert.equal(g.state(),before,'Undo failed at '+(i+1));
    }
    if(width>500){
      fs.writeFileSync(target('boards.png'),sheet.toBuffer('image/png'));
      report.frames.push('boards.png')
    }
    report.runs.push({width,height,levels:levels.length,moves,undos,touch:true});
  }
}
(async()=>{
  try {
    if(mode==='playwright')await browserCheck();else canvasCheck();
    assert.equal(report.errors.length,0,'Game exceptions');
    console.log(mode,'PASS',report.runs)
  } catch(e) {
    report.errors.push(String(e.stack||e).slice(0,1600));process.exitCode=1;
    console.error(report.errors.join('\n'));
  } finally {
    report.passed=!report.errors.length;
    fs.writeFileSync(target('result.json'),JSON.stringify(report,null,2)+'\n');
  }
})();
