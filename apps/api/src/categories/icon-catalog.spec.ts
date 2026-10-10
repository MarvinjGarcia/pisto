import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { UpdateCategoryDto } from './categories.dto.js';
import { categoryIcons } from './icon-catalog.js';

// The same rule the database applies in private.create_category/update_category.
const identifier = /^[a-z][a-z0-9]*(-[a-z0-9]+)*$/;

describe('category icon catalog', () => {
  it('lists unique plain identifiers that the database accepts', () => {
    expect(new Set(categoryIcons).size).toBe(categoryIcons.length);
    for (const icon of categoryIcons) {
      expect(icon, icon).toMatch(identifier);
      expect(icon.length).toBeLessThanOrEqual(40);
    }
  });

  it('offers 60 to 100 icons and keeps the original ten', () => {
    expect(categoryIcons.length).toBeGreaterThanOrEqual(60);
    expect(categoryIcons.length).toBeLessThanOrEqual(100);
    for (const original of [
      'tag',
      'shopping-cart',
      'utensils',
      'car',
      'house',
      'heart',
      'briefcase-business',
      'banknote',
      'gift',
      'wallet',
    ]) {
      expect(categoryIcons).toContain(original);
    }
  });

  it('the DTO accepts catalog icons and rejects everything else', async () => {
    const check = (icon: unknown) =>
      validate(
        plainToInstance(UpdateCategoryDto, {
          name: 'Comida',
          color: '#18864b',
          icon,
        }),
      );
    expect(await check('coffee')).toHaveLength(0);
    expect(await check('gamepad-2')).toHaveLength(0);
    for (const bad of [
      'unknown-icon',
      '<svg>',
      'http://example.com/a.svg',
      'Coffee',
      '',
      null,
      7,
    ]) {
      expect(await check(bad), String(bad)).not.toHaveLength(0);
    }
  });
});
