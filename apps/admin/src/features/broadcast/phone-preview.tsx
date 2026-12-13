import { BellRing } from 'lucide-react';
import { pushBody } from './api';

/** A small phone-shaped card showing how the push will look. */
export function PhonePreview({ title, body }: { title: string; body: string }) {
  return (
    <div data-testid="phone-preview" className="mx-auto w-full max-w-[260px] rounded-[28px] border-4 border-ink/80 bg-band p-3 pt-6">
      <div className="mx-auto mb-4 h-1.5 w-12 rounded-full bg-ink/30" aria-hidden />
      <div className="rounded-2xl bg-white p-3 shadow-sm">
        <div className="mb-1.5 flex items-center gap-1.5 text-[12px] text-soft">
          <span className="grid size-4 place-items-center rounded bg-teal text-white">
            <BellRing className="size-3" aria-hidden />
          </span>
          <span>Draw Manager</span>
          <span aria-hidden>·</span>
          <span>এখন</span>
        </div>
        <p className="text-sm font-semibold break-words text-ink">{title || 'শিরোনাম'}</p>
        <p className="mt-0.5 text-[13px] break-words whitespace-pre-line text-muted">{body ? pushBody(body) : 'বার্তা এখানে দেখাবে'}</p>
      </div>
    </div>
  );
}
