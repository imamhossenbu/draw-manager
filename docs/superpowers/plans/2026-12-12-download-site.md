# ডাউনলোড ওয়েবসাইট Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** `apps/web/`-এ একটা বাংলা স্ট্যাটিক পেজ, যেখান থেকে Draw Manager-এর APK সরাসরি নামে, GitHub Pages-এ চলবে।

**Architecture:** হাতে লেখা `index.html` + `styles.css`, কোনো build tool নেই। APK আর ছবি একই ফোল্ডারে। একটা Python (stdlib) চেক-স্ক্রিপ্ট পেজের লিংক, ফাইল আর লেখা সাইজ যাচাই করে। GitHub Actions `apps/web` ফোল্ডারটা Pages-এ তোলে।

**Tech Stack:** HTML, CSS, Google Fonts (Anek Bangla), Python 3 stdlib (চেক), GitHub Actions (`actions/upload-pages-artifact`, `actions/deploy-pages`)।

**Spec:** `docs/superpowers/specs/2026-12-12-download-site-design.md`

## Global Constraints

- ভাষা বাংলা, `<html lang="bn">`, সব সংখ্যা বাংলা অঙ্কে (ভার্সন ১.০.০, সাইজ, ধাপ)।
- রং আর গঠন canvas-এর `Main.dc.html` ("ডিজাইন ১ — সহজ সবুজ") অনুযায়ী: টিল `#0F8A80`, গাঢ় `#0B6B63`, পটভূমি `#F4F7F7`, লেখা `#0F2A28`, footer `#0A2422`; font Anek Bangla।
- অংশের ক্রম: header+hero, `#features`, `#screens`, `#flow`, `#roles`, `#trust`, `#download`, `#install`, `#faq`, footer।
- মূল APK `download/draw-manager.apk` (arm64-v8a); পুরনো ফোনেরটা `download/draw-manager-old-phones.apk` (armeabi-v7a)।
- লেখা: "Android ৭ বা নতুন"; ভার্সন `apps/mobile/pubspec.yaml`-এর `version` থেকে (এখন ১.০.০)।
- কোনো JavaScript framework নেই; বাইরের নেটওয়ার্ক শুধু Google Fonts।
- Footer-এ শুধু "© ২০২৬ ড্র ম্যানেজার" (যোগাযোগের তথ্য দেওয়া হয়নি)।
- ফোনের প্রস্থে (৩৬০px) কিছু পাশে বেরোবে না।

## Review Focus

1. লেখা সাইজ আর আসল ফাইলের সাইজ না মিললে মানুষ অবিশ্বাস করবে → চেক-স্ক্রিপ্ট মেলায় (Task 1)।
2. ফাইলের লিংক ভুল (404) → চেক-স্ক্রিপ্ট প্রতিটা `href`/`src` ফাইল খোঁজে (Task 1)।
3. GitHub Pages ঠিকানা `/draw-manager/`-এর নিচে চলে, তাই `/` দিয়ে শুরু লিংক ভাঙবে → সব লিংক relative, চেক-স্ক্রিপ্ট `/`-শুরু লিংক নিষেধ করে (Task 1)।
4. ৩৬০px ফোনে লম্বা বাংলা শব্দ/বোতাম বাইরে বেরোনো → Task 3-এ হেডলেস Chrome-এ ৩৬০px স্ক্রিনশট দেখে যাচাই।
5. ব্রাউজার APK-কে লেখা হিসেবে খুলে ফেলা → `<a download>` আর Pages-এর MIME; Task 3-এ deploy-এর পর `curl -I` দিয়ে `Content-Type` দেখা।

---

### Task 1: পেজ, CSS আর চেক-স্ক্রিপ্ট

**Files:**
- Create: `apps/web/index.html`, `apps/web/styles.css`, `apps/web/check.py`
- Create (খালি জায়গা, Task 2 আসল ফাইল দেবে): `apps/web/download/.gitkeep`, `apps/web/assets/.gitkeep`

**Interfaces:**
- Produces: `python3 apps/web/check.py` → সব ঠিক হলে `OK` ছাপে, exit 0; নইলে প্রতিটা সমস্যা এক লাইনে, exit 1।
- Produces: পেজ এই ফাইলগুলো দেখায় (Task 2 বানাবে): `assets/screen-day.png`, `assets/screen-calendar.png`, `assets/screen-draw.png`, `assets/qr.svg`, `assets/icon.svg`, `download/draw-manager.apk`, `download/draw-manager-old-phones.apk`।
- Produces: সাইজের লেখা এই আকারে, বোতামের ভেতরে: `<span data-size-of="download/draw-manager.apk">২৮ MB</span>` (MB এক দশমিক ছাড়া, ১ MB = 1,000,000 byte, রাউন্ড)।

- [ ] **Step 1: `check.py` লিখুন (আগে, পেজ ছাড়াই)।** এটা `apps/web/index.html` পড়ে (`html.parser`) আর যাচাই করে:
  - `<html lang="bn">` আর `<meta name="viewport">` আছে।
  - প্রতিটা `href`/`src` যা `http`, `#`, `mailto:` দিয়ে শুরু নয়, সেটা `/` দিয়ে শুরু নয় এবং `apps/web/`-এর নিচে ফাইল হিসেবে আছে।
  - প্রতিটা `data-size-of` span-এর বাংলা সংখ্যা = ফাইলের আসল সাইজ (উপরের নিয়মে)।
  - দুটো APK লিংকে `download` attribute আছে।
