// All artwork is in CSS pixels. Keep the real HTML buttons aligned with the
// painted keys, even when a device inset changes or a sheet is scaled.
(() => {
  'use strict';
  const gold='#ffda8e', cream='#fff2c7', ice='#97f1eb', white='#effaff', pale='#b9d5e8';
  const themes = [
    ['#70eee6','#166385'],['#ffb2c2','#703963'],['#ffd38b','#693e5a'],
    ['#c5acff','#503889'],['#7ecfff','#245181'],['#efb4ff','#7f427b'],
    ['#87f7c4','#156774'],['#ffae88','#7a3a4c'],['#b3dbff','#486aa4'],
    ['#90f2d0','#227776'],['#f6c79a','#705180'],['#ffe6ac','#98597c']
  ];
  const icons={
    map:['xxxx  xxxx','xxxx  xxxx','xxxx  xxxx','xxxx  xxxx','          ','          ','xxxx  xxxx','xxxx  xxxx','xxxx  xxxx','xxxx  xxxx'],
    pause:['xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx','xxx   xxx'],
    cross:['xx     xx','xxx   xxx',' xxx xxx ','  xxxxx  ','   xxx   ','  xxxxx  ',' xxx xxx ','xxx   xxx','xx     xx'],
    fire:['     x     ','     xx    ','    oxx    ','   ooxxx   ','   ooxxx x ',' xxoooox xx',' xxxoaoooxx','xxooaaaooox','xxoaaaaooxx',' xxxaaaoxx ','  xxxxxxx  '],
    undo:['    xx       ','   xxx       ','  xxx        ',' xxxxxxxxx   ','xxxxxxxxxxx  ',' xxxxxxxxxxx ','  xxx     xx ','   xxx     xx','    xx     xx','           xx','          xx '],
    reset:['    xxxx   xx','  xxxxxxx  xx',' xxx    xxxxx',' xx      xxxx','xx     xxxxxx','xx           ','xx           ','xx         xx',' xx       xx ',' xxx     xxx ','  xxxxxxxxx  ','    xxxxx    '],
    Q:['    xx        ','   xxx        ','  xxx         ',' xxxxxxxxxx   ','xxxxxxxxxxxx  ',' xxx      xxx ','  xxx      xx ','   xxx      xx','    xx      xx','           xxx','          xxx ','   xx    xxx  ','   xxxxxxxx   ','     xxxx     '],
    lock:['  xxxxx  ',' xx   xx ',' xx   xx ',' xx   xx ','xxxxxxxxx','xxxx xxxx','xxxx xxxx','xxxxxxxxx',' xxxxxxx '],
    next:['xx    ',' xx   ','  xx  ','   xx ','    xx','   xx ','  xx  ',' xx   ','xx    '],
    step:['      xxx  ','      xxx  ','      xxx  ','           ','  xxx xxx  ','  xxx      ','  xxx      ','           ','  xxx      '],
    lamp:['     a     ','    aaa    ','  xxxxxxx  ',' xxxaaaxxx ','xxxxxxxxxxx',' xooooooox ',' xoaawaaox ',' xoawwwaox ',' xoawwwaox ',' xoaawaaox ',' xooooooox ',' xxxxxxxxx ','   xxxxx   ','     a     ','    ooo    ']
  };
  let c,w,h,safe,buttons,st,T,accent;
  const clamp=(x,min,max)=>Math.max(min,Math.min(max,x));
  const font=size=>Math.round(size)+'px Moonquay, Harbor, "PingFang SC", sans-serif';

  function rect(x,y,W,H,color){c.fillStyle=color;c.fillRect(x,y,W,H);}
  function grad(x,y,X,Y,...colors){
    const g=c.createLinearGradient(x,y,X,Y);
    colors.forEach((color,i)=>g.addColorStop(i/(colors.length-1),color));
    return g;
  }
  function fade(x,y,W,H,top,bottom){rect(x,y,W,H,grad(x,y,x,y+H,top,bottom));}
  function glow(x,y,r,color){
    const g=c.createRadialGradient(x,y,0,x,y,r);
    g.addColorStop(0,color);g.addColorStop(1,color.slice(0,7)+'00');
    rect(x-r,y-r,2*r,2*r,g);
  }
  function box(x,y,W,H,r,fill,line,width=1){
    const l=x-W/2,t=y-H/2,b=t+H,q=l+W;
    c.beginPath();c.moveTo(l+r,t);c.lineTo(q-r,t);c.lineTo(q,t+r);c.lineTo(q,b-r);
    c.lineTo(q-r,b);c.lineTo(l+r,b);c.lineTo(l,b-r);c.lineTo(l,t+r);c.closePath();
    if(fill){c.fillStyle=fill;c.fill();}
    if(line){c.strokeStyle=line;c.lineWidth=width;c.stroke();}
  }
  // Reuse the 11 × 11 scanlines from scripts/ui/pixel_fallback.gd. These
  // characters are absent from the source font, including the first island.
  const extra={
    "药": [0x104, 0x7ff, 0x104, 0x210, 0x49f, 0x721, 0x251, 0x409, 0x781, 0x001, 0x786],
    "隧": [0x729, 0x511, 0x6bf, 0x611, 0x52a, 0x5d4, 0x545, 0x66a, 0x454, 0x494, 0x53f],
    "簇": [0x210, 0x7df, 0x524, 0x110, 0x7cf, 0x230, 0x39e, 0x2a4, 0x2bf, 0x28a, 0x5b1],
    "汐": [0x210, 0x110, 0x03e, 0x422, 0x242, 0x0a4, 0x114, 0x108, 0x210, 0x220, 0x4c0],
    "斜": [0x102, 0x292, 0x44a, 0x382, 0x112, 0x7ca, 0x103, 0x55c, 0x542, 0x102, 0x302],
    "拖": [0x210, 0x210, 0x7bf, 0x240, 0x228, 0x32e, 0x66a, 0x2aa, 0x228, 0x221, 0x61f],
    "旋": [0x210, 0x110, 0x7bf, 0x240, 0x23f, 0x38a, 0x2a8, 0x2ae, 0x2a8, 0x2b0, 0x5cf],
    "既": [0x7bf, 0x484, 0x794, 0x494, 0x7a4, 0x43f, 0x48a, 0x44a, 0x592, 0x622, 0x043],
    "缘": [0x13e, 0x222, 0x4be, 0x702, 0x17f, 0x219, 0x4ee, 0x718, 0x06c, 0x18b, 0x658],
  };
  function mixedWord(str,x,y,size,color,max,offset){
    const words=str.split(/([拖斜旋既汐簇缘药隧])/).filter(Boolean);
    const widths=words.map(s=>extra[s]?size:c.measureText(s).width);
    const full=widths.reduce((x,y)=>x+y,0);
    c.save();c.translate(x,y);c.scale(Math.min(max/full,1),1);
    c.textAlign='left';
    function draw(col,dy){
      let left=-full/2;
      words.forEach((s,i)=>{
        if(extra[s]){
          const k=size/12;
          extra[s].forEach((bits,row)=>{
            for(let q=0;q<11;q++)if(bits&(1<<(10-q)))rect(left+q*k,dy+(row-6)*k,k+.1,k+.1,col);
          });
        }else{c.fillStyle=col;c.fillText(s,left,dy);}
        left+=widths[i];
      });
    }
    if(offset)draw('#030b19df',offset);
    draw(color,0);c.restore();
  }
  function word(str,x,y,size,color=white,max=1000,shade=true){
    c.font=font(size);c.textAlign='center';c.textBaseline='middle';
    x=Math.round(x);y=Math.round(y);
    if(/[拖斜旋既汐簇缘药隧]/.test(str))return mixedWord(str,x,y,size,color,max,shade?(size<16?1:2):0);
    if(shade){c.fillStyle='#030b19df';c.fillText(str,x,y+(size<16?1:2),max);}
    c.fillStyle=color;c.fillText(str,x,y,max);
  }
  function icon(id,x,y,size,color=ice){
    const rows=icons[id==='E'?'Q':id==='prev'?'next':id];
    // Align each texel with the backing store even at 2.5× / 3.5× DPR.
    const dpr=Math.abs(c.getTransform?.().a||1);
    const z=Math.max(1,Math.round(size*dpr/rows.length))/dpr;
    c.save();c.translate(Math.round(x),Math.round(y));c.scale(id==='E'||id==='prev'?-z:z,z);
    c.translate(-rows[0].length/2,-rows.length/2);
    for(let j=0;j<rows.length;j++){
      const row=rows[j];
      for(let i=0,k;i<row.length;i=k){
        const ch=row[i];
        for(k=i+1;k<row.length&&row[k]===ch;k++){}
        if(ch!==' ')rect(i,j,k-i+.03,1.08,ch==='o'?'#ff9b38':ch==='a'?cream:ch==='w'?'#fff':color);
      }
    }
    c.restore();
  }
  function spark(x,y,r,col=gold){
    rect(x-r,y-r*.18,2*r,r*.36,col);rect(x-r*.18,y-r,r*.36,2*r,col);
  }
  function jewel(x,y,r,col){
    c.save();c.translate(x,y);c.rotate(Math.PI/4);rect(-r,-r,r*2,r*2,col);c.restore();
  }
  // Flanking glints trace the same compass marks as the level selector.
  function rule(x,y,space,len,col){
    for(const sign of [-1,1]){
      const a=x+space*sign, b=a+len*sign;
      rect(a,y,len*sign,1,grad(a,y,b,y,col+'a0',col+'00'));
      jewel(a,y+.5,1.8,col);
    }
  }
  function hit(id,label,x,y,W,H){
    buttons.push({id,label,x:x-W/2,y:y-H/2,w:W,h:H});
  }
  function rim(x,y,W,H,r,color){
    rect(x-W/2+r,y-H/2+1,W-2*r,1,grad(x-W/2,0,x+W/2,0,color+'00',color+'80',color+'00'));
  }
  function key(id,label,x,y,W,H,kind='normal',enabled=true){
    const main=kind==='go',square=kind==='square',active=enabled&&st.hover===id,down=enabled&&st.pressed===id;
    if(enabled)hit(id,label,x,y,Math.max(44,W),Math.max(44,H+3));
    if(down)y+=2;
    const border=main?'#acfff4':active?ice:'#60819990';
    const ink=main?'#092844':!enabled?'#516c83':active?ice:white;
    const fill=main?grad(x,y-H/2,x,y+H/2,'#a6fff2',active?'#96fff4':'#76e3df','#4fc0cd'):
      grad(x,y-H/2,x,y+H/2,active?'#265579f7':'#183552ed','#0b1d37f0');
    if(!down)box(x,y+3,W,H,6,main?'#266d89':'#040f26cc');
    box(x,y,W,H,6,fill,border);
    rim(x,y,W,H,6,'#effaff');
    if(square&&id==='hint')icon('lamp',x,y,21,gold);
    else if(square)icon(id==='close'?'cross':id,x,y,id==='close'?14:16,ink);
    else {
      word(label,x,y,main?21:17,ink,W-14,!main);
      if(id==='advance')icon('next',x+W/2-21,y,12,ink);
    }
  }

  function course(index,x,y){
    const start=index-index%9, step=14;
    for(let i=0;i<9;i++){
      const X=x+(i-4)*step,best=st.run.best[start+i],live=i===index%9;
      const col=best?gold:live?ice:'#5b7b98';
      if(i<8)rect(X+3,y-.5,step-6,1,best?'#bba58388':'#547a954d');
      if(live){glow(X,y,10,col+'88');jewel(X,y,4.2,col);jewel(X,y,2.7,'#123453');}
      jewel(X,y,live?1.7:best?2.4:1.7,col);
    }
  }
  const hintLabel=()=>st.returnBadge?'提示，可回到分岔处':'提示';
  function badge(x,y){
    if(!st.returnBadge)return;
    jewel(x,y,5.6,'#0c2339');
    jewel(x,y,4.2,'#fff2b5');
    jewel(x,y,2.6,'#ed9c48');
  }
  function toolbar(x,y,sz,sw,split){
    const gap=clamp((sw-5*sz-32)/4,5,15),step=sz+gap;
    const total=4*step+sz+gap*.4;
    // Small chamfers, graduated metal rails and a raised lantern in the centre.
    const railWidth=split?step+sz+gap*.4:total;
    const edgeX=sw*.5-railWidth*.5-Math.min(34,sw*.032);
    for(const u of (split?[x-edgeX,x+edgeX]:[x])){
      box(u,y+3,railWidth+9,sz+10,11,'#020b1eb8','#50728c55');
      box(u,y,railWidth+9,sz+6,9,'#081828e0','#5388a567');
    }
    for(const [j,id,label] of [[-2,'undo','撤销'],[-1,'Q','左转'],[0,'hint','提示'],[1,'E','右转'],[2,'reset','重来']]){
      const enabled=j!==-2||st.run.canUndo;
      const hot=enabled&&st.hover===id, down=enabled&&st.pressed===id,sun=j===0;
      if(split&&sun)continue;
      const X=x+j*step+(split?Math.sign(j)*(edgeX-1.5*step):0),Y=y+(down?2:0)-(sun?3:0);
      const width=sz+(j===0?0:gap*.4),height=sz-2+(sun?6:0);
      const edge=sun?gold:hot?ice:'#84c5dc', ink=sun?cream:hot?ice:enabled?'#d1edf8':'#738da5';
      if(enabled)hit(id,sun?hintLabel():label,X,y,width+2,sz+4);
      const metal=grad(X,Y-height/2,X,Y+height/2,
        sun?'#63444d':hot?'#335d7d':'#1e405c',sun?'#3e3246':'#122b49',sun?'#24243c':'#0e223d');
      if(!down)box(X,Y+3,width,height,6,sun?'#965c3f':'#163752','#061329');
      box(X,Y,width,height,6,metal,sun||hot?edge:edge+'4f');
      rim(X,Y,width,height,6,edge);
      const iy=Y-height*.15;
      const size=Math.round(Math.min(25,height*.376));
      if(sun){
        badge(X+width/2-5,Y-height/2+5);
        glow(X,iy,size*1.15,'#ffae455a');
        icon('lamp',X,iy,size*1.17,gold);
        spark(X-size*.56,iy+2,1.8+Math.sin(T*2)*.7,gold);
        spark(X+size*.52,iy-4,2.4+Math.cos(T*2)*.7,cream);
      }else{
        icon(id,X,iy+1,size*.9,'#040e22');
        icon(id,X,iy,size*.9,hot?white:enabled?ice:ink);
      }
      word(label,X,Y+height*.245,height>56?16:14,ink,width-4);
    }
  }

  function wrap(str,y,width,size,x=0,spacing=size+9){
    // Prefer whole clauses, then balance the remaining lines. Full-width
    // Chinese occupies one em even when the fallback font measures wider.
    const limit=Math.floor(width/size),clauses=str.match(/[^，。？！]+[，。？！]?/g)||[];
    let lines=[];
    if(str.length>limit&&clauses.length<=3&&clauses.join('')===str&&clauses.every(s=>s.length<=limit)){
      lines=clauses;
    }else{
      while(str.length>limit){
        const count=Math.ceil(str.length/limit),ideal=Math.ceil(str.length/count);
        const min=Math.max(str.length-(count-1)*limit,ideal-3);
        let cut=ideal;
        for(let i=limit;i>=min;i--){
          if('，。？！、：'.includes(str[i-1])){cut=i;break;}
        }
        if('，。？！、：'.includes(str[cut]))cut++;
        lines.push(str.slice(0,cut));str=str.slice(cut);
      }
      if(str)lines.push(str);
    }
    const dy=Math.min(spacing,116/Math.max(1,lines.length-1));
    lines.forEach((s,i)=>word(s,x,y+(i-(lines.length-1)/2)*dy,size,white,width+8));
  }

  // The sheet's skyline is redrawn from small silhouette runs. It avoids
  // bitmap downloads and keeps the chapter colour visible through the panel.
  function skyline(top,chapter,depth){
    const horizon=top+depth, [tone,water]=themes[chapter];
    const sky='#08182e';
    fade(-170,top,340,depth,sky,water);
    glow(0,horizon-12,115,tone+'46');
    for(let layer=0;layer<2;layer++)for(let i=-11;i<11;i++){
      const n=Math.abs(71+i*37+chapter*31+layer*7);
      const x=i*16+layer*7, height=3+(n%16+layer*7)*(.22+Math.abs(x)/114);
      const col=layer?'#091b32':'#10244497';
      rect(x,horizon-height,15,height+1,col);
      if(n%4===1)rect(x+9,horizon-height-7,1,7,col);
      if(layer){
        if(n%3===1)rect(x,horizon-height,13,1,tone+'b0');
        for(let j=0;j<3&&j*6+6<height;j++){
          rect(x+3,horizon-height+4+j*6,3,2,j===1?gold+'aa':tone+'7f');
          if((n+j)%3)rect(x+9,horizon-height+4+j*6,3,2,tone+'6d');
        }
      }
    }
    fade(-170,horizon,340,30,'#173554',sky);
    for(let i=-23;i<=23;i++){
      const x=i*7,offset=(37+i*3)%16;
      rect(x,horizon+6+offset,2+Math.abs(i)%9,1,tone+'44');
    }
    for(let i=1;i<=42;i++)rect((i*47)%321-160,top+4+(i*7)%(depth-12),i%3?1:2,1,'#ddfcff82');
  }
  function sheet(title,top,H,chapter,won,W){
    const glowColor=won?gold:themes[chapter][0];
    box(0,6,W,H,14,'#00091bac');
    box(0,0,W,H,14,'#08182efc','#68879c');
    c.save();c.clip();
    c.scale(W/344,1);skyline(top,chapter,won?96:66);
    c.restore();
    box(0,0,W,H,14,null,glowColor+'b0',1.3);
    box(0,0,W-10,H-10,11,null,'#a7e9f520');
    rim(0,0,W,H,14,glowColor);
    for(const sign of [-1,1]){
      rect(sign*(W/2-18),top+H-11,-sign*24,1,glowColor+'85');
      jewel(sign*(W/2-18),top+H-11,2.3,glowColor);
    }
    if(!won){
      rule(0,top+39,title.length*13+14,30,glowColor);
      word(title,0,top+39,25,white);
      key('close','关闭',W/2-38,top+39,33,34,'square');
    }
  }
  function lampLit(){
    // A tiny floating harbour light and a broken reflection in the water.
    const y=-125+2*Math.cos(T*1.8);
    glow(0,y,78,'#ff8b306b');glow(0,y,44,'#ffde7bd5');
    icon('lamp',0,y,59,'#ffce76');
    for(let i=-3;i<=3;i++) {
      const k=Math.abs(i);
      rect(-12+k*2+Math.sin(T*2+i)*2,-78+i*2,24-k*4,1,'#ffd9836d');
    }
    for(let i=0;i<16;i++){
      const k=(T*.26+i*.33)%1;
      const x=(i%2?1:-1)*(30+i%8*11+Math.sin(T+i)*4);
      c.save();c.globalAlpha=Math.sin(k*Math.PI);
      spark(x,-95-k*65,1.3+(i%4),i%2?gold:cream);c.restore();
    }
  }
  function condition(run,chapter){
    const first=chapter*9,lamps=run.lamps(chapter);
    if(!run.unlocked(first)){
      if(chapter===9)return '通过第 81 关，开启航线';
      return chapter>9?'在'+Book.islands[chapter-1]+'，点亮任意三盏海灯':
        '在上一岛点亮五盏海灯';
    }
    if(chapter>=9){
      if(chapter+1<run.visibleIslands&&!run.unlocked(first+9))
        return lamps?'再点亮 '+(3-lamps)+' 盏海灯，开启下一岛':'任选三关点亮海灯，开启'+Book.islands[chapter+1];
      return lamps===9?'本岛九盏海灯全部点亮':'本岛可任选一盏海灯';
    }
    if(chapter<8&&lamps<5)return '再点亮 '+(5-lamps)+' 盏海灯，开启下一岛';
    if(chapter===8&&!run.best[80])return '通过第 81 关，前往'+Book.islands[9];
    return '群岛海灯  '+run.best.filter(Boolean).length+' / '+run.best.length;
  }
  function atlasPage(run,wide){
    const cols=wide?4:3,W=wide?114:94,H=wide?58:86;
    for(let i=0;i<run.visibleIslands;i++){
      const name=Book.islands[i],id='isle'+i,lamps=run.lamps(i);
      const x=(i%cols-(cols-1)*.5)*(wide?122:101),y=(wide?-45:-124)+Math.floor(i/cols)*(wide?67:96);
      const unlocked=run.unlocked(i*9),current=i===Math.floor(run.index/9),hot=st.hover===id||st.pressed===id;
      const [tone,water]=themes[i];
      box(x,y+2,W,H,6,'#020f24');
      box(x,y,W,H,6,grad(x,y-H*.5,x,y+H*.5,water,'#10213a'),hot?white:current?ice:tone+'94');
      rim(x,y,W,H,6,tone);
      const xx=wide?x-29:x,yy=wide?y-1:y-19;
      glow(xx,yy,26,tone+'66');
      c.save();c.imageSmoothingEnabled=false;c.drawImage(Harbour.mark(i),xx-22,yy-21);c.restore();
      const textX=wide?x+23:x,progress=wide?y+12:y+30;
      word(name,textX,wide?y-10:y+10,17,white,wide?60:83);
      if(unlocked){
        icon('lamp',textX-20,progress,14,lamps?gold:ice);
        word(lamps+' / 9',textX+7,progress,14,lamps?gold:ice);
      }else{
        icon('lock',textX-21,progress,12,pale);
        word('未开放',textX+8,progress,13,pale);
      }
      if(current)jewel(x-W/2+8,y-H/2+8,3.5,ice);
      hit(id,name+'，'+(unlocked?'海灯 '+lamps+' / 9':'未开放，'+condition(run,i)),x,y,W,H);
    }
    word('点选岛屿，查看关卡与开放条件',0,wide?130:224,14,pale,285);
  }
  function mapPage(run,chapter,wide){
    const first=chapter*9,lamps=run.lamps(chapter),outer=chapter>=9;
    const hasNext=chapter+1<run.visibleIslands;
    const y0=wide?-41:-118,mx=wide?-150:0,dx=wide?76:123;
    key('prev','上一座岛',mx-dx,y0,37,38,'square',chapter>0);
    key('next','下一座岛',mx+dx,y0,37,38,'square',hasNext);
    word(Book.islands[chapter],mx,y0-6,22,themes[chapter][0],wide?99:195);
    word('海灯  '+lamps+' / 9',mx,y0+18,15,gold);
    for(let i=0;i<9;i++){
      const n=first+i,best=run.best[n],available=run.unlocked(n);
      const id='level'+n,active=n===run.index||st.hover===id;
      const x=(wide?97:0)+(i%3-1)*99,y=(wide?-42:-48)+Math.floor(i/3)*70;
      const color=best?gold:ice;
      const patina=grad(x,y-29,x,y+29,active?'#1b5969':best?'#3d3741':available?'#14324e':'#0d223b','#0b1c35');
      box(x,y+2,90,58,6,'#030e21');
      box(x,y,90,58,6,patina,active?ice:best?'#ac925c':'#34516a');
      if(active||best)rim(x,y,90,58,6,color);
      const name=Book.levels[n].name_zh;
      if(available)hit(id,'第 '+(n+1)+' 关 '+name,x,y,90,58);
      if(best)icon('lamp',x-19,y-10,17,gold);
      else if(!available)icon('lock',x-20,y-10,13,'#59788e');
      word(String(n+1).padStart(2,'0'),x+(best||!available?8:0),y-9,21,available?color:'#7798b1');
      word(name,x,y+14,15,available?white:'#81a0b7',80);
    }
    const msg=condition(run,chapter);
    if(wide)wrap(msg,24,173,15,mx,21);
    else word(msg,0,156,16,pale,299);
    if((outer||chapter===8)&&hasNext&&run.unlocked(first+9)){
      key('sail','前往'+Book.islands[chapter+1],mx,wide?94:202,wide?170:274,44,'go');
    }
  }
  function hintPage(run,rescue,wide){
    const level=run.level,more=level.hint_zh;
    const text=st.detail?level.hint_zh:level.nudge_zh||level.cue_zh;
    const x=wide?-95:0;
    const cap=st.detail||run.state.view?'方向以开局为准':'演示结束后，保留当前棋局';
    if(!st.detail&&!rescue){
      const y=wide?-51:-99;
      glow(x,y,38,'#ffb75152');icon('lamp',x,y,29,gold);rule(x,y,22,53,gold);
    }
    // The longest second clue is six lines. Reserve the same space for the
    // warning and explicit rewind even after switching to the detailed clue.
    const y=wide?(st.detail||rescue?2:27):rescue?-80:st.detail?-51:-34;
    wrap(text,y,292,st.detail?17:18,x,23);
    word(cap,x,wide?85:rescue?1:30,15,pale);
    if(rescue)word('这条路走不通了，可以回到分岔处',x,wide?111:24,16,gold,290);
    const label=st.detail?'回到线索':'再想一步';
    const rewind='回到分岔处（撤销 '+rescue+' 步）';
    if(wide){
      let b=29-26*(1+Number(!!rescue)+Number(!!more));
      key('close','再试试',151,b,172,44,'go');
      if(rescue)key('rescue',rewind,151,b+=52,172,42);
      if(more)key('detail',label,151,b+=52,172,42);
      key('demo','看分步演示',151,b+52,172,42);
    }else{
      key('close','再试试',0,rescue?68:78,282,46,'go');
      if(rescue)key('rescue',rewind,0,125,282,44);
      const b=rescue?182:138;
      if(more)key('detail',label,-74,b,134,44);
      key('demo','看分步演示',more?74:0,b,more?134:282,44);
    }
  }
  function page(modal){
    const {run,chapter}=st;
    const index=run.index,won=modal==='win',map=modal==='levels',atlas=modal==='atlas',hint=modal==='hint';
    const ww=w-safe.left-safe.right,hh=h-safe.top-safe.bottom;
    const rescue=hint&&st.rescue;
    const sail=chapter>=8&&chapter+1<run.visibleIslands&&run.unlocked((chapter+1)*9);
    const offer=won&&chapter>=9&&sail&&run.lamps(chapter)===3&&st.fresh;
    const wide=ww>=460&&hh<446;
    const W=wide?520:344;
    const normalHeight=atlas?492:map?(sail?490:424):offer?422:364;
    const H=wide?304:hint?(rescue?454:396):normalHeight,top=-H/2;
    const factor=Math.min((ww-22)/W,(hh-16)/H,1.18);
    const X=safe.left+ww/2,Y=safe.top+hh/2;
    fade(0,0,w,h,'#010c1f85','#010919dc');
    c.save();c.translate(X,Y);c.scale(factor,factor);
    const title=atlas?'群岛总览':map?'群岛航线':hint?(st.detail?'再想一步':'月光提示'):'暂停';
    sheet(title,top,H,map?chapter:Math.floor(index/9),won,W);
    if(atlas)atlasPage(run,wide);
    else if(map){
      key('map','群岛总览',-W/2+38,top+39,33,34,'square');
      mapPage(run,chapter,wide);
    }
    else if(hint)hintPage(run,rescue,wide);
    else if(won){
      const nextIndex=run.next(),outer=index>=81;
      const next=nextIndex<0?'返回群岛':Math.floor(nextIndex/9)!==chapter?
        '前往'+Book.islands[Math.floor(nextIndex/9)]:'下一关   '+String(nextIndex+1).padStart(2,'0');
      const x=wide?-118:0,y=wide?5:offer?-63:-45;
      c.save();c.translate(x,y+45);lampLit();c.restore();
      const heading=run.best.every(Boolean)?'万家灯火':st.improved?'刷新最佳步数':st.fresh?'海灯已点亮':'再次抵达';
      word(heading,x,y,28,gold);
      word('本次 '+run.state.steps+' 步   ·   最佳 '+run.record+' 步',x,y+40,18,white,226);
      const last=run.lamps(chapter);
      const opened=st.fresh&&((last===5&&chapter<8)||index===80||offer);
      const subtitle=opened?'新航线已开通  ·  '+Book.islands[chapter+1]:
        last===9?'本岛九盏海灯全部点亮':outer?Book.islands[chapter]+'   '+last+' / 9':'群岛海灯   '+run.best.filter(Boolean).length+' / '+run.best.length;
      word(run.saveFailed?'无法保存，关闭页面会丢失新进度':subtitle,x,y+72,16,run.saveFailed?gold:ice,wide?222:298);
      const bx=wide?120:0,by=wide?(offer?-59:-30):offer?55:82,bw=wide?221:276;
      key(nextIndex<0?'map':'advance',next,bx,by,bw,47,'go');
      if(offer)key('sail','前往'+Book.islands[chapter+1],bx,by+57,bw,44);
      const row=by+(offer?114:57),half=(bw-12)/2;
      if(nextIndex<0)key('reset','重玩',bx,row,bw,43);
      else{
        key('reset','重玩',bx-half/2-6,row,half,43);
        key('map','选关',bx+half/2+6,row,half,43);
      }
    }else{
      const x=wide?-118:0,y=wide?-8:-72;
      word('滑动或按方向键移动白猫',x,y,18,pale);
      word('Q / E 旋转   Z 撤销   R 重来',x,y+29,16,ice);
      if(run.saveFailed)word('无法保存，关闭页面会丢失新进度',x,y+56,16,gold,wide?229:285);
      const bx=wide?119:0,by=wide?-24:15,bw=wide?224:278,half=(bw-12)/2;
      key('sound',run.muted?'声音  关':'声音  开',bx-half/2-6,by,half,43);
      key('motion',run.still?'动态  关':'动态  开',bx+half/2+6,by,half,43);
      const dy=wide?52:56;
      key('map','群岛选关',bx,by+dy,bw,43);
      key('close','继续',bx,by+dy*2,bw,46,'go');
    }
    for(const b of buttons){
      b.x=X+b.x*factor;b.y=Y+b.y*factor;b.w*=factor;b.h*=factor;
      const growY=Math.max(0,Math.min(44,(wide?51:55)*factor)-b.h);
      const growX=Math.max(0,44-b.w);
      b.x-=growX/2;b.w+=growX;b.y-=growY/2;b.h+=growY;
    }
    c.restore();
  }

  function layout(W,H,inset,demo=false){
    const sw=W-inset.left-inset.right,sh=H-inset.top-inset.bottom,aspect=sw/sh;
    const wide=aspect>1.08,short=sh<500;
    const controls=clamp(Math.min((sw-66)/5,sh*.082),44,68);
    const cy=H-inset.bottom-(short?13:clamp(sh*.044,18,50))-controls/2;
    const split=!demo&&short&&sw>=570&&aspect>=1.48;
    // Reserve both lines of the shadow lesson between the counter and the
    // raised lamp button, even on bezel-free 320 x 568 screens.
    const hint=split?cy+11:cy-controls/2-(short?21:clamp(sh*.054,37,49));
    const statY=hint-(short?22:clamp(sh*.045,36,42));
    const top=inset.top+(wide?(short?55:clamp(sh*.121,76,110)):clamp(sh*.272,107,280));
    const bottom=statY-(short?8:14),mid=inset.left+sw/2;
    // Leave the steam-lit piers visible on each side on wider displays.
    const fraction=aspect<4/3?1-.23*clamp((aspect-1.08)/(4/3-1.08),0,1):
      .77-.11*clamp((aspect-4/3)/(16/9-4/3),0,1);
    const bw=Math.min(sw-8,sw*fraction);
    return {sw,sh,wide,short,split,controls,cy,hint,statY,mid,
      area:{x:mid-bw/2,y:top,w:bw,h:Math.max(8,bottom-top),cap:Math.min(sw*.17,sh*.15,161)}};
  }
  function header(n,isle,L){
    const {sw,sh,mid,short}=L;
    const pad=clamp(sw*.041,10,49),dy=safe.top+(short?26:clamp(sh*.052,31,59));
    const logoW=Math.min(sw*.204,short?75:107);
    const right=w-safe.right-pad-20;
    fade(0,0,w,dy+56,'#010b1dc4','#010b1d00');
    if(st.logo?.width)c.drawImage(st.logo,safe.left+pad,dy-logoW*.201,logoW,logoW*.406);
    if(st.demo)word('演示中',right-16,dy,18,gold);
    else{
      if(L.split){
        key('hint',hintLabel(),right-96,dy,37,37,'square');
        badge(right-83,dy-13);
      }
      key('map','群岛选关',right-48,dy,37,37,'square');
      key('pause','暂停',right,dy,37,37,'square');
    }
    // On very narrow screens fit the title between the logo and first
    // control, keeping it centred on the board whenever there is room.
    const titleRight=right-(L.split?96:48)-24;
    const span=Math.min(titleRight-safe.left-pad-logoW-6,clamp(sw-2*(pad+97),110,360));
    const labelX=Math.min(mid,titleRight-span/2);
    const label=Book.islands[isle]+'  /  '+String(n+1).padStart(2,'0');
    word(label,labelX,dy-(short?10:14),short?14:16,accent,span);
    word(st.run.level.name_zh,labelX,dy+(short?10:12),short?19:sw>520?28:23,white,span);
    if(sh>635)course(n,mid,dy+36);
    if(sw>630&&sh>500)rule(mid,dy+9,79,87,accent);
  }
  // Point at the *current* crystal or cleared tile. Moving off the lesson
  // path or turning away leaves ordinary free play, with the cue intact.
  function lesson(run,g,demo){
    if(run.index!==0||run.best[0]||run.won||demo||g.view!==0)return null;
    const m=g.worlds[0],fire=Rules.remaining(g),north=Rules.neighbor(m,m.b,0);
    if(fire===4&&Rules.neighbor(m,m.p,1)===m.b)return {tile:m.b,push:1};
    if(fire===2&&m.c[north]===-1){
      if(m.p===north)return {tile:m.b,push:2};
      if([m.b-1,north-1].includes(m.p))return {tile:north,push:0};
    }
    return null;
  }
  function paint(ctx,W,H,inset,state){
    c=ctx;w=W;h=H;safe=inset;buttons=[];st=state;T=st.run.still?0:st.time;
    const {run,g,demo,modal}=st,n=run.index,level=run.level,isle=Math.floor(n/9);
    const L=layout(w,h,safe,demo),{sw,sh,short,controls:z,cy,hint,statY,mid}=L;
    accent=themes[isle][0];
    if(modal){page(modal);return buttons;}
    header(n,isle,L);
    // Start above the counters and reach film density below the caption.
    const shadeY=statY-(short?17:34);
    const scrim=c.createLinearGradient(0,shadeY,0,h);
    scrim.addColorStop(0,'#01091a00');
    scrim.addColorStop((statY-shadeY)/(h-shadeY),'#01091a55');
    scrim.addColorStop((hint-shadeY)/(h-shadeY),'#01091a9d');
    scrim.addColorStop(1,'#01091acf');
    rect(0,shadeY,w,h-shadeY,scrim);
    if(st.inset){
      const r=st.inset;
      word('院外',r.x+r.w/2,r.y+r.h+6,14,gold);
    }
    const replaceStats=st.toast&&(short||L.wide);
    if(st.toast){
      const y=replaceStats?statY:(L.area.y+safe.top+(sh>635?94:60))/2;
      const width=Math.min(sw-(L.split?292:20),st.toast.length*17+26);
      box(mid,y,width,short?24:30,6,'#08182ef0','#ffce7466');
      word(st.toast,mid,y,17,gold,width-16);
    }
    if(demo){
      const command=Rules.toScreen(g,level.solution[demo.index]||'');
      word('分步演示  '+demo.index+' / '+level.solution.length,mid,statY,short?16:19,ice);
      const act={U:'向上',D:'向下',L:'向左',R:'向右',Q:'左转',E:'右转'};
      word(command?'下一步  ·  '+act[command]:'演示结束，轮到你了',mid,hint,short?15:18,gold);
      const bw=Math.min(110,(sw-45)/3);
      key('hold',!command?'再看一次':demo.hold?'播放':'暂停',mid-bw-10,cy,bw,Math.min(49,z));
      key('single','单步',mid,cy,bw,Math.min(49,z),'normal',!!command);
      key('exit','返回棋局',mid+bw+10,cy,bw,Math.min(49,z),'go');
    }else{
      const b=short?15:18,fire=Rules.remaining(g);
      if(!replaceStats&&st.chain){
        const msg='连灭 '+st.chain.cleared+' 块'+(fire?' · 还剩 '+fire+' 块':' · 海灯亮了');
        c.font=font(b);
        const span=Math.min(sw-(L.split?292:56),c.measureText(msg).width+6);
        rule(mid,statY,span/2+6,23,ice);
        word(msg,mid,statY,b,fire?ice:gold,span);
      }else if(!replaceStats){
        const measured=n===3&&st.shadowSpan;
        const center=measured?mid-43:mid;
        rule(mid,statY,measured?131:83,measured?clamp(sw*.5-141,0,28):42,'#8fc4d2');
        glow(center-54,statY,17,'#ff671839');
        icon('fire',center-54,statY-1,b+2,'#ff7945');
        word(String(fire),center-30,statY,b+1,cream);
        jewel(center-6,statY,1.6,'#80b3be');
        icon('step',center+14,statY,b*.8,ice);
        word(g.steps+' 步',center+49,statY,b,white,52);
        if(measured){
          jewel(center+83,statY,1.6,'#80b3be');
          word('水影 '+st.shadowSpan+' 格',center+126,statY,b-1,ice,73);
        }
      }
      const cue=n===0?(st.mouse?'按方向键移动，把水晶推到火旁':'点格子移动，点水晶推到火旁'):
        n===2?(st.mouse?'按 Q / E 旋转，月光方向不变':'点左转或右转，月光方向不变'):level.teach?level.cue_zh:'';
      const size=short?15:sw>550?21:18;
      const textWidth=sw-(L.split?292:0);
      if(n===3){
        if(short)word(level.cue_zh,mid,hint,size,white,textWidth-18);
        else level.cue_zh.split('。').filter(Boolean).forEach((s,i)=>{
          word(s,mid,hint-11+22*i,size,white,textWidth-22);
        });
      }else if(n===2&&!short){
        word(cue,mid,hint-11,size,white,textWidth-22);
        word('把火转到水影里',mid,hint+11,size,white,textWidth-22);
      }else if(cue)word(cue,mid,hint,size,st.lesson?gold:white,textWidth-22);
      toolbar(mid,cy,z,sw,L.split);
    }
    return buttons;
  }
  globalThis.Hud={condition,paint,layout,lesson};
})();
