import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { describe, expect, it } from 'vitest'
import { categoryIcon, categoryIconCatalog, categoryIconGroups } from '../lib/categoryIcons'

describe('category icon catalog', () => {
  it('has exactly the identifiers the API allows, so web and app draw the same icons', () => {
    // Las pruebas se ejecutan desde apps/web.
    const source = readFileSync(
      resolve(process.cwd(), '../api/src/categories/icon-catalog.ts'),
      'utf8',
    )
    const allowed = [...source.matchAll(/^\s+'([a-z0-9-]+)',$/gm)].map((match) => match[1]).sort()
    expect(categoryIconCatalog.map((icon) => icon.id).sort()).toEqual(allowed)
    expect(allowed).toHaveLength(69)
  })
  it('falls back to the generic icon for anything unknown', () => {
    expect(categoryIcon('does-not-exist').id).toBe('tag')
    expect(categoryIcon(null).id).toBe('tag')
    expect(categoryIcon('utensils').label).toBe('Comida')
  })
  it('keeps every icon in a named group, with a drawable component', () => {
    expect(categoryIconGroups.length).toBeGreaterThanOrEqual(8)
    for (const icon of categoryIconCatalog) {
      expect(icon.group).not.toBe('')
      expect(icon.component).toBeTruthy()
    }
  })
})
