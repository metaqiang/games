// Borrowed Moonlight • the tide on the other side of the board.
// Palette order follows the chart, rather than the historical level IDs.
(() => {
  'use strict';
  const inks = [
    // deep water, shallows, rail, ferry lamp, moonlit stone
    [0x10274a, 0x3189af, 0x54f2db, 0xffc082, 0x719cc4],
    [0x30234d, 0xbf697e, 0xff97ac, 0x8adcff, 0x998ac1],
    [0x232147, 0x905884, 0xffbb59, 0x5beadb, 0x9c95be],
    [0x1c2056, 0x5b60c9, 0xa59aff, 0x61dfef, 0x858cd3],
    [0x0c2942, 0x2371c3, 0x53caff, 0xffd087, 0x7099c9],
    [0x341e50, 0xa352ad, 0xff87d1, 0x93b2ff, 0xa086c3],
    [0x0b333e, 0x239e90, 0x63fac3, 0xb69aff, 0x679fbb],
    [0x391d34, 0xb34451, 0xff8154, 0xffd682, 0xad8692],
    [0x1b305b, 0x628ed1, 0xa0eaff, 0xcdacff, 0x849ed2]
  ];
  const tau = Math.PI * 2, round = Math.round;
  const mix = (a, b, f) => {
    const channel = s => round(((a >> s) & 255) * (1 - f) + ((b >> s) & 255) * f);
    return (channel(16) << 16) + (channel(8) << 8) + channel(0);
  };
  const hex = n => '#' + n.toString(16).padStart(6, '0');
  const pearl = '#fff5d8';
  function canvas(w, h) {
    const c = typeof document === 'undefined' ? new OffscreenCanvas(w, h) : document.createElement('canvas');
    c.width = w;
    c.height = h;
    return c;
  }

  function build(W, H, zone, inset, pool, berth) {
    const wide = W > H * 1.08;
    const [deep, tide, neon, ember, rock] = inks[zone];
    const ink = hex(mix(deep, 0x010717, 0.72)), stone = hex(rock);
    const warm = hex(ember), rail = hex(neon), shoal = hex(tide);
    const mist = hex(mix(tide, 0x91d6ff, 0.41));
    const r = round(H * (wide ? 0.065 : 0.049));
    const mx = round(W * (wide ? 0.795 : 0.647));
    const my = round(wide ? H*.227 : Math.max(inset+(H-inset)*.185, inset+H*.105+r));
    const sea = my + 2 * r + 14, track = sea - 23;
    const backdrop = canvas(W, H), frame = canvas(W, H);
    let g = backdrop.getContext('2d');
    let seed = 143 + zone;
    const rand = () => (seed = seed * 16807 % 2147483647) / 2147483647;
    const pin = n => Math.floor(rand() * n);
    const lights = [], stars = [], ripples = [], streaks = [];
    function bar(x, y, w, h, color, opacity = 1) {
      if (opacity <= 0 || w <= 0 || h <= 0) return;
      g.globalAlpha = opacity;
      g.fillStyle = color;
      g.fillRect(round(x), round(y), round(w), round(h));
    }
    function glow(x, y, rx, ry, color, a) {
      g.save();
      g.translate(x, y); g.scale(rx, ry);
      const falloff = g.createRadialGradient(0, 0, 0, 0, 0, 1);
      falloff.addColorStop(0, color);
      falloff.addColorStop(0.51, color + '54');
      falloff.addColorStop(1, color + '00');
      g.globalAlpha = a;
      g.fillStyle = falloff;
      g.fillRect(-1, -1, 2, 2);
      g.restore();
    }
    function wash(y, h, stops) {
      const gradient = g.createLinearGradient(0, y, 0, y + h);
      for (const [p, c] of stops) gradient.addColorStop(p, c);
      bar(0, y, W, h, gradient);
    }

    const accent=[0xff66ae,0xffc276,0xff8479,0xe880ff,0x5299ff,0xe05ad8,0xc07aff,0xff6441,0x93cbff][zone];
    const shore = [0, 0];
    if (!wide) {
      wash(0, sea, [[0, ink], [.26, hex(mix(deep, 0x030b28, .4))], [.66, hex(mix(deep, tide, .5))], [1, mist]]);
      glow(mx, my, r * 4.5, r * 3.7, mist, .74);
      for (let k = 0; k < W * .37; k++) {
        const x = pin(W), y = pin(track);
        if (Math.hypot(x - mx, y - my) < r + 4) continue;
        if (k % 8 === 0 && y > H * .07 && y < my) stars.push([x, y, rand() * tau]);
        else bar(x, y, 1, 1, mist, rand() * .58);
      }
      // Artificial moon. The ticks and maintenance lights move separately.
      glow(mx, my, r * 1.5, r * 1.5, '#c4ecff', .55);
      for (let y = -r; y <= r; y++) {
        const dx = round(Math.sqrt(r * r - y * y));
        const f = .5 + y / (2 * r);
        const color = mix(0xfffdf6, mix(tide, 0xbdeaff, .83), f * f);
        bar(mx - dx, my + y, 2 * dx + 1, 1, hex(color));
        if (y > 0 && y % 4 === 0) bar(mx - dx, my + y, 2 * dx + 1, 1, stone, .19);
      }
      for (let k = 0; k < r * 2; k++) {
        const x = pin(2 * r) - r, y = pin(2 * r) - r;
        if (Math.hypot(x, y) < r - 4) bar(mx + x, my + y, pin(3) + 1, pin(3) + 1, stone, .055);
      }
      for (let i = 0; i < 360; i++) {
        const a = tau * i / 360;
        if (i % 30 < 22) bar(mx + Math.sin(a) * (r + 5), my - Math.cos(a) * (r + 5), 1, 1, mist, .32);
        if (i % 30 === 0) bar(mx + Math.sin(a) * (r + 8), my - Math.cos(a) * (r + 8), 1, 1, rail, .82);
      }
      // A few thin banks of vapour leave the clock face legible.
      for (let i = 0; i < 11; i++) {
        const x = pin(W), y = my - r + pin(2 * r);
        for (let j = 0; j < 12; j++) {
          const offset = pin(58);
          bar(x + offset, y + pin(4), pin(18) + 1, 1, mist, rand() * .22);
        }
      }
      // Towers recede into three planes. The side facing the moon catches the rim light.
      function tower(x, w, h, depth) {
        const y = sea - h, side = x + w / 2 > mx ? 1 : -1;
        const cx = x + (w >> 1), rim = side === 1 ? x : x + w - 2;
        const fog = [.70, .39, .13, .03][depth];
        const base = mix(deep, 0x010727, depth * .14);
        const face = hex(mix(base, tide, fog));
        const edge = hex(mix(base, rock, fog + .21));
        const band = hex(mix(base, 0x010614, .28));
        const highlight = rand() < .22 ? warm : rail;
        bar(x, y, w, h, face);
        bar(cx - w * .27, y - 3, w * .54, 4, face);
        bar(rim, y, 2, h, edge, .77);
        bar(x + 1, y, w - 2, 1, mist, .59);
        if (depth === 0) return;
        if (h > 37) {
          bar(cx - 2, y - 6, 4, 4, face);
          bar(cx, y - 13, 1, 8, edge);
          bar(cx, y - 14, 1, 1, warm);
        }
        for (let v = y + 3; v < sea; v += 4) {
          bar(x + 1, v - 1, w - 3, 2, band, .19 + depth * .09);
          if (rand() < .22) continue;
          for (let u = x + 3; u < x + w - 3; u += 4) {
            if (rand() < .49) bar(u, v, 2, 1, rand() < .2 ? warm : mist, .15 + rand() * .65);
          }
        }
        if (depth < 2) return;
        bar(x - 1, y + 6, w + 2, 2, band);
        bar(x + 2, y + 6, w - 4, 1, highlight, .61);
        bar(x + 1, y + 9, w - 2, 1, edge, .63);
      }
      for (let depth = 0; depth < 3; depth++) {
        for (let x = -pin(15); x < W; ) {
          const w = 8 + pin(11) + depth * 3;
          const reach = Math.min(1, Math.max(0, (Math.abs(x + w * .5 - mx) - r * .75) / (r * 2.4)));
          const h = round(12 + r * (.22 + .47 * reach + rand() * (.48 + .86 * reach)));
          if (depth !== 2 || reach > .25) tower(x, w, h + 3 * depth, depth);
          x += w + pin(4 + depth * 5);
        }
      }
      // Commuter line, bridges and supports.
      const span = 28;
      for (let x = -10; x < W; x += span) {
        for (let u = 0; u < span; u++) {
          const f = Math.max(0, 1 - ((u - span / 2) / (span * .44)) ** 2);
          const len = f ? 14 - round(Math.sqrt(f) * 10) : sea - track;
          bar(x + u, track, 1, len, hex(deep));
          bar(x + u, track + len - 1, 1, 1, stone, .8);
        }
        bar(x + 2, track + 3, 1, sea - track - 3, stone, .7);
        bar(x, track + 2, 2, 1, warm);
      }
      bar(0, track, W, 1, mist, .83);
      bar(0, track + 1, W, 2, ink, .84);
      wash(track + 3, sea - track - 3, [[0, mist + '00'], [1, mist + 'ab']]);
      // Near towers jut out of the haze. The dock side has staggered roofs,
      // equipment lifts and backlit enamel signs visible from the ferry.
      const bank = round(Math.min(W * .21,r * 2.14));
      const fuchsia=hex(accent), echo=hex(mix(tide,0x6274a2,.48));
      function highRise(x,w,h,side,style,color) {
        const y=sea-h, bevel=round(w*.24), edge=side ? x : x+w-1;
        const dark=hex(mix(deep,0x03091b,.59)), wall=hex(mix(deep,tide,.20));
        const bright=hex(mix(tide,rock,.55));
        const u=side ? edge : edge-bevel, wing=side?x+bevel:x;
        const mid=round(wing+(w-bevel)*.5);
        // Setback equipment floors and twin aerials.
        if(style===1){
          bar(x+2,y-w*.32,w-4,w*.37,dark);
          bar(x+5,y-w*.45,w-10,w*.17,wall);
          bar(x+2,y-w*.32,w-4,1,color,.7);
          bar(x+2,y-w*.22,w-4,1,color,.4);
        }else{
          bar(mid-w*.19,y-w*.34,w*.38,w*.36,wall);
          bar(mid-w*.18,y-w*.30,w*.34,w*.32,dark);
          bar(mid-w*.18,y-w*.24,w*.34,1,color,.62);
        }
        for(let j=0;j<2;j++){
          const v=y-w*(.58+j*.18), m=mid+(j===0?-.12:.08)*w;
          bar(m,v,1,y-v-w*.34,dark);
          lights.push([m,v,j+.8,color]);
        }
        bar(x,y,w,h,dark);
        bar(wing,y,w-bevel,h,hex(deep));
        bar(u,y,bevel,h,wall);
        bar(edge,y,1,h,echo,.68);
        bar(x,y,w,1,bright,.81);
        const step=Math.max(4,round(w*.145));
        for(let v=y+step;v<sea;v+=step) {
          bar(wing,v-1,w-bevel,step*.77,dark,.85);
          bar(u,v,bevel,step*.42,dark,.62);
          bar(u+1,v,bevel-2,1,mist,rand()*.61);
          const continuous=(style===1 && v<y+h*.27) || (style===2 && v>sea-h*.33);
          if(continuous)bar(wing+2,v,w-bevel-4,step*.46,color,.54*rand()+.18);
          else for(let k=wing+2;k<wing+w-bevel-2;k+=step) {
            if(rand()<.29)continue;
            bar(k,v,step*.61,step*.38,rand()<.23?warm:mist,rand()*.58+.07);
          }
        }
        if(style===2){
          const m=mid+round(w*.18);
          bar(m-3,y+4,6,h-5,ink);
          bar(m-1,y+4,2,h*.43,color,.84);
          for(let i=0;i<3;i++)bar(m-1,y+7+h*.43+i*4,2,2,color,.63-i*.11);
          glow(m,y+h*.28,9,h*.41,color,.42);
        }
        if(style===1){
          bar(x-2,y+h*.28,w+4,5,dark);
          bar(x-1,y+h*.28,w+2,1,color,.94);
          glow(mid,y+h*.28,w,8,color,.24);
        }
        bar(x-1,y+1,w+2,3,dark);
        bar(x,y+1,w,1,color,.72);
        bar(x-2,sea-6,w+3,6,ink);
        bar(x-1,sea-6,w,1,color,.94);
        for(let i=x;i<x+w;i+=5)bar(i,sea-4,3,2,warm,rand()*.53);
      }
      for(let side=0;side<2;side++){
        const dx=round(bank*.435),col=side?fuchsia:rail;
        const backW=round(dx*.81),frontW=bank-dx+4;
        const h=round(Math.min(r*2.36,sea*.43));
        const small=side&&W-bank<mx+1.33*r;
        const pos=(x,w)=>side?W-x-w:x;
        highRise(pos(bank-backW,backW),backW,round(h*(small?.43:side?.89:.68)),side,0,col);
        highRise(pos(dx*.68,dx*.94),dx*.94,round(h*(side?.84:1.12)),side,side?2:1,col);
        highRise(pos(-3,frontW),frontW,round(h*(side?1.22:.86)),side,side?1:2,col);
        shore[side]=bank;
        // Two pixel neon mascots overhanging the canals.
        const m=side?W-dx:dx, n=round(sea-h*(side?.51:.42));
        const scale=Math.max(1,Math.min(3,round(r/22)));
        const w=15*scale, len=19*scale;
        bar(m-w/2-1,n-len/2-1,w+2,len+2,ink);
        bar(m-w/2,n-len/2,w,len,col,.68);
        bar(m-w/2+1,n-len/2+1,w-2,len-2,ink);
        for(let v=-5;v<=5;v++){
          for(let u=-5;u<=5;u++){
            const on=side ? (u*u+v*v<=25&&(u-2)**2+(v+2)**2>21) :
              ((Math.abs(v)<=3&&Math.abs(u)<=5&&!(Math.abs(u)===5&&Math.abs(v)===3)
                &&!(Math.abs(u)===2&&v>=-1&&v<=0)&&!(v===2&&!u)) ||
               (v<=-3&&Math.abs(u)>=-v-1&&Math.abs(u)<=4));
            if(on)bar(m+(u-.5)*scale,n+(v-1.5)*scale,scale,scale,col,.96);
          }
        }
        for(let j=-1;j<=1;j++)bar(m+(j*3-1)*scale,n+6*scale,2*scale,scale,warm,.86);
        glow(m,n,w*1.47,len,col,.30);
        glow(m,sea,w*1.47,len*.69,col,.24);
      }
      // A second haze stratum separates the distant glass from the shore.
      glow(W*.43,track-10,W*.24,26,mist,.16);
      wash(0, my - r * .74, [[0, ink], [.67, ink + 'ca'], [1, ink + '00']]);
      // Reflections are strongest at the horizon, where the moon touches the tide.
      wash(sea, H - sea, [[0, hex(mix(tide, rock, .52))], [.095, hex(mix(deep, tide, .24))],
        [.39, hex(mix(deep, 0x060d26, .32))], [.75, hex(mix(deep, 0x030a1c, .59))], [1, ink]]);
      glow(mx, sea, r * 3, r * 2.4, mist, .39);
      for (let v = 0; v < 35; v++) {
        const fade = .67 * (1 - v / 35) ** 2;
        const offset = round(Math.sin(v * 2.4) * 2 + Math.cos(v * .5) * 3);
        bar(0, sea + v, shore[0] + offset, 1, ink, fade);
        bar(W - shore[1] + offset, sea + v, shore[1] + 6, 1, ink, fade);
      }
      for (let k = 0; k < W * 2.9; k++) {
        const v = rand() ** 2 * (H - sea), u = rand() * W;
        const d = v / (H - sea);
        bar(u, sea + v, 1 + pin(6 + 18 * d), 1, k % 3 ? ink : mist, (.21 - .14 * d) * rand());
      }
      for (let j = 0; j < W * .22; j++) {
        const u = pin(W), color = (j % 4 ? rail : warm);
        if (Math.abs(mx - u) < r) continue;
        for (let v = 0; v < 46; v += 2) {
          bar(u + pin(7) - 3, sea + v, 1 + pin(6), 1, color, (.22 - v * .004) * rand());
        }
      }
      for (let j = 0; j < W * .3; j++) {
        const v = .5 * H * rand() ** 2;
        streaks.push([pin(W), sea + v, 2 + pin(9), rand() * tau, rand() * .11]);
      }
    }

    // The basin and its hard-surface kit are projected once. Geometry shares
    // the tabletop pitch so the lamp bases sit on the same water plane.
    const U = wide ? H / 12 : Math.min(W / 7.6,H / 15.8);
    const jet = mix(deep,0x080d21,.72), steel = mix(deep, rock, .48);
    const basalt = mix(deep,rock,.28), rim = mix(rock,0xeeeeff,.18);
    const brass = mix(0xef9f58,rock,.30);
    const pulse=[], eyes=[], halos=[], rain=[], keepers=[];
    function poly(points,fill,opacity=1) {
      g.globalAlpha=opacity;
      g.beginPath();
      g.moveTo(...points[0]);
      for(let i=1;i<points.length;i++) g.lineTo(...points[i]);
      g.closePath();g.fillStyle=fill;g.fill();
    }
    // Light reflected by the windows and rain breaking up the surface.
    function reflection(x,y,color,len,width) {
      glow(x,y+len*.37,width*1.58,len*.83,color,.16);
      glow(x,y+len*.19,width*.78,len*.53,color,.22);
      for(let k=0;k<108;k++) {
        const phase=rand(), u=x+(rand()-.5)*width*(1+phase), v=y+phase*len;
        const kx=width*(.04+rand()*.63);
        bar(u-kx*.5,v,kx,H*.0019,color,.06+.23*(1-phase));
        if(k%7===0)streaks.push([u,v,kx,rand()*tau,.13,color]);
      }
    }
    if(wide){
      const surface = mix(deep,tide,.12);
      wash(0,H,[[0,ink],[.18,hex(surface)],[.5,hex(mix(deep,0x0c3545,.13))],[.92,ink],[1,ink]]);
      glow(W*.54,H*.17,H*.4,H*.52,mist,.21);
      glow(W*.44,H*.58,H*.46,H*.41,rail,.045);
      for(const side of [-1,1]){
        for(let k=0;k<3;k++) {
          const x=W*.5+side*(pool*U-U*(.33+k*.48));
          const y=H*(k*.25+.09+rand()*.09);
          reflection(x,y,(side>0)!==(k%2===0)?hex(accent):rail,U*(1.68+rand()*1.81),U*(.58+rand()*.81));
        }
      }
      reflection(W*.55,H*.055,mist,H*.51,U*1.8);
    }
    if(!wide) {
      // Lit poster flanks, carried down into the reflected quay.
      for(const sign of [-1,1]){
        const col=sign<0?rail:hex(accent);
        const x=sign<0?W*.10:W*.90;
        glow(x,sea-r*.47,W*.18,r*1.6,col,.20);
        reflection(x,sea+1,col,U*2.13,U*1.1);
        const y=H*.64;
        reflection(x-sign*.025*W,y,col,U*1.77,U*1.18);
      }
    }
    const waterline = wide ? 0:sea;
    for(let i=0;i<210;i++){
      const x=rand()*W,y=waterline+rand()*(H-waterline);
      const n=2+pin(9);
      for(let k=0;k<n;k++){
        const dx=U*rand()*.4;
        bar(x+dx,y+pin(11),U*(rand()*.28+.06),1,k%2?stone:ink,rand()*.19);
      }
    }
    for(let k=0;k<24;k++) {
      const x=rand()*W,y=waterline+(H-waterline)*rand();
      g.globalAlpha=.055;
      g.strokeStyle=mist;
      g.lineWidth=U*.02;g.beginPath();
      for(let j=0;j<18;j++) {
        const u=x+U*j*.18,v=y+U*(Math.sin(j*.47)*.129+Math.cos(j*.68)*.074);
        if(!j)g.moveTo(u,v);else g.lineTo(u,v);
      }
      g.stroke();
    }
    for(let i=0;i<38;i++){
      const x=pin(W),y=waterline+rand()*(H-waterline);
      const dy=(y-H*.5-.155*(x-W*.5))/.801/U;
      const dx=(x-W*.5)/U+dy*.20;
      if(wide ? Math.abs(dx)<pool-.98&&Math.abs(dy)<5.4 : x>.14*W&&x<.86*W)
        ripples.push([x,y,rand(),.18+rand()*.32]);
    }
    if([0,1,4,5,8].includes(zone)){
      for(let i=0;i<(wide?68:31);i++) rain.push([pin(W),pin(H),rand(),rand()*.24+.16]);
    }

    let ox=W*.5,oy=H*.5;
    function project(x,y,z) {return [ox+U*(x-.20*y),oy+U*(.155*x+.77*y-z*.65)];}
    function cap(x,y,z,w,d,color,a=1) {
      const l=x-w/2,r=x+w/2,b=y+d/2,f=y-d/2;
      poly([project(l,f,z),project(r,f,z),project(r,b,z),project(l,b,z)],color,a);
    }
    function block(x,y,z,w,d,h,color,bright=false) {
      const l=x-w/2,r=x+w/2,b=y+d/2,f=y-d/2;
      const a=project(l,f,z+h),p=project(r,f,z+h),q=project(r,b,z+h),u=project(l,b,z+h);
      const surface=(t)=>hex(mix(color,jet,t));
      const side=surface(bright ? .26 : .65),front=surface(bright ? .10 : .44);
      poly([p,q,project(r,b,z),project(r,f,z)],side);
      poly([u,q,project(r,b,z),project(l,b,z)],front);
      let topColor=hex(color);
      if(w>.5&&d>.25) {
        topColor=g.createLinearGradient(...p,...u);
        topColor.addColorStop(0,hex(mix(color,rim,.14)));
        topColor.addColorStop(1,surface(.13));
      }
      poly([a,p,q,u],topColor);
      if(w>.28&&d>.17&&h>.06) {
        const hi=hex(mix(color,0xe4efff,.32));
        cap(x,f+.01,z+h,w,.018,hi,.80);
        cap(x,b-.01,z+h,w,.02,hi,.44);
        cap(r-.008,y,z+h,.016,d,hi,.58);
      }
    }
    function base(x,y,z,w,d,h,color) {
      cap(x-.055,y+.12+h*.12,z,w+.19,d+.21+h*.23,ink,.30);
      cap(x-.02,y+.09,z,w+.07,d+.09,ink,.44);
      block(x,y,z,w,d,h,color);
    }
    function light(x,y,z,col,scale) {
      const [u,v]=project(x,y,z);
      halos.push([u,v,scale*U,hex(col)]);
    }
    function vent(x,y,z,w,d) {
      cap(x,y,z,w+.05,d+.045,hex(rock),.47);
      cap(x,y,z,w,d,ink);
      const n=Math.max(3,round(d/.115));
      for(let k=0;k<n;k++)cap(x,y-d*.5+d*(k+.5)/n,z,w-.04,d*.45/n,hex(steel),.66);
    }
    function strip(x,y,z,w,d,col) {
      cap(x,y,z,w+.04,d+.055,ink);
      cap(x,y,z,w,d,hex(col));
      light(x,y,z,col,.3);
    }
    function lamp(x,y,z) {
      base(x,y,z,.39,.39,.12,basalt);
      block(x,y,z+.12,.326,.326,.095,brass);
      block(x,y,z+.215,.295,.295,.19,0xffbe5a,true);
      for(const sign of [-1,1])block(x+sign*.13,y+.13,z+.215,.035,.06,.195,brass);
      block(x,y,z+.405,.316,.316,.07,steel);
      block(x,y,z+.475,.21,.21,.074,0xffd586,true);
      cap(x,y,z+.55,.16,.16,'#fff9d2');
      const [u,v]=project(x,y,z+.51);
      pulse.push([u,v,pearl,1.1]);
      light(x,y,z+.43,0xffce7d,.82);
    }
    function bush(x,y,z,size) {
      const leaf=mix(neon,steel,.39);
      cap(x,y+.02,z,size*.92,size*.76,ink,.5);
      for(let i=0;i<8;i++){
        const dx=(rand()-.5)*size,dy=(rand()-.5)*size;
        const h=(.16+rand()*.29)*size;
        block(x+dx,y+dy,z,size*.3,size*.25,h,mix(leaf,steel,rand()*.84));
        if(i%3===0)block(x+dx,y+dy,z+h,.079,.079,.088,i===0?0xffd887:0xc2f2ec);
      }
    }
    function stair(x,y,z,side) {
      for(let i=0;i<7;i++){
        const j=side===1?6-i:i;
        const u=x+side*(.54-j*.18),h=.09+(6-j)*.076;
        block(u,y,z,.185,1.18,h,mix(rock,steel,.46+.02*j));
        cap(u-side*.06,y,z+h,.026,1.11,ink,.68);
        for(const v of [-.48,.48])cap(u,y+v,z+h,.085,.13,rail,.60);
      }
      for(const v of [-.64,.64]){
        block(x,y+v,z,1.26,.081,.199,basalt);
        cap(x,y+v,z+.20,1.16,.036,rail,.87);
      }
    }
    // A small wind-up harbour keeper, with blinking lens shutters.
    function keeper(x,y,z) {
      base(x,y,z,.81,.68,.20,basalt);
      block(x,y,z+.2,.61,.49,.43,0xc38247);
      block(x,y+.257,z+.27,.28,.04,.23,0xfad570);
      for(const side of [-1,1]) {
        block(x+side*.36,y+.13,z+.19,.14,.18,.36,0x396779);
        block(x+side*.36,y+.20,z+.20,.13,.16,.09,0xd7a865);
        block(x+side*.21,y+.25,z+.09,.17,.26,.17,0x428598);
      }
      if(wide) keepers.push([x,y,z]);
      else helmet(x,y,z,0);
    }
    function helmet(x,y,z,t) {
      // Counterweighted ears twitch separately when the lift settles.
      const glance=Math.sin(t*.77), breath=Math.sin(t*1.74);
      z+=.023*breath;
      x+=.027*glance;
      block(x,y,z+.58,.83,.58,.54,0x2a718b);
      block(x,y+.30,z+.67,.76,.086,.397,0x132541);
      block(x,y+.38,z+.66,.4,.09,.16,0x87aebb);
      block(x,y+.44,z+.75,.08,.07,.078,0x372c41);
      for(const side of [-1,1]){
        const perk=.073*Math.pow(Math.max(0,Math.cos(t*1.36+side*.25)),14);
        block(x+side*.33,y-.11,z+1.12,.16,.19,.15+perk,0x3b8897);
        block(x+side*.33,y-.11,z+1.27+perk,.10,.15,.06,0xedbf67);
        block(x+side*.43,y+.08,z+.81,.09,.22,.24,brass);
        cap(x+side*.306,y+.32,z+.82,.20,.025,hex(brass));
        const [u,v]=project(x+side*.185+.039*glance,y+.35,z+.89);
        eyes.push([u,v]);
      }
    }
    function beacon(x,y,z) {
      base(x,y,z,.76,.76,.16,basalt);
      block(x,y,z+.16,.55,.55,.32,steel);
      block(x,y,z+.48,.66,.66,.11,brass);
      block(x,y,z+.59,.52,.52,.37,neon,true);
      block(x,y,z+.96,.64,.64,.10,steel);
      block(x,y,z+1.06,.45,.45,.11,brass);
      block(x,y,z+1.17,.23,.23,.19,basalt);
      for(const s of [-1,1])block(x+.24*s,y+.25,z+.59,.07,.07,.37,basalt);
      cap(x,y,z+1.36,.1,.1,pearl);
      light(x,y,z+.82,neon,.84);
    }
    // The skyline beyond the seawall alternates between vents, signal
    // towers and tiered housings. Signs are drawn on their front faces.
    function towerBlock(x,y,w,d,h,col,kind=0) {
      const lens=zone%3===2?ember:neon;
      const bright=hex(col),p=y+d/2;
      const face=(u,z,width,height,color,alpha=1)=>{
        poly([project(u,p,z),project(u+width,p,z),project(u+width,p,z+height),
          project(u,p,z+height)],color,alpha);
      };
      base(x,y,0,w,d,h,kind===1?steel:basalt);
      for(let j=.17;j<h-.09;j+=.24) {
        face(x-w*.5,j-.04,w,.137,ink,.41);
        if(kind===1&&j>h*.46) {
          face(x-w*.45,j,w*.9,.09,bright,.64);
          continue;
        }
        for(let i=-w/2+.12;i<w/2-.13;i+=.17) {
          if(rand()>.55)continue;
          const hi=rand();
          face(x+i,j,.09,.068,hi>.8?warm:hi>.36?bright:mist,rand()*.58+.19);
        }
      }
      const t=h+.07;
      block(x,y,h-.11,w+.08,d+.08,.12,steel);
      block(x,y,h+.01,w-.08,d-.08,.06,basalt);
      strip(x,p-.13,t,w-.24,.04,col);
      if(kind===0){
        vent(x+.08,y-.08,t,w*.54,d*.45);
        block(x-w*.29,y-.09,t,w*.18,d*.52,.11,steel);
        for(let q=0;q<3;q++)cap(x+w*.25+q*.06,y-d*.28,t,.025,.25,hex(lens),.69);
      } else if(kind===1) {
        base(x,y-.11,t,w*.72,d*.64,.20,steel);
        block(x,y-.11,t+.20,w*.62,d*.57,.08,col,true);
        block(x,y-.11,t+.28,w*.69,d*.62,.19,basalt);
        block(x,y-.11,t+.47,w*.58,d*.53,.14,steel);
        for(let q=-1;q<=1;q++)strip(x+q*w*.14,y-.11,t+.61,w*.064,d*.27,col);
        light(x,y,t+.6,col,.86);
      } else {
        const u=x-w*.21;
        vent(x+w*.14,y-.13,t,w*.29,d*.61);
        base(u,y-.12,t,w*.29,d*.58,.27,steel);
        block(u,y-.12,t+.27,w*.27,d*.27,.13,brass);
        block(u,y-.12,t+.4,.095,.12,.74,basalt);
        for(let j=0;j<3;j++)block(u,y-.12,t+.48+j*.21,.58-j*.11,.10,.08,steel);
        block(u,y-.12,t+1.14,.081,.10,.12,col,true);
        light(u,y-.12,t+1.26,col,.5);
        if(h>1.2) {
          face(u-.16,h*.28,.32,h*.63,ink);
          face(u-.055,h*.5,.11,h*.36,bright);
          face(u-.055,h*.36,.11,.11,hex(lens));
        }
      }
      light(x,p,h-.06,col,.59);
    }
    function wall(y,near) {
      const front=near?-1:1;
      const len=pool*2+2.35;
      block(0,y,-.1,len,1.1,.22,jet);
      const count=Math.ceil(len/2.7),seg=len/count;
      for(let k=0;k<count;k++){
        const x=(k+.5)*seg-len*.5;
        const h=.32+.12*(k%3);
        block(x,y,.05,seg-.024,1,h-.05,steel);
        if(k%2===0){
          vent(x+.2,y,h,.84,.49);
          strip(x-.70,y,h,.056,.62,neon);
        }else{
          base(x,y,h,seg-.31,.73,.23,basalt);
          strip(x,y+front*.268,h+.23,seg-.54,.054,k%3?neon:ember);
        }
        for(const dx of [-1,1]) {
          block(x+dx*(seg/2-.11),y+front*.5,h-.21,.11,.24,.26,brass);
        }
      }
    }
    function moon(x,y,z){
      base(x,y,z,.73,.72,.17,basalt);
      block(x,y,z+.17,.57,.52,.083,brass);
      block(x,y,z+.253,.39,.37,.16,steel);
      for(let row=-4;row<=4;row++) {
        const half=Math.sqrt(22-row*row);
        for(let col=-4;col<=4;col++){
          if(Math.abs(col)>half||(col-2)**2+(row-2)**2<15)continue;
          block(x+col*.073,y-row*.042,z+.687+row*.055,.075,.117,.081,0xffdd73,true);
        }
      }
      light(x-.05,y,z+.68,0xffd15b,.72);
    }
    function bank(side) {
      const x=side*(pool+1);
      const localNeon=side>0?accent:neon;
      // Contact shadow along the stepped canal wall and its water-level trim.
      cap(x-side*1.10,.15,0,.88,13,ink,.31);
      cap(x-side*1.04,.15,0,.42,13,ink,.53);
      cap(x-side*1.02,.15,0,.09,13,hex(localNeon),.67);
      // Boardwalk in four raised courses with one recessed landing.
      block(x,.1,-.03,2.07,14,.22,jet);
      for(let k=-4;k<=4;k++){
        const y=k*1.49;
        const h=(k%2?.48:.31);
        block(x,y,.19,1.97,1.455,h-.19,steel);
        if(k===0){stair(x-side*.58,y,.2,side);continue;}
        if(k===-2||k===2) {
          const u=x-side*.92;
          base(u,y,h-.12,1.34,1.28,.34,steel);
          base(u,y,h+.22,1.12,1.06,.11,mix(steel,rock,.26));
          if((k<0)===(side<0)){
            if((side<0)!==(zone===3||zone===6))keeper(u,y+.048,h+.33);
            else moon(u,y,h+.33);
          } else beacon(u,y,h+.33);
          cap(u,y+.82,0,1.47,.56,ink,.35);
          bush(x+side*.24,y,h,.5);
        } else if(k%3===0) {
          vent(x-side*.35,y,h,.66,1.01);
          strip(x+side*.23,y,h,.052,1.13,localNeon);
          block(x+side*.61,y,h,.27,1.14,.13,basalt);
          block(x+side*.61,y,h+.13,.21,1.03,.082,brass);
        } else {
          base(x-side*.27,y,h,.85,1.17,.06,basalt);
          if((k<0)!==(side<0)) {
            for(const r of [-.24,.24]) {
              base(x-side*.28,y+r,h+.06,.55,.37,.17,steel);
              cap(x-side*.28,y+r,h+.23,.12,.37,hex(brass));
            }
          }else bush(x-side*.28,y,h+.06,.55);
          lamp(x-side*.81,y+.39,h);
        }
        if(k!==0){
          block(x-side*.98,y-.56,h-.11,.15,.23,.17,brass);
          if(k%2)strip(x-side*.915,y+.08,h,.037,.71,localNeon);
        }
      }
      for(let k=-4;k<=4;k++) {
        const y=k*2.2+(side<0?.91:-.37),x2=x+side*(1.54+rand()*.4);
        const kind=(k+6+side+zone)%3;
        towerBlock(x2,y,1.14+rand()*.56,1.77+rand()*.34,.80+rand()*2.43,k%3?localNeon:ember,kind);
        if(W/H>1.64) towerBlock(x2+side*1.95,y+.3,1.7,1.96,1.54+rand()*1.91,k%3?ember:localNeon,(kind+1)%3);
      }
    }
    if(wide) {
      // The outer rows extend offscreen. Keep the canal open at the centre.
      cap(0,-5.32,0,pool*2+1,1.23,ink,.27);
      cap(0,-5.54,0,pool*2+1,.85,ink,.26);
      wall(-6.26,false);
      for(const side of [-1,1]){
        for(const y of [-4.53,3.7]) {
          const x=side*(pool-.62);
          const [u,v]=project(x,y,0);
          glow(u,v+U*.29,U*.36,U*.49,ink,.72);
          base(x,y,0,.52,.52,.33,steel);
          lamp(x,y,.33);
        }
        bank(side);
      }
      wall(6.51,true);
      // Taller service blocks are cropped by the near bank. Their irregular
      // silhouettes keep the harbour from reading like another game grid.
      for(const side of [-1,1]){
        for(let k=0;k<4;k++){
          const x=side*(pool-1.32*k+.27),y=8.1+rand()*.54;
          const color=k%3===1?accent:neon;
          towerBlock(x,y,1.28,1.78,1.29+rand()*1.62,color,(k+side+3+zone)%3);
        }
      }
    }else{
      // A near and far berth frame the long phone screen. Their origins are
      // independent so the skyline and the board keep their own clearances.
      for(const side of [-1,1]){
        ox=side<0?0:W;
        oy=sea+U*(side<0?.65:1.04);
        reflection(ox-side*U*.77,oy,warm,U*1.8,U*.54);
        block(0,0,-.1,2.1,.56,.21,basalt);
        block(0,0,.11,2.02,.49,.1,steel);
        lamp(-side*.79,0,.21);
        bush(-side*.15,0,.21,.52);
        ox=side<0?-.011*W:W*1.011;
        oy=H*(side<0?.827:.805);
        block(0,.8,-.1,2.67,3.84,.41,basalt);
        block(-side*.37,.13,.26,1.74,1.98,.19,steel);
        base(-side*.6,-.14,.45,1.09,1.13,.15,mix(steel,rock,.2));
        if(side<0)keeper(.68,-.16,.6);
        else beacon(-.6,-.16,.6);
        lamp(-side*.94,.88,.45);
        towerBlock(-side*.48,2.1,1.55,1.56,1.14,neon);
      }
    }
    g.globalAlpha=1;
    for(const [x,y,spread,color] of halos){
      glow(x,y,spread,spread*.87,color,.24);
      glow(x,y,spread*.58,spread*.47,color,.31);
    }
    // A gentle film wash keeps the high-contrast game pieces dominant.
    if(wide) {
      wash(0,H,[[0,ink+'bc'],[.2,ink+'24'],[.57,ink+'08'],[.75,ink+'27'],[1,ink+'b7']]);
      glow(W*.5,H*.91,W*.33,H*.25,ink,.9);
      glow(W*.5,H*.072,W*.21,H*.14,ink,.82);
    } else {
      wash(H*.61,H*.39,[[0,ink+'00'],[.38,ink+'49'],[.7,ink+'89'],[1,ink+'ce']]);
    }
    g.globalAlpha=1;
    // Reversible maintenance launches. Both hulls stay between the real
    // board edge and the projected dock, including the lip of the stairs.
    function launch(side,t) {
      const phase=t*(side<0?.49:.41)+(side<0?-.30:1.56);
      const along=1.00-.68*Math.cos(phase), speed=Math.sin(phase);
      const y=-side*along, clear=pool-berth+.2*along;
      const x=side*(pool-Math.min(.76,.61*clear));
      const z=.034+.016*Math.sin(t*2.57+side);
      const [u,v]=project(x,y,0);
      const col=side<0?0xffb660:0x76dded;
      // The returning wake can reach the stairs before the hull. Trim
      // its last glints to the water strip when the safe area is narrow.
      const edge=W*.5+side*(berth*U+2.5);
      g.save();
      g.beginPath();
      g.rect(side<0?0:edge,0,side<0?edge:W-edge,H);
      g.clip();
      glow(u,v+.08*U,.29*U,.48*U,ink,.95);
      for(let i=0;i<12;i++) {
        const a=(i+(t*2)%1)/12;
        const v=y+side*Math.sign(speed)*(.27+a*.57);
        const dx=.108+.114*a+.023*Math.sin(a*17+t*3);
        const strength=.67*(1-a)*Math.abs(speed);
        for(const s of [-1,1])cap(x+s*dx,v,0,.061,.042,mist,strength);
        cap(x,v,0,.103,.021,mist,strength*.72);
      }
      block(x,y,z,.307,.63,.089,jet);
      block(x,y,z+.089,.291,.63,.028,steel);
      for(const sign of [-1,1]) {
        block(x,y+sign*.334,z,.211,.08,.101,basalt);
        cap(x,y+sign*.334,z+.101,.117,.044,hex(col));
        block(x+sign*.142,y,z+.084,.029,.56,.071,brass);
        cap(x+sign*.142,y,z+.155,.026,.29,mist);
      }
      block(x,y,z+.117,.196,.365,.083,0x296986);
      block(x,y,z+.20,.209,.233,.036,col);
      cap(x,y-.044,z+.236,.13,.044,pearl,.88);
      const [lampX,lampY]=project(x,y+.3,z+.103);
      glow(lampX,lampY,U*.16,U*.19,hex(col),.45);
      g.restore();
    }
    // Static layers remain at the logical pixel resolution, even on 4K displays.
    const fg = frame.getContext('2d');
    function paint(t,hideBoats) {
      g = fg;
      g.globalAlpha = 1;
      g.drawImage(backdrop, 0, 0);
      if(!wide) {
        for (const [x,y,phase,color] of lights) {
          const a=.39+.47*Math.cos(phase+t*2.4);
          bar(x-1,y-1,2,2,color,a);
        }
        for (const [x, y, a] of stars) {
          const k = (1 + Math.sin(a + t * .87)) * .5;
          bar(x, y, 1, 1, pearl, .15 + k * .7);
          if (k > .91) {
            bar(x - 1, y, 3, 1, mist, (k - .91) * 4);
            bar(x, y - 1, 1, 3, mist, (k - .91) * 4);
          }
        }
        for (let i = 0; i < 3; i++) {
          const a = (Math.floor(t) - i) * tau / 60;
          bar(mx + Math.sin(a) * (r + 8), my - Math.cos(a) * (r + 8), 2, 2, warm, 1 - i * .22);
        }
        const a = t * .08 + .77;
        for (const side of [-1, 1]) {
          const u = mx + side * Math.cos(a) * (r + 5), v = my + side * Math.sin(a) * (r + 5);
          bar(u - 2, v - 1, 5, 3, ink); bar(u - 1, v - 1, 3, 1, pearl);
        }
        const length = W - shore[0] - shore[1];
        const shift = (t * 16 + length * .37) % (length + 120);
        const nose = shore[0] + shift;
        if (length > 0 && shift < length + 58) {
          g.save();
          g.beginPath();
          g.rect(shore[0], track - 8, length, 10);
          g.clip();
          glow(nose, track - 1, 10, 6, warm, .49);
          for (let i = 0; i < 3; i++) {
            const x = nose - 18 - 19 * i;
            bar(x, track - 4, 18, 4, ink);
            bar(x, track - 5, 18, 1, stone);
            for (let k = 0; k < 4; k++) bar(x + 2 + k * 4, track - 3, 2, 1, warm, .92);
            if (!i) bar(nose - 1, track - 2, 2, 1, pearl);
          }
          g.restore();
        }
      }
      for (const [x, y, w, offset, intensity, color] of streaks) {
        const s = Math.sin(t * 1.4 + offset);
        bar(x + s * 3, y, w, 1, color||mist, intensity * (1 + s));
      }
      if(!wide) for (let i = 0; i < r * 2; i++) {
        const f = i / (2 * r), vert = i + sea;
        const sway = Math.sin(t * 1.2 + i * .43) + Math.sin(i * 2 - t) * .7;
        const x = mx + sway * (5 + 16 * f);
        const w = (1 - f) * (r * .6 + 7 * Math.sin(i * 46 + t));
        const power = (1 - f) ** 2;
        bar(x - w, vert, 2 * w, 1, mist, power * .55);
        if (i % 3) bar(x - w * .5, vert, w * .83, 1, pearl, power * (.36 + sway * .11));
      }
      for(const [u,v,col,amp] of pulse) {
        const strength=.57+.29*Math.sin(t*1.53+u)+.14*Math.cos(t*3.11+v);
        glow(u,v,U*.44,U*.44,col,strength*.22*amp);
        bar(u-U*.24,v,U*.48,1,col,.39*strength);
      }
      if(wide) {
        eyes.length=0;
        for(const [x,y,z] of keepers) helmet(x,y,z,t);
        if(!hideBoats && pool-berth>.56) {
          launch(-1,t);
          if(W/H>1.52) launch(1,t);
        }
      }
      for(const [u,v] of eyes) {
        const blink=t%5.7>5.53;
        bar(u-U*.041,v-U*(blink?0:.055),U*.082,U*(blink?.025:.13),warm);
        glow(u,v,U*.15,U*.15,warm,blink?.05:.25);
      }
      for(const [x,y,offset,rate] of ripples) {
        const age=(offset+rate*t)%1;
        const r=(.036+age*.34)*U;
        g.globalAlpha=.119*Math.sin(Math.PI*age);
        g.strokeStyle=mist;g.lineWidth=Math.max(1,U*.017);
        g.beginPath();g.ellipse(x,y,r,r*.72,0,0,tau);g.stroke();
      }
      if(rain.length) {
        g.globalAlpha=.16;
        g.lineWidth=Math.max(1,U*.014);
        g.strokeStyle=mist;
        g.beginPath();
        for(const [x,y,phase,rate] of rain){
          const v=(y+t*rate*H)%H, u=(W+x-.21*v)%W;
          if(wide ? v<H*.1||v>H*.9 : v<sea)continue;
          const len=U*(.085+phase*.25);
          g.moveTo(u,v);g.lineTo(u-.21*len,v+len);
        }
        g.stroke();
      }
      g.globalAlpha = 1;
    }
    return { W, H, zone, inset, pool, berth, frame, paint, tick: -1 };
  }

  let scene;
  function draw(ctx, w, h, t, island, still, top=0, area=null, hideBoats=false) {
    if (!(w > 0 && h > 0)) return;
    const scale = Math.max(w / 1560, h / 940, .5);
    const W = Math.max(1, round(w / scale)), H = Math.max(1, round(h / scale));
    const zone = inks[island] ? island : 0;
    const inset=round(top/scale);
    const half=area?area.w/scale*.5:W*.34;
    const shift=Number.isFinite(area?.x)?Math.abs((area.x+area.w*.5)/scale-W*.5):0;
    const berth=W<=H*1.08?0:(half+shift)/(H/12);
    const pool = berth?Math.min(W*.42,Math.max(W*.34,half+shift+H*.053))/(H/12):0;
    if (!scene || scene.W !== W || scene.H !== H || scene.zone !== zone ||
        scene.inset!==inset || scene.pool!==pool || scene.berth!==berth)
      scene = build(W, H, zone, inset, pool, berth);
    const tick = still ? 0 : Math.floor((t || 0) * 16);
    if (tick !== scene.tick || scene.hideBoats!==hideBoats) {
      scene.paint(tick / 16,hideBoats);
      scene.tick = tick;
      scene.hideBoats=hideBoats;
    }
    ctx.save();
    ctx.imageSmoothingEnabled = true;
    ctx.drawImage(scene.frame, 0, 0, w, h);
    ctx.restore();
  }
  globalThis.Harbour = { draw };
})();
