// Local read-only inspection. Never prints personal records or copies data into Git.
import { readFileSync, mkdtempSync, writeFileSync, unlinkSync, rmdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { inflateRawSync } from 'node:zlib';
import { DatabaseSync } from 'node:sqlite';
const file=process.argv[2];
if(!file)throw new Error('Pass an absolute backup path');
const buffer=readFileSync(file),start=8;
if(buffer.readUInt32LE(start)!==0x04034b50)throw new Error('Unsupported backup');
const size=buffer.readUInt32LE(start+18),nameLength=buffer.readUInt16LE(start+26),extraLength=buffer.readUInt16LE(start+28);
const name=buffer.subarray(start+30,start+30+nameLength).toString();
if(name!=='MyFinance.db')throw new Error('Unexpected first entry');
const data=inflateRawSync(buffer.subarray(start+30+nameLength+extraLength,start+30+nameLength+extraLength+size),{maxOutputLength:32*1024*1024});
const directory=mkdtempSync(join(tmpdir(),'mm-inspect-')),path=join(directory,'source.sqlite');
let db;
try {
  writeFileSync(path,data,{mode:0o600});
  db=new DatabaseSync(path,{readOnly:true,enableDoubleQuotedStringLiterals:false,allowExtension:false});
  const tables=db.prepare("SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'").all();
  for(const table of tables){
    const id='"'+table.name.replaceAll('"','""')+'"';
    console.log(JSON.stringify({table:table.name,columns:db.prepare(`PRAGMA table_info(${id})`).all().map(c=>({name:c.name,type:c.type})),count:db.prepare(`SELECT count(*) AS n FROM ${id}`).get().n}));
  }
  for(const sql of [
    'SELECT type,count(*) AS n,v FROM "transaction" GROUP BY type,v',
    'SELECT entityType,otherType,count(*) AS n FROM sync_link WHERE isRemoved=0 GROUP BY entityType,otherType',
    'SELECT type,count(*) AS n FROM category GROUP BY type',
    'SELECT sum(amountInAccountCurrency<0) AS negative,sum(amountInAccountCurrency=0) AS zero FROM "transaction" WHERE isRemoved=0',
    'SELECT count(*) AS n FROM account_balance b JOIN account a ON a.uid=b.uid',
    'SELECT sum(fromAmount<>toAmount) AS unequal,sum(fromCurrencyCode<>toCurrencyCode) AS crossCurrency,sum(fromAmount<=0 OR toAmount<=0) AS nonPositive,count(*) AS n FROM transfer WHERE isRemoved=0',
    'SELECT typeof(fromAmount) AS f,typeof(toAmount) AS t,typeof(fromCurrencyCode) AS fc,typeof(toCurrencyCode) AS tc,count(*) AS n FROM transfer GROUP BY 1,2,3,4',
    "SELECT entityType,fieldName,valueType,count(*) AS n FROM sync_action WHERE entityType='Transfer' GROUP BY 1,2,3",
    'SELECT currencyCode,count(*) AS n FROM account GROUP BY currencyCode',
    'SELECT key FROM user_profile', 'SELECT key FROM user',
    'SELECT sum(amountInAccountCurrency % 100 = 0) AS divisible100,sum(amountInAccountCurrency % 10000 = 0) AS divisible10000,sum(amountInAccountCurrency % 1000000 = 0) AS divisible1000000,count(*) AS n FROM "transaction"',
  ])console.log(JSON.stringify({query:sql,result:db.prepare(sql).all()}));
  console.log(JSON.stringify({dateShape:db.prepare('SELECT date FROM "transaction" LIMIT 1').get().date.replace(/[0-9]/g,'0')}));
}finally{db?.close();unlinkSync(path);rmdirSync(directory);}
