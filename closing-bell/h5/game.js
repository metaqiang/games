(() => {
  'use strict';

  const $ = id => document.getElementById(id);
  const M = Market, g = new M();
  const pad = n => String(n).padStart(2,'0');
  const signed = (v, unit='') => (v<0?'−':v>0?'+':'') + unit + Math.abs(v);
  const amount = v => `<span class="${v<0?'loss':'gain'}">${signed(v,'$')}</span>`;
  // The tape is in market points. The stop includes the crossing candle,
  // regardless of side or stake. Apply the player's side only at settlement.
  const counted = quote => quote.path[quote.exit]*quote.side;
  const button = (cmd, label, cls='', disabled=false) =>
    `<button class="${cls}" data-cmd="${cmd}" ${disabled?'disabled':''}>${label}</button>`;
  const icon = path => `<svg aria-hidden="true" viewBox="0 0 24 24"><path d="${path}"/></svg>`;
  const bell = icon('M4 17v-2a8 8 0 0 1 16 0v2M2 17h20M3 20h18M12 7V4M10 4h4M7 14l1-2');
  const deck = icon('M8 3h12v16H8zM5 6H3v16h13M11 13v-3M14 13V7M17 13V9M11 16h6');
  const undo = icon('M8 4 3 9l5 5M3 9h11a6 6 0 1 1 0 12h-4');
  const morning = () => {
    const d = new Date();
    return Number(`${d.getFullYear()}${pad(d.getMonth()+1)}${pad(d.getDate())}`);
  };
  const key = 'closing-bell:h5:1';
  let saved = {}, failed = false;
  try {
    const raw = localStorage.getItem(key);
    if (raw && raw.length < 16384) saved = JSON.parse(raw) || {};
  } catch { failed = true; }
  const restored = !!saved.run && g.restore(saved.run);
  const archive=new Archive(saved,g);
  Locale.set(saved.lang);
  const prefs = {
    quiet:saved.quiet===true, music:saved.music!==false, green:saved.green===true, hints:saved.hints!==false,
    calm:typeof saved.calm==='boolean' ? saved.calm : matchMedia('(prefers-reduced-motion:reduce)').matches,
    best:Number.isSafeInteger(saved.best) ? saved.best : 0
  };
  let difficulty=M.STANDARD, candles=M.DEFAULT_CANDLES;
  if (M.valid_setup(saved.difficulty,saved.candles)) ({difficulty,candles}=saved);
  let daily=restored && saved.daily===true;
  // Display history is separate from the replayed market and never supplies
  // a balance or a settlement. Discard an incomplete history on older saves.
  const nights=restored ? g.day-Number(g.phase==='trade') : 0;
  let ledger=restored && Array.isArray(saved.ledger) && saved.ledger.length===nights &&
    saved.ledger.every(Number.isSafeInteger) ? saved.ledger : [];
  let side=restored && saved.side===-1 ? -1 : 1, stake=restored && saved.stake===2 ? 2 : 1;
  let selected=-1, aiming=-1, pending='', level=difficulty, count=candles;
  let seedText='', requestedSeed='';
  let reel=null, toastID, pointer=null;
  const finished = () => g.phase==='won' || g.phase==='lost';
  const teaching = () => prefs.hints && g.day<=4 && !reel;
  let lastAction='', confirming='', revealMove=false;

  function persist() {
    try {
      localStorage.setItem(key, JSON.stringify({
        run:g.serialize(), side,stake,daily,difficulty,candles,ledger,lang:Locale.code,...prefs,...archive.save()
      }));
      failed=false;
    } catch {
      if (!failed) toast('无法写入本机存档');
      failed=true;
    }
  }
  function toast(text) {
    $('toast').textContent=Locale.text(text);
    $('toast').className='show';
    clearTimeout(toastID);
    toastID=setTimeout(()=>$('toast').className='',1700);
  }

  // Feed swipes never unlock audio. Page cache, WebView and browser visibility
  // have independent lifetimes, so one show event cannot clear another hide.
  const clips=new Map();
  let unlocked=false, hostHidden=false, pageHidden=false, paused=document.hidden;
  function play(id) {
    if (paused || !unlocked || prefs.quiet || (id==='desk' && !prefs.music)) return;
    try {
      if (!clips.has(id)) {
        const clip=new Audio(`./audio/${id}.${id==='desk'?'mp3':'wav'}`);
        clip.loop=id==='desk';
        clips.set(id,clip);
      }
      const clip=clips.get(id);
      if (clip.loop && !clip.paused) return;
      if (!clip.loop) clip.currentTime=0;
      clip.play()?.catch(()=>{});
    } catch { /* A host may not provide audio. */ }
  }
  function mix() {
    for (const [id,clip] of clips) {
      if (paused || prefs.quiet || (!prefs.music && id==='desk')) clip.pause();
    }
    play('desk');
  }
  function visibility() {
    const next=hostHidden || pageHidden || document.hidden;
    if (paused===next) return;
    paused=next;
    document.body.classList.toggle('sleeping',paused);
    if (paused) {
      pointer=null;
      releaseKey();
      if (reel) clearTimeout(reel.timer);
      clearAim();
    } else if (reel) tick();
    mix();
  }
  document.addEventListener('visibilitychange',visibility);
  addEventListener('pagehide',()=>{pageHidden=true;visibility()});
  addEventListener('pageshow',()=>{pageHidden=false;visibility()});
  const host=globalThis.tap;
  if (host?.onHide && host?.onShow) {
    try {
      host.onHide(()=>{hostHidden=true;visibility()});
      host.onShow(()=>{hostHidden=false;visibility()});
    } catch { /* DOM lifecycle events still work in a partial host. */ }
  }

  function render(deal=false) {
    document.body.classList.toggle('still',prefs.calm);
    document.body.classList.toggle('green',prefs.green);
    $('menu').disabled=!!reel;
    const balance=reel ? g.capital-g.last.pnl : g.capital;
    const playing=g.phase==='trade' || !!reel;
    const target=playing ? (g.boss ? g.boss+' · $'+g.target : `第 ${g.act*4} 夜查账　$${g.target}`)
      : g.setup_label();
    $('account').innerHTML=`<span class="night">${daily?'每日同局 · ':''}第 ${pad(g.day)} 夜 <i>/ ${M.LAST_DAY}</i></span>
      <span id="capital">$${balance}</span><small>${target}</small>`;
    $('desk').innerHTML=playing ? trade() : results();
    Locale.apply($('account'));
    Locale.apply($('desk'));
    if ($('plot')) plot();
    if (deal) $('desk').firstElementChild.classList.add('deal');
  }
  function mission(q) {
    if (g.day===1 && g.bells) {
      const final=q.bell_bonus>0;
      return `<div class="mission"><aside><b>${final?'金铃响了':'首夜金铃'}</b></aside>
        <div class="steps"><small>出 2 张 · 合计</small>
          <i class="${final?'done':'active'}">${signed(M.BELL_FINAL)}</i></div>
        <strong>+$${M.BELL_PRIZE}</strong></div>`;
    }
    const c=g.contract;
    if (!c.id) return `<div class="mission"><b>自由交易</b></div>`;
    const bet=reel?reel.bounty:g.bounty_active;
    const price=c.reward+(bet?M.BOUNTY_PRIZE:0);
    const title=g.signed_contract ? (q.contract_met?'已履约':g.used.length?'未履约':'已签约')
      : g.used.length?'未签约':bet?'追赏':'密约';
    return `<div class="mission"><aside><b>${title} · ${c.name}</b><small>${c.rule}</small></aside>
      <div class="fees">+$${price}<i>−$${c.penalty}</i></div>
      ${button('contract',g.signed_contract?'撤约':'签约','contract'+(g.signed_contract?' taken':''),!!reel||g.used.length>0)}</div>`;
  }
  // The guide reacts to the board instead of advancing a scripted game. It
  // reads point totals and contract conditions only. Never optimize for cash.
  function pactMove() {
    const cards=selected<0?g.hand.map((_,i)=>i):[selected];
    for (const x of cards) {
      for (let y=0;y<g.candles;y++) {
        const tape=g.inspect_card(x,y);
        if (tape.length && g.preview_deltas(tape,side,stake).contract_met) return {x,y};
      }
    }
    return {x:-1};
  }
  function guidance(q) {
    const left=g.play_limit()-g.used.length;
    if (reel) return {text:'收盘中'};
    const pair=(first,second,focus={})=>({text:`<span class="tip">${first}</span><small>${second}</small>`,...focus});
    const stop=`第 ${q.exit+1} 根停手`;
    const sum=counted(q);
    const previous=g._snapshots[g.used.length-1];
    const changed=previous?.some((v,i)=>v!==g.deltas[i]);
    const change=changed?`合计 ${signed(counted(g.preview_deltas(previous,side,stake)))} → ${signed(sum)}`:'行情不变';
    const trial=teaching();
    const bellNight=trial && g.day===1 && g.bells;
    const move=bellNight && left
      ? (g.used.length ? g.bell_follow_up(side,stake,selected) : side===1&&stake===1?g.opening_hint:null)
      : trial && g.day===2 && left && g.signed_contract ? pactMove():null;
    const second=bellNight && g.used.length===1;
    const offerHelp=second && move?.x>=0 && !revealMove;
    if (selected>=0) {
      if (offerHelp) return pair('凑到 +15','看提示 ›',{request:true});
      if (move?.x===selected) {
        const goal=bellNight ? `点第 ${move.y+1} 根，凑 ${signed(q.bell_goal)}` : `点第 ${move.y+1} 根履约`;
        return pair(goal,'按住预览，松手落牌',{bar:move.y});
      }
      return pair(second?'凑到 +15':'选一根看牌效','按住预览，松手落牌');
    }
    if (!g.signed_contract && g.bounty_active && g.used.length) {
      return pair('未签约','撤回全部可签约',{focus:'undo'});
    }
    if (g.signed_contract && !left && !g._fits(g.contract.id,g.deltas)) {
      return pair('未履约，可撤回',q.liquidated?stop:change,{focus:'undo'});
    }
    if (trial && move?.x>=0) {
      if (offerHelp) return pair(q.liquidated?stop:'凑到 +15','看提示 ›',{request:true});
      const reason=q.liquidated?stop:bellNight
        ? (second ? '凑到 +15' : `合计 ${signed(sum)} → ${signed(q.bell_goal)}`) : '用一张牌履约';
      return pair(`点「${g.hand[move.x].name}」`,reason,{card:move.x});
    }
    if (q.liquidated) {
      if (trial) {
        if (stake===2 && !g.preview(side,1).liquidated) return pair(stop,'换单倍能避开红线',{focus:'one'});
        if (!g.preview(-side,stake).liquidated) return pair(stop,'换方向能避开红线',{focus:side===1?'short':'long'});
      }
      return pair(stop,g.signed_contract?'碰到红线就算违约':'之后的涨跌不计');
    }
    if (!g.signed_contract && g.bounty_active) {
      return pair('出牌前可签约',`履约再赚 $${M.BOUNTY_PRIZE}`,{focus:'contract'});
    }
    if (trial) {
      if (lastAction==='two') return pair('双倍每点 $2',`手续费 $${q.fee}　亏 ${q.stop} 点停手`);
      if (lastAction==='one') return pair('单倍可重置手续费',`停手线 ${signed(-side*q.stop)}`);
      if (lastAction==='long'||lastAction==='short') {
        return pair(side===1?'押涨赚涨幅':'押跌赚跌幅','触线后不再计数');
      }
      if (bellNight) {
        if (q.bell_bonus) return pair('合计正数押涨，负数押跌','敲钟前可撤回');
        if (g.used.length) return pair(change,'撤回可再试金铃',{focus:'undo'});
        return pair('押涨赚涨，押跌赚跌','每夜最多两张牌');
      }
      if (g.signed_contract && left) return pair('用一张牌履约','碰到红线就算违约');
      if (g.boss) return pair(`收盘资金至少 $${g.target}`,'查账不过就出局');
      if (g.signed_contract) return pair('已履约',change);
      if (g.day===2 && g.contract.id) {
        if (!g.used.length) return pair('出牌前可签约','签约后只能出一张',{focus:'contract'});
        return pair(change,'撤回全部可签约');
      }
      if (g.day===3 && !g.used.length) {
        const double=g.preview(side,2);
        return pair(double.liquidated?`双倍会在第 ${double.exit+1} 根停手`:'双倍每点 $2',
          `手续费 $${double.fee}　亏 ${double.stop} 点停手`);
      }
      if (g.used.length) return pair(change,left?'还能出一张':'敲钟前可撤回');
    }
    if (!left) return {text:'已出完'};
    if (g.signed_contract) return {text:'签约后只能出一张'};
    return {text:`还可出 ${left} 张牌`};
  }
  function ticket() {
    const action=(cmd,label,cls,on) => button(cmd,label,cls+(on?' current':''),!!reel);
    const trigger=reel ? button('skip',bell+`行情 ${amount(reel.sum)}　·　跳过`,'secondary skip') :
      selected>=0 ? button('cancel','取消选牌','secondary') : button('settle',bell+'敲钟收盘','primary');
    return `<div id="ticket"><div class="row">
      <div class="segment">${action('long','▲ 押涨','up',side>0)}${action('short','▼ 押跌','down',side<0)}</div>
      <div class="segment">${action('one','单倍','',stake===1)}${action('two','双倍','',stake===2)}</div>
    </div><div class="row">${trigger}</div></div>`;
  }
  function trade() {
    const q=reel?g.last:g.preview(side,stake);
    const guide=guidance(q);
    const hint=guide.request ? `<button id="hint" data-cmd="hint">${guide.text}</button>` :
      `<span id="hint" role="status">${guide.text}</span>`;
    return `<div id="trade" data-focus="${guide.focus||''}">${mission(q)}<div id="plot"></div>
      <div id="rail">${button('deck',deck+'牌库','',!!reel)}${hint}
      ${button('undo',undo+(selected>=0?'取消':'撤回'),'',(!g.used.length&&selected<0)||!!reel)}</div>
      ${Sleeve.hand(g.hand,{selected,used:g.used,guide:guide.card,locked:!!reel || g.used.length>=g.play_limit()})}
      ${ticket()}</div>`;
  }

  // Plot raw market movement, not signed P/L. A short moves the stop line
  // above zero. Holding a target shows the proposed tape without recording it.
  function plot() {
    const preview=aiming>=0 && selected>=0;
    const values=preview ? g.inspect_card(selected,aiming) : g.deltas;
    const q=reel ? g.last : preview ? g.preview_deltas(values,side,stake) : g.preview(side,stake);
    const stops=-side*q.stop, path=[0,...q.path.map(v=>side*v)];
    // Once a card is selected, every possible target shares the same scale.
    // Switching columns keeps the zero and stop marks perfectly stationary.
    const range=[0,stops];
    for (let i=-1;i<(selected<0?0:g.candles);i++) {
      const tape=i<0 ? g.deltas : g.inspect_card(selected,i);
      let sum=0;
      for (const delta of tape) range.push(sum+=delta);
    }
    const hi=Math.max(...range), lo=Math.min(...range);
    const ceiling=hi-lo || 1;
    const guide=guidance(preview?g.preview(side,stake):q);
    const pct=n=>20+60*(hi-n)/ceiling;
    const delta=reel ? (reel.i<0?0:path[reel.i+1]) : counted(q);
    if (selected>=0) {
      const changed=values.some((v,i)=>v!==g.deltas[i]);
      const reason=q.liquidated?`第 ${q.exit+1} 根停手`:
        g.signed_contract?(q.contract_met?'已履约':'未履约'):
        !changed?'行情不变':`合计 ${signed(counted(g.preview(side,stake)))} → ${signed(delta)}`;
      $('hint').innerHTML=preview ? `<span class="tip">${reason}</span><small>松手落牌</small>` : guide.text;
      Locale.apply($('hint'));
    }
    const risk=q.liquidated?`第 ${q.exit+1} 根停手`:`停手 ${signed(stops)}`;
    const title=g.boss ? button('audit',g.rule,'urgent',!!reel) : '';
    const costs=g.boss && !q.fee ? '' : `手续费 $${q.fee}`;
    const bars=values.map((v,i)=>{
      const top=pct(Math.max(path[i],path[i+1]));
      const status=[v<0?'down':'up',i>q.exit?'gone':'',i===q.exit&&q.liquidated?'hit':'',reel?.i===i?'tick':'',
        i===aiming?'over':i===guide.bar?'target':selected>=0?'aim':'',
        preview && v!==g.deltas[i]?'changed':''].join(' ');
      return `<button class="bar ${status}" data-cmd="bar${i}" aria-label="第 ${i+1} 根，${signed(v)}${i>q.exit?' · 不计':''}"
        style="--delay:${i*45}ms;--hi:${top}%;--length:${60*Math.abs(v)/ceiling}%" ${reel?'disabled':''}><i></i><b>${signed(v)}</b></button>`;
    }).join('');
    const label=q.liquidated?'计入合计':preview?'预览':'合计';
    $('plot').innerHTML=`<div class="market-info"><span>${label}<b style="color:var(--${delta<0?'down':delta>0?'up':'ivory'})">${signed(delta)}</b></span>
      <span class="right">${title}<span>${costs}</span>${!g.boss || q.liquidated ? `<span class="${q.liquidated?'urgent':''}">${risk}</span>`:''}</span></div>
      <div id="bars"><i class="mark" style="top:${pct(0)}%"><span>0</span></i>
      <i class="mark stop" style="top:${pct(stops)}%"><span>${signed(stops)}</span></i>${bars}</div>`;
    Locale.apply($('plot'));
  }

  // Only use information the player has already seen. On a failed audit,
  // replay up to the closing command to recover that night's actual fees.
  function alternative() {
    if (g.phase!=='lost') return '';
    const run=g.serialize(), prior=new M();
    run.moves.pop();
    if (!prior.restore(run)) return '';
    let best=null;
    for (const size of [1,2]) for (const direction of [g.last.side,-g.last.side]) {
      const q=prior.preview(direction,size);
      if (q.capital>=(prior.boss?prior.target:1) && (!best || q.capital>best.capital)) best=q;
    }
    if (!best) return '';
    const choice=(best.side>0?'押涨':'押跌')+(best.stake===1?'单倍':'双倍');
    const advice=prior.boss ? `出牌不变，改选${choice}，能以 $${best.capital} 通过查账。`
      : `出牌不变，改选${choice}，还能剩 $${best.capital}。`;
    return `<small>${advice}</small>`;
  }
  function tip(item) {
    const {BASICS,AUDITS,BOUNTY,PAIRS}=M.ADVICE;
    const id=item.id;
    return AUDITS[g.day+1]?.[id] || (g.bounty_active && BOUNTY[id]) ||
      g.relics.map(relic=>PAIRS[relic.id]?.[id]).find(Boolean) || BASICS[id];
  }
  function historyChart() {
    if (ledger.length!==g.day) return '';
    const values=[M.INITIAL,...ledger];
    const high=Math.max(g.target,...values),low=Math.min(0,...values);
    const x=i=>8+i*304/g.day, y=n=>72-64*(n-low)/(high-low);
    const path=values.map((v,i)=>x(i)+','+y(v)).join(' ');
    const checks=g.goals.slice(0,g.act).map((goal,i)=>{
      const at=x(Math.min(g.day,4*(i+1)));
      return `<path d="M${x(i*4)} ${y(goal)}H${at}" stroke="#e9ba74" stroke-dasharray="3 3"/>`;
    }).join('');
    return `<div class="ledger"><svg role="img" aria-label="每夜收盘资金 ${ledger.join('，')}" viewBox="0 0 320 80">
      ${checks}<polyline points="${path}" stroke="#61ddbf" stroke-width="2" fill="none"/>
      ${values.map((v,i)=>`<circle cx="${x(i)}" cy="${y(v)}" r="3" fill="${i===g.day&&g.phase==='lost'?'#ff756b':'#f4e5bb'}"/>`).join('')}
      </svg><small>开局</small><small>收盘资金　<em>┄ 查账目标</em></small><small>第 ${g.day} 夜</small></div>`;
  }
  function streak() {
    // Both point spends confirm in place. Picking a free reward cannot
    // accidentally commit or silently discard a pending purchase.
    const prize=`下夜签约并完成，再赚 $${M.BOUNTY_PRIZE}`;
    const paid=g.bounty_active||g.rerolled;
    const info=confirming ? (confirming==='bounty'?`花 ${M.BOUNTY_COST} 点追赏`:`花 ${M.REROLL_COST} 点重抽`)
      : paid ? (g.rerolled?'已重抽':'已追赏') : '盈利 +1 点，持平或亏损清零';
    const title=`<div class="points"><b>连胜点 <i>${g.win_chain}</i></b><small>${info}</small></div>`;
    if (confirming) {
      const bounty=confirming==='bounty';
      return `<div class="bets">${title}<div class="row">
        ${button('decline','返回','secondary')}${button('buy',bounty?'确认追赏':'确认重抽','primary')}</div>
        <small>${bounty?'与重抽二选一。只有下夜没有密约才退点。':'保留现有行情，换一组奖励。每夜只能重抽或追赏一次。'}</small></div>`;
    }
    return `<div class="bets">${title}<div class="row">
      ${button('reroll',`花 ${M.REROLL_COST} 点重抽`,'secondary',!g.can_reroll())}
      ${button('bounty',`花 ${M.BOUNTY_COST} 点追赏`,'secondary',!g.can_bounty())}</div>
      <div class="explain"><small>换一组奖励</small><small>${prize}</small></div></div>`;
  }
  function results() {
    const q=g.last;
    const label=q.liquidated?'第 '+(q.exit+1)+' 根停手':q.bell_bonus?'金铃 +$'+q.bell_bonus:
      q.bounty_bonus?'追赏 +$'+q.bounty_bonus:q.contract_bonus?'密约 '+signed(q.contract_bonus,'$'):'净收益';
    const summary=`<div class="result">
      <h2>${finished() ? (g.phase==='won'?'天亮了。':'钟声已落。') : (g.boss?'查账通过':'第 '+g.day+' 夜收盘')}</h2>
      <div class="sum">${finished()? '$'+g.capital:amount(q.pnl)}</div>
      ${button('details',`${finished()?signed(q.pnl,'$'):label}　·　收盘明细 ›`)}
    </div>`;
    if (finished()) {
      const end=g.phase==='won' ? '十二夜 · 查账通过' :
        g.capital<=0 ? '资金用尽' : `查账目标 $${g.target} · 还差 $${g.target-g.capital}`;
      return `<div class="settled ending">${summary}${historyChart()}<p>${end}</p>${alternative()}
        <div class="row">${button('setup','新局','secondary')}${button('retry','原局重试','primary')}</div></div>`;
    }
    const audit=(g.day+1)%4===0;
    const act=Math.floor(g.day/4);
    const forecast=audit ? `<div class="audit">下夜查账 · ${M.BOSS_NAMES[act]}　$${g.goals[act]}<br>${M.BOSS_RULES[act]}</div>` :
      `<small>第 ${(act+1)*4} 夜查账　$${g.goals[act]}</small>`;
    const offers=g.rewards.map(item => item.kind==='card'
      ? `<em>新牌 +$${M.CARD_CASH}${teaching()?'<small>下夜必抽</small>':''}</em>`
      : `<em class="treasure">藏品${teaching()?'<small>整局生效</small>':''}</em>`).join('');
    return `<div class="settled">${summary}<div class="result">${forecast}</div>
      <div class="draft"><div class="row"><b>选一件奖励</b>${button('tips','怎么选 ›')}</div>
      ${Sleeve.hand(g.rewards,{draft:true,locked:!!confirming})}<div class="offer">${offers}</div></div>
      ${streak()}</div>`;
  }

  const moon=icon('M21 13A9 9 0 1 1 11 3a8 8 0 0 0 10 10Z');
  let moonTimer;
  function intro(title,html) {
    clearTimeout(moonTimer);
    const secret=title==='设置'?`<button data-cmd="moon" aria-label="观月">${moon}</button>`:'';

    document.body.classList.toggle('lobby',['设置','语言','开局设置','每日同局','新局','收藏图鉴'].includes(title));
    $('shade').hidden=false;
    $('game').inert=true;
    $('sheet').innerHTML=`<div class="top"><h2 id="heading">${title}</h2>${secret}<button data-cmd="close" aria-label="关闭">×</button></div>${html}`;
    Locale.apply($('sheet'));
    $('sheet').scrollTop=0;
    $('sheet').querySelector('[data-cmd=close]').focus({preventScroll:true});
  }
  function close() {
    document.body.classList.remove('lobby');
    $('shade').hidden=true;
    $('game').inert=false;
    $('sheet').replaceChildren();
  }
  async function copyRun() {
    const field=$('run-code');
    try {
      await navigator.clipboard.writeText(field.value);
      toast('局码已复制');
    } catch {
      // Embedded WebViews may block the Clipboard API. Keep the exact text
      // selectable for the native copy action, even if execCommand is disabled.
      if (!field.isConnected) return;
      field.focus();
      field.select();
      let copied=false;
      try { copied=document.execCommand('copy'); } catch {}
      toast(copied?'局码已复制':'长按复制');
    }
  }

  function show(panel) {
    const toggle=(id,label,flag,positive='开',negative='关') =>
      button(id,`<span>${label}</span><span>${flag?positive:negative}</span>`,'toggle'+(flag?'':' off'));
    const pair=(left,right)=>`<div class="row">${left}${right}</div>`;
    const entry=(name,number) => `<div class="entry">${name}<strong>${number}</strong></div>`;
    const choice=(name,items,index,base=0) =>
      `<div class="row"><div class="segment">${items.map((label,i)=>button(name+(i+base),label,i+base===index?'current':'')).join('')}</div></div>`;
    const itinerary=goals=>goals.map((v,i)=>entry(`第 ${(i+1)*4} 夜 · ${M.BOSS_NAMES[i]}`,'$'+v)).join('');
    switch (panel) {
      case 'language':
        intro('语言','<div class="languages">'+Locale.codes.map(code=>
          button('lang-'+code,Locale.names[code],code===Locale.code?'primary':'secondary')).join('')+'</div>');
        break;
      case 'tips':
        intro('怎么选',g.rewards.map(item => `<h3>${item.name}</h3><p>${tip(item)}</p>`).join('')+
          `<small>新牌 +$${M.CARD_CASH}　·　${g.rewards.some(item=>item.kind==='relic')?'下夜必抽。藏品整局生效。':'下夜必抽'}</small>`);
        break;
      case 'menu':
        intro('设置',`<p>${daily?'每日同局 · ':''}<span>${g.setup_label()}</span>　·　最高 $${Math.max(prefs.best,g.capital)}</p>
          <div class="share-row"><input id="run-code" aria-label="本局码" readonly value="${g.share_code()}">
            ${g._version===M.VERSION?`<button class="secondary" data-cmd="copy" aria-label="复制局码">${icon('M8 8h12v13H8zM5 16H3V3h12v2')}</button>`:''}</div>
          ${toggle('archive','收藏图鉴',true,archive.total)}
          ${toggle('language','语言',true,Locale.names[Locale.code])}
          ${toggle('mute','全部声音',!prefs.quiet)}${toggle('music','背景音乐',prefs.music)}
          ${toggle('color','涨跌颜色',prefs.green,'绿涨红跌','红涨绿跌')}
          ${toggle('hints','前四夜引导',prefs.hints)}${toggle('calm','减少动态效果',prefs.calm)}
          ${pair(button('help','操作说明','secondary'),button('deck','牌库','secondary'))}
          ${pair(button('setup','新局','secondary'),button('daily','每日同局','secondary'))}
          ${pair(button('quiet','静桌','secondary'),button('close','继续游戏','primary'))}
          <small>${failed?'无法写入本机存档':'进度自动保存在本机'}　·　Finbone</small>`);
        break;
      case 'setup':
        intro('开局设置',`<h3>难度</h3>${choice('level',M.DIFFICULTIES,level)}
          <h3>每夜 K 线</h3>${choice('count',[3,4,5,6,7,8],count,M.MIN_CANDLES)}
          <h3><label for="run-seed">种子或局码</label></h3>
          <input id="run-seed" type="text" spellcheck="false" autocapitalize="off" autocomplete="off" autocorrect="off" enterkeyhint="done" aria-describedby="seed-error">
          <small role="alert" hidden id="seed-error">请输入数字种子或本版局码</small>
          <h3>查账目标</h3><div id="goals">${itinerary(M.targets_for(level,count))}</div>
          ${pair(button('menu','返回','secondary'),button('start','开始游戏','primary'))}`);
        // Set untrusted text via DOM properties only. Updating the preview
        // in place avoids dismissing a phone keyboard or moving its cursor.
        $('run-seed').placeholder=Locale.text('留空随机');
        $('run-seed').value=seedText;
        $('run-seed').addEventListener('input',event=>{
          seedText=event.target.value;
          const setup=M.parse_setup(seedText,level,count);
          $('seed-error').hidden=true;
          event.target.removeAttribute('aria-invalid');
          if (!setup || (level===setup.level && count===setup.count)) return;
          ({level,count}=setup);
          for (const control of $('sheet').querySelectorAll('.segment button')) {
            const cmd=control.dataset.cmd;
            control.classList.toggle('current',cmd==='level'+level||cmd==='count'+count);
          }
          $('goals').innerHTML=itinerary(M.targets_for(level,count));
          Locale.apply($('goals'));
        });
        break;
      case 'confirm':
        intro(pending==='daily'?'每日同局':'新局',`<p>第 ${g.day} 夜 · $${g.capital}</p><p>覆盖当前进度？</p>
          ${pair(button('close','返回','secondary'),button('confirm','开始游戏','primary'))}`);
        break;
      case 'audit':
      case 'help':
        intro('十二夜',`<p>资金用尽或查账不达标即出局。</p>
          ${g.boss?`<p><em>${g.boss}　${g.rule}</em></p>`:''}
          ${itinerary(g.goals)}
          <h3>手牌</h3><p>先点牌，再点 K 线。按住预览，松手落牌。每夜最多两张，只有出牌时首尾相邻，幅度上限 9。</p>
          <h3>押涨 / 押跌</h3><p>押涨赚上涨，押跌赚下跌。触线后不再计数。</p>
          <p>×1　$1　·　亏 ${g.preview(1,1).stop} 点停手<br>×2　$2　·　亏 ${g.preview(1,2).stop} 点停手　·　手续费 $${g.margin_fee(g.streak)}</p>
          <p>连续双倍，每夜手续费再加 $${M.STREAK_FEE}。</p>
          <p>敲钟后逐根结算，再计奖金和费用</p>
          <h3>密约</h3><p>签约只出一张，碰到红线就算违约</p><p>新牌 +$${M.CARD_CASH}　·　下夜必抽。藏品整局生效。</p>
          ${pair(button('close','返回','primary'),'')}`);
        break;
      case 'deck': {
        const rows=items=>items.map(item=>`<div class="entry">
          <span class="icon">${Sleeve.artwork(item)}</span><b>${item.name}</b><small>${item.desc}</small></div>`).join('');
        intro('牌库',`<div class="catalog">${g.relics.length?`<h3>藏品　${g.relics.length}</h3>${rows(g.relics)}`:''}<h3>牌库　${g.deck.length}</h3>${rows(g.deck)}</div>`);
        break;
      }
      case 'details': {
        if (g.phase==='trade') return;
        const q=g.last;
        intro('收盘明细',`<p>${q.liquidated?'第 '+(q.exit+1)+' 根触线，算到这一根为止':'走完全盘'}</p>
          ${entry(q.liquidated?'计入合计':'行情合计',signed(counted(q)))}
          ${entry((q.side===1?'押涨':'押跌')+' × '+q.stake,amount(q.path[q.exit]*q.stake))}
          ${q.details.map(item=>entry(item.name,amount(item.value))).join('')}
          ${entry('净收益',amount(q.pnl))}${entry('收盘资金','$'+q.capital)}`);
        break;
      }
    }
  }

  function resetNight() {
    archive.acquire(g);
    archive.rewound=archive.sawRisk=false;
    selected=aiming=-1;
    side=stake=1;
    lastAction='';
    confirming='';
    revealMove=false;
  }
  function start(mode) {
    if (mode==='retry') g.restart();
    else {
      const isDaily=mode==='daily';
      const ok=isDaily ? g.start(morning()) : g.start(requestedSeed||Math.floor(Math.random()*0x100000000),level,count);
      if (!ok) {toast('未找到可通关的行情，请重新开局'); return;}
      daily=isDaily;
      if (!daily) { difficulty=level; candles=count; }
      seedText=requestedSeed='';
    }
    ledger=[];
    resetNight();
    close();
  }
  function finishReel() {
    clearTimeout(reel?.timer);
    reel=null;
    play(g.last.pnl>0?'cash':'loss');
    render(true);
  }
  function tick() {
    if (!reel || paused) return;
    if (reel.i>=g.last.exit) { finishReel(); return; }
    reel.i++;
    reel.sum=g.last.path[reel.i]*stake;
    play('tally');
    render();
    reel.timer=setTimeout(tick,reel.i===g.last.exit ? 540:200);
  }
  function settle() {
    const bounty=g.bounty_active;
    g.settle(side,stake);
    archive.settle(g);
    ledger.push(g.capital);
    prefs.best=Math.max(prefs.best,g.capital);
    // Persist the committed result before playing the optional count-up.
    persist();
    play('bell');
    if (!prefs.calm) {
      reel={i:-1,sum:0,bounty,timer:setTimeout(tick,260)};
    }
    render();
  }

  function act(cmd) {
    if (paused || !cmd) return;
    if (toastID) {
      clearTimeout(toastID);
      toastID=0;
      $('toast').className='';
    }
    unlocked=true;
    if (reel) {
      if (cmd==='skip') finishReel();
      return;
    }
    if (cmd==='close') { close(); return; }
    if (cmd==='copy') { copyRun(); return; }
    if (cmd==='archive' || cmd.startsWith('arc-tab-')) {
      intro('收藏图鉴',archive.page(cmd==='archive'?0:Number(cmd.slice(8))));
      archive.detail(archive.index);
      return;
    }
    if (cmd.startsWith('arc-item-')) {
      archive.detail(Number(cmd.slice(9)));
      return;
    }
    if (cmd==='moon') {
      const control=$('sheet').querySelector('[data-cmd=moon]');
      control.dataset.cmd='moon-bell';
      control.setAttribute('aria-label',Locale.text('敲钟'));
      control.innerHTML=bell;
      play('chime');
      moonTimer=setTimeout(()=>{
        control.dataset.cmd='moon';
        control.setAttribute('aria-label',Locale.text('观月'));
        control.innerHTML=moon;
      },6500);
      return;
    }
    if (cmd==='moon-bell') {
      archive.stars.add('eclipse');
      play('jackpot');
      persist();
      show('menu');
      return;
    }
    if (cmd.startsWith('lang-')) {
      Locale.set(cmd.slice(5));
      persist();
      render();
      show('menu');
      return;
    }
    if (['menu','help','deck','details','audit','setup','tips','language'].includes(cmd)) {
      if (cmd==='setup') { level=difficulty; count=candles; seedText=''; }
      show(cmd);
      mix();
      return;
    }
    if (cmd==='quiet') {
      close();
      globalThis.Quiet.open();
      return;
    }
    if (['mute','music','hints','color','calm'].includes(cmd)) {
      const id={mute:'quiet',color:'green'}[cmd]||cmd;
      prefs[id]=!prefs[id];
      mix();
      persist();
      render();
      show('menu');
      return;
    }
    mix();
    let sound='click';
    if (g.phase==='trade') lastAction=cmd.startsWith('bar') ? 'play' : cmd;
    const i=Number(cmd.slice(-1));
    if (cmd.startsWith('level')||cmd.startsWith('count')) {
      // A manual adjustment after pasting a code keeps its seed but releases
      // the encoded settings so the visible choices always win.
      const setup=M.parse_setup(seedText,level,count);
      if (setup) seedText=setup.seed;
      if (cmd.startsWith('level')) level=i; else count=i;
      show('setup');
      return;
    }
    if (cmd==='start' || cmd==='daily') {
      if (cmd==='start') {
        const setup=M.parse_setup($('run-seed').value,level,count);
        if (!setup) {
          $('seed-error').hidden=false;
          $('run-seed').setAttribute('aria-invalid','true');
          $('run-seed').focus();
          return;
        }
        ({level,count,seed:requestedSeed}=setup);
      }
      pending=cmd;
      if (!finished() && (g.day>1 || g.used.length || g.phase==='reward')) {
        show('confirm');
        return;
      }
      start(pending);
    } else if (cmd==='confirm') {
      start(pending);
    } else if (cmd==='retry') {
      start('retry');
    } else if (cmd.startsWith('pick')) {
      if (confirming) return;
      const bet=g.bounty_active;
      const choice=g.rewards[i];
      if (!g.pick(i)) return;
      if (bet && !g.bounty_active) toast('本夜无密约，追赏点数已退还');
      else toast(`${Locale.text(choice.name)} · ${Locale.text(choice.kind==='card'?`新牌到手，立得 $${M.CARD_CASH}`:'整局生效')}`);
      prefs.best=Math.max(prefs.best,g.capital);
      resetNight();
      sound='shuffle';
    } else if (cmd==='bounty' || cmd==='reroll') {
      if (cmd==='bounty'?!g.can_bounty():!g.can_reroll()) return;
      confirming=cmd;
    } else if (cmd==='decline') {
      confirming='';
    } else if (cmd==='buy') {
      if (!confirming) return;
      const bounty=confirming==='bounty';
      if (!(bounty ? g.bounty() : g.reroll())) return;
      confirming='';
      sound=bounty?'stamp':'shuffle';
    } else if (g.phase!=='trade') return;
    else if (cmd==='hint') {
      revealMove=true;
    }
    else if (cmd.startsWith('card')) {
      if (g.used.includes(i) || g.used.length>=g.play_limit()) return;
      selected=selected===i?-1:i;
      sound='paper';
    } else if (cmd.startsWith('bar')) {
      if (selected<0) { toast(g.used.length===g.play_limit()?'已出完':'先选一张牌'); return; }
      if (!g.play(selected,i)) return;
      selected=-1;
      revealMove=false;
      const q=g.preview(side,stake);
      sound=q.bell_bonus?'jackpot':q.bell_step===1 && g.used.length===1?'chime':'stamp';
    } else if (cmd==='contract') {
      if (!g.toggle_contract()) { toast('先撤回，再改签'); return; }
      sound=g.signed_contract?'stamp':'undo';
    } else if (cmd==='cancel'||(cmd==='undo'&&selected>=0)) {
      selected=-1;
    } else if (cmd==='undo') {
      const wasRisky=g.preview(side,stake).liquidated;
      if (!g.undo()) return;
      archive.sawRisk ||= wasRisky;
      archive.rewound=true;
      revealMove=false;
      sound='undo';
    } else if (cmd==='long' || cmd==='short') side=cmd==='long'?1:-1;
    else if (cmd==='one' || cmd==='two') stake=cmd==='one'?1:2;
    else if (cmd==='settle' && selected<0) { settle(); return; }
    else return;

    if (g.phase==='trade' && (cmd.startsWith('bar') || ['short','long','one','two'].includes(cmd))) {
      archive.sawRisk ||= g.preview(side,stake).liquidated;
    }
    aiming=-1;
    play(sound);
    persist();
    render(sound==='shuffle' || ['start','daily','retry','confirm'].includes(cmd));
  }

  // Native vertical scrolling belongs to the feed. A candle press alone
  // previews a move. Releasing outside the tape, swiping up/down, multi-touch
  // or losing visibility cancels without selecting, saving or starting sound.
  function clearAim() {
    if (aiming<0) return;
    aiming=-1;
    if ($('plot')) plot();
  }
  // Visual feedback starts on contact. No game action, audio or storage is
  // triggered by a press, and a vertical feed gesture releases the key.
  let pressed;
  function releaseKey() {
    pressed?.key.classList.remove('pressing');
    pressed=null;
  }
  document.addEventListener('pointerdown',ev=>{
    releaseKey();
    const key=ev.target.closest('button:not(:disabled):not(.bar)');
    if (!key || !ev.isPrimary || ev.button!==0 || paused) return;
    pressed={key,x:ev.clientX,y:ev.clientY};
    key.classList.add('pressing');
  },{capture:true,passive:true});
  document.addEventListener('pointermove',ev=>{
    if (pressed && (Math.abs(ev.clientY-pressed.y)>12 || Math.abs(ev.clientX-pressed.x)>12)) releaseKey();
  },{capture:true,passive:true});
  for (const event of ['pointerup','pointercancel','visibilitychange']) {
    document.addEventListener(event,releaseKey,true);
  }
  function slot(ev) {
    const rect=$('bars')?.getBoundingClientRect();
    if (!rect || ev.clientY<rect.top || ev.clientY>rect.bottom || ev.clientX<rect.left || ev.clientX>=rect.right) return -1;
    return Math.floor((ev.clientX-rect.left)/rect.width*g.candles);
  }
  document.addEventListener('pointerdown',ev=>{
    if (!ev.isPrimary) {pointer=null;clearAim();return;}
    const cmd=ev.target.closest('button[data-cmd]:not(:disabled)')?.dataset.cmd;
    if (paused || ev.button!==0 || !cmd) {pointer=null;return;}
    const bar=cmd.startsWith('bar') && selected>=0;
    pointer={id:ev.pointerId,x:ev.clientX,y:ev.clientY,bar,cmd};
    if (bar) {
      aiming=slot(ev);
      plot();
    }
  });
  function moved(ev) {
    if (!pointer || pointer.id!==ev.pointerId) return;
    const dx=Math.abs(ev.clientX-pointer.x), dy=Math.abs(ev.clientY-pointer.y);
    if (dy>12 || (!pointer.bar && dx>12)) {
      pointer=null;
      clearAim();
    } else if (pointer.bar && slot(ev)!==aiming) {
      aiming=slot(ev);
      plot();
    }
  }
  document.addEventListener('pointermove',moved);
  document.addEventListener('pointercancel',()=>{pointer=null;clearAim()});
  document.addEventListener('pointerup',ev=>{
    moved(ev);
    if (!pointer || pointer.id!==ev.pointerId) return;
    if (pointer.bar) {
      pointer=null;
      if (aiming>=0) act('bar'+aiming);
      else clearAim();
    }
  });
  document.addEventListener('click',ev=>{
    const cmd=ev.target.closest('button[data-cmd]:not(:disabled)')?.dataset.cmd;
    // Keyboard and assistive-technology clicks have detail 0.
    if (ev.detail!==0 && pointer?.cmd!==cmd) return;
    pointer=null;
    act(cmd);
  });
  globalThis.BellAudio={play};
  if (!restored) start('new');
  render(true);
})();
