// Synthetic data only: no real backup or personal records are included in tests.
import { DatabaseSync } from 'node:sqlite';
import { mkdtempSync, readFileSync, unlinkSync, rmdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { crc32, deflateRawSync } from 'node:zlib';
export function zipDatabase(data: Buffer) {
  const name = Buffer.from('MyFinance.db'),
    compressed = deflateRawSync(data),
    local = Buffer.alloc(30),
    central = Buffer.alloc(46),
    end = Buffer.alloc(22);
  local.writeUInt32LE(0x04034b50);
  local.writeUInt16LE(20, 4);
  local.writeUInt16LE(8, 8);
  local.writeUInt32LE(crc32(data), 14);
  local.writeUInt32LE(compressed.length, 18);
  local.writeUInt32LE(data.length, 22);
  local.writeUInt16LE(name.length, 26);
  central.writeUInt32LE(0x02014b50);
  central.writeUInt16LE(20, 6);
  central.writeUInt16LE(8, 10);
  central.writeUInt32LE(crc32(data), 16);
  central.writeUInt32LE(compressed.length, 20);
  central.writeUInt32LE(data.length, 24);
  central.writeUInt16LE(name.length, 28);
  end.writeUInt32LE(0x06054b50);
  end.writeUInt16LE(1, 8);
  end.writeUInt16LE(1, 10);
  end.writeUInt32LE(central.length + name.length, 12);
  end.writeUInt32LE(local.length + name.length + compressed.length, 16);
  return Buffer.concat([
    Buffer.alloc(8, 8),
    local,
    name,
    compressed,
    central,
    name,
    end,
  ]);
}
export function syntheticBackup(change?: (db: DatabaseSync) => void) {
  const directory = mkdtempSync(join(tmpdir(), 'mm-fixture-')),
    path = join(directory, 'fixture.sqlite');
  const db = new DatabaseSync(path);
  try {
    db.exec(`CREATE TABLE account(uid TEXT,title TEXT,currencyCode TEXT,ignoreInBalance INTEGER,isArchived INTEGER,isRemoved INTEGER,isActive INTEGER);
      CREATE TABLE category(uid TEXT,title TEXT,type TEXT,color INTEGER,isArchived INTEGER,isRemoved INTEGER);
      CREATE TABLE account_balance(uid TEXT,value INTEGER);
      CREATE TABLE "transaction"(uid TEXT,type TEXT,amountInAccountCurrency INTEGER,accountCurrencyCode TEXT,date TEXT,comment TEXT,isRemoved INTEGER);
      CREATE TABLE transfer(uid TEXT,fromAmount INTEGER,toAmount INTEGER,fromCurrencyCode TEXT,toCurrencyCode TEXT,date TEXT,comment TEXT,isRemoved INTEGER);
      CREATE TABLE sync_link(entityType TEXT,entityUid TEXT,otherType TEXT,otherUid TEXT,isRemoved INTEGER);
      INSERT INTO account VALUES('cash','Test cash','HNL',0,0,0,1),('bank','Test bank','HNL',0,1,0,1);
      INSERT INTO account_balance VALUES('cash',7500),('bank',2000);
      INSERT INTO category VALUES('food','Test food','Expense',-16711936,1,0);
      INSERT INTO "transaction" VALUES('expense','Expense',500,'HNL','2026-10-04','Synthetic lunch',0),('removed','Expense',999,'HNL','2026-10-04','Removed',1);
      INSERT INTO transfer VALUES('transfer',2000,NULL,'HNL',NULL,'2026-10-04','Synthetic transfer',0);
      INSERT INTO sync_link VALUES('Transaction','expense','Account','cash',0),('Transaction','expense','Category','food',0),('Transfer','transfer','FromAccount','cash',0),('Transfer','transfer','ToAccount','bank',0);`);
    change?.(db);
    db.close();
    return zipDatabase(readFileSync(path));
  } finally {
    try {
      db.close();
    } catch {
      /* already closed */
    }
    unlinkSync(path);
    rmdirSync(directory);
  }
}
