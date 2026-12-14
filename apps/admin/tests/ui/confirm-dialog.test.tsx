import { describe, expect, it, vi } from 'vitest';
import { render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { ConfirmDialog } from '@/components/ui/confirm-dialog';

function setup(onConfirm: () => Promise<void>, extra: Partial<React.ComponentProps<typeof ConfirmDialog>> = {}) {
  const onClose = vi.fn();
  render(
    <ConfirmDialog
      open
      title="'রহিম' block করবেন?"
      body="রহিম আর অ্যাপে ঢুকতে পারবেন না।"
      confirmLabel="Block করুন"
      tone="danger"
      typeToConfirm="01812990011"
      onConfirm={onConfirm}
      onClose={onClose}
      {...extra}
    />,
  );
  return { onClose };
}

describe('ConfirmDialog', () => {
  it('is an accessible modal with the object name in the title', () => {
    setup(vi.fn().mockResolvedValue(undefined));
    const dialog = screen.getByRole('alertdialog');
    expect(dialog).toHaveAttribute('aria-modal', 'true');
    expect(dialog).toHaveAccessibleName("'রহিম' block করবেন?");
  });

  it('the confirm field shows the text to type as its placeholder', () => {
    setup(vi.fn().mockResolvedValue(undefined));
    expect(screen.getByRole('textbox')).toHaveAttribute('placeholder', '01812990011');
  });

  it('keeps the action disabled until the typed text matches, then confirms once', async () => {
    const user = userEvent.setup();
    const onConfirm = vi.fn().mockResolvedValue(undefined);
    setup(onConfirm);
    const button = screen.getByRole('button', { name: 'Block করুন' });
    const input = screen.getByRole('textbox');
    expect(button).toBeDisabled();
    await user.type(input, '01812990012');
    expect(button).toBeDisabled();
    await user.clear(input);
    await user.type(input, '01812990011');
    expect(button).toBeEnabled();
    await user.click(button);
    await waitFor(() => expect(onConfirm).toHaveBeenCalledTimes(1));
  });

  it('stays open and shows the friendly error when onConfirm rejects', async () => {
    const user = userEvent.setup();
    const onConfirm = vi.fn().mockRejectedValue({ hint: 'ADMIN_TARGET' });
    const { onClose } = setup(onConfirm);
    await user.type(screen.getByRole('textbox'), '01812990011');
    await user.click(screen.getByRole('button', { name: 'Block করুন' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('অ্যাডমিনের ওপর এই কাজ করা যায় না');
    expect(screen.getByRole('alertdialog')).toBeInTheDocument();
    expect(onClose).not.toHaveBeenCalled();
    expect(screen.getByRole('button', { name: 'Block করুন' })).toBeEnabled();
  });

  it('closes after a successful confirm', async () => {
    const user = userEvent.setup();
    const { onClose } = setup(vi.fn().mockResolvedValue(undefined), { typeToConfirm: undefined });
    expect(screen.queryByRole('textbox')).not.toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Block করুন' }));
    await waitFor(() => expect(onClose).toHaveBeenCalledTimes(1));
  });

  it('uses the normalize prop for comparison', async () => {
    const user = userEvent.setup();
    setup(vi.fn().mockResolvedValue(undefined), { normalize: (s) => s.replace(/\D/g, '') });
    await user.type(screen.getByRole('textbox'), '01812-990011');
    expect(screen.getByRole('button', { name: 'Block করুন' })).toBeEnabled();
  });

  it('closes on Escape', async () => {
    const user = userEvent.setup();
    const { onClose } = setup(vi.fn().mockResolvedValue(undefined));
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledTimes(1);
  });
});
