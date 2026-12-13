import { describe, expect, it } from 'vitest';
import { normalizePhone, phoneToEmail } from '@/lib/phone';

describe('normalizePhone', () => {
  it.each(['০১৭১২-৩৪৫৬৭৮', '+8801712345678', '8801712345678', '1712345678', '01712 345678'])(
    'accepts %s',
    (v) => expect(normalizePhone(v)).toBe('+8801712345678'),
  );
  it.each(['0171234', '02912345678', '', '01212345678'])('rejects %s', (v) =>
    expect(normalizePhone(v)).toBeNull(),
  );
  it('builds the hidden email', () => {
    expect(phoneToEmail('+8801712345678')).toBe('8801712345678@phone.drawmanager.app');
  });
});
