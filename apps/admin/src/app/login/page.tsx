import { Suspense } from 'react';
import { LoginForm } from '@/features/auth/login-form';

export default function LoginPage() {
  return (
    <main className="grid min-h-dvh place-items-center px-4 py-10">
      <div className="w-full max-w-[400px] rounded-2xl border border-line bg-white p-7 shadow-[0_1px_2px_rgb(15_42_40/0.04)]">
        <h1 className="text-xl font-semibold text-ink">ড্র ম্যানেজার অ্যাডমিন</h1>
        <p className="mt-1 mb-6 text-sm text-soft">আপনার মোবাইল নম্বর ও পাসওয়ার্ড দিয়ে ঢুকুন।</p>
        <Suspense>
          <LoginForm />
        </Suspense>
      </div>
    </main>
  );
}
