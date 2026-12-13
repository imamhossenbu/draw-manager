import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, fireEvent, render, screen } from '@testing-library/react';
import { SearchField } from '@/components/ui/search-field';

afterEach(() => vi.useRealTimers());

describe('SearchField', () => {
  it('debounces onChange by 300ms', () => {
    vi.useFakeTimers();
    const onChange = vi.fn();
    render(<SearchField value="" onChange={onChange} placeholder="নাম বা ফোন" />);
    const input = screen.getByPlaceholderText('নাম বা ফোন');
    fireEvent.change(input, { target: { value: 'রহ' } });
    fireEvent.change(input, { target: { value: 'রহিম' } });
    act(() => vi.advanceTimersByTime(299));
    expect(onChange).not.toHaveBeenCalled();
    act(() => vi.advanceTimersByTime(1));
    expect(onChange).toHaveBeenCalledTimes(1);
    expect(onChange).toHaveBeenCalledWith('রহিম');
  });
});
