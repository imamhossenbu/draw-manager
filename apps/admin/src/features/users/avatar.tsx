'use client';

import { useState } from 'react';
import { cn } from '@/components/ui/cn';

/** Profile picture, or the name's first letter on a tinted circle when missing or failing to load. */
export function Avatar({ name, url, className }: { name: string; url: string | null; className?: string }) {
  // Remembers which url failed, so a new url gets a fresh try.
  const [failedUrl, setFailedUrl] = useState<string | null>(null);
  const failed = url !== null && failedUrl === url;
  const base = cn('size-9 shrink-0 rounded-full', className);
  if (url && !failed) {
    // eslint-disable-next-line @next/next/no-img-element
    return <img src={url} alt={name} loading="lazy" onError={() => setFailedUrl(url)} className={cn(base, 'object-cover')} />;
  }
  return (
    <span aria-hidden data-testid="avatar-fallback" className={cn(base, 'grid place-items-center bg-band font-semibold text-teal-dark')}>
      {[...name.trim()][0] ?? '?'}
    </span>
  );
}
