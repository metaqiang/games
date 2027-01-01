// Run after python3 tools/export_h5.py, with Chrome and Playwright installed.
// Uses a temporary, isolated browser profile. No network or platform login.
'use strict';
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const { pathToFileURL } = require('node:url');
const { join } = require('node:path');
const { mkdirSync } = require('node:fs');
const root = join(__dirname,'..');
const preview=process.env.CB_H5_RELEASE || join(root,'build/taptap-h5/preview');
const out=join(root,'build/taptap-h5/screens');
const url=pathToFileURL(join(preview,'index.html')).href;
const saveKey='closing-bell:h5:1';
require(join(preview,'market.js'));

async function test(browser) {
  const errors=[];
  const page=await browser.newPage({viewport:{width:390,height:844},deviceScaleFactor:1,isMobile:true,hasTouch:true,locale:'zh-CN'});
  page.on('pageerror',e=>errors.push(String(e)));
  page.on('requestfailed',req=>errors.push(req.url()));
  await page.route(/^https?:/,route=>route.abort());
  await page.addInitScript(()=>{
    Math.random=()=>.631;
    window.tap={onHide(fn){this.hide=fn},onShow(fn){this.show=fn}};
    const NativeAudio=window.Audio;
    window.clips=[];
    window.Audio=function(src) {
      const el=new NativeAudio(src);
      clips.push(el);
      return el;
    };
  });
  page.setDefaultTimeout(12000);
  const touch=await page.context().newCDPSession(page);
  const send=(type,x,y)=>touch.send('Input.dispatchTouchEvent',{type,touchPoints:x?[{x,y}]:[]});
  const saved=()=>page.evaluate(k=>JSON.parse(localStorage.getItem(k)),saveKey);
  const load=async data=>{
    await page.evaluate(([k,d])=>localStorage.setItem(k,JSON.stringify(d)),[saveKey,data]);
    await page.reload();
  };
  const snap=async name=>{
    await page.waitForTimeout(500);
    await page.screenshot({path:join(out,name+'.png')});
  };
  const tap=selector=>page.locator(selector).first().tap();
  const click=cmd=>tap(`[data-cmd="${cmd}"]`);
  const text=()=>page.locator('body').innerText();
  const visible=async cmd=>assert(await page.locator(`[data-cmd="${cmd}"]`).first().isVisible(),cmd);
  const center=async selector=>{
    const box=await page.locator(selector).first().boundingBox();
    return [box.x+box.width/2,box.y+box.height/2];
  };
  const fit=async ()=>{
    const clear=await page.evaluate(()=>{
      const capital=document.querySelector('#capital');
      const old=capital.textContent;
      capital.textContent='$9999';
      const balance=capital.getBoundingClientRect();
      const target=document.querySelector('#account small').getBoundingClientRect();
      capital.textContent=old;
      return balance.right<=target.left || balance.bottom<=target.top;
    });
    assert(clear,'balance overlaps the target at '+JSON.stringify(page.viewportSize()));
    const clipped=await page.evaluate(()=>[...document.querySelectorAll('#desk button,#desk .card small,#account,.brand')].filter(el=>{
      const rect=el.getBoundingClientRect();
      return rect.width<1 || rect.height<1 || rect.top<0 || rect.bottom>innerHeight+.5 ||
        rect.left<0 || rect.right>innerWidth+.5 || el.scrollWidth-el.clientWidth>3;
    }).map(el=>el.dataset.cmd||el.className));
    assert.deepEqual(clipped,[],`clipped at ${JSON.stringify(page.viewportSize())}`);
  };
  const hint=()=>page.locator('#hint').innerText();

  mkdirSync(out,{recursive:true});
  await page.goto(url);
  assert.equal(await page.locator('#signal').count(),0);
  assert.equal(await page.locator('[data-cmd=settle] svg').count(),1);
  const verifyAtlas=async palette=>{
    const result=await page.evaluate(async()=>{
      const image=new Image();
      image.src='./skills.png';
      await image.decode();
      const skills=[...document.querySelectorAll('#trade .hand .skill')];
      return {size:[image.naturalWidth,image.naturalHeight],positions:skills.map(el=>getComputedStyle(el).backgroundPositionY),
        square:skills.every(el=>el.clientWidth>=32 && Math.abs(el.clientWidth-el.clientHeight)<=1)};
    });
    assert.deepEqual(result,{size:[32*Market.CARDS.length,64],positions:Array(3).fill(palette),square:true});
  };
  await verifyAtlas('0%');
  assert.deepEqual(await page.locator('#trade .stub').allTextContents(),['01','02','03']);
  const rainFrame=()=>page.locator('#rain').evaluate(el=>el.toDataURL());
  const running=await rainFrame();
  await page.waitForTimeout(240);
  assert.notEqual(await rainFrame(),running,'Window rain moves');
  assert.equal(await page.locator('.brand rect').evaluate(el=>getComputedStyle(el).animationName),'cursor');
  assert(await page.evaluate(async()=>{
    const [logo]=await document.fonts.load('400 24px BellSilk','CLOSING BELL');
    const [pixel]=await document.fonts.load('800 24px BellPixel','收盘之前');
    const [counter]=await document.fonts.load('700 48px BellCounter','$135−');
    const font=selector=>getComputedStyle(document.querySelector(selector)).fontFamily;
    return logo?.status==='loaded' && pixel?.status==='loaded' && counter?.status==='loaded' &&
      ['#capital','.bar b','.steps i','[data-cmd=two]'].every(selector=>font(selector).startsWith('BellCounter')) &&
      ['.card b','[data-cmd=settle]'].every(selector=>font(selector).startsWith('BellPixel'));
  }),'Pixel UI and original numeric font must load offline');
  console.log('Checking portrait and landscape layouts.');
  for (const [width,height] of [[320,480],[375,667],[568,320],[844,390],[768,1024],
     [1024,768],[1280,720],[1440,900],[430,932],[390,844]]) {
    await page.setViewportSize({width,height});
    await fit();
    const extent=await page.evaluate(()=>{
      const points=['.brand svg','#menu','#bars','.hand','#ticket','.mission'].map(selector=>
        document.querySelector(selector).getBoundingClientRect());
      const span=(a,b)=>Math.max(...points.map(p=>p[b]))-Math.min(...points.map(p=>p[a]));
      const plot=points[2],hand=points[3];
      return {w:span('left','right')/innerWidth,h:span('top','bottom')/innerHeight,split:plot.right<=hand.left};
    });
    assert(extent.w>.86 && extent.h>.84,'too much unused space '+JSON.stringify({width,height,...extent}));
    assert.equal(extent.split,width>=1.2*height);
    await snap(`trade-${width}`);
  }

  // All four corners stay intact throughout a touch, and the face reaches
  // the lip without activating the control when the OS cancels the gesture.
  const measure=selector=>page.locator(selector).evaluate(el=>{
    const style=getComputedStyle(el);
    return {top:el.getBoundingClientRect().top,shadow:style.boxShadow,
      radii:['TopLeft','TopRight','BottomRight','BottomLeft'].map(k=>parseFloat(style['border'+k+'Radius']))};
  });
  const keyframe=(selector,top)=>page.waitForFunction(([selector,top])=>{
    const el=document.querySelector(selector);
    return Math.abs(el.getBoundingClientRect().top-top)<.01 &&
      !el.getAnimations().some(a=>a instanceof CSSTransition && a.playState==='running');
  },[selector,top]);
  for (const cmd of ['menu','short','two','settle']) {
    const selector=`[data-cmd="${cmd}"]`;
    const home=await measure(selector);
    assert(home.radii.every(r=>r===home.radii[0]&&r>4));
    const [x,y]=await center(selector);
    await send('touchStart',x,y);
    await keyframe(selector,home.top+(cmd==='settle'?3:2));
    const held=await measure(selector);
    assert.deepEqual(held.radii,home.radii);
    assert.notEqual(held.shadow,home.shadow);
    assert(Math.abs(held.top-home.top-(cmd==='settle'?3:2))<.25,'key travel '+cmd);
    if (cmd==='settle') await snap('pressed');
    await send('touchCancel');
    await keyframe(selector,home.top);
    assert.deepEqual(await measure(selector),home);
  }

  // Neither the feed itself nor an unfinished vertical drag owns an action.
  const swipe=async selector=>{
    const [x,y]=await center(selector);
    await send('touchStart',x,y);
    await send('touchMove',x,y-28);
    await send('touchMove',x,y-110);
    await send('touchEnd');
    await page.waitForTimeout(60);
  };
  await swipe('.guide');
  await swipe('[data-cmd=settle]');
  assert.equal(await saved(),null);
  assert.equal(await page.evaluate(()=>clips.length),0);

  assert.match(await hint(),/合计 .* → \+11/);
  await tap('.guide');
  const first=await saved();
  assert.equal(first.run.moves.length,0);
  assert.equal(first.archive_ids.length,3);
  assert.match(await hint(),/凑 \+11/);
  const [x,y]=await center('.target');
  await send('touchStart',x,y);
  assert.match(await hint(),/松手落牌/);
  assert.doesNotMatch(await text(),/净收益/);
  await send('touchCancel');
  await swipe('.target');
  assert.deepEqual(await saved(),first);
  await snap('aim');
  await tap('.target');
  const played=await saved();
  assert.match(await hint(),/凑到 \+15/);
  assert.equal(await page.locator('.guide').count(),0);
  await snap('second');
  assert.equal(await page.locator('.card.used svg.back').count(),1);
  await click('hint');
  await tap('.guide');
  await click('undo');
  assert.deepEqual((await saved()).run,played.run);
  assert.equal(await page.locator('.picked').count(),0);
  assert.equal(played.run.moves.length,1);
  await page.reload();
  assert.equal(await page.locator('[data-cmd=details]').count(),0);
  await click('short');
  await click('long');
  assert.deepEqual((await saved()).run,played.run);
  await click('undo');
  await click('menu'); await click('hints'); await click('close');
  assert.equal(await page.locator('.guide').count(),0);
  await click('menu'); await click('hints'); await click('close');
  await click('card2'); await click('bar0');
  assert.match(await hint(),/金铃|停手|合计|凑到/);
  await click('undo');
  await tap('.guide'); await tap('.target');
  await click('hint');
  await tap('.guide'); await tap('.target');
  await snap('bells');
  assert.match(await text(),/金铃响了/);
  assert.match(await hint(),/敲钟前可撤回/);

  await click('settle');
  await page.evaluate(()=>tap.hide());
  await page.waitForTimeout(500);
  await visible('skip');
  assert(await page.evaluate(()=>clips.every(a=>a.paused)));
  await page.evaluate(()=>tap.show());
  await click('skip');
  await fit(); await snap('reward');
  assert.deepEqual((await saved()).archive_ids,first.archive_ids,'Offers must not unlock entries');
  assert.equal(await page.locator('.card.foil .relic').count(),0);
  for (const [width,height] of [[844,390],[1440,900],[390,844]]) {
    await page.setViewportSize({width,height}); await fit();
    if (width>height) await snap('reward-'+width);
  }
  assert.match(await text(),/花 2 点重抽/);
  assert.match(await text(),/花 2 点追赏/);
  assert.match(await text(),/下夜签约并完成，再赚 \$12/);
  assert.equal(await page.locator('.points i').innerText(),'1');
  assert(await page.locator('[data-cmd=reroll]').isDisabled());
  assert(await page.locator('[data-cmd=bounty]').isDisabled());
  await page.setViewportSize({width:320,height:480});
  await fit(); await snap('reward-small');
  await page.setViewportSize({width:390,height:844});
  await click('tips'); await click('close');
  await click('pick0');
  assert.match(await page.locator('#toast').textContent(),/新牌到手，立得 \$14/);
  assert.equal(await page.locator('#capital').textContent(),'$135');
  console.log('Checking contracts, settings and saved runs.');
  await snap('contract');
  assert.match(await hint(),/出牌前可签约/);
  await click('card0');
  await click('contract');
  assert.equal(await page.locator('.picked').count(),1);
  await page.reload();
  assert.match(await text(),/撤约/);
  assert.match(await hint(),/用一张牌履约/);
  await tap('.guide');
  assert.match(await hint(),/点第 .* 根履约/);
  await tap('.target');
  assert.match(await hint(),/已履约/);
  assert(await page.locator('[data-cmd=contract]').isDisabled());
  await click('undo');
  assert(await page.locator('[data-cmd=contract]').isEnabled());
  await click('menu');
  await snap('menu');
  assert.equal((await saved()).archive_ids.length,4);
  await click('archive');
  assert.equal(await page.locator('.arc-grid .found').count(),4);
  assert(await page.locator('.arc-grid .skill').evaluateAll(icons=>icons.length===4 && icons.every(el=>el.clientWidth>=30 && el.clientHeight>=30)));
  await snap('archive');
  await click('arc-tab-1');
  assert.equal(await page.locator('.arc-grid .found').count(),0);
  await click('arc-tab-2'); await click('arc-item-5');
  assert.match(await text(),/设置里的月亮/);
  await click('close'); await click('menu');
  await click('moon'); await click('moon-bell');
  assert((await saved()).stars.includes('eclipse'));
  await click('quiet');
  await snap('quiet');
  await tap('[data-quiet="close"]');
  await click('menu'); await click('color'); await click('calm'); await click('mute');
  await click('setup'); await click('level2'); await click('count8'); await click('start');
  await click('close');
  assert.equal((await saved()).run.candles,5);
  await click('menu'); await click('setup'); await click('level2'); await click('count8');
  await click('start'); await click('confirm');
  assert.equal((await saved()).run.candles,8);
  await verifyAtlas('100%');
  assert.equal(await page.locator('[data-cmd=details]').count(),0);
  await fit(); await snap('eight');
  await click('menu'); await click('daily');
  assert.equal((await saved()).daily,true);
  assert.equal((await saved()).run.candles,5);

  // Neither a malformed input nor a setup preview changes the current save.
  const playedDaily=await saved();
  await click('menu'); await click('setup');
  const inputSeed=page.locator('#run-seed');
  await inputSeed.fill('CB4-1-5-123');
  await click('start');
  assert(await page.locator('#seed-error').isVisible());
  assert.deepEqual(await saved(),playedDaily);
  await inputSeed.fill('CB5-0-3--9223372036854775808');
  await visible('start');
  assert.equal(await page.locator('#sheet .segment button.current').first().getAttribute('data-cmd'),'level0');
  await snap('seed');
  await click('start');
  assert.deepEqual((await saved()).run,{version:5,seed:'-9223372036854775808',difficulty:0,candles:3,moves:[]});
  assert.equal((await saved()).daily,false);
  await page.reload(); await click('menu');
  assert((await saved()).stars.includes('eclipse'));
  assert.equal(await page.locator('#run-code').inputValue(),'CB5-0-3--9223372036854775808');
  // Stub clipboard writes inside the page so the test never alters the user's clipboard.
  await page.evaluate(()=>Object.defineProperty(navigator,'clipboard',{value:{async writeText(text){window.copied=text}}}));
  await click('copy');
  assert.equal(await page.evaluate(()=>window.copied),'CB5-0-3--9223372036854775808');
  await click('setup'); await inputSeed.fill('+042'); await click('count4');
  assert.equal(await inputSeed.inputValue(),'42');
  await click('start');
  assert.deepEqual((await saved()).run,{version:5,seed:'42',difficulty:0,candles:4,moves:[]});

  // The stop includes the crossing candle. The ignored tail flips the sign
  // on this tape, and a short flips the P/L, not the market itself.
  const start={version:4,seed:'14',difficulty:1,candles:5,moves:[]};
  await load({run:start,calm:true,quiet:true,archive_ids:['card:fake',3,'relic:none']});
  await click('menu');
  assert.equal(await page.locator('#run-code').inputValue(),'CB4-1-5-14');
  assert.equal(await page.locator('[data-cmd=copy]').count(),0);
  await click('close');
  await click('two');
  assert.equal(await page.locator('.market-info b').innerText(),'−4');
  assert.equal(await page.locator('.gone').count(),4);
  assert.equal(await page.locator('.hit').count(),1);
  await snap('stop');
  await click('settle'); await click('details');
  assert.match(await text(),/第 1 根触线/);
  assert.match(await text(),/−\$8/);
  await load({run:{...start,seed:'1',moves:[20,30,15,52]},side:-1,calm:true,quiet:true});
  assert.equal(await page.locator('.hit').getAttribute('data-cmd'),'bar4');
  assert.match(await text(),/未履约/);
  assert.equal(await page.locator('.market-info b').innerText(),'+11');
  await click('settle'); await click('details');
  assert.match(await text(),/第 5 根触线/);
  assert.match(await text(),/押跌 × 1/);
  assert.match(await text(),/−\$11/);
  assert.match(await text(),/违约/);
  await snap('short-details');

  const offer={version:4,seed:'0',difficulty:1,candles:5,moves:[52,41,21,32,15,52,22]};
  await load({run:offer,calm:true,quiet:true});
  await snap('streak');
  const before=Number(await page.locator('.points i').innerText());
  await click('reroll');
  assert(await page.locator('[data-cmd=pick0]').isDisabled());
  assert.deepEqual((await saved()).run.moves,offer.moves);
  await click('decline'); await click('reroll'); await click('buy');
  assert.equal(Number(await page.locator('.points i').innerText()),before-2);
  assert(await page.locator('[data-cmd=bounty]').isDisabled());
  await load({run:offer,calm:true,quiet:true});
  await click('bounty');
  assert(await page.locator('#shade').isHidden());
  await snap('bounty-confirm');
  await click('decline');
  assert.deepEqual((await saved()).run.moves,offer.moves);
  await click('bounty'); await click('buy');
  await page.reload();
  assert.equal(Number(await page.locator('.points i').innerText()),before-2);
  assert(await page.locator('[data-cmd=reroll]').isDisabled());
  await click('pick2'); await click('card0'); await click('bar3');
  // The loaded v4 fixture already took the first relic with move 32.
  assert.equal((await saved()).archive_ids.filter(id=>id.startsWith('relic:')).length,2);
  assert.match(await hint(),/撤回全部可签约/);
  await click('undo'); await click('contract'); await click('card0'); await click('bar3');
  await click('short');
  const expectedPrice=await page.locator('.fees').innerText();
  await click('menu'); await click('calm'); await click('close');
  await click('settle');
  assert.equal(await page.locator('.fees').innerText(),expectedPrice);
  await click('skip');
  await click('details');
  assert.match(await text(),/追赏/);
  await click('close');
  await fit(); await snap('audit-warning');
  await page.setViewportSize({width:320,height:480});
  await fit(); await snap('audit-small');
  await page.setViewportSize({width:390,height:844});

  // Use the public witness only to plan inputs. All 12 nights on the page
  // advance via touch, including any contracts, bets and reward choices.
  const model=new Market();
  console.log('Replaying all 12 nights by touch.');
  assert(model.start(1,Market.STANDARD,5));
  await load({run:model.serialize(),quiet:true,calm:true});
  assert(Market.Route.try_clear(model));
  const input=model.serialize().moves;
  let days=0;
  for (const code of input) {
    if (code>=40) {
      await click('card'+Math.floor((code-40)/5));
      await click('bar'+(code-40)%5);
    } else if (code===15) await click('contract');
    else if (code>=30) await click('pick'+(code-30));
    else {
      days++;
      if (code>=22) await click('short');
      if (code%2) await click('two');
      if (days%4===0) { await fit(); await snap('audit-'+days); }
      await click('settle');
    }
    await fit();
  }
  assert.equal(days,12);
  assert.deepEqual((await saved()).run,model.serialize());
  assert.match(await text(),/天亮了/);
  await snap('win');
  await click('retry');
  const fresh=(await saved()).run;
  assert.deepEqual(fresh.moves,[]);
  for(let i=0;i<4;i++) {
    await click('settle');
    if (i<3) await click('pick2');
  }
  assert.match(await text(),/钟声已落/);
  await snap('loss'); await click('retry');
  assert.deepEqual((await saved()).run,fresh);
  assert.deepEqual(errors,[]);
  console.log('Mobile feed, preview, storage, lifecycle, daily, variants, 12-night replay and retry passed.',out);
}
(async()=>{
  const browser=await chromium.launch({channel:'chrome',headless:true,chromiumSandbox:true,timeout:30000});
  try { await test(browser); } finally { await browser.close(); }
})().catch(error=>{ console.error(error); process.exitCode=1; });