- [ ] **Step 2:** `python3 apps/web/check.py` চালান। Expected: FAIL (index.html নেই)।
- [ ] **Step 3:** `index.html` + `styles.css` লিখুন, canvas-এর `Main.dc.html` থেকে লেখা আর গঠন নিয়ে (canvas: https://claude.ai/artifact/UVNf1qiNHYCShMr8GL5emR; ফাইলটা `mcp__claude-artifacts__read_file` দিয়ে `project/Main.dc.html` পড়ুন)। পার্থক্য:
  - inline style-এর বদলে `styles.css`-এ class।
  - "অ্যাপের ভেতরটা দেখুন"-এ আঁকা ফোনের বদলে তিনটা `<img>` (উপরের ফাইলনাম, `alt` বাংলায়, `loading="lazy"`, `width`/`height` দেওয়া)।
  - ডাউনলোড অংশে মূল বোতাম + নিচে ছোট লিংক: "ইনস্টল না হলে পুরনো ফোনের জন্য এটা নিন (<span data-size-of=…>)"।
  - QR অংশ শুধু চওড়া স্ক্রিনে দেখায় (`@media (min-width: 900px)`), ফোনে লুকানো।
  - "Android ৭ বা নতুন"; FAQ-এ iPhone প্রশ্ন থাকবে।
  - `<title>ড্র ম্যানেজার — অ্যাপ ডাউনলোড</title>`, `meta description`, Open Graph title/description, `link rel="icon" href="assets/icon.svg"`।
- [ ] **Step 4:** Task 2-এর ফাইল এখনো নেই, তাই চেক শুধু সেই ফাইলগুলোর জন্য FAIL দেখাবে — অন্য কোনো লাইন নয়। আউটপুট দেখে নিশ্চিত হোন।
- [ ] **Step 5: Commit** `feat(web): download page from design 1, with a link and size check`

### Task 2: APK, স্ক্রিনশট, QR আর আইকন

**Files:**
- Create: `apps/web/download/draw-manager.apk`, `apps/web/download/draw-manager-old-phones.apk`, `apps/web/assets/screen-day.png`, `screen-calendar.png`, `screen-draw.png`, `qr.svg`, `icon.svg`
- Modify: `apps/web/index.html` (শুধু `data-size-of` লেখাগুলো আসল সাইজে)

**Interfaces:**
- Consumes: Task 1-এর ফাইলনাম আর `check.py`।

- [ ] **Step 1:** `cd apps/mobile && flutter build apk --release --split-per-abi --dart-define-from-file=env/dev.json`; `app-arm64-v8a-release.apk` → `draw-manager.apk`, `app-armeabi-v7a-release.apk` → `draw-manager-old-phones.apk` কপি।
- [ ] **Step 2:** এমুলেটরে (Pixel_7_2, TU1 `01300000001`/`test123`, কমিটি "Daily Test") light theme-এ তিনটা স্ক্রিনশট: কিস্তি ট্যাব (দিনের তালিকা), একটা নামের ক্যালেন্ডার sheet, ড্র ট্যাবের চাকা। `adb exec-out screencap -p`, তারপর `sips -Z 900` দিয়ে ছোট (প্রতিটা ≤ ২৫০ KB)।
- [ ] **Step 3:** `qr.svg` = `https://imamhossenbu.github.io/draw-manager/`-এর QR (`npx --yes qrcode -t svg -o apps/web/assets/qr.svg <url>`)। `icon.svg` = অ্যাপের ছক্কা-চিহ্ন (টিল চারকোনা, তিনটা সাদা বিন্দু), Task 1-এর header SVG-এর মতো।
- [ ] **Step 4:** `index.html`-এর সাইজ লেখা আসল সাইজে বসান।
- [ ] **Step 5:** `python3 apps/web/check.py` → Expected: `OK`।
- [ ] **Step 6: Commit** `feat(web): APKs, real app screens, QR and icon`

### Task 3: Pages deploy, ফোনে যাচাই আর README

**Files:**
- Create: `.github/workflows/pages.yml`
- Modify: `README.md` ("ডাউনলোড সাইট আপডেট" অংশ)

- [ ] **Step 1:** `pages.yml`: `main`-এ `apps/web/**` বদলালে আর হাতে (`workflow_dispatch`) চলে; ধাপ: checkout → `python3 apps/web/check.py` → `actions/configure-pages` → `actions/upload-pages-artifact` (`path: apps/web`, `check.py` বাদে) → `actions/deploy-pages`; permissions `pages: write`, `id-token: write`।
- [ ] **Step 2:** হেডলেস Chrome দিয়ে ৩৬০px আর ১২৮০px প্রস্থে স্ক্রিনশট (`"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless --screenshot=… --window-size=360,6000 file://…/apps/web/index.html`)। দেখে নিশ্চিত হোন: কিছু পাশে বেরোয়নি, ফোনে QR লুকানো।
- [ ] **Step 3:** README-তে: নতুন ভার্সন হলে Task 2-এর Step 1, 4, 5 আবার চালিয়ে push।
- [ ] **Step 4: Commit** `ci(web): deploy the download site to GitHub Pages`
- [ ] **Step 5 (controller, মালিকের অনুমতি নিয়ে):** branch `main`-এ merge + push, তারপর repo-র Settings › Pages › Source = GitHub Actions (`gh api -X POST repos/imamhossenbu/draw-manager/pages -f build_type=workflow`)। workflow সবুজ হলে `curl -sI https://imamhossenbu.github.io/draw-manager/download/draw-manager.apk` → `200`, আর ফোন/এমুলেটরে বোতাম চেপে APK নামে কিনা দেখা।
