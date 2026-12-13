'use client';

import { AnimatePresence, motion, useReducedMotion } from 'motion/react';
import { X } from 'lucide-react';
import { useId, useRef, type ReactNode, type RefObject } from 'react';
import { createPortal } from 'react-dom';
import { cn } from './cn';
import { useModal, useMounted } from './use-modal';

export interface DialogProps {
  open: boolean;
  onClose: () => void;
  title: ReactNode;
  description?: ReactNode;
  children?: ReactNode;
  footer?: ReactNode;
  size?: 'sm' | 'md' | 'lg';
  /** false while a request runs: Escape, backdrop and × do nothing. */
  dismissible?: boolean;
  initialFocus?: RefObject<HTMLElement | null>;
  role?: 'dialog' | 'alertdialog';
}

const SIZES = { sm: 'max-w-md', md: 'max-w-lg', lg: 'max-w-2xl' };

export function Dialog(props: DialogProps) {
  const mounted = useMounted();
  if (!mounted) return null;
  return createPortal(
    <AnimatePresence>{props.open && <DialogPanel key="dialog" {...props} />}</AnimatePresence>,
    document.body,
  );
}

function DialogPanel({
  onClose,
  title,
  description,
  children,
  footer,
  size = 'md',
  dismissible = true,
  initialFocus,
  role = 'dialog',
}: DialogProps) {
  const reduce = useReducedMotion();
  const panel = useRef<HTMLDivElement>(null);
  const titleId = useId();
  const descId = useId();
  const tryClose = () => {
    if (dismissible) onClose();
  };
  useModal(true, panel, tryClose, initialFocus);

  return (
    <div className="fixed inset-0 z-50 flex items-end justify-center p-0 sm:items-center sm:p-6">
      <motion.div
        className="absolute inset-0 bg-ink/40 backdrop-blur-[2px]"
        initial={{ opacity: 0 }}
        animate={{ opacity: 1 }}
        exit={{ opacity: 0 }}
        transition={{ duration: reduce ? 0 : 0.18 }}
        onClick={tryClose}
        aria-hidden
      />
      <motion.div
        ref={panel}
        role={role}
        aria-modal="true"
        aria-labelledby={titleId}
        aria-describedby={description ? descId : undefined}
        tabIndex={-1}
        className={cn(
          'relative flex max-h-[90dvh] w-full flex-col rounded-t-2xl bg-white shadow-xl outline-none sm:rounded-2xl',
          SIZES[size],
        )}
        initial={reduce ? { opacity: 0 } : { opacity: 0, y: 16, scale: 0.98 }}
        animate={reduce ? { opacity: 1 } : { opacity: 1, y: 0, scale: 1 }}
        exit={reduce ? { opacity: 0 } : { opacity: 0, y: 8, scale: 0.98 }}
        transition={reduce ? { duration: 0 } : { type: 'spring', stiffness: 420, damping: 34, mass: 0.8 }}
      >
        <div className="flex items-start gap-3 px-6 pt-5">
          <div className="min-w-0 flex-1">
            <h2 id={titleId} className="text-[17px] leading-snug font-semibold text-ink">
              {title}
            </h2>
            {description && (
              <div id={descId} className="mt-1.5 text-sm leading-relaxed text-muted">
                {description}
              </div>
            )}
          </div>
          <button
            type="button"
            onClick={tryClose}
            disabled={!dismissible}
            aria-label="বন্ধ করুন"
            className="-mt-1 -mr-2 grid size-11 shrink-0 place-items-center rounded-lg text-soft transition-colors hover:bg-bg hover:text-ink disabled:opacity-40"
          >
            <X className="size-[18px]" aria-hidden />
          </button>
        </div>
        {children && <div className="overflow-y-auto px-6 pt-4">{children}</div>}
        {footer && (
          <div className="mt-5 flex flex-col-reverse gap-2 border-t border-line bg-bg/60 px-6 py-4 sm:flex-row sm:justify-end sm:rounded-b-2xl">
            {footer}
          </div>
        )}
        {!footer && <div className="pb-6" />}
      </motion.div>
    </div>
  );
}
