# Super Admin Panel — ডিজাইন (২০২৬-১২-১৩)

মূল ডিজাইন: `2026-12-09-draw-manager-design.md` §3 (Super admin), §12 (admin table), §13 (panel)। এই ডক সেটাকে বাস্তব রূপ দেয় এবং যেখানে বদলেছে তা বলে দেয়।

## ১. উদ্দেশ্য ও কেন

অ্যাপ এখন আসল ইউজারদের হাতে (ডাউনলোড সাইট লাইভ ২০২৬-১২-১২)। মালিকের এখন সাপোর্ট দেওয়ার হাতিয়ার দরকার: কেউ পাসওয়ার্ড ভুলে গেলে রিসেট, ম্যানেজার হারিয়ে গেলে নতুন ম্যানেজার, গোলমেলে কমিটি/ইউজার block, সবাইকে ঘোষণা, জোর করে আপডেট/maintenance। মালিক পরে আরও লোক (সাপোর্ট টিম) ঢোকাবেন, তাই role ও permission সহ টিম ব্যবস্থাও এখনই লাগবে **[মালিক, ২০২৬-১২-১৩: "আরও কাউকে ঢোকাবো... সব করো"]**।

সফলতা: মালিক ফোন বা ল্যাপটপ থেকে `https://imamhossenbu.github.io/draw-manager/admin/` খুলে, অ্যাপের ফোন+পাসওয়ার্ড দিয়ে ঢুকে, উপরের সব কাজ নিজে করতে পারবেন; টিমের লোক শুধু তার অনুমতির কাজ দেখবে ও করতে পারবে; প্রতিটা কাজ audit log-এ থাকবে।

## ২. Goals / Non-goals / Anti-goals

**Goals (v1):** অ্যাপে notification তালিকা (§৮), Login, Dashboard, কমিটি (তালিকা, খোঁজা, বিস্তারিত, block, ম্যানেজার বদল), ইউজার (তালিকা, খোঁজা, বিস্তারিত, অস্থায়ী পাসওয়ার্ড, সব device থেকে logout, block), Notification পাঠান (broadcast), App control, Audit log, Admin টিম ও role।

**Non-goals (v1):** support ticket, report, manager-দের সাথে chat, অ্যাপের ভেতরে password-reset অনুরোধ (মূল ডিজাইন §5: v1-এ নেই, support নম্বরের মাধ্যমে), scheduled broadcast (তাৎক্ষণিক পাঠানোই যথেষ্ট), CSV export, dark mode toggle।

**Anti-goals (কাজ করলেও ব্যর্থ):**
- কোনো গোপন key (service_role) ব্রাউজারে বা repo-তে যাওয়া।
- প্যানেল UI কোনো বোতাম লুকালেও সার্ভার সেটা না আটকানো — প্রতিটা অনুমতি ডাটাবেসে/Edge Function-এ যাচাই হবে, UI শুধু লুকায়।
- Super admin কিস্তি লেখা বা ড্র করা (মূল ডিজাইন §3: নিষেধ) — প্যানেল শুধু দেখে, এগুলো করে না।
- অস্থায়ী পাসওয়ার্ড কোথাও সংরক্ষণ বা log করা।
- Flutter-default/টেমপ্লেট-চেহারা: প্যানেল অ্যাপ ও ডাউনলোড সাইটের পরিচয় (Anek Bangla, রং) মেনে চলবে।

## ৩. সীমাবদ্ধতা

- **Hosting: GitHub Pages, static only [মালিক: /admin-এ রাখো]।** কোনো server নেই → Next.js `output: 'export'`, `basePath: '/draw-manager/admin'`। ফলে: server actions, route handlers, middleware, `cookies()` নেই; সব ডাটা ব্রাউজার থেকে supabase-js দিয়ে। Dynamic route (`/committees/[id]`) static export-এ চলে না (`generateStaticParams` লাগে) → বিস্তারিত পেজ query string দিয়ে: `/committees/view?id=…`, client-এ `useSearchParams`। `.nojekyll` দরকার নেই কারণ Actions-এর `upload-pages-artifact` দিয়ে deploy হয় (Jekyll চলে না)।
- **Framework: Next.js [মালিক]**, TypeScript, App Router, Tailwind v4 — মেস ম্যানেজারের `apps/admin`-এর সাথে মিল রেখে (একই version লাইন: next 16, react 19, tailwind 4, motion)।
- **Session:** supabase-js browser client, localStorage-এ session (cookie লাগবে না)। অ্যাপের সাথে একই Supabase Auth।
- **Login:** অ্যাপের মতো ফোন + পাসওয়ার্ড; ফোন normalize করে `<8801XXXXXXXXX>@phone.drawmanager.app` email দিয়ে `signInWithPassword` (`apps/mobile/lib/core/phone.dart` এর নিয়ম)।
- **Public config:** Supabase URL ও publishable (anon) key build-time env (`NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`) — এগুলো গোপন নয় (অ্যাপের APK-তেও আছে); GitHub Actions-এ repository variable হিসেবে রাখা হবে, `.env.local` gitignored।
- **Supabase project:** wxwicuoodotbbjzwvxom (লাইভ)। নতুন migration ও Edge Function লাইভে দেওয়ার আগে মালিকের OK লাগবে।

