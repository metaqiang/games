// After export_h5.py. Exercise the entire menu and both tables offline.
'use strict';
const {chromium}=require('playwright');
const assert=require('node:assert/strict');
const {pathToFileURL}=require('node:url');
const {join}=require('node:path');
const {mkdirSync}=require('node:fs');
const root=join(__dirname,'../build/taptap-h5');
mkdirSync(join(root,'screens'),{recursive:true});
const url=pathToFileURL(join(process.env.CB_H5_RELEASE || join(root,'preview'),'index.html')).href;
async function check(browser) {
  const page=await browser.newPage({viewport:{width:360,height:720},isMobile:true,hasTouch:true,locale:'en-US'});
  const errors=[];
  page.on('pageerror',err=>errors.push(err.message));
  await page.route(/^https?:/,r=>r.abort());
  await page.addInitScript(()=>{
    Math.random=()=>0;
    if (!localStorage.getItem('closing-bell:h5:1')) localStorage.setItem('closing-bell:h5:1',JSON.stringify({calm:true,quiet:true}));
  });
  await page.goto(url);
  assert.equal(await page.locator('.brand rect').evaluate(el=>getComputedStyle(el).animationName),'none');
  await page.evaluate(()=>document.fonts.ready);
  await page.waitForTimeout(180);
  const frame=()=>page.locator('#rain').evaluate(el=>el.toDataURL());
  const still=await frame();
  await page.waitForTimeout(240);
  assert.equal(await frame(),still,'Reduced motion freezes the entire window');
  assert.deepEqual(await page.evaluate(()=>['zh-Hans-HK','zh-HK','zh-Hant','pt-PT','ja-JP','ar'].map(Locale.initial)),
                   ['zh_CN','zh_TW','zh_TW','pt_BR','ja','en']);
  assert.equal(await page.evaluate(()=>Locale.code),'en');
  const codes=await page.evaluate(()=>Locale.codes);
  assert.equal(codes.length,12);
  for (const [width,height] of [[360,720],[320,480],[844,390],[768,1024],[1440,900]]) {
    await page.setViewportSize({width,height});
    for (const code of codes) {
      const report=await page.evaluate(code=>{
        const bad=new Set();
        function read(container) {
          const area=document.querySelector(container);
          if (code==='en' && container!=='.languages') {
            const strings=[...area.innerText.split('\n'),...[...area.querySelectorAll('[aria-label]')].map(el=>el.getAttribute('aria-label'))];
            for (const s of strings) if (/[\u3400-\u9fff]/.test(s) && !Object.values(Locale.names).includes(s)) bad.add(s);
          }
          if (area.innerText.includes('${') || /\{\d+\}/.test(area.innerText)) bad.add('unfilled template');
          for (const el of area.querySelectorAll('.card b,.card small,.mission b,.bar b,.segment button,.q-score span,.q-note,#hint,.draft .row,button.primary,.market-info,.bets button,.points,.explain,.offer')) {
            if (!el.clientWidth || !el.clientHeight) continue;
            if (el.scrollWidth>el.clientWidth+3||el.scrollHeight>el.clientHeight+4) bad.add('overflow '+el.innerText);
            if (el.id==='hint' && el.clientHeight>el.parentElement.clientHeight+3) bad.add('tall hint '+el.innerText);
          }
        }
        function hit(name) {
          const el=document.querySelector(`[data-cmd="${name}"]`);
          if (!el || el.disabled) throw new Error('missing '+name+' in '+code);
          el.click();
        }
        hit('menu'); hit('language'); hit('lang-'+code); read('#sheet');
        hit('archive'); read('#sheet');
        hit('arc-tab-1'); read('#sheet');
        hit('arc-tab-2');
        for(let i=0;i<6;i++) { hit('arc-item-'+i); read('#sheet'); }
        hit('close'); hit('menu');
        for (const name of ['help','deck','setup']) {
          hit(name); read('#sheet'); hit('close'); hit('menu');
        }
        hit('quiet'); read('#quiet');
        document.querySelector('[data-quiet=card0]').click(); read('#quiet');
        document.querySelector('[data-quiet=bar1]').click();
        document.querySelector('[data-quiet=ring]').click(); read('#quiet');
        document.querySelector('[data-quiet=close]').click();
        read('#game');
        document.querySelector('.guide').click(); read('#game');
        document.querySelector('.target').click();
        read('#game'); hit('hint');
        document.querySelector('.guide').click(); document.querySelector('.target').click(); read('#game');
        hit('settle'); read('#game');
        hit('details'); read('#sheet'); hit('close');
        hit('tips'); read('#sheet'); hit('close');
        hit('pick2'); read('#game');
        read('#toast');
        hit('contract'); read('#game');
        if (document.querySelector('.guide')) {
          document.querySelector('.guide').click(); read('#game');
          document.querySelector('.target').click(); read('#game');
          hit('undo');
        }
        hit('two'); read('#game'); hit('one'); read('#game');
        hit('short'); read('#game');
        hit('long'); read('#game');
        hit('menu'); hit('daily'); read('#sheet'); hit('confirm'); read('#game');
        hit('menu'); hit('setup'); hit('start');
        return [...bad];
      },code);
      if (report.length) errors.push([width,code,report]);
      if (width===360 && ['en','ja','ko','ru'].includes(code)) await page.screenshot({path:join(root,'screens','locale-'+code+'.png')});
    }
  }
  await page.reload();
  assert.equal(await page.evaluate(()=>Locale.code),codes.at(-1));
  // Test every unlocked plate and caption separately from hidden hints.
  await page.evaluate(()=>{
    const key='closing-bell:h5:1', profile=JSON.parse(localStorage.getItem(key));
    profile.archive_ids=Market.CARDS.map(([id])=>'card:'+id).concat(Market.RELICS.map(([id])=>'relic:'+id));
    profile.stars=Object.keys(STARS);
    localStorage.setItem(key,JSON.stringify(profile));
  });
  await page.reload();
  await page.setViewportSize({width:320,height:480});
  for (const code of codes) {
    const bad=await page.evaluate(code=>{
      const hit=name=>document.querySelector(`[data-cmd="${name}"]`).click();
      const issues=[];
      hit('menu'); hit('language'); hit('lang-'+code); hit('archive');
      for (let page=0;page<3;page++) {
        hit('arc-tab-'+page);
        const cells=document.querySelectorAll('.arc-grid .found');
        if (cells.length!==[17,12,6][page]) issues.push('entry count '+page);
        for (const cell of cells) {
          cell.click();
          const detail=document.getElementById('arc-detail');
          if (code==='en' && /[\u3400-\u9fff]/.test(detail.innerText)) issues.push(detail.innerText);
          if (detail.scrollWidth>detail.clientWidth+2) issues.push('overflow '+detail.innerText);
          if (page!==2 && !cell.querySelector('i')?.clientWidth) issues.push('missing stamp '+cell.dataset.cmd);
        }
      }
      hit('close');
      return issues;
    },code);
    if (bad.length) errors.push(['archive',code,bad]);
  }
  if (errors.length) console.error(JSON.stringify(errors));
  assert.equal(errors.length,0);
  console.log('12 locales, persisted language and offline layout passed.');
}
(async()=>{
  const browser=await chromium.launch({channel:'chrome',headless:true,chromiumSandbox:true,timeout:30000});
  try { await check(browser); } finally { await browser.close(); }
})().catch(err=>{ console.error(err); process.exitCode=1; });
