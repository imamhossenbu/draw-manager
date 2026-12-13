import { describe, expect, it, vi } from 'vitest';
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Pagination } from '@/components/ui/pagination';

describe('Pagination', () => {
  it('shows page count in Bangla and moves pages', async () => {
    const onPage = vi.fn();
    render(<Pagination page={1} pageSize={25} total={51} onPage={onPage} />);
    expect(screen.getByText('৩ পাতার ১')).toBeInTheDocument();
    expect(screen.getByText('১–২৫, মোট ৫১')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'আগের পাতা' })).toBeDisabled();
    await userEvent.click(screen.getByRole('button', { name: 'পরের পাতা' }));
    expect(onPage).toHaveBeenCalledWith(2);
  });

  it('disables next on the last page', () => {
    render(<Pagination page={3} pageSize={25} total={51} onPage={() => {}} />);
    expect(screen.getByText('৫১–৫১, মোট ৫১')).toBeInTheDocument();
    expect(screen.getByRole('button', { name: 'পরের পাতা' })).toBeDisabled();
  });
});
