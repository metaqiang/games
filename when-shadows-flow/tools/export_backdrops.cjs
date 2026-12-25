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
function section(begin,end){
  const a=src.indexOf(begin),b=src.indexOf(end,a);
  assert(a>=0&&b>a,'Source marker changed: '+begin);return src.slice(a,b)
}
const make=vm.runInNewContext([
  'const TAU=2*Math.PI,{sin,cos}=Math,clamp=(n,a=0,b=1)=>Math.max(a,Math.min(b,n));',
  section('function tint(a,b,t)','function washAt('),
  section('const azimuth=','function backdrop('),
  'carveCave'
].join('\n'),{document:{createElement:()=>createCanvas(1,1)}},{timeout:10000});
const w=480,h=270;
const dest = values.out ? path.resolve(values.out) : fs.mkdtempSync(path.join(os.tmpdir(),'legacy-backdrops-'));
if (values.out) fs.mkdirSync(dest,{mode:0o700});
console.log('Artifacts:',dest);
const metadata=[];
let bytes=0;
const fixed=n=>typeof n==='number'?Math.round(n*1000)/1000:n;
// One trim-packed sheet per island. Keep the distant, middle, and near
// planes independent so no transition needs a captured game screenshot.
for(let island=0;island<10;island++){
  const id=island*8,scene=make(id,w,h,true);
  const {floor,period,bleed,edge,pal,droplets,mirrors}=scene;
  const meta={floor,period,bleed,edge,pal,droplets,mirrors,boxes:{},sides:[]};
  const pieces=[];
  function add(key,img){
    pieces.push({key,img});
  }
  add('sky',scene.art);add('quiet',make(id,w,h,false).art);
  add('ridge',scene.ridge);
  for(const [i,band] of scene.aurora.entries())add('band'+i,band);
  for(const [col,img] of Object.entries(scene.glints))add(col,img);
  for(const [i,{side,shore,frame,lamps,flora,falls}] of scene.layers.entries()){
    add('shore'+i,shore);add('frame'+i,frame);
    meta.sides.push({side,lamps,flora,falls})
  }
  // Shelf-packing by height, 1px gutters avoid cross-sprite reads.
  pieces.sort((a,b)=>b.img.height-a.img.height);
  const width=1152;let x=1,y=1,row=0;
  for(const {key,img} of pieces){
    if(x+img.width+1>width){x=1;y+=row+2;row=0}
    meta.boxes[key]=[x,y,img.width,img.height];x+=img.width+2;row=Math.max(row,img.height)
  }
  const atlas=createCanvas(width,y+row+1),c=atlas.getContext('2d');
  for(const {key,img} of pieces)c.drawImage(img,...meta.boxes[key]);
  const png=atlas.toBuffer('image/png');bytes+=png.length;
  fs.writeFileSync(path.join(dest,'cave_'+String(island).padStart(2,'0')+'.png'),png);
  metadata.push(meta)
}
// Native Resource metadata keeps the layer data available in exported PCKs.
const payload=JSON.stringify(metadata,(_,v)=>fixed(v));
fs.writeFileSync(path.join(dest,'layers.tres'),'[gd_resource type="Resource" format=3]\n\n[resource]\nmetadata/layers = '+payload+'\n');
console.log('Backdrops:',metadata.length,'atlases + layout,',bytes+Buffer.byteLength(payload),'bytes')
