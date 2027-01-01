// A quiet table is never committed to the nightly ledger. Even a failed
// bell leaves the same hand in play so the player can change just one thing.
(() => {
  'use strict';
  const key = 'closing-bell:quiet:1';
  const signed = n => (n < 0 ? '−' : n > 0 ? '+' : '') + Math.abs(n);
  const pad = n => String(n).padStart(2, '0');
  const play = cue => globalThis.BellAudio?.play(cue);
  const svg = path => `<svg aria-hidden="true" viewBox="0 0 24 24"><path d="${path}"/></svg>`;
  const bell = svg('M4 17v-2a8 8 0 0 1 16 0v2M2 17h20M3 20h18M12 7V4M10 4h4M7 14l1-2');
  const button = (cmd, text, style='', off=false) =>
    `<button data-quiet="${cmd}" class="${style}" ${off?'disabled':''}>${text}</button>`;

  let panel, studies, game, at=0, side=1, selected=-1, verdict='', tap;
  const solved = new Set();
  function load() {
    try {
      const saved = JSON.parse(localStorage.getItem(key));
      if (Number.isInteger(saved?.at) && studies[saved.at]) at=saved.at;
      if (Array.isArray(saved?.solved)) {
        for (const i of saved.solved) if (Number.isInteger(i) && studies[i]) solved.add(i);
      }
    } catch { /* A private WebView can still keep progress in memory. */ }
  }
  function save() {
    try { localStorage.setItem(key, JSON.stringify({at,solved:[...solved]})); } catch {}
  }

  function deal(index) {
    at=index;
    const study=studies[at];
    game=new Market();
    game.start_classic(1, false, false);
    game.candles=study.tape.length;
    game.deltas=study.tape.slice();
    game.original=study.tape.slice();
    game.hand=study.cards.map(id => {
      const [,name,desc]=Market.CARDS.find(row=>row[0]===id);
      return {id,name,desc,kind:'card'};
    });
    side=1;
    selected=-1;
    verdict='';
    save();
  }

  // The price chart doesn't invert when shorting. Move the stop through
  // zero instead. Continue drawing skipped candles, but mute their ink.
  function chart(q) {
    const stop=-side*q.stop;
    const path=[0,...q.path.map(v=>v*side)];
    const hi=Math.max(stop,...path), lo=Math.min(stop,...path);
    const y=v=>20+60*(hi-v)/(hi-lo);
    const marks=[0,stop].map(v=>
      `<div class="mark ${v?'stop':''}" style="top:${y(v)}%"><span>${signed(v)}</span></div>`).join('');
    const bars=game.deltas.map((v,i)=>{
      const cls=[v<0?'down':'up',i>q.exit?'gone':'',selected>=0?'aim':'',
        i===q.exit && q.liquidated?'q-hit':''].join(' ');
      return `<button data-quiet="bar${i}" class="bar ${cls}" aria-label="第 ${i+1} 根，${signed(v)}"
        style="--hi:${y(Math.max(path[i],path[i+1]))}%;--length:${60*Math.abs(v)/(hi-lo)}%"
        ${selected<0?'disabled':''}><i></i><b>${signed(v)}</b></button>`;
    }).join('');
    return `<div class="q-plot">${marks}${bars}</div>`;
  }

  function render() {
    const study=studies[at], q=game.preview(side,1);
    const last=at===studies.length-1, passed=verdict==='pass';
    const sum=q.path[q.exit]*side;
    const dots=studies.map((_,i)=>`<i class="${i===at?'here':''} ${solved.has(i)?'lit':''}"></i>`).join('');
    const status=q.liquidated ? `第 ${q.exit+1} 根停手` : `停手线 ${signed(-side*q.stop)}`;
    const note=passed ? study.insight :
      verdict==='miss' ? `${q.liquidated?status:'收盘'}，净得 ${signed(q.pnl)} 点。可以接着试。` :
      selected>=0 ? `「${game.hand[selected].name}」 · 点一根 K 线落牌` :
      '净得恰好等于目标，途中不能碰到停手线。';
    const action=passed ? button(last?'close':'next',last?'回到牌桌':'下一题　›','primary') :
      selected>=0 ? button('cancel','取消选牌','secondary') : button('ring',bell+'敲钟','primary');
    panel.innerHTML=`<div class="q-page">
      <header class="q-cover">
        <div>静 桌　<small>${pad(at+1)} / ${pad(studies.length)}</small></div>
        <h2 id="q-name">${study.name}</h2>
        <small>已解 ${solved.size} / ${studies.length}</small>
        <button data-quiet="close" aria-label="回到牌桌">${svg('M5 5l14 14M19 5 5 19')}</button>
      </header>
      <nav aria-label="切换残局">
        ${button('prev',svg('M15 5l-7 7 7 7')+'上题','',at===0)}
        <span aria-hidden="true">${dots}</span>
        ${button('next','下题'+svg('M9 5l7 7-7 7'),'',last)}
      </nav>
      <div class="q-score">
        <span>${q.liquidated?'计入合计':'行情合计'}<b style="color:var(--${sum>0?'up':sum<0?'down':'ivory'})">${signed(sum)}</b></span>
        <span>单倍净得<b class="${q.pnl>0?'gain':q.pnl<0?'loss':''}">${signed(q.pnl)}</b></span>
        <span>目标净得<b>${signed(study.goal)}</b></span>
      </div>
      ${chart(q)}
      <div class="q-tools">
        ${button('reset',svg('M3 4v6h6M3 10a9 9 0 1 1 2 8')+'重置')}
        <span class="${q.liquidated?'loss':''}">${status}</span>
        ${button('undo',svg('M8 4 3 9l5 5M3 9h11a6 6 0 1 1 0 12h-4')+(selected>=0?'取消':'撤回'),'',selected<0&&!game.used.length)}
      </div>
      <div class="q-orders">${Sleeve.hand(game.hand,{selected,used:game.used})}</div>
      <p role="status" class="q-note ${verdict}">${passed?'<b>解开</b>':''}${note}</p>
      <div class="q-foot">
        <div class="segment">${button('long','▲ 押涨','up'+(side===1?' current':''))}
          ${button('short','▼ 押跌','down'+(side===-1?' current':''))}</div>
        ${action}
      </div>
    </div>`;
    // Reuse the deck artwork without registering any live-game commands.
    for (const card of panel.querySelectorAll('[data-cmd]')) {
      card.dataset.quiet=card.dataset.cmd;
      card.removeAttribute('data-cmd');
      card.setAttribute('aria-pressed',String(card.classList.contains('picked')));
    }
    Locale.apply(panel);
  }

  function act(cmd) {
    if (cmd==='close') {
      document.body.classList.remove('study');
      panel.remove();
      panel=null;
      document.getElementById('game').inert=false;
      document.getElementById('menu').focus({preventScroll:true});
      return;
    }
    let sound='click';
    verdict='';
    if (cmd==='next' || cmd==='prev' || cmd==='reset') {
      deal(at+(cmd==='next'?1:cmd==='prev'?-1:0));
      sound='shuffle';
    } else if (cmd.startsWith('card')) {
      const i=Number(cmd.slice(4));
      selected=selected===i?-1:i;
      sound='paper';
    } else if (cmd.startsWith('bar')) {
      if (selected<0 || !game.play(selected,Number(cmd.slice(3)))) return;
      selected=-1;
      sound='stamp';
    } else if (cmd==='cancel'||(cmd==='undo'&&selected>=0)) {
      selected=-1;
    } else if (cmd==='undo') {
      if (!game.undo()) return;
      selected=-1;
      sound='undo';
    } else if (cmd==='long' || cmd==='short') {
      side=cmd==='long'?1:-1;
    } else if (cmd==='ring') {
      const q=game.preview(side,1);
      verdict=!q.liquidated && q.pnl===studies[at].goal?'pass':'miss';
      sound=verdict==='pass'?'chime':'bell';
      if (verdict==='pass') { solved.add(at); save(); }
    }
    play(sound);
    render();
  }

  function open() {
    if (panel) return;
    studies=globalThis.STUDIES;
    load();
    deal(at);
    panel=document.createElement('section');
    panel.id='quiet';
    panel.setAttribute('role','dialog');
    panel.setAttribute('aria-modal','true');
    panel.setAttribute('aria-labelledby','q-name');
    document.getElementById('game').inert=true;
    document.body.classList.add('study');
    document.body.append(panel);
    render();
    panel.querySelector('[data-quiet="close"]').focus({preventScroll:true});

    // Never claim a vertical gesture. A swipe or second finger disarms a
    // tap even when a WebView sends a compatibility click after cancellation.
    const target=ev=>ev.target.closest('button[data-quiet]:not(:disabled)');
    tap=null;
    panel.addEventListener('pointerdown',ev=>{
      tap=ev.isPrimary && ev.button===0 ?
        {button:target(ev),x:ev.clientX,y:ev.clientY,id:ev.pointerId} : null;
    });
    function move(ev) {
      if (tap && (tap.id!==ev.pointerId || Math.abs(tap.y-ev.clientY)>10 ||
        Math.abs(tap.x-ev.clientX)>10)) tap=null;
    }
    panel.addEventListener('pointermove',move);
    panel.addEventListener('pointerup',move);
    panel.addEventListener('pointercancel',()=>{tap=null});
    panel.addEventListener('click',ev=>{
      ev.stopPropagation();
      const btn=target(ev);
      const allowed=ev.detail===0 || tap?.button===btn;
      tap=null;
      if (!btn || !allowed || document.hidden || document.body.classList.contains('sleeping')) return;
      const cmd=btn.dataset.quiet;
      act(cmd);
      if (panel && !ev.detail) {
        const focus=panel.querySelector(`[data-quiet="${cmd}"]:not(:disabled)`) ||
          panel.querySelector('.q-foot>button');
        focus.focus({preventScroll:true});
      }
    });
    panel.addEventListener('keydown',ev=>{
      if (ev.key==='Escape') {
        ev.stopPropagation();
        act(selected>=0?'cancel':'close');
      }
    });
  }

  globalThis.Quiet={open};
})();