## ৪. Approaches (কীভাবে বানানো)

| পথ | কী | trade-off |
|---|---|---|
| **A. Next.js static export, apps/admin, একই Pages site-এ /admin [বেছে নেওয়া]** | আলাদা Next.js app, build করে `_site/admin/`-এ কপি | মালিকের চাওয়া (Next.js + /admin) পূরণ; খরচ শূন্য; server না থাকায় সব RPC/Edge Function-নির্ভর — যেটা নিরাপত্তার দিক থেকে এমনিতেই ঠিক পথ |
| B. Next.js server mode, Vercel-এ, ডোমেইন /admin-এ proxy | মেস ম্যানেজারের কোড প্রায় হুবহু | দ্বিতীয় hosting, GitHub Pages থেকে proxy করা যায় না → /admin শর্ত ভাঙে |
| C. plain HTML/JS, apps/web/admin | build ছাড়া | মালিক Next.js চেয়েছেন; বড় প্যানেলে রক্ষণাবেক্ষণ কঠিন |

মালিক Next.js ও /admin বলে দিয়েছেন; A-ই একমাত্র পথ যা দুটোই মানে।

## ৫. Folder structure [আমার সিদ্ধান্ত]

```
apps/admin/
  package.json, next.config.ts, tsconfig.json, eslint.config.mjs, postcss/tailwind config
  .env.example                      # NEXT_PUBLIC_SUPABASE_URL, NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY
  public/                            # favicon, logo
  src/
    app/
      layout.tsx                     # html lang="bn", Anek Bangla font, providers
      globals.css                    # Tailwind + design tokens
      login/page.tsx
      (panel)/
        layout.tsx                   # AdminGate (session + admin_me) + AppShell (sidebar/topbar)
        page.tsx                     # Dashboard
        committees/page.tsx          # তালিকা
        committees/view/page.tsx     # ?id=
        users/page.tsx
        users/view/page.tsx          # ?id=
        broadcast/page.tsx
        app-control/page.tsx
        audit/page.tsx
        team/page.tsx                # admins + roles (tabs)
        account/page.tsx             # নিজের প্রোফাইল, পাসওয়ার্ড বদল, logout
      not-found.tsx
    components/
      ui/                            # Button, Input, Select, Badge, Card, Dialog, ConfirmDialog, Toast,
                                     # Table, Pagination, EmptyState, Skeleton, StatCard, Tabs, Drawer
      layout/                        # Sidebar, Topbar, MobileNav, PageHeader
    features/
      auth/                          # useSession, useAdmin (admin_me), AdminGate, Can (permission)
      committees/                    # api.ts (RPC calls + types), components
      users/
      broadcast/
      app-control/
      audit/
      team/
      dashboard/
    lib/
      supabase.ts                    # single browser client
      phone.ts                       # normalize + email (অ্যাপের নিয়মের কপি)
      format.ts                      # বাংলা সংখ্যা, টাকা (৳১০,০০০), তারিখ (Asia/Dhaka)
      errors.ts                      # RPC hint → বাংলা বার্তা
      permissions.ts                 # permission key-এর তালিকা ও বাংলা নাম
  tests/                             # vitest: lib/* এবং features/*/api mapping
```

নিয়ম: পেজ ফাইল পাতলা; ডাটা আনা `features/<x>/api.ts`-এ; UI primitive `components/ui`-এ, কোনো feature-নির্ভরতা নেই। ডাটা আনার জন্য `@tanstack/react-query` (cache, loading/error অবস্থা, mutation-এর পরে refetch) **[আমার সিদ্ধান্ত]**।

