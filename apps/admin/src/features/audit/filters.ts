import type { AuditFilters } from './api';

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** 'yyyy-MM-dd' that is a real calendar date, else ''. */
function realDate(v: string | null): string {
  if (!v || !/^\d{4}-\d{2}-\d{2}$/.test(v)) return '';
  const [y, m, d] = v.split('-').map(Number);
  const t = new Date(Date.UTC(y, m - 1, d));
  return t.getUTCFullYear() === y && t.getUTCMonth() === m - 1 && t.getUTCDate() === d ? v : '';
}

/**
 * URL params are untrusted: invalid values are dropped (unset) so the server never gets a bad cast.
 * `action` may be any non-empty string without whitespace (old logs can hold keys we have no label for).
 * A reversed date range is swapped.
 */
export function parseAuditFilters(sp: URLSearchParams): AuditFilters {
  const admin = sp.get('admin') ?? '';
  const action = sp.get('action') ?? '';
  let from = realDate(sp.get('from'));
  let to = realDate(sp.get('to'));
  if (from && to && from > to) [from, to] = [to, from];
  const page = sp.get('page') ?? '';
  return {
    admin: UUID.test(admin) ? admin : '',
    action: /^\S+$/.test(action) ? action : '',
    from,
    to,
    page: /^[1-9]\d*$/.test(page) ? Number(page) : 1,
  };
}
