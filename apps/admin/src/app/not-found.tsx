import Link from 'next/link';

export default function NotFound() {
  return (
    <main className="mx-auto max-w-md p-8 text-center">
      <h1 className="text-2xl font-semibold text-ink">পেজ পাওয়া যায়নি</h1>
      <p className="mt-2 text-muted">এই ঠিকানায় কিছু নেই।</p>
      <Link href="/" className="mt-6 inline-flex min-h-11 items-center rounded-lg bg-teal px-5 text-white">
        হোমে ফিরুন
      </Link>
    </main>
  );
}
