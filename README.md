<div align="center">

<img src="docs/images/cover.webp" width="100%" alt="Draw Manager screenshots">

# Draw Manager

**Run a savings committee (ROSCA): instalments, draw dates and a spinning-wheel draw**

<img src="https://img.shields.io/badge/Flutter-02569B?style=flat-square&logo=flutter&logoColor=white" alt="Flutter">
<img src="https://img.shields.io/badge/Next.js-000000?style=flat-square&logo=nextdotjs&logoColor=white" alt="Next.js">
<img src="https://img.shields.io/badge/Supabase-3FCF8E?style=flat-square&logo=supabase&logoColor=white" alt="Supabase">
<img src="https://img.shields.io/badge/PostgreSQL-4169E1?style=flat-square&logo=postgresql&logoColor=white" alt="PostgreSQL">

</div>

---

কমিটি (ROSCA) চালানোর অ্যাপ: কিস্তির হিসাব, ড্রয়ের তারিখ আর চাকা ঘুরিয়ে ড্র।

- Design: [docs/superpowers/specs/2026-12-09-draw-manager-design.md](docs/superpowers/specs/2026-12-09-draw-manager-design.md)
- Plan ১ (backend): [docs/superpowers/plans/2026-12-09-draw-manager-1-backend.md](docs/superpowers/plans/2026-12-09-draw-manager-1-backend.md)
- Mobile app (Flutter, Android): [apps/mobile](apps/mobile/README.md): run, build আর UI নিয়ম

## Development

```
scripts/db-migrate.sh            # pending migration apply করা
scripts/db-migrate.sh --status   # applied / pending দেখা
scripts/db-test.sh               # supabase/tests/[0-9]*.sql চালানো (প্রতিটা rollback হয়)
```

`.env` লাগবে (`.env.example` দেখো)।

## ডাউনলোড সাইট আপডেট

সাইটটা `apps/web`-এ আছে। `main`-এ `apps/web`-এর কিছু বদলালে GitHub Actions নিজেই সেটা GitHub Pages-এ তুলে দেয় (https://imamhossenbu.github.io/draw-manager/)।

নতুন ভার্সন বেরোলে:

1. APK বানান: `cd apps/mobile && flutter build apk --release --split-per-abi --dart-define-from-file=env/dev.json`
   (`env/dev.json`-এ `DOWNLOAD_URL` = `https://imamhossenbu.github.io/draw-manager/` থাকতে হবে, নইলে "আপডেট লাগবে" স্ক্রিনে ডাউনলোড বোতাম আসবে না।)
   APK আসল চাবি দিয়ে সই হয়, যদি `apps/mobile/android/key.properties` থাকে (git-এ নেই; চাবি আর তার ব্যাকআপ `~/draw-manager-keys/`-এ, সেটার README দেখুন)। এই ফাইল না থাকলে পরীক্ষার চাবি দিয়ে সই হবে, আর সেই APK মানুষের ফোনে আপডেট হিসেবে বসবে না।
2. কপি করুন: `app-arm64-v8a-release.apk` → `apps/web/download/draw-manager.apk`, আর `app-armeabi-v7a-release.apk` → `apps/web/download/draw-manager-old-phones.apk`
3. `apps/web/index.html`-এ ভার্সন নম্বর আর দুই ফাইলের সাইজ (বাংলা অঙ্কে, MB) বদলান।
4. যাচাই করুন: `python3 apps/web/check.py` → `OK` লিখতে হবে। সাইজ না মিললে এটা বলে দেবে কোনটা।
5. commit করে `main`-এ push করুন।

## অ্যাডমিন প্যানেল

মালিক ও টিমের ওয়েব প্যানেল `apps/admin`-এ (Next.js static export)। লাইভ ঠিকানা: https://imamhossenbu.github.io/draw-manager/admin/

**লোকালে চালানো**

1. `apps/admin/.env.local` বানান (git-এ নেই) এবং দুটো মান বসান:
   - `NEXT_PUBLIC_SUPABASE_URL`: Supabase প্রজেক্টের URL
   - `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`: Supabase-এর publishable (anon) key
   দুটোই `apps/mobile/env/dev.json`-এ আছে। service_role key কখনো এখানে বসাবেন না।
2. `cd apps/admin && npm ci && npm run dev`
3. খুলুন http://localhost:3000/draw-manager/admin/

মান না থাকলে `next build` স্পষ্ট error দিয়ে থেমে যায়।

**Deploy কীভাবে হয়**

`main`-এ `apps/admin` বা `apps/web` বদলালে `.github/workflows/pages.yml` চলে: ডাউনলোড পেজ যাচাই, তারপর admin-এর `npm ci`, `npm run lint`, `npm test`, `npm run build`; শেষে ডাউনলোড সাইটের সঙ্গে `out/` কপি হয় `_site/admin/`-এ আর GitHub Pages-এ যায়। lint, test বা build ফেল করলে কিছুই deploy হয় না।

build-এর দুটো মান GitHub repository **variables** থেকে আসে (secrets নয়; এগুলো ব্রাউজারে যায়, গোপন নয়)। Settings, Secrets and variables, Actions, Variables ট্যাবে ঠিক এই নামে বানান:

- `NEXT_PUBLIC_SUPABASE_URL`
- `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`

**প্রথম Super Admin**

প্যানেলে ঢোকার আগে অন্তত একজন Super Admin লাগে। তিনি অ্যাপে আগে থেকে রেজিস্টার করা থাকতে হবে। তারপর `.env` ঠিক রেখে:

```
scripts/bootstrap-super-admin.sh <ফোন>
```

ফোন যেকোনো ফরম্যাটে চলে (`01712345678`, `+8801712345678`)। এরপর বাকি অ্যাডমিন প্যানেলের "টিম" পেজ থেকে যোগ হবে।
