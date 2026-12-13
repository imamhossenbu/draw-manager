export type PermissionKey =
  | 'committees.view' | 'users.view' | 'users.reset_password' | 'users.block'
  | 'committees.block' | 'committees.set_manager' | 'broadcast' | 'app_control'
  | 'audit.view' | 'admins.manage';

export const PERMISSIONS: { key: PermissionKey; label: string; help: string }[] = [
  { key: 'committees.view', label: 'কমিটি দেখা', help: 'কমিটির তালিকা ও বিস্তারিত দেখতে পারবেন' },
  { key: 'users.view', label: 'ইউজার দেখা', help: 'ইউজারের তালিকা ও বিস্তারিত দেখতে পারবেন' },
  { key: 'users.reset_password', label: 'অস্থায়ী পাসওয়ার্ড', help: 'ইউজারের জন্য অস্থায়ী পাসওয়ার্ড দিতে পারবেন' },
  { key: 'users.block', label: 'ইউজার ব্লক', help: 'ইউজার ব্লক/আনব্লক ও সব device থেকে লগআউট করাতে পারবেন' },
  { key: 'committees.block', label: 'কমিটি ব্লক', help: 'কমিটি ব্লক বা আনব্লক করতে পারবেন' },
  { key: 'committees.set_manager', label: 'ম্যানেজার বদল', help: 'কমিটির ম্যানেজার বদলাতে পারবেন' },
  { key: 'broadcast', label: 'ঘোষণা পাঠানো', help: 'সব বা নির্বাচিত ইউজারকে ঘোষণা পাঠাতে পারবেন' },
  { key: 'app_control', label: 'অ্যাপ নিয়ন্ত্রণ', help: 'অ্যাপের ভার্সন ও রক্ষণাবেক্ষণ সেটিং বদলাতে পারবেন' },
  { key: 'audit.view', label: 'অডিট লগ দেখা', help: 'কে কী করেছে তার লগ দেখতে পারবেন' },
  { key: 'admins.manage', label: 'টিম ও রোল', help: 'অ্যাডমিন যোগ/সরানো এবং রোল তৈরি/বদলাতে পারবেন' },
];
