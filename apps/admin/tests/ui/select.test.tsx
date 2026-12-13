import { describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Select } from '@/components/ui/select';

const options = [
  { value: 'all', label: 'সব' },
  { value: 'running', label: 'চলমান' },
  { value: 'finished', label: 'শেষ' },
];

describe('Select', () => {
  it('opens a listbox and picks with the keyboard', async () => {
    const user = userEvent.setup();
    const onChange = vi.fn();
    render(<Select label="অবস্থা" value="all" onChange={onChange} options={options} />);
    const trigger = screen.getByRole('combobox', { name: 'অবস্থা' });
    expect(trigger).toHaveTextContent('সব');
    trigger.focus();
    await user.keyboard('{ArrowDown}');
    expect(screen.getByRole('listbox')).toBeInTheDocument();
    await user.keyboard('{ArrowDown}{Enter}');
    expect(onChange).toHaveBeenCalledWith('running');
    expect(screen.queryByRole('listbox')).not.toBeInTheDocument();
  });

  it('picks with the mouse and closes on Escape', async () => {
    const user = userEvent.setup();
    const onChange = vi.fn();
    render(<Select label="অবস্থা" value="all" onChange={onChange} options={options} />);
    await user.click(screen.getByRole('combobox'));
    await user.click(screen.getByRole('option', { name: 'শেষ' }));
    expect(onChange).toHaveBeenCalledWith('finished');
    await user.click(screen.getByRole('combobox'));
    await user.keyboard('{Escape}');
    expect(screen.queryByRole('listbox')).not.toBeInTheDocument();
  });
});
