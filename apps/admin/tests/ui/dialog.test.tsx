import { describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Dialog } from '@/components/ui/dialog';
import { Drawer } from '@/components/ui/drawer';

describe('Dialog', () => {
  it('moves focus inside, traps Tab and closes on Escape', async () => {
    const user = userEvent.setup();
    const onClose = vi.fn();
    render(
      <>
        <button>বাইরে</button>
        <Dialog open onClose={onClose} title="ম্যানেজার বদল" footer={<button>সেভ করুন</button>}>
          <input aria-label="নাম" />
        </Dialog>
      </>,
    );
    const dialog = screen.getByRole('dialog', { name: 'ম্যানেজার বদল' });
    expect(dialog).toHaveAttribute('aria-modal', 'true');
    const close = screen.getByRole('button', { name: 'বন্ধ করুন' });
    expect(close).toHaveFocus();
    await user.tab();
    expect(screen.getByLabelText('নাম')).toHaveFocus();
    await user.tab();
    expect(screen.getByRole('button', { name: 'সেভ করুন' })).toHaveFocus();
    await user.tab();
    expect(close).toHaveFocus();
    await user.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it('renders nothing when closed', () => {
    render(<Dialog open={false} onClose={() => {}} title="x" />);
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  });
});

describe('Drawer', () => {
  it('is a labelled modal that closes on Escape', async () => {
    const onClose = vi.fn();
    render(
      <Drawer open onClose={onClose} title="মেনু">
        <a href="#x">কমিটি</a>
      </Drawer>,
    );
    expect(screen.getByRole('dialog', { name: 'মেনু' })).toHaveAttribute('aria-modal', 'true');
    await userEvent.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledTimes(1);
  });
});