## ৬. Visual design [আমার সিদ্ধান্ত, প্রচলিত admin pattern অনুসারে]

গবেষণা থেকে নেওয়া নীতি (AdminLTE 2026 guide, Smashing Magazine "dangerous actions", Elastic EUI confirmation prompts, Stripe dashboard-এর ঘন টেবিল):

- **Layout:** বামে fixed sidebar ২৪০px (icon + বাংলা লেবেল), উপরে পাতলা topbar (পেজের নাম, breadcrumb, নিজের avatar মেনু)। ট্যাবলেটে sidebar icon-only, ফোনে (<৭৬৮px) hamburger → drawer। কনটেন্ট সর্বোচ্চ ~১২৮০px।
- **রং:** অ্যাপ/ডাউনলোড সাইটের brand রং (`apps/web/styles.css` থেকে token নেওয়া) primary হিসেবে; বাকিটা নিরপেক্ষ ধূসর; status রং — সবুজ (চলমান/সক্রিয়), হলুদ (setup/অপেক্ষমাণ), লাল (blocked/বিপজ্জনক), ধূসর (শেষ)। হালকা থিম (dark mode v1-এ নেই)।
- **টাইপোগ্রাফি:** Anek Bangla সব জায়গায়; সংখ্যা বাংলা অঙ্কে, tabular (টেবিলে কলাম মেলানো); টাকা `৳১০,০০০`।
- **টেবিল:** ঘন কিন্তু পড়ার মতো (সারি ~৪৮px), উপরে খোঁজার ঘর + ফিল্টার chip, server-side pagination (২৫/পেজ), সারিতে ক্লিক করলে বিস্তারিত; ফোনে টেবিল কার্ড-তালিকায় রূপ নেয়; touch target ≥৪৪px।
- **অবস্থা:** প্রতিটা তালিকায় skeleton loading, খালি অবস্থা (ছবি/আইকন + বাক্য), error অবস্থা (আবার চেষ্টা বোতাম)।
- **বিপজ্জনক কাজ:** লাল বোতাম, পেজ হেডারের "আরও" মেনুতে বা বিস্তারিত পেজের নিচে "বিপদ অঞ্চল" কার্ডে। Confirm dialog নির্দিষ্ট: বস্তুর নাম বলে ("'বন্ধু সমিতি' block করবেন?"), কী হবে বলে, বোতামে ক্রিয়া ("Block করুন", "নিশ্চিত" নয়)। সবচেয়ে গুরুতর কাজে (ইউজার block, অ্যাডমিন সরানো) নাম/ফোন টাইপ করে নিশ্চিত করা। ছোট/ফেরানো যায় এমন কাজে (unblock, app control সেভ) dialog নয়, toast।
- **Toast:** উপরে-ডানে (ফোনে উপরে-মাঝে), topbar-এর নিচে — overlap হবে না।
- **Motion:** পেজ বদলে হালকা fade/slide (motion library), dialog/drawer-এ spring; `prefers-reduced-motion` মানা।
- **ব্রাউজার default নয়:** নিজের Select/Dialog/Toast/date picker; native `alert/confirm` কখনো না।

## ৭. পেজ ও আচরণ

প্রতিটা পেজ/বোতাম permission দিয়ে সুরক্ষিত; permission না থাকলে menu item দেখাবে না, URL-এ সরাসরি গেলে "অনুমতি নেই" অবস্থা। ভাষা: বাংলা।

