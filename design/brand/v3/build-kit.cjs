// Final D1 brand export. One shared p path; approved seasonal accessories are traced as flat layers.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
let sharp;try{sharp=require('sharp');}catch{sharp=require('C:/Users/marvi/.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules/sharp');}
const root=__dirname,model=JSON.parse(fs.readFileSync(path.join(root,'source/geometry.json')));
const ink='#1C1914',paper='#F6F2EA',light='#F3EEE4';
const themes={papel:{light:{fg:ink,bg:paper},dark:{fg:light,bg:'#14110D'}},grafito:{light:{fg:'#16191E',bg:'#F2F3F5'},dark:{fg:'#EDEFF2',bg:'#0F1114'}},bosque:{light:{fg:'#13201A',bg:'#EEF2EC'},dark:{fg:'#E8EFE9',bg:'#0E1612'}}};
const written=new Set(),round=v=>Math.round(v*1000)/1000;
function save(name,data){const file=path.join(root,name);fs.mkdirSync(path.dirname(file),{recursive:true});fs.writeFileSync(file,data);written.add(name);}
function shift(d,tx,ty){const t=d.match(/[MLQZ]|-?\d*\.?\d+/g);let i=0,a=[];while(i<t.length){const op=t[i++];a.push(op);for(let n=0;n<({M:2,L:2,Q:4,Z:0}[op]);n++)a.push(round(Number(t[i++])+(n%2?ty:tx)));}return a.join(' ');}
function parts(kind,season,color){return[{name:'D1',color,d:kind==='wordmark'?model.wordmark.d:model.p.d},...(season==='base'?[]:model.seasons[season].layers.map(l=>({...l,d:kind==='wordmark'?shift(l.d,0,112):l.d})))];}
function points(layers){return layers.flatMap(l=>{const n=l.d.match(/-?\d*\.?\d+/g).map(Number);return Array.from({length:n.length/2},(_,i)=>[n[i*2],n[i*2+1]]);});}
function bounds(layers){const pts=points(layers),xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]);return{x:Math.min(...xs),y:Math.min(...ys),width:Math.max(...xs)-Math.min(...xs),height:Math.max(...ys)-Math.min(...ys)};}
const paths=layers=>layers.map(l=>`<path data-layer="${l.name}" fill="${l.color}" fill-rule="evenodd" d="${l.d}"/>`).join('');
function svg(w,h,body,view=`0 0 ${w} ${h}`,title='Pisto'){return `<svg xmlns="http://www.w3.org/2000/svg" width="${round(w)}" height="${round(h)}" viewBox="${view}" role="img" aria-label="${title}"><title>${title}</title>${body}</svg>`;}
function mark(kind,season,color,pad=24){const layers=parts(kind,season,color),b=bounds(layers);return svg(b.width+pad*2,b.height+pad*2,paths(layers),`${round(b.x-pad)} ${round(b.y-pad)} ${round(b.width+pad*2)} ${round(b.height+pad*2)}`);}
function fit(layers,x,y,w,h){const b=bounds(layers),s=Math.min(w/b.width,h/b.height);return `<g transform="translate(${round(x+(w-b.width*s)/2-b.x*s)} ${round(y+(h-b.height*s)/2-b.y*s)}) scale(${round(s)})">${paths(layers)}</g>`;}
function centered(layers,size,mode='icon'){
 const b=bounds(layers),cx=b.x+b.width/2,cy=b.y+b.height/2;
 const radius=Math.max(...points(layers).map(([x,y])=>Math.hypot(x-cx,y-cy)));
 const scale=mode==='adaptive'?Math.min(52/b.height,31/radius):Math.min(.60*size/b.height,.38*size/radius);
 return{scale,tx:size/2-cx*scale,ty:size/2-cy*scale,radius:radius*scale,b};
}
function icon(season,color,bg,size=1024){const layers=parts('isotype',season,color),t=centered(layers,size);return svg(size,size,`<rect width="${size}" height="${size}" fill="${bg}"/><g transform="translate(${round(t.tx)} ${round(t.ty)}) scale(${t.scale})">${paths(layers)}</g>`);}
function androidVector(layers){const t=centered(layers,108,'adaptive');return `<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108"><group android:translateX="${round(t.tx)}" android:translateY="${round(t.ty)}" android:scaleX="${t.scale}" android:scaleY="${t.scale}">${layers.map(l=>`<path android:fillColor="${l.color}" android:fillType="evenOdd" android:pathData="${l.d}"/>`).join('')}</group></vector>`;}
async function png(name,xml,w,opaque=false){let im=sharp(Buffer.from(xml));if(w)im=im.resize({width:w});if(opaque)im=im.removeAlpha();save(name,await im.png().toBuffer());}
async function ico(name,season){const sizes=[16,32,48],buffers=[];for(const size of sizes)buffers.push(await sharp(Buffer.from(icon(size<32?'base':season,paper,ink))).resize(size,size).removeAlpha().png().toBuffer());const header=Buffer.alloc(6+16*buffers.length);header.writeUInt16LE(1,2);header.writeUInt16LE(buffers.length,4);let offset=header.length;for(let i=0;i<sizes.length;i++){const p=6+i*16;header[p]=sizes[i];header[p+1]=sizes[i];header.writeUInt16LE(1,p+4);header.writeUInt16LE(32,p+6);header.writeUInt32LE(buffers[i].length,p+8);header.writeUInt32LE(offset,p+12);offset+=buffers[i].length;}save(name,Buffer.concat([header,...buffers]));}
function preview(season,color=ink,bg=paper){return svg(1600,600,`<rect width="1600" height="600" fill="${bg}"/><defs><clipPath id="tile"><rect x="96" y="150" width="300" height="300" rx="64"/></clipPath></defs><g clip-path="url(#tile)"><g transform="translate(96 150)">${icon(season,paper,ink,300)}</g></g>${fit(parts('wordmark',season,color),510,110,990,380)}`);}
const config={seasons:['base','patrio','navidad','verano'],themes,smallIcon:'base below 32px',nativeMonochrome:'base p for all seasons',pPath:model.p.d,wordmarkPath:model.wordmark.d,wordmarkBounds:bounds(parts('wordmark','base',ink)),isotypeBounds:bounds(parts('isotype','base',ink))};
(async()=>{
 for(const season of config.seasons){
  const prefix=season==='base'?'':`seasons/${season}/`;
  for(const [variant,color]of[['ink',ink],['light',light],['black','#000000'],['white','#FFFFFF']])for(const kind of['wordmark','isotype']){
   const name=kind==='isotype'?'isotype':kind;
   save(`${prefix}masters/${name}-${variant}.svg`,mark(kind,season,color));
   await png(`${prefix}png/${name}-${variant}.png`,mark(kind,season,color),kind==='wordmark'?2048:1024);
  }
  save(`${prefix}masters/app-icon.svg`,icon(season,paper,ink));
  save(`${prefix}masters/app-icon-light.svg`,icon(season,ink,paper));
  for(const size of[16,24,32,48,180,192,512])await png(`${prefix}web/icon-${size}.png`,icon(size<32?'base':season,paper,ink),size,true);
  save(`${prefix}web/favicon.svg`,icon('base',paper,ink,64));
  await ico(`${prefix}web/favicon.ico`,season);
  for(const size of[192,512])await png(`${prefix}web/icon-maskable-${size}.png`,icon(season,paper,ink),size,true);
  save(`${prefix}web/logo-ink.svg`,mark('wordmark',season,ink));save(`${prefix}web/logo-light.svg`,mark('wordmark',season,light));
  save(`${prefix}web/manifest-icons.json`,JSON.stringify({icons:[{src:'/brand/icon-192.png',sizes:'192x192',type:'image/png',purpose:'any'},{src:'/brand/icon-512.png',sizes:'512x512',type:'image/png',purpose:'any'},{src:'/brand/icon-maskable-192.png',sizes:'192x192',type:'image/png',purpose:'maskable'},{src:'/brand/icon-maskable-512.png',sizes:'512x512',type:'image/png',purpose:'maskable'}]},null,2));
  await png(`${prefix}web/social-preview-1200x630.png`,svg(1200,630,`<rect width="1200" height="630" fill="${paper}"/>${fit(parts('wordmark',season,ink),80,150,1040,330)}`));
  await png(`${prefix}android/store-icon-512.png`,icon(season,paper,ink),512,true);
  await png(`${prefix}android/app-icon-1024.png`,icon(season,paper,ink),1024,true);
  const fg=parts('isotype',season,paper),mono=parts('isotype','base','#FFFFFF'),t=centered(fg,108,'adaptive');
  save(`${prefix}android/pisto_foreground.xml`,androidVector(fg));
  save(`${prefix}android/pisto_monochrome.xml`,androidVector(mono));
  save(`${prefix}android/pisto_background.xml`,`<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle"><solid android:color="${ink}"/></shape>`);
  save(`${prefix}android/pisto_adaptive_api26.xml`,'<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@drawable/pisto_background"/><foreground android:drawable="@drawable/pisto_foreground"/></adaptive-icon>');
  save(`${prefix}android/pisto_adaptive_api33.xml`,'<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@drawable/pisto_background"/><foreground android:drawable="@drawable/pisto_foreground"/><monochrome android:drawable="@drawable/pisto_monochrome"/></adaptive-icon>');
  save(`${prefix}android/adaptive-foreground.svg`,svg(108,108,`<g transform="translate(${round(t.tx)} ${round(t.ty)}) scale(${t.scale})">${paths(fg)}</g>`));
  save(`${prefix}android/adaptive-monochrome.svg`,svg(108,108,`<g transform="translate(${round(centered(mono,108,'adaptive').tx)} ${round(centered(mono,108,'adaptive').ty)}) scale(${centered(mono,108,'adaptive').scale})">${paths(mono)}</g>`));
  save(`${prefix}android/adaptive-background.svg`,svg(108,108,`<rect width="108" height="108" fill="${ink}"/>`));
  await png(`${prefix}android/adaptive-foreground-432.png`,fs.readFileSync(path.join(root,`${prefix}android/adaptive-foreground.svg`)),432);
  for(const [density,size]of[['mdpi',48],['hdpi',72],['xhdpi',96],['xxhdpi',144],['xxxhdpi',192]])await png(`${prefix}android/legacy/${density}/ic_launcher.png`,icon(season,paper,ink),size,true);
  await png(`${prefix}android/feature-graphic-1024x500.png`,svg(1024,500,`<rect width="1024" height="500" fill="${paper}"/>${fit(parts('wordmark',season,ink),70,100,884,290)}`));
  for(const [theme,palettes]of Object.entries(themes))for(const [mode,palette]of Object.entries(palettes)){
   save(`${prefix}themes/${theme}-${mode}/wordmark.svg`,mark('wordmark',season,palette.fg));
   save(`${prefix}themes/${theme}-${mode}/isotype.svg`,mark('isotype',season,palette.fg));
   save(`${prefix}splash/${theme}-${mode}.svg`,svg(512,512,fit(parts('isotype',season,palette.fg),70,70,372,372)));
   await png(`${prefix}splash/${theme}-${mode}.png`,fs.readFileSync(path.join(root,`${prefix}splash/${theme}-${mode}.svg`)),1024);
  }
  if(season!=='base')for(const layer of model.seasons[season].layers){const b=bounds([layer]);save(`${prefix}layers/${layer.name}.svg`,svg(b.width+8,b.height+8,paths([layer]),`${b.x-4} ${b.y-4} ${b.width+8} ${b.height+8}`));}
  await png(`preview/${season}-light.png`,preview(season));await png(`preview/${season}-dark.png`,preview(season,light,'#14110D'));
 }
 // Runtime data keeps every layer separate for recoloring and future animation.
 save('integration/brand-v3.json',JSON.stringify({...config,seasons:Object.fromEntries(config.seasons.map(s=>[s,s==='base'?[]:model.seasons[s].layers])),geometry:model},null,2));
 const runtime={p:model.p.d,word:model.wordmark.d,seasons:Object.fromEntries(Object.entries(model.seasons).map(([s,v])=>[s,v.layers.map(l=>({name:l.name,color:l.color,d:l.d}))]))};
 save('integration/flutter/pisto_brand_data.g.dart',`// Generated from Pisto v3 SVG geometry. M/L/Q/Z, even-odd fill.\nconst pistoV3Data = r'''${JSON.stringify(runtime)}''';\n`);
 save('integration/web/brand-v3.generated.ts',`// Generated from Pisto v3 SVG geometry.\nexport const brandV3 = ${JSON.stringify(runtime)} as const\n`);
 const boundsMap=Object.fromEntries(config.seasons.map(s=>[s,{isotype:bounds(parts('isotype',s,ink)),wordmark:bounds(parts('wordmark',s,ink))}]));
 save('integration/bounds.json',JSON.stringify(boundsMap,null,2));
 // Inspection sheet of actual 16, 48 and 96px exports (nearest-neighbor enlargement).
 const layers=[];for(let c=0;c<4;c++)for(let r=0;r<3;r++){const s=config.seasons[c],pre=s==='base'?'':`seasons/${s}/`,size=[16,48,96][r];const file=size===96?`${pre}android/legacy/xhdpi/ic_launcher.png`:`${pre}web/icon-${size}.png`;layers.push({input:await sharp(path.join(root,file)).resize(96,96,{kernel:'nearest'}).png().toBuffer(),left:100+c*170,top:60+r*130});}
 layers.push({input:Buffer.from(svg(820,470,`<g font-family="Segoe UI, sans-serif" font-size="17" fill="${ink}">${['Base','Patrio','Regalo','Verano'].map((s,c)=>`<text x="${110+c*170}" y="30">${s}</text>`).join('')}${[16,48,96].map((s,r)=>`<text x="18" y="${115+r*130}">${s} px</text>`).join('')}<text x="100" y="450">Exportaciones ampliadas para inspeccionar píxeles.</text></g>`)),left:0,top:0});
 save('preview/sizes.png',await sharp({create:{width:820,height:470,channels:3,background:paper}}).composite(layers).png().toBuffer());
 save('export-config.json',JSON.stringify({...config,seasonBounds:boundsMap},null,2));
 console.log(JSON.stringify({exports:written.size,seasons:config.seasons}));
})().catch(e=>{console.error(e);process.exitCode=1;});
