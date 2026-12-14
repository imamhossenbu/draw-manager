const SIZE = 512;

/** Centred square crop, scaled to 512px, as JPEG 0.8 (the app does the same). */
export async function shrinkImage(f: File): Promise<Blob> {
  let img: ImageBitmap;
  try {
    img = await createImageBitmap(f);
  } catch {
    // e.g. HEIC in Chrome: retrying never helps, another format does.
    throw { hint: 'BAD_IMAGE', message: 'image could not be decoded' };
  }
  try {
    const side = Math.min(img.width, img.height);
    const out = Math.min(SIZE, side);
    const canvas = document.createElement('canvas');
    canvas.width = out;
    canvas.height = out;
    const ctx = canvas.getContext('2d');
    if (!ctx) throw new Error('canvas unavailable');
    ctx.fillStyle = '#fff'; // transparent PNGs get a white background, not black
    ctx.fillRect(0, 0, out, out);
    ctx.drawImage(img, (img.width - side) / 2, (img.height - side) / 2, side, side, 0, 0, out, out);
    return await new Promise<Blob>((resolve, reject) =>
      canvas.toBlob((b) => (b ? resolve(b) : reject(new Error('encode failed'))), 'image/jpeg', 0.8),
    );
  } finally {
    img.close();
  }
}
