'use client';

import { AnimatePresence, motion, useReducedMotion } from 'motion/react';
import { X } from 'lucide-react';
import { useId, useRef, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { cn } from './cn';
import { useModal, useMounted } from './use-modal';

export interface DrawerProps {
  open: boolean;
  onClose: () => void;
  /** Accessible name; shown as a header unless hideHeader. */
  title: string;
  side?: 'left' | 'right';
  hideHeader?: boolean;
  className?: string;
  children: ReactNode;
}

export function Drawer(props: DrawerProps) {
  const mounted = useMounted();
  if (!mounted) return null;
  return createPortal(
    <AnimatePresence>{props.open && <DrawerPanel key="drawer" {...props} />}</AnimatePresence>,
    document.body,
  );
}

function DrawerPanel({ onClose, title, side = 'left', hideHeader = false, className, children }: DrawerProps) {
  const reduce = useReducedMotion();
  const panel = useRef<HTMLDivElement>(null);
  const titleId = useId();
  useModal(true, panel, onClose);
  const offscreen = side === 'left' ? '-100%' : '100%';

  return (
    <div className="fixed inset-0 z-50">
      <motion.div
        className="absolute inset-0 bg-ink/40"
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        exit={{ opacity: 0 }}
        transition={{ duration: reduce ? 0 : 0.2 }}
        onClick={onClose}
        aria-hidden
      />
      <motion.div
        ref={panel}
        role="dialog"
        aria-modal="true"
        aria-labelledby={titleId}
        tabIndex={-1}
        className={cn(
          'absolute inset-y-0 flex w-[min(320px,86vw)] flex-col bg-white shadow-xl outline-none',
          side === 'left' ? 'left-0' : 'right-0',
          className,
        )}
        initial={reduce ? { opacity: 0 } : { x: offscreen }}
        animate={reduce ? { opacity: 1 } : { x: 0 }}
        exit={reduce ? { opacity: 0 } : { x: offscreen }}
        transition={reduce ? { duration: 0 } : { type: 'spring', stiffness: 380, damping: 38 }}
      >
        <div className={cn('flex h-14 items-center justify-between border-b border-line pr-2 pl-5', hideHeader && 'sr-only')}>
          <h2 id={titleId} className="text-[15px] font-semibold text-ink">
            {title}
          </h2>
          <button
            type="button"
            onClick={onClose}
            aria-label="বন্ধ করুন"
            className="grid size-11 place-items-center rounded-lg text-soft hover:bg-bg hover:text-ink"
          >
            <X className="size-[18px]" aria-hidden />
          </button>
        </div>
        <div className="min-h-0 flex-1 overflow-y-auto">{children}</div>
      </motion.div>
    </div>
  );
}
