// Only acquired inventory and committed discoveries enter this record.
// The market's solver, the practice desk and visible offers never write it.
(() => {
  'use strict';
  const tabs=['交易单','藏品','隐星'];
  const items=(data,kind)=>data.map(([id,name,desc])=>({id,kind,name,desc:SHORT_RULES[id]||desc}));
  const pages=[items(Market.CARDS,'card'),items(Market.RELICS,'relic'),
    Object.entries(STARS).map(([id,s])=>({id,kind:'star',name:s.name,desc:s.note}))];
  const code=item=>item.kind==='star'?item.id:item.kind+':'+item.id;
  function load(raw,rows) {
    const known=new Set(rows.map(code));
    return new Set(Array.isArray(raw)?raw.filter(id=>known.has(id)):[]);
  }

  class Archive {
    constructor(saved,game) {
      this.ids=load(saved.archive_ids,pages[0].concat(pages[1]));
      this.stars=load(saved.stars,pages[2]);
      this.rewound=game.phase==='trade' && saved.rewound===true;
      this.sawRisk=game.phase==='trade' && saved.saw_risk===true;
      this.acquire(game);
    }
    acquire(game) {
      for (const item of [...game.deck,...game.relics]) this.ids.add(code(item));
    }
    save() {
      return {archive_ids:[...this.ids], stars:[...this.stars], rewound:this.rewound, saw_risk:this.sawRisk};
    }
    settle(game) {
      // Match epiphany.gd. A stop, including one on the last candle, counts.
      const q=game.last;
      if (q.liquidated) return;
      const sum=values=>values.reduce((n,v)=>n+v,0);
      if (!game.used.length && q.pnl>0) this.stars.add('stillness');
      if (sum(game.deltas)===0) this.stars.add('origin');
      if (q.pnl>0 && q.side<0 && sum(game.original)>0) this.stars.add('inversion');
      if (game.difficulty>=Market.STANDARD && ((game.signed_contract && q.contract_met) ||
          (game.day%4===0 && game.phase!=='lost'))) this.stars.add('certainty');
      if (this.rewound && this.sawRisk && q.pnl>0) this.stars.add('rewind');
    }
    get total() {
      return (this.ids.size+this.stars.size)+' / '+pages.reduce((n,p)=>n+p.length,0);
    }
    has(item) {
      return (item.kind==='star'?this.stars:this.ids).has(code(item));
    }
    page(index) {
      this.tab=index;
      this.index=Math.max(0,pages[index].findIndex(item=>this.has(item)));
      const choices=pages.map((rows,i)=>`<button data-cmd="arc-tab-${i}" class="${i===index?'current':''}">
        <span>${tabs[i]}</span><i>${rows.filter(item=>this.has(item)).length} / ${rows.length}</i></button>`).join('');
      const cells=pages[index].map((item,i)=>{
        const known=this.has(item);
        const art=!known?'?':item.kind==='star'?'✦':Sleeve.artwork(item);
        return `<button data-cmd="arc-item-${i}" aria-label="${known?item.name:'未收录'} · ${i+1}"
          class="${known?'found':''}">${art}</button>`;
      }).join('');
      return `<div class="row"><div class="segment arc-tabs">${choices}</div></div>
        <div class="catalog arc-grid">${cells}</div><div id="arc-detail" class="catalog" aria-live="polite"></div>`;
    }
    detail(i) {
      const item=pages[this.tab][i], known=this.has(item);
      let hint=item.desc;
      if (!known) {
        if (item.kind==='star') hint=item.id==='eclipse'?'设置里的月亮与铜钟有关。':STAR_HINT[item.id];
        else if (item.kind==='relic') hint='偶尔出现在收盘奖励中。\n选中后收录。';
        else hint=i<Market.STARTER_COUNT?'开局拿到或收盘时选中。':'收盘时选中这张牌。';
      }
      const art=!known?'?':item.kind==='star'?STARS[item.id].num:Sleeve.artwork(item);
      document.querySelectorAll('.arc-grid button').forEach((b,j)=>b.setAttribute('aria-pressed',String(i===j)));
      const detail=document.getElementById('arc-detail');
      detail.innerHTML=`<span class="arc-mark">${art}</span><div><b>${known?item.name:'未收录'}</b><p>${hint}</p></div>`;
      Locale.apply(detail);
    }
  }
  globalThis.Archive=Archive;
})();
