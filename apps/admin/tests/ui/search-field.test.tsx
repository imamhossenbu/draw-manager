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

describe('SearchField with a parent that owns the value', () => {
  it('a parent reset cancels the pending emit', () => {
    vi.useFakeTimers();
    const onChange = vi.fn();
    const { rerender } = render(<SearchField value="" onChange={onChange} placeholder="খুঁজুন" />);
    const input = screen.getByPlaceholderText('খুঁজুন');
    fireEvent.change(input, { target: { value: 'রহিম' } });
    act(() => vi.advanceTimersByTime(300));
    expect(onChange).toHaveBeenLastCalledWith('রহিম');
    rerender(<SearchField value="রহিম" onChange={onChange} placeholder="খুঁজুন" />);
    fireEvent.change(input, { target: { value: 'রহিম উ' } });
    rerender(<SearchField value="" onChange={onChange} placeholder="খুঁজুন" />); // "reset filters"
    expect(input).toHaveValue('');
    act(() => vi.advanceTimersByTime(1000));
    expect(onChange).toHaveBeenCalledTimes(1);
    expect(input).toHaveValue('');
  });

  it('a late echo of the emitted value does not drop newer keystrokes', () => {
    vi.useFakeTimers();
    const onChange = vi.fn();
    const { rerender } = render(<SearchField value="" onChange={onChange} placeholder="খুঁজুন" />);
    const input = screen.getByPlaceholderText('খুঁজুন');
    fireEvent.change(input, { target: { value: 'ab' } });
    act(() => vi.advanceTimersByTime(300));
    expect(onChange).toHaveBeenLastCalledWith('ab');
    fireEvent.change(input, { target: { value: 'abc' } });
    rerender(<SearchField value="ab" onChange={onChange} placeholder="খুঁজুন" />); // URL state catches up
    expect(input).toHaveValue('abc');
    act(() => vi.advanceTimersByTime(300));
    expect(onChange).toHaveBeenLastCalledWith('abc');
    expect(onChange).toHaveBeenCalledTimes(2);
  });
});
