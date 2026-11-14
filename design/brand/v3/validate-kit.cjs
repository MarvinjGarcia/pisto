const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
let sharp;try{sharp=require('sharp');}catch{sharp=require('C:/Users/marvi/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/sharp');}
const root=__dirname,model=JSON.parse(fs.readFileSync(path.join(root,'source/geometry.json'))),config=JSON.parse(fs.readFileSync(path.join(root,'export-config.json')));
const hash=b=>crypto.createHash('sha256').update(b).digest('hex');
function files(dir){return fs.readdirSync(dir,{withFileTypes:true}).flatMap(item=>item.isDirectory()?files(path.join(dir,item.name)):[path.join(dir,item.name)]);}
function allPoints(d){const n=d.match(/-?\d*\.?\d+/g).map(Number);return Array.from({length:n.length/2},(_,i)=>[n[i*2],n[i*2+1]]);}
(async()=>{
 const entries=[],radii=[];
 for(const file of files(root).filter(f=>!['manifest.json','qa.json'].includes(path.basename(f)))){
  const relative=path.relative(root,file).replaceAll('\\','/'),data=fs.readFileSync(file);if(!data.length)throw Error(`Empty: ${relative}`);
  const entry={file:relative,bytes:data.length,sha256:hash(data)};
  if(relative.endsWith('.svg')){
   const xml=data.toString();if(/<(script|image|text|foreignObject)\b|href=/.test(xml))throw Error(`Non-vector SVG: ${relative}`);
   if(!xml.includes('<svg')||!xml.includes('viewBox='))throw Error(`Invalid SVG wrapper: ${relative}`);
  }
  if(relative.endsWith('.png')){
   const meta=await sharp(data).metadata();Object.assign(entry,{width:meta.width,height:meta.height,hasAlpha:meta.hasAlpha});
   if(/store-icon|app-icon-1024|ic_launcher|\/icon-(?:16|24|32|48|180|192|512)|icon-maskable/.test(relative)&&meta.hasAlpha)throw Error(`Opaque icon has alpha channel: ${relative}`);
   if(/\/wordmark-(?:ink|light)\.png$/.test(relative)&&!meta.hasAlpha)throw Error(`Wordmark lost transparency: ${relative}`);
  }
  entries.push(entry);
 }
 const mono=fs.readFileSync(path.join(root,'masters/wordmark-ink.svg'),'utf8');
 const d=mono.match(/\sd="([^"]+)"/)[1];if(/[^MQLZ0-9.,\s-]/.test(d))throw Error('Base wordmark incompatible with existing reader');
 const baseP=fs.readFileSync(path.join(root,'masters/isotype-ink.svg'),'utf8').match(/\sd="([^"]+)"/)[1];
 if(baseP!==model.p.d)throw Error('D1 p changed');
 for(const season of config.seasons){const pre=season==='base'?'':`seasons/${season}/`;
  const xml=fs.readFileSync(path.join(root,pre,'android/pisto_foreground.xml'),'utf8');
  const scale=Number(xml.match(/android:scaleX="([^"]+)"/)[1]),tx=Number(xml.match(/android:translateX="([^"]+)"/)[1]),ty=Number(xml.match(/android:translateY="([^"]+)"/)[1]);
  const pts=[...xml.matchAll(/android:pathData="([^"]+)"/g)].flatMap(m=>allPoints(m[1]));
  const radius=Math.max(...pts.map(([x,y])=>Math.hypot(x*scale+tx-54,y*scale+ty-54)));
  if(radius>31.01)throw Error(`Unsafe foreground: ${season} radius ${radius}`);radii.push({season,radiusDp:radius,limitDp:33});
  const iso=fs.readFileSync(path.join(root,pre,'masters/isotype-ink.svg'),'utf8');if(!iso.includes(`d="${model.p.d}"`))throw Error(`Different p: ${season}`);
  const word=fs.readFileSync(path.join(root,pre,'masters/wordmark-ink.svg'),'utf8');if(!word.includes(`d="${model.wordmark.d}"`))throw Error(`Different wordmark: ${season}`);
  for(const size of[16,24]){
   const a=fs.readFileSync(path.join(root,pre,`web/icon-${size}.png`)),b=fs.readFileSync(path.join(root,`web/icon-${size}.png`));if(!a.equals(b))throw Error('Small-size policy mismatch');
  }
 }
 const result={filesChecked:entries.length,pureVectorSVGs:true,sharedD1Path:true,sameWordmarkAllSeasons:true,baseReaderMQLZ:true,opaqueIcons:true,transparentWordmarks:true,androidSafeZone:radii,sourceModelHash:hash(fs.readFileSync(path.join(root,'source/geometry.json'))),limitations:['No real launcher/device visual test.','Native launcher season switching requires activity aliases and an app bridge; not installed by this asset package.','Seasonal flat accessory contours are a cleaned approximation of approved ImageGen previews.']};
 fs.writeFileSync(path.join(root,'qa.json'),JSON.stringify(result,null,2));
 fs.writeFileSync(path.join(root,'manifest.json'),JSON.stringify({version:3,selection:config.seasons,method:'D1 shared vector master; flat vector accessory reconstruction from selected previews; deterministic PNG/XML exports.',files:entries},null,2));
 console.log(JSON.stringify({filesChecked:entries.length,checks:'passed',radii}));
})().catch(e=>{console.error(e);process.exitCode=1;});
