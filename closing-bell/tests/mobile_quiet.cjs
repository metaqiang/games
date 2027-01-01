// Run after tools/export_h5.py. Uses Playwright, a temporary Chrome profile
// and the packaged preview. An optional directory argument writes QA stills.
const assert = require('node:assert/strict');
const {resolve,join} = require('node:path');
const {mkdirSync} = require('node:fs');
const {pathToFileURL} = require('node:url');
const {chromium} = require('playwright');
const studies = require('../game/data/studies.json');
const url = pathToFileURL(resolve(process.env.CB_H5_RELEASE || resolve(__dirname,'../build/taptap-h5/preview'),'index.html')).href;
const frames = process.argv[2];
if (frames) mkdirSync(frames,{recursive:true});
const shots = [
  [], ['card0','bar2','short'], ['card0','bar2'], ['card0','bar3','short'],
  ['card0','bar2'], ['card0','bar2','short'],
  ['card0','bar3','card1','bar3','short'], ['card1','bar3','card0','bar3']
];

async function check(browser) {
  const errors=[];
  const page=await browser.newPage({viewport:{width:390,height:844},hasTouch:true,isMobile:true,locale:'zh-CN'});
  await page.route(/^https?:/,route=>route.abort());
  page.setDefaultTimeout(12000);
  page.on('pageerror',e=>errors.push(e.message));
  const client=await page.context().newCDPSession(page);
  const btn=cmd=>page.locator(`[data-quiet="${cmd}"]`).first();
  const tap=cmd=>btn(cmd).tap();
  const text=css=>page.locator('#quiet '+css).textContent();
  const shot=async name=>{if (frames) await page.screenshot({path:join(frames,name+'.png')})};
  const open=async()=>{
    await page.locator('#menu').tap();
    await page.locator('[data-cmd="quiet"]').tap();
    assert.equal(await page.locator('#quiet [data-cmd]').count(),0);
  };
  const state=()=>page.evaluate(()=>localStorage.getItem('closing-bell:h5:1'));
  async function swipe(cmd,dy) {
    const r=await btn(cmd).boundingBox();
    const x=r.x+r.width/2, y=r.y+r.height/2;
    for (const [type,delta] of [['touchStart',0],['touchMove',dy/2],['touchMove',dy],['touchEnd',dy]]) {
      await client.send('Input.dispatchTouchEvent',{type,touchPoints:type==='touchEnd'?[]:[{x,y:y+delta}]});
    }
  }
  async function fits() {
    const overflow=await page.locator('#quiet').evaluate(root=>[...root.querySelectorAll('button,.bar b,.q-note,.q-score b')].flatMap(el=>{
      const r=el.getBoundingClientRect();
      const outside=r.left<-.5 || r.top<-.5 || r.right>innerWidth+.5 || r.bottom>innerHeight+.5;
      const plot=root.querySelector('.q-plot').getBoundingClientRect();
      const clip=el.matches('.bar b') && (r.top<plot.y-.5 || r.bottom>plot.bottom+.5);
      return outside||clip||r.width===0||r.height===0?[el.outerHTML.slice(0,90)]:[];
    }));
    assert.deepEqual(overflow,[],JSON.stringify(page.viewportSize()));
  }
  await page.goto(url);
  await page.locator('[data-cmd="short"]').tap();
  const baseline=await state();
  assert.equal(JSON.parse(baseline).side,-1);
  await open();
  await shot('quiet');
  await swipe('ring',-74);
  assert.equal(await page.locator('#quiet .pass').count(),0);
  await swipe('card0',-74);
  assert.equal(await page.locator('#quiet .picked').count(),0);
  await swipe('next',74);
  assert.equal(await text('h2'),studies[0].name);
  await tap('card0');
  await swipe('bar1',-52);
  assert.equal(await page.locator('#quiet .picked').count(),1);
  await tap('bar0');
  await tap('ring');
  assert.match(await text('.q-note'),/净得 −1 点/);
  assert(!((await text('.q-note')).includes(studies[0].insight)));
  await tap('undo');
  await tap('short');
  await tap('reset');
  assert.equal(await text('.q-score span:nth-child(2) b'),'+5');
  for (let i=0;i<studies.length;i++) {
    const study=studies[i];
    assert.equal(await text('h2'),study.name);
    assert(!(await text('.q-note')).includes(study.insight));
    if (i===4 || i===6) {
      for (const [width,height] of [[320,480],[320,568],[360,640],[390,844],[430,932],[568,320],[844,390],[768,1024],[1024,768],[1280,720],[1440,900]]) {
        await page.setViewportSize({width,height});
        await shot(`quiet-${i}-${width}-${height}`);
        await fits();
      }
      await page.setViewportSize({width:390,height:844});
    }
    if (i===5) {
      await tap('card0');
      await tap('bar2');
      await tap('ring');
      assert.match(await text('.q-note'),/第 2 根停手，净得 −8 点/);
      assert.equal(await text('.q-score span:first-child b'),'−8');
      await shot('quiet-stop');
      await tap('reset');
    }
    for (const cmd of shots[i]) await tap(cmd);
    await tap('ring');
    assert((await text('.q-note')).includes(study.insight),study.name);
    await fits();
    if (i===6) await shot('quiet-solved');
    if (i+1<studies.length) await page.locator('#quiet .q-foot .primary').tap();
  }
  await tap('prev');
  await tap('close');
  assert.equal(await state(),baseline);
  await page.reload();
  await open();
  assert.equal(await page.locator('#quiet nav .lit').count(),studies.length);
  assert.equal(await text('h2'),studies.at(-2).name);
  await tap('close');
  assert.equal(await page.locator('#game').evaluate(el=>el.inert),false);
  assert.deepEqual(errors,[]);
  console.log('Quiet table: 8 studies, both stops, swipe cancellation, reset/undo, progress, live-save isolation, 11 viewports passed.');
}

(async()=>{
  const browser=await chromium.launch({channel:'chrome',headless:true,chromiumSandbox:true,
    args:['--mute-audio','--disable-background-networking']});
  try { await check(browser); } finally { await browser.close(); }
})().catch(e=>{console.error(e);process.exitCode=1});
