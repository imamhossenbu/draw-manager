import type { NextConfig } from 'next';
import { PHASE_PRODUCTION_BUILD } from 'next/constants';

export default function config(phase: string): NextConfig {
  if (phase === PHASE_PRODUCTION_BUILD) {
    for (const k of ['NEXT_PUBLIC_SUPABASE_URL', 'NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY']) {
      if (!process.env[k]) throw new Error(`${k} is required for next build`);
    }
  }
  return {
    output: 'export',
    basePath: '/draw-manager/admin',
    trailingSlash: true,
    images: { unoptimized: true },
  };
}
