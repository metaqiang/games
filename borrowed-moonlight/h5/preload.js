// Start local requests while the rest of the scripts parse. No playback,
// timers or simulated progress. The same elements are reused during play.
(() => {
  'use strict';
  const letters=/* LETTERS */[], media=/* MEDIA */[];
  const pen=document.getElementById('brand').getContext('2d');
  pen.fillStyle='#fff';
  // Rest pose of Finbone.fish(), pixel for pixel.
  for(let x=0;x<24;x++)for(let y=0;y<24;y++){
    const edge=Math.min(y,23-y),cut=x-(edge>>1);
    if(edge>=7+x||(edge<10&&cut>=0&&cut<12&&(cut&3)>=2))continue;
    if(x>=17&&x<21&&y>=6&&y<10)continue;
    pen.fillRect(13+x,y,1,1);
  }
  let left=0;
  letters.forEach((glyph,i)=>{
    const w=i===1?2:6;
    glyph.forEach((bits,y)=>{
      for(let x=0;x<w;x++)if(bits&(1<<(w-1-x)))pen.fillRect(left+x,33+y,1,1);
    });
    left+=w+2;
  });
  globalThis.performance?.mark('finbone-start');
  const bar=document.getElementById('progress'), waits=[], audio=new Map();
  const total=media.length+5; // three images and two fonts
  let loaded=0,painted=0;
  function progress(){
    bar.style.transform='scaleX('+((loaded/total+painted)*.5)+')';
  }
  function wait(promise){
    waits.push(Promise.resolve(promise).catch(()=>{}).then(()=>{loaded++;progress();}));
  }
  function image(src){
    const img=new Image();
    img.src=src;
    if(img.decode)wait(img.decode());
    else if(img.complete===false)wait(new Promise(resolve=>{img.onload=img.onerror=resolve;}));
    else wait();
    return img;
  }
  const atlas=image('./art/sprout.webp'),kit=image('./kitten.png'),logo=image('./logo.svg');
  wait(document.fonts?.load('20px Harbor'));
  wait(document.fonts?.load('20px Moonquay'));
  // Images and text must settle independently of WebView audio policy.
  const visuals=Promise.all(waits);
  for(const path of media){
    wait(new Promise(resolve=>{
      const key=path.split('/').pop().split('.')[0];
      const player=new Audio('./'+path);
      player.preload='auto';
      audio.set(key,player);
      if(player.readyState>=4||!player.addEventListener)return resolve();
      player.addEventListener('canplaythrough',resolve,{once:true});
      player.addEventListener('error',resolve,{once:true});
      player.load();
    }));
  }
  globalThis.Warmup={
    atlas,kit,logo,audio,visuals,ready:Promise.all(waits),
    painted(fraction){painted=fraction;progress();}
  };
})();
