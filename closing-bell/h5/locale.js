// Keep the action log and rule engine language-independent. Text is localized
// once on freshly rendered DOM, using the desktop dictionary and mobile copy.
(() => {
  'use strict';
  const names={zh_CN:'简体中文',zh_TW:'繁體中文',en:'English',ja:'日本語',ko:'한국어',
    fr:'Français',de:'Deutsch',es:'Español',it:'Italiano',pt_BR:'Português (Brasil)',pl:'Polski',ru:'Русский'};
  const codes=Object.keys(names);
  const words=new Map(), cache=new Map(), rules=[], fragments=new Map();
  let current;
  function initial(raw) {
    const parts=raw.toLowerCase().split('.')[0].split(/[-_]/), base=parts[0];
    if (base==='zh') return !parts.includes('hans') && parts.some(p=>['hant','tw','mo','hk'].includes(p)) ? 'zh_TW':'zh_CN';
    if (base==='pt') return 'pt_BR';
    return codes.includes(base)?base:'en';
  }
  const norm=s=>s.replace(/\n/g,'').trim();
  const literal=s=>s.replace(/[.*+?^${}()|[\]\\]/g,'\\$&');
  const han=/[\u3400-\u9fff]/;
  function set(code) {
    if (!codes.includes(code)) code=initial(navigator.language||'en');
    if (current===code) return;
    current=code;
    document.documentElement.lang=code.replace('_','-');
    document.body.classList.toggle('wide',!['zh_CN','zh_TW','ko','ja'].includes(code));
    words.clear(); cache.clear(); rules.length=0; fragments.clear();
    const index=codes.indexOf(code)-1;
    if (index>=0) {
      for (const [source,row] of Object.entries(DICTIONARY)) words.set(norm(source),row[index]);
      for (const key of [...words.keys()].sort((a,b)=>b.length-a.length)) {
        const parts=key.split(/\{(\d+)\}/);
        if (parts.length>1) {
          const ids=[];
          const pattern=parts.map((p,i)=>{
            if (i%2===0) return literal(p);
            ids.push(+p);
            return '(.+?)';
          }).join('');
          rules.push({key,pattern:new RegExp('^'+pattern+'$'),ids});
        } else if (han.test(key[0])) {
          if (!fragments.has(key[0])) fragments.set(key[0],[]);
          fragments.get(key[0]).push(key);
        }
      }
    }
    document.title=code==='zh_CN'?'收盘之前 · Closing Bell':'Closing Bell';
    document.getElementById('menu').setAttribute('aria-label',text('设置'));
  }
  function lookup(source,depth=0) {
    if (words.has(source)) return words.get(source);
    if (!han.test(source)) return source;
    if (depth<3) {
      for (const {key,pattern,ids} of rules) {
        const m=pattern.exec(source);
        if (!m) continue;
        const values=[];
        ids.forEach((id,j)=>{values[id]=lookup(m[j+1],depth+1)});
        return words.get(key).replace(/\{(\d+)\}/g,(_,n)=>values[n]??'');
      }
      // The phone puts independently translated labels, day, price and
      // keyboard-free controls on a single line. Translate each segment.
      const comma=source.indexOf('，');
      if (comma>0 && words.has(source.slice(0,comma))) {
        return words.get(source.slice(0,comma))+', '+lookup(source.slice(comma+1),depth+1);
      }
      if (/[　·，]/.test(source)) {
        return source.split(/(　+|\s*·\s*|，)/).map((part,i)=>
          i%2 ? (part==='，'?', ':part) : lookup(part.trim(),depth+1)).join('');
      }
    }
    let out='';
    for (let i=0;i<source.length;) {
      const key=fragments.get(source[i])?.find(k=>source.startsWith(k,i));
      if (key) { out+=words.get(key); i+=key.length; }
      else out+=source[i++];
    }
    return out;
  }
  function text(value) {
    if (current==='zh_CN'||!han.test(value)||Object.values(names).includes(value)) return value;
    if (cache.has(value)) return cache.get(value);
    const output=lookup(norm(value));
    if (cache.size>=1024) cache.clear();
    cache.set(value,output);
    return output;
  }
  function apply(root) {
    if (current==='zh_CN') return;
    const walker=document.createTreeWalker(root,NodeFilter.SHOW_TEXT);
    while (walker.nextNode()) {
      const node=walker.currentNode;
      if (han.test(node.nodeValue)) node.nodeValue=text(node.nodeValue);
    }
    for (const el of root.querySelectorAll('[aria-label]')) el.setAttribute('aria-label',text(el.getAttribute('aria-label')));
  }
  globalThis.Locale={names,codes,set,initial,text,apply,get code(){return current}};
})();