1. **Login** (`/login`): ফোন + পাসওয়ার্ড, "দেখান" টগল। সফল হলে `admin_me()`; null হলে sign out করে "এই অ্যাকাউন্ট অ্যাডমিন নয়"। `profiles.must_change_password` true হলে (অস্থায়ী পাসওয়ার্ড) আগে নতুন পাসওয়ার্ড বসানোর ধাপ। Blocked user ঢুকতে পারবে না।
2. **Dashboard** (`/`): চারটা stat card — মোট কমিটি, মোট ইউজার, চলমান কমিটি, এই মাসের ড্র (Asia/Dhaka মাস)। নিচে: গত ৩০ দিনে নতুন ইউজার ও নতুন কমিটি (ছোট bar chart), সাম্প্রতিক ১০টা ড্র, সাম্প্রতিক ১০টা audit ঘটনা (audit.view থাকলে)। কোনো permission না লাগলেও admin হলেই দেখা যায়।
3. **কমিটি** (`committees.view`): তালিকা — নাম, কোড, ম্যানেজার, ধরন (প্রতি ড্র/দৈনিক), অবস্থা (setup/running/finished + blocked badge), সদস্য সংখ্যা, নাম সংখ্যা, রাউন্ড x/y, তৈরি। খোঁজা: নাম/কোড/ম্যানেজারের ফোন। ফিল্টার: অবস্থা, ধরন, blocked।
   **বিস্তারিত** (`?id=`): হেডার (নাম, কোড, অবস্থা, ধরন, কিস্তি/পট, ম্যানেজার + ফোন)। ট্যাব — সদস্য (অ্যাপ-ওয়ালা/অফলাইন, অবস্থা, নামগুলো), রাউন্ড (তারিখ, পট, বিজয়ী, payout), কিস্তি (রাউন্ড বেছে নিয়ে কে দিয়েছে/দেয়নি; দৈনিক ধরনে দিনের হিসাবের সারসংক্ষেপ), বাতিল ড্র, activity log (সর্বশেষ ৫০)। কাজ: Block/Unblock (`committees.block`), ম্যানেজার বদল (`committees.set_manager`, অনুমোদিত অ্যাপ-ওয়ালা সদস্যদের তালিকা থেকে বাছাই)। শুধু পড়া — কিস্তি/ড্র বদল নয়।
4. **ইউজার** (`users.view`): তালিকা — avatar, নাম, ফোন, email (verified চিহ্ন), কতগুলো কমিটিতে / কতগুলোর ম্যানেজার, blocked, মোছার অনুরোধ আছে কি, যোগদানের তারিখ। খোঁজা: নাম/ফোন (যেকোনো ফরম্যাটে ফোন normalize করে)। ফিল্টার: blocked, ম্যানেজার, মোছার অনুরোধ।
   **বিস্তারিত**: প্রোফাইল, কমিটিগুলোর তালিকা (ভূমিকা সহ, লিংক), শেষ সক্রিয় (device_tokens.updated_at সর্বশেষ, app_version)। কাজ:
   - **অস্থায়ী পাসওয়ার্ড** (`users.reset_password`): confirm dialog-এ মনে করিয়ে দেয় "ইউজারের নিজের নম্বর থেকে যোগাযোগ ও কমিটি মিলিয়েছেন তো?"; Edge Function `admin-reset-password` ৮ অক্ষরের পাসওয়ার্ড বানায়, `must_change_password=true` করে, সব session বাতিল করে, audit লেখে; পাসওয়ার্ড একবার বড় করে দেখায় + কপি বোতাম; dialog বন্ধ হলে আর দেখা যায় না।
   - **সব device থেকে logout** (`users.reset_password`)।
   - **Block/Unblock** (`users.block` — নতুন permission): ফোন টাইপ করে নিশ্চিত। Block **সার্ভারেই** কার্যকর [আমার সিদ্ধান্ত; builder check দেখিয়েছে আজ is_blocked শুধু অ্যাপ দেখে]: `profiles.is_blocked=true` + `auth.users.banned_until` দূর ভবিষ্যতে (login-ই আটকায়) + সব session বাতিল; `_require_auth`, `is_admin`, `has_permission` blocked ইউজারকে আটকায়। Unblock এগুলো উল্টায়। Blocked ইউজার কোনো setup/running কমিটির ম্যানেজার হলে block হবে, তবে dialog আগে সেই কমিটিগুলোর তালিকা দেখায় ও "ম্যানেজার বদলান" লিংক দেয় [আমার সিদ্ধান্ত]।
   - **অ্যাডমিন অ্যাকাউন্ট রক্ষা [আমার সিদ্ধান্ত]:** লক্ষ্য ইউজার যদি নিজেই অ্যাডমিন (যেকোনো role) হয়, তাহলে অস্থায়ী পাসওয়ার্ড, সব device থেকে logout ও block শুধু Super Admin করতে পারবে, আর নিজের ওপর কেউ পারবে না — যাতে `users.reset_password` থাকা টিম-সদস্য কোনো অ্যাডমিনের অ্যাকাউন্ট দখল করতে না পারে।
