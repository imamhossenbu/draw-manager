import { afterEach, describe, expect, it, vi } from 'vitest';
import { fireEvent, render, screen } from '@testing-library/react';
import { Avatar } from '@/features/users/avatar';
import { shrinkImage } from '@/features/account/shrink-image';
import { friendlyError } from '@/lib/errors';

afterEach(() => vi.unstubAllGlobals());

describe('shrinkImage', () => {
  it('an image the browser cannot open rejects with BAD_IMAGE', async () => {
    vi.stubGlobal('createImageBitmap', vi.fn().mockRejectedValue(new DOMException('decode', 'InvalidStateError')));
    await expect(shrinkImage(new File(['h'], 'a.heic', { type: 'image/heic' }))).rejects.toMatchObject({ hint: 'BAD_IMAGE' });
  });
  it('BAD_IMAGE says to pick another format, not to retry', () => {
    expect(friendlyError({ hint: 'BAD_IMAGE', message: 'x' })).toBe('এই ছবি খোলা যায়নি; JPG, PNG বা WebP দিন');
  });
});

describe('Avatar', () => {
  it('a new url after a failed one shows the new photo', () => {
    const { rerender } = render(<Avatar name="রহিম" url="https://x/a.jpg" />);
    fireEvent.error(screen.getByRole('img'));
    expect(screen.getByTestId('avatar-fallback')).toBeInTheDocument();
    rerender(<Avatar name="রহিম" url="https://x/b.jpg" />);
    expect(screen.getByRole('img')).toHaveAttribute('src', 'https://x/b.jpg');
  });
});
