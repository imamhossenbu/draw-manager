# ড্র ম্যানেজার: Flutter app (Plan ২), ধাপে ধাপে

তারিখ: ২০২৬-১২-১০ · অবস্থা: মালিকের অনুমোদনের অপেক্ষায়

মূল design: [2026-12-09-draw-manager-design.md](2026-12-09-draw-manager-design.md)। কী বানানো হবে সব সেখানে আছে। এই doc শুধু **কোন ক্রমে** বানানো হবে সেটা ঠিক করে।

> চিহ্ন: **[মালিক]** = মালিক ঠিক করেছেন। **[আমার সিদ্ধান্ত]** = মালিক বদলাতে পারেন।

## কেন ধাপে ধাপে

প্রতিটা ধাপের শেষে মালিক নিজের ফোনে APK চালিয়ে দেখবেন। এতে ভুল আগে ধরা পড়বে, আর পরের ধাপ সেই মতামত নিয়ে শুরু হবে।

## Approaches

| পথ | ফল |
|---|---|
| **ক. তিন ধাপ, প্রতিটার শেষে চালানো যায় এমন APK** | **[মালিক] বেছে নিয়েছেন।** |
| খ. ২৪টা screen একসাথে, একটা বড় plan | বাদ: শেষের আগে ফোনে দেখা যায় না, ভুল জমে থাকে |

## ধাপগুলো

### ধাপ ১: কাঠামো, login, কমিটি খোলা ও join
- `apps/mobile` Flutter project; package `com.drawmanager.app` (Firebase-এ register করা); মেস ম্যানেজারের `apps/mobile` কাঠামো (Riverpod, go_router, easy_localization বাংলা/English, theme, `lib/features/<feature>/`)
- Design ক্যানভাসের রং, font আর component (কালো background, ফিরোজা #2DD4BF, Hind Siliguri)
- শুরু: Splash/gate (force update, maintenance, `app_config` থেকে), Login, Signup (`signup` Edge Function দিয়ে), নতুন password বাধ্যতামূলক, Password ভুলে গেছি (email code; email না থাকলে support যোগাযোগ)
- Push: FCM token নিবন্ধন (`register_device_token`), যাতে join অনুরোধের push এখনই আসে **[আমার সিদ্ধান্ত]**
- Home: আমার কমিটির তালিকা, অপেক্ষমাণ অনুরোধ
- কমিটি খোলা; code লিখে বা QR scan করে join
- কমিটির ভেতরে: সারাংশ আর সদস্য tab
- ম্যানেজার: join অনুরোধ অনুমোদন/প্রত্যাখ্যান (কয়টা নাম), app-ছাড়া সদস্য যোগ, নাম যোগ/বদল/মোছা, code/QR দেখানো ও বদলানো, কমিটি সেটিংস, "কমিটি শুরু করুন"
- Server-এর error code (`hint`) বাংলা/English বার্তায় অনুবাদ

### ধাপ ২: কিস্তি ও ড্র
কিস্তি tab (ড্র ধরে দিয়েছে/বাকি, bulk টিক), কিস্তি লেখা/বদল/মোছা, কিস্তির বদলের ইতিহাস; ড্রয়ের তারিখের তালিকা আর তারিখ বদল; ডোনাট চাকা (ফল server থেকে, Realtime-এ সবার ফোনে একসাথে ঘোরে), "আবার দেখুন", ড্র বাতিল, টাকা হাতে দেওয়ার চিহ্ন, নাম হস্তান্তর।

### ধাপ ৩: বাকি সব
Settings (profile, ছবি, email যোগ ও verify, ফোন বদল, password বদল, ভাষা, theme), notification তালিকা, ড্রয়ের পুরো ইতিহাস, activity log, ম্যানেজারের password reset, archive/মুছে ফেলা, account মুছে ফেলা, app icon ও splash, release APK।

## সীমা
- শুধু Android (iOS v1-এ নেই)।
- নিয়ম সব server-এ; app শুধু দেখায় আর RPC ডাকে। Backend বদলানো এই plan-এর কাজ না; কিছু লাগলে আলাদা করে মালিককে বলা হবে।
- Secret (service account, secret key) কখনো app-এ বা repo-তে না; app-এ শুধু Supabase URL আর publishable key।

## Builder-এর হাতে
- মেস ম্যানেজার থেকে কোন file কতটা নেওয়া
- QR scanner package, state-এর খুঁটিনাটি
- Test: phone normalize, error অনুবাদ, router-এর redirect-এর unit/widget test; বাকিটা ফোনে হাতে চালিয়ে দেখা