5. **Notification পাঠান** (`broadcast`): শিরোনাম (≤১২০), বার্তা (≤১০০০), লক্ষ্য — সবাই / শুধু ম্যানেজার / বাছাই করা কমিটি (খুঁজে বাছাই)। পাঠানোর আগে "কতজন পাবে" সংখ্যা দেখায়; ফোন-আকৃতির preview। পাঠালে লক্ষ্য ইউজারদের `notifications`-এ `kind='broadcast'` সারি (বিদ্যমান trigger → send-push → FCM; অ্যাপের notification তালিকায়ও দেখাবে)। নিচে আগের broadcast-এর ইতিহাস (কে, কখন, কতজন)।
6. **App control** (`app_control`): latest_version, min_version, soft_update, maintenance (চালু/বন্ধ, বার্তা, কখন পর্যন্ত), support_whatsapp, support_email, privacy_url, terms_url। সেভ করার আগে min ≤ latest যাচাই; maintenance চালু করতে confirm ("সব ইউজার অ্যাপ ব্যবহার করতে পারবে না")। শেষ কে কখন বদলেছে দেখায়।
7. **Audit log** (`audit.view`): সময়, অ্যাডমিন, কাজ (বাংলা নাম), লক্ষ্য (লিংক), বিস্তারিত (খোলা যায়)। ফিল্টার: অ্যাডমিন, কাজের ধরন, তারিখ পরিসর। Pagination।
8. **টিম** (`admins.manage`): দুই ট্যাব।
   - **অ্যাডমিন:** তালিকা (নাম, ফোন, role, অবস্থা, কে যোগ করেছে, কবে)। **যোগ করা:** বিদ্যমান অ্যাপ ইউজারের ফোন নম্বর + role দিয়ে [আমার সিদ্ধান্ত: অ্যাপের সব ইউজারের ফোন আছে, তাই মেস ম্যানেজারের email-invite ধাপের দরকার নেই; নতুন লোককে আগে অ্যাপে সাইন আপ করতে হবে]। role বদল, নিষ্ক্রিয়/সক্রিয়, সরানো। নিজেকে বদলানো যাবে না; শেষ সক্রিয় Super Admin রক্ষা (বিদ্যমান trigger)। Super Admin role দেওয়া/সরানো শুধু Super Admin পারবে।
   - **Role:** তালিকা; নতুন/সম্পাদনা — নাম, বিবরণ, permission checkbox (বাংলা নাম ও ব্যাখ্যা সহ); "Super Admin" locked। ব্যবহৃত role মোছা যাবে না।
   - **ক্ষমতার সীমা [আমার সিদ্ধান্ত]:** Super Admin নয় এমন `admins.manage`-ধারী শুধু সেই permission দিতে পারবে যা তার নিজের আছে — নিজের চেয়ে বেশি ক্ষমতার role বানানো/সম্পাদনা বা কাউকে দেওয়া যাবে না, নিজের role সম্পাদনাও না; অন্য অ্যাডমিনের role/অবস্থা বদলাতে পারবে শুধু যদি সেই অ্যাডমিনের permission তার নিজের permission-এর ভেতরে থাকে।
9. **আমার অ্যাকাউন্ট:** নাম, ফোন, role, permission তালিকা; পাসওয়ার্ড বদল; logout।

## ৮. সার্ভারের দিক (নতুন migration + Edge Function)

সব নতুন RPC `security definer`, `search_path=''`, শুরুতে `_require_permission(key)`, লেখার কাজে `_audit(...)`, authenticated-কে execute grant, anon থেকে revoke। তালিকা RPC-গুলো `(p_q, filters…, p_limit, p_offset)` নেয় এবং `{rows, total}` jsonb ফেরায়।

**নতুন permission key:** `users.block` (admin_permission_keys-এ যোগ; Super Admin locked role স্বয়ংক্রিয়ভাবে পায়)।

**পড়া:** `admin_dashboard()`, `admin_list_committees(...)`, `admin_committee(p_id)` (হেডার + সদস্য + রাউন্ড + বাতিল ড্র), `admin_committee_payments(p_id, p_round)`, `admin_committee_activity(p_id, p_limit)`, `admin_list_users(...)`, `admin_user(p_id)`, `admin_list_audit(...)`, `admin_audit_admins()`, `admin_list_broadcasts(...)`, `admin_broadcast_audience(p_target, p_committee_ids)`, `admin_pick_committees(p_q)`, `admin_app_config()`, `admin_list_team()`, `admin_list_roles()`।

