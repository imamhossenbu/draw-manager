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
});
