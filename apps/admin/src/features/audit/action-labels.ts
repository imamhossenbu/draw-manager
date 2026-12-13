export const ACTION_LABELS: Record<string, string> = {
  'committee.block': 'কমিটি block',
  'committee.unblock': 'কমিটি unblock',
  'committee.set_manager': 'ম্যানেজার বদল',
  'user.block': 'ইউজার block',
  'user.unblock': 'ইউজার unblock',
  'user.logout_all': 'সব device থেকে লগআউট',
  'user.password_reset': 'অস্থায়ী পাসওয়ার্ড',
  'app_config.update': 'অ্যাপ সেটিং বদল',
  'broadcast.send': 'ঘোষণা পাঠানো',
  'admin.add': 'অ্যাডমিন যোগ',
  'admin.update': 'অ্যাডমিন বদল',
  'admin.remove': 'অ্যাডমিন সরানো',
  'role.create': 'role তৈরি',
  'role.update': 'role বদল',
  'role.delete': 'role মোছা',
};

/** Unknown actions show their raw key so nothing is hidden. */
export const actionLabel = (key: string): string => ACTION_LABELS[key] ?? key;
