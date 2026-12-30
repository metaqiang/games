// Poses baked from the desktop GLB, using the original porcelain coat.
// Keep the paws on one common anchor so a new pose never shifts a tile.
(() => {
  'use strict';
  const atlas = new Image();
  const cell = 192, size = 1.445;
  const ready = new Promise(resolve => {
    atlas.onerror = () => resolve(false);
    atlas.onload = () => resolve(atlas.naturalWidth===cell*16 && atlas.naturalHeight===cell*8);
    atlas.src = './art/sprout.webp';
  });
  function draw(ctx, {time=0,walk=0,win=false,face='D',still=false,push=false,stride=0,winTime}) {
    if (atlas.naturalWidth!==cell*16 || atlas.naturalHeight!==cell*8) return false;
    let frame=0, bounce=0;
    if (win) {
      const beat=still ? .74 : Math.max(0,Math.min(1,winTime??(time%1)));
      frame=112+Math.round(beat*15);
      if (!still) bounce=.175*Math.sin(Math.PI*Math.max(0,(beat-.47)/.53));
    } else if (!still && walk>0 && walk<1) {
      const dir=Math.max(0,'URDL'.indexOf(face));
      const start=push ? 88+dir*6 : 40+dir*12+(stride&1)*6;
      frame=start+Math.floor(6*walk);
    } else if (!still) {
      const phase=Math.floor(time*12)%112;
      frame=phase<96 ? phase%24 : 24+phase-96;
    }
    ctx.save();
    ctx.imageSmoothingEnabled=true;
    ctx.drawImage(atlas,(frame%16)*cell,Math.floor(frame/16)*cell,cell,cell,
      -size/2,-size/2-.343-bounce,size,size);
    ctx.restore();
    return true;
  }
  globalThis.Sprout=Object.freeze({draw,ready});
})();
