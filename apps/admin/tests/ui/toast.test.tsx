import { describe, expect, it } from 'vitest';
import { act, render, screen } from '@testing-library/react';
import { ToastViewport, useToast } from '@/components/ui/toast';

function Trigger() {
  const toast = useToast();
  return (
    <>
      <button onClick={() => toast.success('সেভ হয়েছে')}>ok</button>
      <button onClick={() => toast.error('হয়নি')}>bad</button>
    </>
  );
}

describe('toast', () => {
  it('announces success and error messages', () => {
    render(<><Trigger /><ToastViewport /></>);
    act(() => screen.getByText('ok').click());
    act(() => screen.getByText('bad').click());
    expect(screen.getByRole('status')).toHaveTextContent('সেভ হয়েছে');
    expect(screen.getByRole('alert')).toHaveTextContent('হয়নি');
  });
});
