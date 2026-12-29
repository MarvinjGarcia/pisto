import { describe, expect, it } from 'vitest'
import { backupIsOld, lastBackupText, readLastBackup, saveLastBackup } from '../lib/lastBackup'
import { movementsSheet, type PistoBackup } from '../lib/movementsSheet'

describe('último respaldo', () => {
  const now = new Date(2026, 11, 29, 9)
  const ago = (days: number) => new Date(2026, 11, 29 - days, 23, 50)
  it('says how long ago in calendar days', () => {
    expect([0, 1, 12, 59, 60, 364, 365].map((days) => lastBackupText(ago(days), now))).toEqual([
      'hoy',
      'ayer',
      'hace 12 días',
      'hace 59 días',
      'hace 2 meses',
      'hace 12 meses',
      'hace más de un año',
    ])
  })
  it('only calls old what was saved more than 30 days ago', () => {
    expect(backupIsOld(null, now)).toBe(false)
    expect(backupIsOld(ago(30), now)).toBe(false)
    expect(backupIsOld(ago(31), now)).toBe(true)
  })
  it('remembers one date per space, and ignores a broken one', () => {
    saveLastBackup('a', now)
    expect(readLastBackup('a')).toEqual(now)
    expect(readLastBackup('b')).toBeNull()
    localStorage.setItem('pisto.lastBackup.b', 'x')
    expect(readLastBackup('b')).toBeNull()
  })
})

describe('hoja de movimientos', () => {
  const backup: PistoBackup = {
    format: 'pisto',
    version: 1,
    accounts: [
      { id: 'a', name: 'Banco, principal' },
      { id: 'b', name: 'Efectivo' },
    ],
    categories: [{ id: 'c', name: 'Café "La Esquina"' }],
    movements: [
      {
        id: '2',
        kind: 'transfer',
        occurredAt: new Date(2026, 11, 2, 8, 5).toISOString(),
        note: null,
        entries: [
          { accountId: 'b', amountMinor: '50000', currency: 'HNL' },
          { accountId: 'a', amountMinor: '-50000', currency: 'HNL' },
        ],
      },
      {
        id: '1',
        kind: 'expense',
        categoryId: 'c',
        occurredAt: new Date(2026, 11, 1, 18, 30).toISOString(),
        note: '=SUMA(A1)',
        entries: [{ accountId: 'b', amountMinor: '-1205', currency: 'HNL' }],
      },
      {
        id: '3',
        kind: 'income',
        occurredAt: new Date(2026, 11, 3).toISOString(),
        deletedAt: new Date(2026, 11, 4).toISOString(),
        entries: [{ accountId: 'b', amountMinor: '100', currency: 'HNL' }],
      },
    ],
  }
  it('has one row per account, oldest first, without the cancelled ones', () => {
    expect(movementsSheet(backup)).toBe(
      [
        '\uFEFFFecha,Hora,Tipo,Cuenta,Categoría,Importe,Moneda,Otra cuenta,Nota',
        `2026-12-01,18:30,Gasto,Efectivo,"Café ""La Esquina""",-12.05,HNL,,'=SUMA(A1)`,
        '2026-12-02,08:05,Transferencia,"Banco, principal",,-500.00,HNL,Efectivo,',
        '2026-12-02,08:05,Transferencia,Efectivo,,500.00,HNL,"Banco, principal",',
        '',
      ].join('\r\n'),
    )
  })
})
