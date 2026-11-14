// Test the project's existing brand pipeline in an isolated staging directory.
const fs=require('node:fs'),path=require('node:path'),cp=require('node:child_process');
const root=__dirname,project=path.resolve(process.argv[2]||path.join(root,'../../money-manager'));
const staging=path.resolve(root,'../.v3-consumer-check');
for(const d of['tools/brand','design/brand'])fs.mkdirSync(path.join(staging,d),{recursive:true});
fs.cpSync(root,path.join(staging,'design/brand/v3'),{recursive:true});
const original=fs.readFileSync(path.join(project,'tools/brand/build.mjs'),'utf8');
const staged=original.replace(/const KIT = '[^']+';/,"const KIT = 'design/brand/v3';");
if(!staged.includes("const KIT = 'design/brand/v3';"))throw Error('Brand generator KIT assignment not found');
fs.writeFileSync(path.join(staging,'tools/brand/build.mjs'),staged);
fs.copyFileSync(path.join(project,'design/tokens.json'),path.join(staging,'design/tokens.json'));
cp.execFileSync(process.execPath,[path.join(staging,'tools/brand/build.mjs')],{stdio:'pipe'});
const checked=cp.execFileSync(process.execPath,[path.join(staging,'tools/brand/build.mjs'),'--check'],{encoding:'utf8'});
console.log(JSON.stringify({projectUntouched:true,stage:staging,existingGenerator:checked.trim(),generatedFlutter:fs.existsSync(path.join(staging,'apps/mobile/lib/core/brand/brand_paths.g.dart')),generatedWeb:fs.existsSync(path.join(staging,'apps/web/src/assets/brand.generated.ts'))}));
