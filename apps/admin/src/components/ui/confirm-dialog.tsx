'use client';

import { AlertCircle } from 'lucide-react';
import { useId, useRef, useState, type ReactNode } from 'react';
import { friendlyError } from '@/lib/errors';
import { Button } from './button';
import { Dialog } from './dialog';
import { inputClass } from './input';

export interface ConfirmDialogProps {
  open: boolean;
  /** Names the object: "'বন্ধু সমিতি' block করবেন?" */
  title: ReactNode;
  /** Says what will happen. */
  body: ReactNode;
  /** An action verb: "Block করুন", never "নিশ্চিত". */
  confirmLabel: string;
  tone: 'danger' | 'default';
  /** For the gravest actions: the phone/name the admin must type. */
  typeToConfirm?: string;
  /** How typed text and typeToConfirm are compared (default: trim). */
  normalize?: (s: string) => string;
  onConfirm: () => Promise<void>;
  onClose: () => void;
}

const trim = (s: string) => s.trim();

export function ConfirmDialog(props: ConfirmDialogProps) {
  // Remount the body on each open so typed text and errors start fresh.
  const [openCount, setOpenCount] = useState(0);
  const [wasOpen, setWasOpen] = useState(false);
  if (props.open !== wasOpen) {
    setWasOpen(props.open);
    if (props.open) setOpenCount((n) => n + 1);
  }
  return <ConfirmBody key={openCount} {...props} />;
}

function ConfirmBody({
  open,
  title,
  body,
  confirmLabel,
  tone,
  typeToConfirm,
  normalize = trim,
  onConfirm,
  onClose,
}: ConfirmDialogProps) {
  const [typed, setTyped] = useState('');
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const inputRef = useRef<HTMLInputElement>(null);
  const cancelRef = useRef<HTMLButtonElement>(null);
  const inputId = useId();

  const needsTyping = typeToConfirm !== undefined;
  const matches = !needsTyping || normalize(typed) === normalize(typeToConfirm);

  async function run() {
    if (!matches || busy) return;
    setBusy(true);
    setError(null);
    try {
      await onConfirm();
      setBusy(false);
      onClose();
    } catch (e) {
      setBusy(false);
      setError(friendlyError(e));
    }
  }

  return (
    <Dialog
      open={open}
      onClose={onClose}
      title={title}
      description={body}
      size="sm"
      role="alertdialog"
      dismissible={!busy}
      initialFocus={needsTyping ? inputRef : cancelRef}
      footer={
        <>
          <Button ref={cancelRef} variant="secondary" onClick={onClose} disabled={busy}>
            বাতিল
          </Button>
          <Button variant={tone === 'danger' ? 'danger' : 'primary'} onClick={run} disabled={!matches} loading={busy}>
            {confirmLabel}
          </Button>
        </>
      }
    >
      {(needsTyping || error) && (
        <form
          className="flex flex-col gap-3"
          onSubmit={(e) => {
            e.preventDefault();
            void run();
          }}
        >
          {needsTyping && (
            <div className="flex flex-col gap-1.5">
              <label htmlFor={inputId} className="text-sm text-muted">
                নিশ্চিত করতে নিচে লিখুন{' '}
                <span className="rounded bg-bg px-1.5 py-0.5 font-semibold text-ink ring-1 ring-line select-all">
                  {typeToConfirm}
                </span>
              </label>
              <input
                ref={inputRef}
                id={inputId}
                placeholder={typeToConfirm}
                value={typed}
                onChange={(e) => setTyped(e.target.value)}
                disabled={busy}
                autoComplete="off"
                spellCheck={false}
                className={inputClass()}
              />
            </div>
          )}
          {error && (
            <p role="alert" className="flex items-start gap-2 rounded-lg bg-bad/10 px-3 py-2.5 text-sm text-bad">
              <AlertCircle className="mt-0.5 size-4 shrink-0" aria-hidden />
              {error}
            </p>
          )}
        </form>
      )}
    </Dialog>
  );
}
