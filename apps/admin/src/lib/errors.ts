const HINTS: Record<string, string> = {
  NOT_AUTH: 'আবার লগইন করুন',
  NOT_ADMIN: 'আপনি অ্যাডমিন নন',
  NO_PERMISSION: 'এই কাজের অনুমতি আপনার নেই',
  NOT_FOUND: 'খুঁজে পাওয়া যায়নি',
  NOT_MEMBER: 'এই ব্যক্তি কমিটির সদস্য নন',
  ROLE_LOCKED: 'এই রোল বদলানো বা মোছা যায় না',
  LAST_SUPER_ADMIN: 'শেষ সুপার অ্যাডমিনকে সরানো বা বদলানো যায় না',
  USER_BLOCKED: 'এই অ্যাকাউন্ট ব্লক করা আছে',
  TARGET_BLOCKED: 'এই ইউজার ব্লক করা আছে',
  SELF_TARGET: 'নিজের ওপর এই কাজ করা যায় না',
  ADMIN_TARGET: 'অ্যাডমিনের ওপর এই কাজ করা যায় না',
  PERMISSION_ESCALATION: 'আপনার নিজের অনুমতির বাইরের অনুমতি দেওয়া যায় না',
  ROLE_IN_USE: 'এই রোল কারও নামে আছে, আগে তাদের রোল বদলান',
  NOT_APP_USER: 'এই ব্যক্তি অ্যাপ ব্যবহারকারী নন',
  ALREADY_ADMIN: 'ইনি আগে থেকেই অ্যাডমিন',
  BAD_VERSION: 'ভার্সন নম্বর ঠিক নয়',
  MIN_ABOVE_LATEST: 'সর্বনিম্ন ভার্সন সর্বশেষ ভার্সনের চেয়ে বড় হতে পারে না',
  BAD_TARGET: 'প্রাপক ঠিক নয়',
  NO_AUDIENCE: 'এই নির্বাচনে কোনো প্রাপক নেই',
  INVALID_PHONE: 'ফোন নম্বর ঠিক নয়',
  INVALID_NAME: 'নাম ঠিক নয়',
  PHONE_TAKEN: 'এই ফোন নম্বর আগে থেকেই ব্যবহৃত',
  REASON_REQUIRED: 'কারণ লিখুন',
  INVALID_AVATAR: 'ছবি সেভ হয়নি, আবার চেষ্টা করুন',
  BAD_IMAGE: 'এই ছবি খোলা যায়নি; JPG, PNG বা WebP দিন',
};

const GENERIC = 'কিছু একটা ভুল হয়েছে, আবার চেষ্টা করুন';
const NETWORK = 'ইন্টারনেট সংযোগ দেখুন';

function field(e: unknown, k: string): string {
  if (e && typeof e === 'object' && k in e) {
    const v = (e as Record<string, unknown>)[k];
    return typeof v === 'string' ? v : '';
  }
  return '';
}

export function friendlyError(e: unknown): string {
  const hint = field(e, 'hint');
  if (hint && HINTS[hint]) return HINTS[hint];
  const msg = field(e, 'message');
  if (/failed to fetch|networkerror|load failed|network request failed/i.test(msg)) return NETWORK;
  if (/jwt expired/i.test(msg)) return HINTS.NOT_AUTH;
  return GENERIC;
}

export function isAuthError(e: unknown): boolean {
  const hint = field(e, 'hint');
  if (hint === 'NOT_AUTH' || hint === 'USER_BLOCKED' || hint === 'NOT_ADMIN') return true;
  return /jwt expired/i.test(field(e, 'message'));
}
