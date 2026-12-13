'use client';

import { AnimatePresence, motion, useReducedMotion } from 'motion/react';
import { CheckCircle2, X, XCircle } from 'lucide-react';
import { useSyncExternalStore } from 'react';
import { cn } from './cn';

type Kind = 'success' | 'error';
interface Item { id: number; kind: Kind; msg: string }

// A tiny module store so any component can toast without a provider.
let items: Item[] = [];
let nextId = 1;
const listeners = new Set<() => void>();
const timers = new Map<number, ReturnType<typeof setTimeout>>();
const MAX = 3;
const DURATION: Record<Kind, number> = { success: 4000, error: 6500 };

function emit() {
  for (const l of listeners) l();
}

function dismiss(id: number) {
  clearTimeout(timers.get(id));
  timers.delete(id);
  items = items.filter((t) => t.id !== id);
  emit();
}

function push(kind: Kind, msg: string) {
  const id = nextId++;
  items = [...items, { id, kind, msg }].slice(-MAX);
  timers.set(id, setTimeout(() => dismiss(id), DURATION[kind]));
  emit();
}

const api = {
  success: (msg: string) => push('success', msg),
  error: (msg: string) => push('error', msg),
};

export function useToast(): { success: (msg: string) => void; error: (msg: string) => void } {
  return api;
}

function subscribe(l: () => void) {
  listeners.add(l);
  return () => listeners.delete(l);
}
const snapshot = () => items;
const empty: Item[] = [];
const serverSnapshot = () => empty;

/** Mount once in the app shell. Sits just below the topbar (--topbar-h). */
export function ToastViewport() {
  const list = useSyncExternalStore(subscribe, snapshot, serverSnapshot);
  const reduce = useReducedMotion();
  const successes = list.filter((t) => t.kind === 'success');
  const errors = list.filter((t) => t.kind === 'error');

  const render = (t: Item) => (
    <motion.div
      key={t.id}
      layout={!reduce}
      initial={reduce ? { opacity: 0 } : { opacity: 0, y: -8, scale: 0.98 }}
      animate={reduce ? { opacity: 1 } : { opacity: 1, y: 0, scale: 1 }}
      exit={reduce ? { opacity: 0 } : { opacity: 0, scale: 0.98, transition: { duration: 0.15 } }}
      transition={reduce ? { duration: 0 } : { type: 'spring', stiffness: 500, damping: 36 }}
      className="pointer-events-auto flex w-full items-start gap-3 rounded-xl border border-line bg-white py-3 pr-2 pl-3.5 shadow-lg shadow-ink/5"
    >
      {t.kind === 'success' ? (
        <CheckCircle2 className="mt-0.5 size-[18px] shrink-0 text-ok" aria-hidden />
      ) : (
        <XCircle className="mt-0.5 size-[18px] shrink-0 text-bad" aria-hidden />
      )}
      <p className="min-w-0 flex-1 py-px text-sm leading-relaxed text-ink">{t.msg}</p>
      <button
        type="button"
        onClick={() => dismiss(t.id)}
        aria-label="বার্তা বন্ধ করুন"
        className="-my-1.5 grid size-8 shrink-0 place-items-center rounded-md text-soft hover:bg-bg hover:text-ink pointer-coarse:size-11"
      >
        <X className="size-4" aria-hidden />
      </button>
    </motion.div>
  );

  return (
    <div
      className={cn(
        'pointer-events-none fixed inset-x-3 top-[calc(var(--topbar-h)+12px)] z-[60] flex flex-col items-center',
        'sm:inset-x-auto sm:right-5 sm:w-[380px] sm:items-end',
      )}
    >
      <div role="status" aria-live="polite" className="flex w-full flex-col gap-2">
        <AnimatePresence initial={false}>{successes.map(render)}</AnimatePresence>
      </div>
      <div role="alert" aria-live="assertive" className="flex w-full flex-col gap-2 not-empty:mt-2">
        <AnimatePresence initial={false}>{errors.map(render)}</AnimatePresence>
      </div>
    </div>
  );
}
