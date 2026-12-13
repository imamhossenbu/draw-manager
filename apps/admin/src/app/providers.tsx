'use client';

import { useEffect, useState, type ReactNode } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { MutationCache, QueryCache, QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { clearRedirectGuard, onAuthFailure, setAuthLocation } from '@/features/auth/redirect';

export default function Providers({ children }: { children: ReactNode }) {
  const router = useRouter();
  const pathname = usePathname();
  useEffect(() => {
    setAuthLocation(router, pathname);
    if (pathname.startsWith('/login')) clearRedirectGuard();
  }, [router, pathname]);

  const [client] = useState(() => {
    const qc: QueryClient = new QueryClient({
      queryCache: new QueryCache({ onError: (e) => onAuthFailure(e, () => qc.clear()) }),
      mutationCache: new MutationCache({ onError: (e) => onAuthFailure(e, () => qc.clear()) }),
      defaultOptions: { queries: { retry: false, refetchOnWindowFocus: false } },
    });
    return qc;
  });
  return <QueryClientProvider client={client}>{children}</QueryClientProvider>;
}
