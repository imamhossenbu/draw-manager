'use client';

import Link from 'next/link';
import { ConfirmDialog } from '@/components/ui';
import { normalizePhone } from '@/lib/phone';
import { localPhone } from './phone-display';

export function BlockUserDialog({
  open,
  onClose,
  name,
  phone,
  managed,
  onConfirm,
}: {
  open: boolean;
  onClose: () => void;
  name: string;
  phone: string;
  managed: { id: string; name: string }[];
  onConfirm: () => Promise<void>;
}) {
  return (
    <ConfirmDialog
      open={open}
      title={`"${name}" block করবেন?`}
      body={
        <div className="space-y-2">
          <p>ইউজার আর অ্যাপে ঢুকতে পারবেন না, সব device থেকে বের হয়ে যাবেন।</p>
          {managed.length > 0 && (
            <div className="rounded-lg bg-warn/10 px-3 py-2 text-warn">
              <p className="font-medium">ইনি এখনো চলমান কমিটির ম্যানেজার। block করলে কমিটিগুলো ম্যানেজার ছাড়া থাকবে:</p>
              <ul className="mt-1 list-disc pl-5">
                {managed.map((c) => (
                  <li key={c.id}>
                    <Link href={`/committees/view?id=${encodeURIComponent(c.id)}`} className="underline" onClick={onClose}>
                      {c.name}
                    </Link>
                  </li>
                ))}
              </ul>
            </div>
          )}
        </div>
      }
      confirmLabel="Block করুন"
      tone="danger"
      typeToConfirm={localPhone(phone)}
      normalize={(s) => normalizePhone(s) ?? s.trim()}
      onConfirm={onConfirm}
      onClose={onClose}
    />
  );
}
