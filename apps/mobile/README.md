# ড্র ম্যানেজার (Draw Manager) - mobile

Flutter Android app (ধাপ ১)। Backend: `../../supabase`। শুধু Android, iOS v1-এ নেই।

## আগে যা লাগবে
- Flutter 3.47.x (Dart SDK `^3.13.5`, `pubspec.yaml` দেখুন), Android SDK, একটা emulator বা USB-debug করা ফোন।
- Supabase আর Firebase প্রকল্পের মান (নিচে env দেখুন)।

## env সেটআপ
Secret repo-তে থাকে না। `env/dev.json` git-ignored।

```
cp env/example.json env/dev.json
```

তারপর `env/dev.json`-এ এই key-গুলোর মান বসান:
- `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` (শুধু publishable key, secret key কখনো না)
- `FIREBASE_API_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_ANDROID_APP_ID` (Firebase init এই dart-define মান থেকে হয়)
- `DOWNLOAD_URL` (force update-এ যে লিংকে পাঠানো হবে)

## চালানো
```
flutter pub get
flutter run --dart-define-from-file=env/dev.json
```

## test আর analyze
```
flutter test
flutter analyze
```
দুটোই পরিষ্কার থাকতে হবে। একটা guard test stock Material widget ব্যবহার আটকায়।

## release APK
```
flutter build apk --release --dart-define-from-file=env/dev.json
```
ফাইল: `build/app/outputs/flutter-apk/app-release.apk`

## signing
এখন release build debug key দিয়ে sign হয় (`android/app/build.gradle.kts`), তাই `key.properties` ছাড়াই build হয়। আসল release signing ধাপ ৩-এ।

## ফোল্ডার
- `lib/core/`: env, palette, surfaces, theme, theme_mode, phone, fmt, errors, version
- `lib/features/`: `auth`, `committees`, `gate`, `home`, `notifications`, `session`
- `lib/widgets/`: নিজেদের UI (AppTopBar, toast, AppDialog, calendar sheet, option card, AppLoader, ভাষা ও theme toggle)
- `assets/translations/`: `bn.json`, `en.json`

## UI নিয়ম
- Font: Anek Bangla (Hind Siliguri-র অঙ্ক পড়া যেত না, তাই বদল)।
- Style B, "soft elevated": রং `lib/core/palette.dart`, surface `lib/core/surfaces.dart`। নতুন রং বা shadow সরাসরি লিখবেন না।
- শুধু নিজেদের widget: stock Material widget (AppBar, SnackBar, AlertDialog, showDatePicker, CircularProgressIndicator ইত্যাদি) চলবে না, guard test ধরবে।
- Light ও dark দুটো theme; ডিফল্টে system অনুযায়ী। login, signup ও home-এ toggle আছে, পছন্দ সংরক্ষিত থাকে।
- ভাষা: বাং / EN toggle, পছন্দ সংরক্ষিত। সব লেখা `bn.json` ও `en.json`-এ, code-এ hard-code না।
- Home-এর countdown প্রতি সেকেন্ডে চলে।

## কোন ধাপে কী
**ধাপ ১:** Splash/gate (force update, maintenance), Login, Signup, বাধ্যতামূলক নতুন password, password ভুলে গেছি, push token নিবন্ধন, Home (কমিটির তালিকা, অপেক্ষমাণ অনুরোধ), কমিটি খোলা, code বা QR দিয়ে join, কমিটির সারাংশ ও সদস্য tab, ম্যানেজারের join অনুমোদন, app-ছাড়া সদস্য, code/QR, কমিটি সেটিংস, "কমিটি শুরু করুন"।

**ধাপ ২ (এখন):** কিস্তি tab (ইতিহাস; ম্যানেজার জমা লেখা, একসাথে অনেক নামের bulk জমা, বদলানো, মুছে ফেলা), ড্র tab (Realtime ডোনাট চাকা, ড্রয়ের তালিকা, "আবার দেখুন" replay, ড্রয়ের তারিখ বদল, ড্র বাতিল, টাকা হাতে দেওয়ার চিহ্ন), সদস্যের পাতায় নাম হস্তান্তর, push notification ছুঁলে সংশ্লিষ্ট tab-এ যাওয়া।

**দৈনিক কিস্তি:** কমিটি বানানোর সময় "প্রতি ড্রয়ে একবার" বা "প্রতিদিন" বেছে নেওয়া যায়। "প্রতিদিন" কমিটিতে প্রতি নামে প্রতিদিন কিস্তি, প্রতি ড্রয়ের পট নির্দিষ্ট (ম্যানেজার আসন্ন ড্রয়ের পট বদলাতে পারেন), আর ড্রয়ের তারিখ প্রতি N দিন বা মাসিক, ম্যানেজার তারিখ বদলাতে পারেন। কিস্তি tab-এ দিন বাছাই ও প্রতি নামের ক্যালেন্ডার (তারিখের পরিসর ধরে জমা লেখা); ড্র tab-এ জমা/লক্ষ্যমাত্রার বার, বাকি টাকা পরের ড্রয়ে যোগ (carry) এবং লক্ষ্যের নিচে থাকলে সতর্কতা। অনাদায়ী দিনে আগের exclude/সতর্কতার নিয়মই খাটে। reminder যায় ড্রয়ের আগের দিন ও ড্রয়ের দিন।

**ধাপ ৩:** Settings (profile, ছবি, email, ফোন ও password বদল), notification তালিকা, ড্রয়ের পুরো ইতিহাস, activity log, archive/মুছে ফেলা, account মুছে ফেলা, app icon ও splash, আসল release signing।

বিস্তারিত: `../../docs/superpowers/specs/2026-12-10-mobile-app-phases-design.md`
