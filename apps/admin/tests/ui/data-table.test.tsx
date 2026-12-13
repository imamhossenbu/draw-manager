import { describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { DataTable } from '@/components/ui/table';

interface Row { id: string; name: string }
const columns = [{ key: 'name', header: 'নাম', cell: (r: Row) => r.name }];
const card = (r: Row) => <div>কার্ড {r.name}</div>;

describe('DataTable', () => {
  it('shows the empty node when there are no rows', () => {
    render(<DataTable columns={columns} rows={[]} loading={false} empty={<p>কোনো কমিটি নেই</p>} mobileCard={card} />);
    expect(screen.getByText('কোনো কমিটি নেই')).toBeInTheDocument();
    expect(screen.queryAllByTestId('skeleton-row')).toHaveLength(0);
  });

  it('shows skeleton rows while loading', () => {
    render(<DataTable columns={columns} rows={[]} loading empty={<p>কোনো কমিটি নেই</p>} mobileCard={card} />);
    expect(screen.getAllByTestId('skeleton-row').length).toBeGreaterThan(0);
    expect(screen.queryByText('কোনো কমিটি নেই')).not.toBeInTheDocument();
  });

  it('renders rows as table and mobile cards and handles row click', async () => {
    const onRowClick = vi.fn();
    const rows = [{ id: '1', name: 'বন্ধু সমিতি' }];
    render(<DataTable columns={columns} rows={rows} loading={false} empty={null} mobileCard={card} onRowClick={onRowClick} />);
    expect(screen.getByRole('columnheader', { name: 'নাম' })).toBeInTheDocument();
    expect(screen.getByText('কার্ড বন্ধু সমিতি')).toBeInTheDocument();
    await userEvent.click(screen.getByRole('cell', { name: 'বন্ধু সমিতি' }));
    expect(onRowClick).toHaveBeenCalledWith(rows[0]);
  });

  it('a button inside a cell runs its own action, not onRowClick (click and Enter)', async () => {
    const user = userEvent.setup();
    const onRowClick = vi.fn();
    const onCellAction = vi.fn();
    const rows = [{ id: '1', name: 'বন্ধু সমিতি' }];
    const cols = [
      ...columns,
      { key: 'act', header: 'কাজ', cell: () => <button onClick={onCellAction}>খুলুন</button> },
    ];
    const cardWithButton = () => <button onClick={onCellAction}>কার্ডে খুলুন</button>;
    render(<DataTable columns={cols} rows={rows} loading={false} empty={null} mobileCard={cardWithButton} onRowClick={onRowClick} />);

    const cellButton = screen.getByRole('button', { name: 'খুলুন' });
    await user.click(cellButton);
    expect(onCellAction).toHaveBeenCalledTimes(1);
    cellButton.focus();
    await user.keyboard('{Enter}');
    expect(onCellAction).toHaveBeenCalledTimes(2);

    await user.click(screen.getByText('কার্ডে খুলুন'));
    expect(onCellAction).toHaveBeenCalledTimes(3);
    expect(onRowClick).not.toHaveBeenCalled();

    // The row itself still responds to Enter.
    screen.getByRole('cell', { name: 'বন্ধু সমিতি' }).closest('tr')!.focus();
    await user.keyboard('{Enter}');
    expect(onRowClick).toHaveBeenCalledTimes(1);
  });
});
