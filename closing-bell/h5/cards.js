// The small engravings use the same up/down inks as the tape. Each illustrates
// a specific effect, even when a narrow phone leaves room for just one line.
(() => {
  'use strict';
  const labels = {
    flip:'涨跌反转', double:'幅度翻倍\n最多 9 点', echo:'复制到右边', follow:'左右两根\n跟随这根涨跌',
    pivot:'从这根起\n涨跌全部反转', mirror:'幅度更小的\n全部反转', limit:'幅度变 9\n右边翻面',
    rally:'同方向的每根\n幅度加 2', absorb:'吃下右边幅度\n右边降至 1', invert:'翻面后\n复制到右边',
    front:'移到开头\n幅度加 4', spread:'复制给左右', pair:'和右边一起\n幅度翻倍', damp:'反方向的每根\n幅度降至 1',
    ends:'复制到首尾', twins:'和左边翻面\n幅度各加 3', fix:'右边跟这根涨跌\n两根幅度都变 6',
    buffer:'停手线放宽\n2 点', rebate:'双倍手续费\n少交 $5', dividend:'押单倍\n多赚 $10', bull:'押涨 +$6', bear:'押跌 +$6',
    swing:'每次转向\n多赚 $3', bookend:'首尾完全相同\n多赚 $10', ceiling:'每根 9 点\n多赚 $4', wave:'全部同方向\n多赚 $10',
    match:'相邻幅度相同\n每对赚 $4', rebound:'首错尾对\n多赚 $10', watch:'只出一张牌\n多赚 $7'
  };
  // The build prints both palettes straight from the desktop 32×32 plates.
  function artwork(item) {
    if (item.kind === 'relic') {
      const i = Market.RELICS.findIndex(([id]) => id===item.id);
      return `<i aria-hidden="true" class="relic" style="background-position:${i%4*100/3}% ${Math.floor(i/4)*100/3}%"></i>`;
    }
    const i=Market.CARDS.findIndex(([id])=>id===item.id);
    return `<i aria-hidden="true" class="skill" style="background-size:${100*Market.CARDS.length}% 200%;background-position-x:${100*i/(Market.CARDS.length-1)}%"></i>`;
  }

  // A punched order stub on the face. The executed side carries the
  // exchange seal: sunrise, three quotation bars and the closing bell.
  const receipt=`<svg class="back" viewBox="0 0 80 86" aria-hidden="true">
    <g stroke-width="1.2" stroke-linecap="butt">
      <path d="M4 44a36 36 0 0 1 72 0M9 44a31 31 0 0 1 62 0M16 44a24 24 0 0 1 48 0"/>
      <path d="M40 8v12m-18-7 6 10.5M9 26l10.5 6M58 13l-6 10.5M71 26 61 32"/>
      <path d="M1 44h17m44 0h17M5 48h12m46 0h12M9 52h8m46 0h8"/>
    </g>
    <path d="M20 55v-5a20 20 0 0 1 40 0v5M15 56h50M12 60h56M40 30v-5M36 25h8" stroke-width="2.5"/>
    <path d="M29 51v-8h5v8zm8 0V36h6v15zm9 0V40h5v11z" fill="currentColor" stroke="none"/>
    <path d="M21 64h38M34 64q6 10 12 0M28 73l12 5 12-5"/>
  </svg>`;
  function hand(items, { draft=false, used=[], locked=false, selected=-1, guide=-1 }={}) {
    return `<div class="hand">${items.map((item, i) => {
      const serial=`<span class="stub" aria-hidden="true">${String(i+1).padStart(2,'0')}</span>`;
      if (used.includes(i)) return `<button class="card used" disabled aria-label="已用${item.name}">${serial}${receipt}</button>`;
      const cue = i===selected ? 'picked' : locked || selected>=0 ? 'dim' : i===guide ? 'guide' : '';
      const desc=Locale.code==='zh_CN'?labels[item.id]:SHORT_RULES[item.id];
      return `<button class="card ${item.kind==='relic'?'foil':''} ${cue}" data-cmd="${draft?'pick':'card'}${i}" ${locked?'disabled':''}
        ${draft?'':`aria-pressed="${i===selected}"`} aria-label="${item.name}，${item.desc.replaceAll('\n','')}">
        ${serial}<span class="plate">${artwork(item)}</span>
        <b>${item.name}</b><small>${desc||item.desc}</small>
      </button>`;
    }).join('')}</div>`;
  }
  globalThis.Sleeve = { hand, artwork };
})();
