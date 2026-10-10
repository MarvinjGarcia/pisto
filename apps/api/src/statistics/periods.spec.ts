import {
  addDays,
  inclusiveDays,
  periodEnd,
  periodStart,
  periodStarts,
  previousRange,
} from './periods.js';

describe('period arithmetic on civil dates', () => {
  it('starts weeks on Monday and months on the 1st', () => {
    // 2026-10-01 is a Thursday, 2026-10-04 a Sunday, 2026-10-05 a Monday.
    expect(periodStart('2026-10-01', 'week')).toBe('2026-09-28');
    expect(periodStart('2026-10-04', 'week')).toBe('2026-09-28');
    expect(periodStart('2026-10-05', 'week')).toBe('2026-10-05');
    expect(periodStart('2026-10-17', 'month')).toBe('2026-10-01');
    expect(periodStart('2026-10-17', 'day')).toBe('2026-10-17');
  });

  it('knows where each period ends, including leap February', () => {
    expect(periodEnd('2026-09-28', 'week')).toBe('2026-10-04');
    expect(periodEnd('2028-02-01', 'month')).toBe('2028-02-29');
    expect(periodEnd('2026-02-01', 'month')).toBe('2026-02-28');
    expect(periodEnd('2026-12-01', 'month')).toBe('2026-12-31');
    expect(periodEnd('2026-10-17', 'day')).toBe('2026-10-17');
  });

  it('lists every period that touches the range, crossing years', () => {
    expect(periodStarts('2026-12-30', '2027-01-02', 'day')).toEqual([
      '2026-12-30',
      '2026-12-31',
      '2027-01-01',
      '2027-01-02',
    ]);
    expect(periodStarts('2026-10-01', '2026-10-31', 'week')).toEqual([
      '2026-09-28',
      '2026-10-05',
      '2026-10-12',
      '2026-10-19',
      '2026-10-26',
    ]);
    expect(periodStarts('2026-11-15', '2027-02-01', 'month')).toEqual([
      '2026-11-01',
      '2026-12-01',
      '2027-01-01',
      '2027-02-01',
    ]);
  });

  it('counts days inclusively and builds the previous range of the same length', () => {
    expect(inclusiveDays('2026-10-01', '2026-10-01')).toBe(1);
    expect(inclusiveDays('2026-10-01', '2026-10-31')).toBe(31);
    expect(previousRange('2026-11-01', '2026-11-30')).toEqual({
      from: '2026-10-02',
      to: '2026-10-31',
    });
    expect(previousRange('2026-03-01', '2026-03-01')).toEqual({
      from: '2026-02-28',
      to: '2026-02-28',
    });
    expect(addDays('2026-03-01', -1)).toBe('2026-02-28');
  });
});
