#!/usr/bin/env node
'use strict';
// Optional historical comparison. Only run trusted local files.
// Run with --help for usage. Native model and panorama assets are independent.
const fs = require('node:fs'), path = require('node:path'), os = require('node:os');
const assert = require('node:assert/strict'), vm = require('node:vm');
const {values} = require('node:util').parseArgs({options:{
  html:{type:'string'},out:{type:'string'},help:{type:'boolean',short:'h'}
}});
const usage = 'Usage: node '+path.basename(__filename)+' --html <trusted-local-file.html> [--out <new-directory>]';
if (values.help) { console.log(usage); process.exit(0); }
const input = values.html;
if (!input?.trim()) { console.error(usage); process.exit(2); }
const file = path.resolve(input);
if (!/\.html?$/i.test(file) || !fs.statSync(file,{throwIfNoEntry:false})?.isFile()) {
  console.error('Expected a trusted, local HTML file: '+file);
  process.exit(2);
}
const src=fs.readFileSync(file,'utf8');
const {createCanvas} = require(require.resolve('@napi-rs/canvas',{paths:[
  path.resolve(path.dirname(process.execPath),'..'),__dirname,process.cwd(),
  path.join(os.homedir(),'.cache/codex-runtimes/codex-primary-runtime/dependencies/node')
]}));
const start=src.indexOf('function springBud('),end=src.indexOf('// Sliding and shattering',start);
assert(start>=0&&end>start,'Check the springBud function boundaries in the supplied HTML file');
const sprout=vm.runInNewContext(src.slice(start,end)+'\nspringBud',{}, {timeout:1000});
const azimuth=Number(src.match(/const azimuth=([.\d]+)/)?.[1]);
assert(Number.isFinite(azimuth),'Camera azimuth missing in the supplied HTML file');
const W=80,H=88,cols=16,rows=23;
const sheet=createCanvas(cols*W,rows*H),ctx=sheet.getContext('2d');
function frame(col,row,clock,opts){
  ctx.save();
  ctx.translate(col*W,row*H);
  ctx.beginPath();
  ctx.rect(0,0,W,H);
  ctx.clip();
  ctx.translate(W/2,76);
  sprout(ctx,2,clock,opts);
  ctx.restore();
}
for(let col=0;col<cols;col++){
  const fraction=col/cols,f=col/(cols-1);
  const t=fraction*(2*Math.PI/2.6);
  for(let side=0;side<2;side++){
    const face=1-2*side;
    frame(col,side,t,{face});
    frame(col,2+side,.06,{face});
    frame(col,21+side,.15,{face,wind:face*f});
  }
  frame(col,4,.16+fraction*(2*Math.PI/7),{win:true,face:1});
  for(let j=0;j<16;j++){
    const angle=(j%4)*Math.PI/2+azimuth;
    const px=Math.cos(angle),py=Math.sin(angle);
    frame(col,5+j,.15+f*.16,{f,px,py,face:Math.sign(px),gait:j&4?-1:1,push:j>=8});
  }
}
// Keep visible pixels clear of neighbouring frames when sampling the sheet.
const data=ctx.getImageData(0,0,sheet.width,sheet.height).data;
for(let y=0;y<sheet.height;y++) for(let x=0;x<sheet.width;x++){
  if((!((x+1)%W)||!(x%W)||!((y+1)%H)||!(y%H)) && data[(y*sheet.width+x)*4+3]>18){
    throw Error('Sprout touches the frame border at '+[x,y]);
  }
}
const dest = values.out ? path.resolve(values.out) : fs.mkdtempSync(path.join(os.tmpdir(),'legacy-sprout-'));
if (values.out) fs.mkdirSync(dest,{mode:0o700});
console.log('Artifacts:',dest);
const png=sheet.toBuffer('image/png');
fs.writeFileSync(path.join(dest,'sprout.png'),png);
console.log('Sprout atlas: '+sheet.width+'x'+sheet.height+' / '+png.length+' bytes');
