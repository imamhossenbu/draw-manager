# draw-manager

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
