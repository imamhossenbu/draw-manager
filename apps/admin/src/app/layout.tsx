import type { Metadata } from 'next';
import { Anek_Bangla } from 'next/font/google';
import Providers from './providers';
import './globals.css';

const anek = Anek_Bangla({ subsets: ['bengali', 'latin'], variable: '--font-anek', display: 'swap' });

export const metadata: Metadata = { title: 'ড্র ম্যানেজার অ্যাডমিন' };

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="bn" className={anek.variable}>
      <body>
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
