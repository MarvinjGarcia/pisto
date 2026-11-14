const fs=require('node:fs'),path=require('node:path'),{createRequire}=require('node:module');
const root=path.resolve(__dirname,'..'),project=path.resolve(process.argv[2]||path.join(root,'../../money-manager'));
const dependency=createRequire(path.join(project,'apps/web/package.json'));
const {parse,compileScript}=dependency('@vue/compiler-sfc'),ts=dependency('typescript');
const vue=dependency('vue'),{renderToString}=dependency('@vue/server-renderer');
const options={compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2022}};
function evaluate(code,requireFn){const module={exports:{}};new Function('require','module','exports',code)(requireFn,module,module.exports);return module.exports;}
const data=evaluate(ts.transpileModule(fs.readFileSync(path.join(root,'integration/web/brand-v3.generated.ts'),'utf8'),options).outputText,dependency);
const filename=path.join(root,'integration/web/PistoLogoV3.vue');
const {descriptor,errors}=parse(fs.readFileSync(filename,'utf8'),{filename});if(errors.length)throw errors[0];
const compiled=compileScript(descriptor,{id:'pisto-brand-v3',inlineTemplate:true});
const component=evaluate(ts.transpileModule(compiled.content,options).outputText,name=>name==='./brand-v3.generated'?data:dependency(name)).default;
(async()=>{const cases=[];for(const season of[null,'patrio','navidad','verano'])for(const isotype of[false,true]){const html=await renderToString(vue.createSSRApp(component,{season,isotype,height:48}));if(!html.includes('aria-label="Pisto"')||!html.includes('fill-rule="evenodd"'))throw Error('Missing accessible vector output');if(season&&html.split('<path').length<3)throw Error('Missing seasonal layers');cases.push({season:season||'base',isotype,rendered:true});}console.log(JSON.stringify({vueSSR:true,cases:cases.length}));})().catch(e=>{console.error(e);process.exitCode=1;});
