import { describe, expect, it } from 'vitest';
import { bnDigits, fmtDate, fmtDateTime, money, relTime } from '@/lib/format';

describe('format', () => {
  it('bnDigits', () => expect(bnDigits(2026)).toBe('২০২৬'));
  it('money', () => {
    expect(money(10000)).toBe('৳১০,০০০');
    expect(money(950)).toBe('৳৯৫০');
    expect(money(1250000)).toBe('৳১,২৫০,০০০');
  });
  it('fmtDate uses Asia/Dhaka', () => {
    expect(fmtDate('2026-12-13T18:30:00Z')).toBe('১৪ ডিসেম্বর ২০২৬');
    expect(fmtDate('2026-12-13')).toBe('১৩ ডিসেম্বর ২০২৬');
  });
  it('fmtDateTime', () => {
    expect(fmtDateTime('2026-12-13T09:05:00Z')).toBe('১৩ ডিসেম্বর ২০২৬, বিকাল ৩:০৫');
    expect(fmtDateTime('2026-12-13T18:30:00Z')).toBe('১৪ ডিসেম্বর ২০২৬, রাত ১২:৩০');
  });
  it('relTime', () => {
    const now = new Date('2026-12-13T10:00:00Z');
    expect(relTime('2026-12-13T09:55:00Z', now)).toBe('৫ মিনিট আগে');
    expect(relTime('2026-12-13T09:59:50Z', now)).toBe('এইমাত্র');
    expect(relTime('2026-12-13T07:00:00Z', now)).toBe('৩ ঘণ্টা আগে');
    expect(relTime('2026-12-10T10:00:00Z', now)).toBe('৩ দিন আগে');
    expect(relTime('2026-10-10T10:00:00Z', now)).toBe('১০ অক্টোবর ২০২৬');
  });
});