**লেখা:** `admin_set_user_blocked(p_user, p_blocked)` (session বাতিল সহ), `admin_logout_everywhere(p_user)`, `admin_send_broadcast(p_title, p_body, p_target, p_committee_ids)` (broadcasts সারি + notifications সারি, sent_count), `admin_update_app_config(...)`, `admin_add_admin(p_phone, p_role)`, `admin_update_admin(p_user, p_role, p_disabled)`, `admin_remove_admin(p_user)`, `admin_save_role(p_id, p_name, p_description, p_permissions)`, `admin_delete_role(p_id)`। বিদ্যমান `admin_block_committee`, `admin_change_manager` যেমন আছে।

**Notification:** `notifications.kind` check-এ `'broadcast'` যোগ; `send-push/text.ts`-এ broadcast-এর শিরোনাম/বার্তা `data`-থেকে।

**অ্যাপে notification তালিকা [মালিক, ২০২৬-১২-১৩: "সব রাখো"]:** অ্যাপে এখন কোনো তালিকা নেই (শুধু push)। নতুন: হোমের header-এ ঘণ্টা আইকন + না-পড়ার সংখ্যার badge; notification screen — সব ধরনের notification (broadcast সহ) নতুন থেকে পুরনো, না-পড়া আলাদা চিহ্নে, ট্যাপে পড়া হয় (`mark_notifications_read`) এবং কমিটি-সংক্রান্ত হলে সেই কমিটিতে যায়; broadcast-এ পুরো বার্তা দেখায়; "সব পড়া হয়েছে" বোতাম; খালি অবস্থা; pull-to-refresh, pagination। Push ট্যাপে broadcast হলে এই screen খোলে। লেখা বিদ্যমান push text-এর নিয়মে বাংলায় (তারিখ/টাকা সুন্দর ফরম্যাটে)। এরপর version bump ও নতুন APK ডাউনলোড সাইটে (README-র "ডাউনলোড সাইট আপডেট" ধাপ)।

**Push চালু থাকা:** broadcast-এর push পৌঁছাতে Firebase secret (`PUSH_SECRET`, `FIREBASE_SERVICE_ACCOUNT_B64`) সেট থাকতে হবে — এটা মালিকের পেন্ডিং ধাপ (key rotate সহ); না থাকলেও broadcast অ্যাপের তালিকায় পৌঁছাবে।

**Edge Function `admin-reset-password`** (JWT verify চালু, `manager-reset-password`-এর আদলে): caller-এর JWT দিয়ে `has_permission('users.reset_password')` যাচাই → service role দিয়ে পাসওয়ার্ড সেট, `must_change_password=true`, `_revoke_user_sessions`, audit (`user.password_reset`, পাসওয়ার্ড ছাড়া) → `{temp_password}`। CORS: Pages origin।

**প্রথম Super Admin (bootstrap):** একবারের SQL — মালিকের অ্যাপ অ্যাকাউন্টের ফোন দিয়ে `admins`-এ Super Admin role সহ সারি; মালিকের OK নিয়ে লাইভে চালানো হবে, script `scripts/`-এ।

**Test:** প্রতিটা RPC-র database test (বিদ্যমান `scripts/db-test.sh` ধাঁচে): permission না থাকলে আটকায়, anon আটকায়, audit লেখা হয়, শেষ Super Admin রক্ষা, নিজেকে block/সরানো যায় না।

## ৯. Deploy

`.github/workflows/pages.yml` বাড়ানো: Node সেটআপ → `apps/admin`-এ `npm ci && npm run lint && npm test && npm run build` (env repository variable থেকে) → `apps/admin/out/` → `_site/admin/`। Trigger path-এ `apps/admin/**` যোগ। Download site আগের মতোই। লোকালে `npm run dev` (basePath সহ `localhost:3000/draw-manager/admin`)।

## ১০. Builder-এর হাতে যা
- মেস ম্যানেজারের `apps/admin` থেকে কোন component/lib কপি করে client-side-এ রূপান্তর করা হবে
- Chart library (হালকা কিছু, বা নিজের SVG bar)
- আইকন সেট (lucide-react প্রস্তাবিত)
- RPC-র ভেতরের SQL, index, ঠিক কোন কলাম ফেরাবে
- Test-এর বিস্তারিত পরিকল্পনা
