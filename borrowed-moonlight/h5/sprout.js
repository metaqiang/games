// Keeper poses baked from the same hooded desktop model.
// Keep the paws on one common anchor so a new pose never shifts a tile.
(() => {
  'use strict';
  const atlas = Warmup.atlas;
  const cell = 192, size = 1.66;
  // Tint the silhouette of this pose in one reusable tile, then show only
  // its top and side pixels behind the original. No atlas readback.
  let rim, last=-1, color='';
  function silhouette(ctx,x,y,frame,light){
    if(!rim){
      rim=document.createElement('canvas');
      rim.width=96;rim.height=96;
    }
    const id=light?.[3]||0;
    const tint=id>0?'#ffdb9d':id<0?'#acf5f5':'#d4ebff';
    if(last!==frame||color!==tint){
      const pen=rim.getContext('2d');
      pen.globalCompositeOperation='copy';
      pen.drawImage(atlas,(frame%16)*cell,Math.floor(frame/16)*cell,cell,cell,0,0,96,96);
      pen.globalCompositeOperation='source-in';
      pen.fillStyle=tint;pen.fillRect(0,0,96,96);
      last=frame;color=tint;
    }
    ctx.save();
    ctx.globalAlpha=.62;
    ctx.drawImage(rim,x+.012,y-.026,size,size);
    ctx.restore();
  }
  function draw(ctx, {time=0,light,walk=0,win=false,face='D',still=false,push=false,stride=0,winTime}) {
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
    silhouette(ctx,-size/2,-size/2-.419-bounce,frame,light);
    ctx.drawImage(atlas,(frame%16)*cell,Math.floor(frame/16)*cell,cell,cell,
      -size/2,-size/2-.419-bounce,size,size);
    ctx.restore();
    return true;
  }
  globalThis.Sprout=Object.freeze({draw});
})();
