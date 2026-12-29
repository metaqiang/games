'use strict';
// Rasterise the commands emitted by KeeperStory, including its font fallback.
// Keep at most one movie frame and the six-thumbnail sheet in memory.
const path = require('node:path'), os = require('node:os');
const {createCanvas, GlobalFonts} = require(require.resolve('@napi-rs/canvas', {paths: [
  __dirname, path.join(os.homedir(), '.cache/codex-runtimes/codex-primary-runtime/dependencies/node')
]}));
const fs = require('node:fs'), readline = require('node:readline'), {once} = require('node:events');
if (!GlobalFonts.registerFromPath('game/assets/fonts/ark_pixel_12px_zh_cn.ttf','Ark')) throw new Error('Ark missing');
const font = fs.readFileSync('game/scripts/ui/pixel_fallback.gd','utf8');
const glyphs = {};
for(const [,key,rows] of font.matchAll(/"([^"]+)": \[([^\]]+)\]/g)) glyphs[key] = rows.split(',').map(x=>parseInt(x,16));
const w=1280, h=720, mode=process.argv[2];
let canvas=createCanvas(w,h), ctx=canvas.getContext('2d');
const sheet = createCanvas(w, 1080), stills = [53, 163, 277, 399, 518, 646];
const grid = sheet.getContext('2d');
function words([cx,y,line,px,ink]){
 ctx.fillStyle='#'+ink;
 ctx.font=px+'px Ark';
 ctx.textAlign='left';ctx.textBaseline='alphabetic';
 const chars=Array.from(line);
 const widths=chars.map(ch=>glyphs[ch]?px:ctx.measureText(ch).width);
 let x=Math.round(cx-widths.reduce((a,b)=>a+b,0)/2), d=px/12;
 for(let i=0;i<chars.length;i++) {
  const ch=chars[i];
  if(glyphs[ch]) glyphs[ch].forEach((row,j)=>{for(let col=0;col<11;col++)if((row>>(10-col))&1)ctx.fillRect(x+d*col,y-10*d+d*j,d,d)});
  else ctx.fillText(ch,Math.round(x),y);
  x+=widths[i];
 }
}
(async function(){
 const stream=readline.createInterface({input:fs.createReadStream('game/frames.jsonl')});
 let k=0, still=0;
 for await(const ln of stream){
  const rec=JSON.parse(ln);
  if(!rec.rects.length || rec.frame!==k)throw new Error('invalid frame '+rec.frame);
  ctx.fillStyle='#09132d';ctx.fillRect(0,0,w,h);
  for(const [x,y,a,b,ink,stroke] of rec.rects){
   if(stroke){ctx.strokeStyle='#'+ink;ctx.lineWidth=stroke;ctx.strokeRect(x,y,a,b)}
   else {ctx.fillStyle='#'+ink;ctx.fillRect(x,y,a,b)}
  }
  rec.words.forEach(words);
  if(rec.fade<1){ctx.globalAlpha=1-rec.fade;ctx.fillStyle='#080f20';ctx.fillRect(0,0,w,h);ctx.globalAlpha=1}
  if (rec.frame === stills[still]) {
   if (rec.page !== still) throw new Error('Wrong shot for thumbnail ' + still);
   grid.drawImage(canvas, (still%2)*640, Math.floor(still/2)*360, 640, 360);
   still++;
  }
  if (mode === 'movie') {
   const rgba = Buffer.from(ctx.getImageData(0, 0, w, h).data.buffer);
   if (!process.stdout.write(rgba)) await once(process.stdout, 'drain');
  }
  k++;
 }
 if (k !== 720 || still !== 6) throw new Error('Incomplete story render ' + k);
 fs.writeFileSync('prologue.png', sheet.toBuffer('image/png'));
})().catch(e=>{console.error(e);process.exitCode=1});
