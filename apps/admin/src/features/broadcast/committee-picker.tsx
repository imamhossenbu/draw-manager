'use client';

import { useQuery } from '@tanstack/react-query';
import { Plus, X } from 'lucide-react';
import { useState } from 'react';
import { SearchField, Skeleton } from '@/components/ui';
import { friendlyError } from '@/lib/errors';
import { pickCommittees, type CommitteeOption } from './api';

export function CommitteePicker({ chosen, onChange }: { chosen: CommitteeOption[]; onChange: (v: CommitteeOption[]) => void }) {
  const [q, setQ] = useState('');
  const res = useQuery({ queryKey: ['broadcast', 'pick', q], queryFn: () => pickCommittees(q) });
  const ids = new Set(chosen.map((c) => c.id));
  const options = (res.data ?? []).filter((c) => !ids.has(c.id));

  return (
    <div className="flex flex-col gap-3">
      {chosen.length > 0 && (
        <ul className="flex flex-wrap gap-2" aria-label="বাছাই করা কমিটি">
          {chosen.map((c) => (
            <li key={c.id} className="inline-flex items-center gap-1 rounded-full bg-band py-1 pr-1 pl-3 text-sm text-ink">
              {c.name}
              <button
                type="button"
                aria-label={`সরান: ${c.name}`}
                onClick={() => onChange(chosen.filter((x) => x.id !== c.id))}
                className="grid size-8 place-items-center rounded-full text-soft hover:bg-white hover:text-ink pointer-coarse:size-11"
              >
                <X className="size-4" aria-hidden />
              </button>
            </li>
          ))}
        </ul>
      )}
      <SearchField value={q} onChange={setQ} placeholder="কমিটির নাম বা কোড খুঁজুন" className="sm:max-w-none" />
      <div className="max-h-56 overflow-y-auto rounded-lg border border-line">
        {res.isLoading ? (
          <Skeleton className="m-3 h-10" />
        ) : res.isError ? (
          <p className="p-3 text-sm text-bad">{friendlyError(res.error)}</p>
        ) : options.length === 0 ? (
          <p className="p-3 text-sm text-soft">{res.data?.length ? 'সব কমিটি বাছা হয়েছে' : 'কোনো কমিটি পাওয়া যায়নি'}</p>
        ) : (
          <ul>
            {options.map((c) => (
              <li key={c.id} className="border-b border-line last:border-b-0">
                <button
                  type="button"
                  onClick={() => onChange([...chosen, c])}
                  className="flex min-h-11 w-full items-center justify-between gap-3 px-3 text-left text-[15px] text-ink hover:bg-band"
                >
                  <span className="truncate">
                    {c.name} <span className="text-[13px] text-soft">{c.join_code}</span>
                  </span>
                  <Plus className="size-4 shrink-0 text-teal" aria-hidden />
                </button>
              </li>
            ))}
          </ul>
        )}
      </div>
    </div>
  );
}
