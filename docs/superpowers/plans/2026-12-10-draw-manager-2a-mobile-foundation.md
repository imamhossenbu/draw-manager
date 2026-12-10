# ড্র ম্যানেজার — Plan ২ক: Flutter app ধাপ ১ (কাঠামো, login, কমিটি খোলা ও join) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** ফোনে চালানো যায় এমন একটা Android APK, যেখানে signup/login, কমিটি খোলা, code/QR দিয়ে join, ম্যানেজারের অনুমোদন, সদস্য ও নাম সামলানো আর "কমিটি শুরু করুন" কাজ করে।

**Architecture:** `apps/mobile`-এ নতুন Flutter project, মেস ম্যানেজারের `apps/mobile` কাঠামো কপি করে ছাঁটা: একটা `SessionController` (ChangeNotifier) ঠিক করে app কোথায় থাকবে, go_router তার উপর `redirectFor()` (pure, unit-tested) চালায়; প্রতিটা feature `lib/features/<feature>/`-এ নিজের repository (Supabase call) + Riverpod provider + screen। সব নিয়ম server-এ (Plan ১-এর RPC/RLS); app শুধু ডাকে আর server-এর `hint` code বাংলা/English বার্তায় দেখায়।

**Tech Stack:** Flutter 3.47 (`/Users/imam/flutter/bin/flutter`), Dart ^3.13, `supabase_flutter`, `flutter_riverpod` ^3, `go_router`, `easy_localization`, `firebase_core` + `firebase_messaging`, `package_info_plus`, `url_launcher`, `share_plus`, `shared_preferences`, `qr_flutter` (QR দেখানো), `mobile_scanner` (QR scan), `intl`।

**Spec:** [docs/superpowers/specs/2026-12-10-mobile-app-phases-design.md](../specs/2026-12-10-mobile-app-phases-design.md) (ধাপ ১) আর মূল [2026-12-09-draw-manager-design.md](../specs/2026-12-09-draw-manager-design.md) (§4–§7, §10)।
**Design:** `docs/design/F1-Shuru.dc.html` (login, signup, forgot, join), `docs/design/F2-Committee.dc.html` (home, কমিটি খোলা, code/QR, সারাংশ), `docs/design/F5-Sodosso.dc.html` (সদস্য, অনুরোধ, app-ছাড়া সদস্য, সদস্যের বিস্তারিত)। Browser-এ খুলে দেখুন; লেখা (copy) এগুলো থেকে হুবহু নিন।
**রেফারেন্স কোড (শুধু পড়া/কপি):** `/Users/imam/mess manager/apps/mobile/` — `lib/main.dart`, `lib/router.dart`, `lib/core/{env,errors,fmt,theme,theme_mode,language}.dart`, `lib/features/session/session_controller.dart`, `lib/features/gate/gate_screens.dart`, `lib/features/auth/auth_screens.dart`, `lib/features/notifications/push_service.dart`, `lib/widgets/{common,feedback}.dart`, `assets/fonts/`, `assets/translations/`।
**Backend reference:** `supabase/README.md` → "Notes for app builders"; RPC-র signature `supabase/migrations/*.sql`-এ (একই নামের function পরের migration-এ বদলে থাকলে শেষেরটা সত্যি)।

## Global Constraints

- Android only; `applicationId` আর `namespace` = `com.drawmanager.app`; minSdk মেস ম্যানেজারের মতো।
- App-এ শুধু `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` আর Firebase-এর public client value (`env/dev.json`, git-ignored; `env/example.json` commit হবে)। Secret key, service account কখনো app-এ বা repo-তে না।
- Firebase init `--dart-define` value দিয়ে (মেস ম্যানেজারের `Env`/`push_service.dart`-এর মতো), `google-services.json` বা gradle plugin ছাড়া। Value: project id `draw-manager-db8e5`, sender id `121966685023`, android app id `1:121966685023:android:a81b9899b1890effe824ea`, API key `~/Downloads/google-services (4).json`-এর `current_key`।
- Login email: `<8801XXXXXXXXX>@phone.drawmanager.app` (normalize করা নম্বর, `+` ছাড়া)। User কখনো এটা দেখবে না।
- Signup শুধু `signup` Edge Function দিয়ে (`{"full_name","phone","password"}`), তারপর `signInWithPassword`। Password কমপক্ষে ৬ অক্ষর (design F1)।
- Password reset: `email-code` function, action `send_reset {phone}` → `confirm_reset {phone, code, new_password}`। `send_reset` সবসময় `{ok:true}` দেয়; app কখনো বলবে না নম্বরে email আছে কিনা।
- `committee_members` কখনো `select *` না; column নাম ধরে (`id, committee_id, user_id, display_name, role, status, requested_at, approved_at`)। সদস্যের ফোন শুধু ম্যানেজার, `committee_member_contacts(p_committee_id)` দিয়ে। `app_config`-ও column ধরে (`updated_by` বাদ)।
- টাকা পূর্ণ সংখ্যা; দেখানো হবে বাংলা অঙ্কে, কমা দিয়ে, শেষে ` ৳` (যেমন `৬০,০০০ ৳`); English locale-এ `60,000 ৳`।
- Theme (design B1): background `#0B0F1A`, surface `#121829`, surface-2 `#1B2338`, border `#2F3955`, primary (ফিরোজা) `#2DD4BF`, on-primary `#04201C`, text `#E7EAF2`, muted `#9AA3B8`, danger `#FF9B9B`, warning `#FCD34D`। Font Hind Siliguri (bundled, মেস ম্যানেজারের `assets/fonts/` থেকে)। ধাপ ১-এ শুধু dark theme; light theme ধাপ ৩-এ।
- ভাষা: `bn` default, `en` দ্বিতীয়; সব লেখা `assets/translations/{bn,en}.json`-এ, কোডে hard-coded বাংলা না।
- Server error → `friendlyError()`; প্রতিটা `hint` code-এর দুই ভাষায় বার্তা থাকবে (তালিকা Task 2-এ)।
- কমিটির ভেতরের "কিস্তি" আর "ড্র" tab ধাপ ১-এ দেখাবে কিন্তু ভেতরে "শীঘ্রই আসছে" (ধাপ ২)।
- প্রতিটা task শেষে `flutter analyze` পরিষ্কার আর `flutter test` সবুজ; commit message `feat(mobile): …`।

## Review Focus

1. **লগইনে নম্বর ভিন্নভাবে লেখা** (`০১৭১২…` বাংলা অঙ্কে, `+880 1712-…` space/dash সহ, `8801712…`) → একই account-এ ঢুকবে — Task 2 `normalizePhone` test আর Task 4 `authEmailFor` test।
2. **Join code ছোট হাতে বা space দিয়ে লেখা** (`drw-4k7p `, `DRW4K7P`, `4k7p`) → একই কমিটি পাবে — Task 7 `normalizeJoinCode` test।
3. **`must_change_password` থাকা user** login করলে নতুন password না দেওয়া পর্যন্ত অন্য কোনো screen-এ যেতে পারবে না (back চাপলেও না) — Task 3 `redirectFor` test।
4. **অনুমোদনের অপেক্ষায় থাকা user কমিটি খুললে** শুধু "অপেক্ষায়" দেখবে, কোনো সদস্য বা হিসাব না; প্রত্যাখ্যাত হলে home-এ সেটা জানবে — Task 6 `CommitteeCard.fromRow` test আর Task 8 shell-এর pending state।
5. **"কমিটি শুরু করুন" দুইবার চাপা বা ২টার কম নাম** → একবারই শুরু হবে; কম নামে `NOT_ENOUGH_SHARES` বাংলা বার্তায় — Task 9-এ button busy-lock widget test আর hint অনুবাদ (Task 2)।

---

## File Structure

```
apps/mobile/
  pubspec.yaml, analysis_options.yaml, README.md
  env/example.json                      (commit) · env/dev.json (git-ignored)
  android/app/build.gradle.kts          applicationId/namespace com.drawmanager.app, app label
  assets/fonts/ (HindSiliguri-*.ttf, OFL.txt) · assets/translations/{bn,en}.json
  lib/
    main.dart                           init (Supabase, Firebase, easy_localization), ProviderScope, MaterialApp.router
    router.dart                         routes + redirectFor()
    core/env.dart                       Env (dart-define)
    core/theme.dart                     AppColors + buildTheme()
    core/fmt.dart                       bnDigits, money, phone display, dates, countdown
    core/phone.dart                     normalizePhone, authEmailFor
    core/errors.dart                    friendlyError, hintCodes
    core/version.dart                   compareVersions
    widgets/common.dart                 AppButton (busy-lock), AppField, SectionCard, EmptyState, showError/showOk
    features/session/session_controller.dart   GateStatus, AppConfig, MyProfile, SessionController
    features/gate/gate_screens.dart     Splash, Maintenance, ForceUpdate
    features/auth/auth_repository.dart  signUp, signIn, sendReset, confirmReset, changePassword, signOut
    features/auth/auth_screens.dart     Login, Signup, Forgot, MustChangePassword
    features/notifications/push_service.dart   init + token register/unregister
    features/committees/committee_models.dart  CommitteeCard, Committee, Member, Share, JoinRequest, Cadence
    features/committees/committee_repository.dart  সব committee RPC/select
    features/committees/providers.dart  myCommitteesProvider, committeeProvider(id), membersProvider(id), joinRequestsProvider(id)
    features/home/home_screen.dart
    features/committees/create_committee_screen.dart
    features/committees/join_screen.dart          (code + QR scan + preview + request)
    features/committees/committee_shell.dart      tabs: সারাংশ · কিস্তি · ড্র · সদস্য
    features/committees/summary_tab.dart
    features/committees/members_tab.dart
    features/committees/invite_screen.dart        code/QR, share, regenerate, start
    features/committees/join_requests_screen.dart
    features/committees/add_offline_member_screen.dart
    features/committees/member_detail_screen.dart
    features/committees/committee_settings_screen.dart
  test/  (প্রতিটা task-এর test, নিচে নাম দেওয়া)
```

---

### Task 1: Project কাঠামো, theme, ভাষা

**Files:**
- Create: `apps/mobile/` (`flutter create`), `pubspec.yaml`, `env/example.json`, `lib/main.dart`, `lib/core/env.dart`, `lib/core/theme.dart`, `assets/fonts/*`, `assets/translations/{bn,en}.json`, `README.md`
- Modify: `android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml` (label `ড্র ম্যানেজার`, INTERNET, CAMERA), root `.gitignore` (`apps/mobile/env/dev.json`, `apps/mobile/build/`, `apps/mobile/.dart_tool/`)
- Also commit (এই branch-এ প্রথম commit-এ): `docs/superpowers/specs/2026-12-10-mobile-app-phases-design.md`, `docs/design/F*.dc.html`, এই plan
- Test: `test/theme_test.dart`, `test/translations_test.dart`

**Interfaces:**
- Produces: `Env.supabaseUrl`, `Env.supabaseKey`, `Env.isConfigured`, `Env.firebase*` (মেস ম্যানেজারের নামেই), `Env.downloadUrl` (default খালি → update screen-এ button লুকানো); `AppColors` (Global Constraints-এর নামে: `bg, surface, surface2, border, primary, onPrimary, text, muted, danger, warning`); `ThemeData buildTheme()`।

- [ ] **Step 1:** `cd apps && flutter create --org com.drawmanager --project-name draw_manager --platforms android mobile`; তারপর `build.gradle.kts`-এ `namespace` আর `applicationId` `com.drawmanager.app` করুন, `MainActivity.kt` সেই package-এ সরান। Dependency যোগ করুন (Tech Stack), fonts কপি করুন, `env/example.json` (খালি value-সহ সব key), `env/dev.json` (আসল value: Supabase URL/publishable key `/Users/imam/draw-manager/.env` থেকে, Firebase value Global Constraints থেকে)।
- [ ] **Step 2: failing test লিখুন**

```dart
// test/theme_test.dart
test('theme uses design B1 colors', () {
  final t = buildTheme();
  expect(t.scaffoldBackgroundColor, const Color(0xFF0B0F1A));
  expect(t.colorScheme.primary, const Color(0xFF2DD4BF));
  expect(t.textTheme.bodyMedium!.fontFamily, 'HindSiliguri');
});
// test/translations_test.dart
test('bn and en have the same keys', () {
  final bn = flatKeys(jsonDecode(File('assets/translations/bn.json').readAsStringSync()));
  final en = flatKeys(jsonDecode(File('assets/translations/en.json').readAsStringSync()));
  expect(bn.difference(en), isEmpty);
  expect(en.difference(bn), isEmpty);
});
```
(`flatKeys` test-এর ভেতরের helper: nested map → `a.b.c` key set। এই test পরের সব task-কে দুই ভাষায় key রাখতে বাধ্য করে।)
- [ ] **Step 3:** `flutter test` → FAIL (`buildTheme` নেই)।
- [ ] **Step 4:** `theme.dart`, `env.dart`, `main.dart` লিখুন: `main` Supabase init করে (Env না থাকলে "env/dev.json দিন" লেখা একটা screen), `EasyLocalization(supportedLocales: [bn, en], fallbackLocale: bn)`, `ProviderScope`, এখনকার জন্য একটা খালি home।
- [ ] **Step 5:** `flutter test && flutter analyze` → PASS, কোনো issue নেই; `flutter build apk --debug --dart-define-from-file=env/dev.json` সফল।
- [ ] **Step 6: Commit** — `feat(mobile): scaffold Flutter app with B1 theme and bn/en`

---

### Task 2: Core helper — ফোন, টাকা, তারিখ, error

**Files:**
- Create: `lib/core/phone.dart`, `lib/core/fmt.dart`, `lib/core/errors.dart`, `lib/core/version.dart`; translations-এ `errors.*`
- Test: `test/phone_test.dart`, `test/fmt_test.dart`, `test/errors_test.dart`, `test/version_test.dart`

**Interfaces:**
- Produces:
  - `String? normalizePhone(String input)` → `+8801XXXXXXXXX` বা ভুল হলে `null` (server-এর `normalize_phone`-এর হুবহু নিয়ম: বাংলা অঙ্ক → ইংরেজি, অঙ্ক ছাড়া সব বাদ, শুরুতে `88` থাকলে বাদ, তারপর `^01[3-9]\d{8}$`)
  - `String authEmailFor(String normalizedPhone)` → `8801XXXXXXXXX@phone.drawmanager.app`
  - `String bnDigits(String s)`; `String money(int taka, {required bool bangla})`; `String displayPhone(String normalized, {required bool bangla})` → `০১৮১২-৯৯০০১১`; `String dateLong(DateTime d, {required bool bangla})` → `১০ জানুয়ারি, শনিবার`; `({int days, int hours, int minutes}) countdown(DateTime from, DateTime to)` (negative হলে সব ০)
  - `String friendlyError(Object e)`; `const Set<String> hintCodes` (নিচের তালিকা); `String? hintOf(Object e)`
  - `int compareVersions(String a, String b)`

- [ ] **Step 1: failing test লিখুন**

```dart
// phone_test.dart
for (final s in ['01712345678', '+8801712345678', '8801712345678', '০১৭১২৩৪৫৬৭৮', '+880 1712-345678'])
  expect(normalizePhone(s), '+8801712345678');
for (final s in ['', '0171234567', '01212345678', '017123456789', 'abc'])
  expect(normalizePhone(s), isNull);
expect(authEmailFor('+8801712345678'), '8801712345678@phone.drawmanager.app');
// fmt_test.dart
expect(money(60000, bangla: true), '৬০,০০০ ৳');
expect(money(1250000, bangla: true), '১২,৫০,০০০ ৳');   // দক্ষিণ এশীয় কমা
expect(money(60000, bangla: false), '60,000 ৳');
expect(displayPhone('+8801812990011', bangla: true), '০১৮১২-৯৯০০১১');
expect(dateLong(DateTime(2027, 1, 10), bangla: true), '১০ জানুয়ারি, রবিবার');
expect(countdown(DateTime(2027,1,1,10), DateTime(2027,1,13,16,40)), (days: 12, hours: 6, minutes: 40));
expect(countdown(DateTime(2027,1,2), DateTime(2027,1,1)), (days: 0, hours: 0, minutes: 0));
// errors_test.dart
test('every hint code has a message in both languages', () { /* bn.json আর en.json-এ errors.hint.<CODE> আছে, hintCodes-এর প্রতিটার জন্য */ });
test('PostgrestException with hint maps to its message', () {
  expect(hintOf(PostgrestException(message: 'x', hint: 'NOT_ENOUGH_SHARES')), 'NOT_ENOUGH_SHARES');
});
test('signup function error body maps too', () {
  expect(hintOf(FunctionException(status: 409, details: {'error': 'PHONE_TAKEN'})), 'PHONE_TAKEN');
});
// version_test.dart
expect(compareVersions('1.0.10', '1.0.9'), greaterThan(0));
expect(compareVersions('1.2.0', '1.2'), 0);
```
- [ ] **Step 2:** `flutter test` → FAIL।
- [ ] **Step 3:** লিখুন। `hintCodes` = `NOT_AUTH, INVALID_PHONE, PHONE_TAKEN, INVALID_CODE, ALREADY_MEMBER, NOT_MANAGER, NOT_MEMBER, NOT_FOUND, COMMITTEE_BLOCKED, COMMITTEE_NOT_SETUP, COMMITTEE_NOT_RUNNING, COMMITTEE_RUNNING, NOT_ENOUGH_SHARES, MEMBER_HAS_SHARES, SOLE_MANAGER, SAME_MEMBER, INVALID_AMOUNT, INVALID_CADENCE, INVALID_COUNT, INVALID_DATE, INVALID_NAME, INVALID_METHOD, INVALID_PLATFORM, INVALID_TOKEN, ALREADY_PAID, ROUND_DRAWN, ROUND_NOT_NEXT, TOO_EARLY, NO_ELIGIBLE, NOT_DRAWN, POOL_SHRUNK, ALREADY_CANCELLED, NOT_LATEST_DRAW, CANCEL_WINDOW_PASSED, REASON_REQUIRED, RESET_NOT_ALLOWED, ROLE_LOCKED` আর function-এর `WEAK_PASSWORD, TOO_MANY_REQUESTS, SIGNUP_FAILED, EMAIL_NOT_CONFIGURED`। অজানা code → `errors.generic`; network → `errors.network`; Auth `invalid_credentials` → "ফোন নম্বর বা পাসওয়ার্ড ভুল"। বাকি `_auth` mapping মেস ম্যানেজারের `errors.dart` থেকে।
- [ ] **Step 4:** `flutter test && flutter analyze` → PASS।
- [ ] **Step 5: Commit** — `feat(mobile): phone, money, date helpers and server error messages`

---

### Task 3: Session, gate আর router

**Files:**
- Create: `lib/features/session/session_controller.dart`, `lib/features/gate/gate_screens.dart`, `lib/router.dart`
- Modify: `lib/main.dart` (router যুক্ত)
- Test: `test/router_test.dart`

**Interfaces:**
- Consumes: `compareVersions`, `Env`
- Produces:
  - `enum GateStatus { loading, ok, maintenance, forceUpdate }`
  - `class AppConfig` (মেস ম্যানেজারের মতো, সাথে `supportWhatsapp`, `supportEmail`); read: `from('app_config').select('latest_version, min_version, soft_update, maintenance, maintenance_message, maintenance_until, support_whatsapp, support_email').eq('id', 1).single()`
  - `class MyProfile { id, fullName, phone, email, emailVerified, mustChangePassword, isBlocked }` (`profiles` থেকে, নিজের row)
  - `class SessionController extends ChangeNotifier { GateStatus gate; AppConfig? config; Session? session; MyProfile? profile; bool profileLoaded; Object? profileError; bool softUpdateAvailable; Future<void> reloadProfile(); Future<void> signOut(); }` + `final sessionProvider`
  - `String? redirectFor({required String location, required GateStatus gate, required bool signedIn, required bool profileLoaded, required bool profileError, required bool mustChangePassword, required bool blocked})`
  - Route path: `/splash /maintenance /update /login /signup /forgot /change-password /blocked /home /create /join /c/:id /c/:id/invite /c/:id/requests /c/:id/add-member /c/:id/member/:mid /c/:id/settings`

- [ ] **Step 1: failing test লিখুন** (`router_test.dart`, প্রতিটা আলাদা `test`):

```dart
String? r(String loc, {gate = GateStatus.ok, signedIn = true, loaded = true, err = false, must = false, blocked = false}) =>
  redirectFor(location: loc, gate: gate, signedIn: signedIn, profileLoaded: loaded, profileError: err,
              mustChangePassword: must, blocked: blocked);
expect(r('/home', gate: GateStatus.loading), '/splash');
expect(r('/home', gate: GateStatus.maintenance), '/maintenance');
expect(r('/login', gate: GateStatus.forceUpdate, signedIn: false), '/update');
expect(r('/c/1', signedIn: false), '/login');
expect(r('/signup', signedIn: false), isNull);
expect(r('/forgot', signedIn: false), isNull);
expect(r('/home', loaded: false), '/splash');
expect(r('/home', must: true), '/change-password');        // Review Focus ৩
expect(r('/c/1', must: true), '/change-password');
expect(r('/change-password', must: true), isNull);
expect(r('/home', blocked: true), '/blocked');
expect(r('/login'), '/home');
expect(r('/change-password'), '/home');                    // বদলানো হয়ে গেলে আর থাকবে না
expect(r('/c/1/invite'), isNull);
```
- [ ] **Step 2:** `flutter test test/router_test.dart` → FAIL।
- [ ] **Step 3:** লিখুন। `SessionController`: শুরুতে `app_config` পড়ে gate ঠিক করে (`maintenance` → maintenance; app version < `min_version` → forceUpdate; < `latest_version` আর `soft_update` → `softUpdateAvailable`); `onAuthStateChange` শুনে profile লোড করে; profile `is_blocked` হলে blocked; app resume-এ config আবার পড়ে (মেস ম্যানেজারের `AppLifecycleListener`)। Gate screen: Splash (logo + লেখা), Maintenance (`maintenance_message`, `maintenance_until`), ForceUpdate (`Env.downloadUrl` থাকলে button), Blocked ("আপনার অ্যাকাউন্ট বন্ধ, সাপোর্টে যোগাযোগ করুন" + logout)। Profile লোডে error হলে splash-এ "আবার চেষ্টা করুন" button।
- [ ] **Step 4:** `flutter test && flutter analyze` → PASS।
- [ ] **Step 5: Commit** — `feat(mobile): session controller, gate screens and router`

---

### Task 4: Login, signup, password ভুলে গেছি, নতুন password বাধ্যতামূলক

**Files:**
- Create: `lib/features/auth/auth_repository.dart`, `lib/features/auth/auth_screens.dart`, `lib/widgets/common.dart`
- Test: `test/auth_repository_test.dart`, `test/auth_screens_test.dart`

**Interfaces:**
- Consumes: `normalizePhone`, `authEmailFor`, `friendlyError`, `SessionController.reloadProfile`
- Produces:
  - `class AuthRepository { AuthRepository(SupabaseClient c); Future<void> signUp({required String name, required String phone, required String password}); Future<void> signIn({required String phone, required String password}); Future<void> sendReset(String phone); Future<void> confirmReset({required String phone, required String code, required String newPassword}); Future<void> changePassword(String newPassword); Future<void> signOut(); }` + `authRepositoryProvider`
  - `AppButton({required String label, required Future<void> Function()? onPressed, bool primary = true})`: চাপলে নিজে busy হয়, কাজ শেষ না হওয়া পর্যন্ত আবার চাপা যায় না, error হলে `showError(context, friendlyError(e))`
  - `AppField`, `SectionCard`, `EmptyState`, `showError`, `showOk`
- `signIn`/`signUp` ভুল নম্বরে network ছাড়াই `PostgrestException(hint: 'INVALID_PHONE')`-এর মতো error ছোড়ে (`AppException('INVALID_PHONE')`, `hintOf` এটাও চেনে)।
- `changePassword`: `auth.updateUser(UserAttributes(password: p))` তারপর `rpc('mark_password_changed')`, তারপর `reloadProfile()`।

- [ ] **Step 1: failing test লিখুন**

```dart
// auth_repository_test.dart — SupabaseClient-এর জায়গায় fake (mocktail বা হাতে বানানো) দিয়ে
test('signIn sends the synthetic email for any way of writing the number', ...
  // '০১৭১২৩৪৫৬৭৮' → signInWithPassword(email: '8801712345678@phone.drawmanager.app')
test('signUp calls the signup function with the normalized phone, then signs in', ...
  // functions.invoke('signup', body: {'full_name': 'করিম', 'phone': '+8801712345678', 'password': 'secret1'})
test('invalid phone fails before any network call', ...
  // hintOf(error) == 'INVALID_PHONE', fake-এ কোনো call নেই
// auth_screens_test.dart
testWidgets('signup shows mismatch and short-password errors', ...)   // ৫ অক্ষর → error; দুই password আলাদা → error
testWidgets('forgot screen shows support WhatsApp when config has it', ...)
```
- [ ] **Step 2:** `flutter test` → FAIL।
- [ ] **Step 3:** লিখুন। Screen design F1 অনুযায়ী: Login (ফোন, password, "পাসওয়ার্ড ভুলে গেছেন?", "নতুন খুলুন"); Signup (নাম, ফোন, password, আবার password, SMS/email-এর নোট); Forgot (ফোন → "ইমেইলে কোড পাঠান" → ৬ সংখ্যার code + নতুন password; নিচে "ইমেইল নেই?" অংশ, `support_whatsapp` থাকলে `https://wa.me/<digits>` খোলে); MustChangePassword (নতুন password দুইবার, back বন্ধ: `PopScope(canPop: false)`, নিচে logout)। Code পাঠানোর পর ৬০ সেকেন্ড পর্যন্ত আবার পাঠানো বন্ধ (মেস ম্যানেজারের মতো)। মেস ম্যানেজারের `OtpInput` লাগলে কপি করুন।
- [ ] **Step 4:** `flutter test && flutter analyze` → PASS।
- [ ] **Step 5: হাতে দেখা** — emulator/ফোনে: নতুন account খুলুন → home-এ যায়; logout → `০১…` বাংলা অঙ্কে login হয়; ভুল password-এ বাংলা বার্তা।
- [ ] **Step 6: Commit** — `feat(mobile): login, signup, password reset and forced password change`

---

### Task 5: Push token

**Files:**
- Create: `lib/features/notifications/push_service.dart`
- Modify: `lib/main.dart`, `session_controller.dart` (login হলে register, logout-এর আগে unregister)
- Test: `test/push_service_test.dart`

**Interfaces:**
- Produces: `class PushService { static bool get enabled; Future<void> init(); Future<void> registerFor(SupabaseClient c); Future<void> unregister(SupabaseClient c); }`
- Register: `rpc('register_device_token', params: {'p_token': t, 'p_platform': 'android', 'p_app_version': v})`; `onTokenRefresh`-এও। Unregister: `from('device_tokens').delete().eq('token', t)`, তারপর sign out।
- Foreground-এ push এলে উপরে ছোট SnackBar; push চাপলে `data.committee_id` থাকলে `/c/<id>` খোলে।

- [ ] **Step 1: failing test** — `Env.firebase*` খালি হলে `PushService.enabled == false` আর `registerFor` কিছু ডাকে না (fake client-এ কোনো call নেই)।
- [ ] **Step 2:** FAIL দেখুন। **Step 3:** লিখুন (মেস ম্যানেজারের `push_service.dart` থেকে; Android 13+-এ notification permission চাওয়া)। **Step 4:** PASS + analyze।
- [ ] **Step 5: হাতে দেখা** — ফোনে login করুন; Supabase-এ `select user_id, platform from device_tokens` এ row আছে; অন্য account থেকে join অনুরোধ পাঠালে (Task 7-এর পর) ম্যানেজারের ফোনে push আসে।
- [ ] **Step 6: Commit** — `feat(mobile): register FCM token for push`

---

### Task 6: Committee data layer আর Home

**Files:**
- Create: `lib/features/committees/committee_models.dart`, `committee_repository.dart`, `providers.dart`, `lib/features/home/home_screen.dart`
- Test: `test/committee_models_test.dart`, `test/home_screen_test.dart`

**Interfaces:**
- Produces:
  - `enum Cadence { everyNDays, monthlyDay }` (`every_n_days`/`monthly_day`), `enum UnpaidRule { exclude, warn }`, `enum CommitteeStatus { setup, running, finished }`, `enum MemberStatus { pending, approved, rejected, removed }`
  - `class CommitteeCard { committeeId, name, myRole, myStatus, committeeStatus, isBlocked, totalShares, myShares, drawnRounds, totalRounds, nextDrawDate, nextPot; factory CommitteeCard.fromRow(Map) }`
  - `class Committee { id, name, installment, cadence, cadenceValue, firstDrawDate, unpaidRule, joinCode, status, isBlocked, managerId, startedAt }`
  - `class Member { id, userId, displayName, role, status, requestedAt, approvedAt, List<Share> shares; bool get hasApp => userId != null; }`, `class Share { id, memberId, label }`
  - `class JoinRequest { memberId, userId, displayName, phone, requestedAt, offlineMatchId, offlineMatchName }` (`pending_join_requests`-এর column)
  - `CommitteeRepository` (Task 7–9 সব এখানে যোগ করবে): এই task-এ `Future<List<CommitteeCard>> myCommittees()`
  - `myCommitteesProvider` (FutureProvider, pull-to-refresh-এ `ref.invalidate`)
- `myCommittees()`: নিজের `committee_members` row (status `pending|approved|rejected`, `archived_by_manager` বাদ) + embedded `committees(...)`; approved কমিটির জন্য `shares(id, member_id)` আর `rounds(number, scheduled_date, status, pot)` আলাদা select করে গুনুন (RLS approved সদস্যকেই দেয়)। Pending/rejected কার্ডে শুধু নাম আর অবস্থা।

- [ ] **Step 1: failing test লিখুন**

```dart
test('pending card carries no numbers', () {
  final c = CommitteeCard.fromRow({...pendingRow});      // committees embedded, কোনো shares/rounds না
  expect(c.myStatus, MemberStatus.pending);
  expect(c.totalShares, isNull); expect(c.nextDrawDate, isNull);
});
test('running card computes progress and next draw', () { // ১২ round, ৪টা drawn → drawnRounds 4, next = ৫ম-এর তারিখ ও pot
});
testWidgets('home shows hero countdown for the nearest next draw across committees', ...)
testWidgets('home shows "অনুমোদনের অপেক্ষায়" and "প্রত্যাখ্যাত" chips', ...)
testWidgets('empty home shows both buttons', ...)   // "+ কমিটি খুলুন", "কোড দিয়ে যোগ"
```
- [ ] **Step 2:** FAIL দেখুন।
- [ ] **Step 3:** লিখুন। Home design F2 #৫: উপরে "শুভ সকাল/দুপুর/সন্ধ্যা/রাত, <নাম>" + avatar অক্ষর; hero card-এ সবচেয়ে কাছের পরের ড্রয়ের countdown (দিন/ঘণ্টা/মিনিট, প্রতি মিনিটে update) আর "<কমিটি> · <pot> ৳"; "আমার কমিটিগুলো" তালিকা (`drawn/total` বৃত্ত, নাম, "ম্যানেজার · আমার ২টা নাম", block হলে লাল chip "সাময়িক বন্ধ"); নিচে দুই button। Rejected কার্ড চাপলে "অনুরোধ প্রত্যাখ্যাত হয়েছে" sheet। AppBar-এ আপাতত শুধু logout (settings ধাপ ৩)। কার্ড চাপলে `/c/<id>`।
- [ ] **Step 4:** PASS + analyze। **Step 5: Commit** — `feat(mobile): committee models and home`

---

### Task 7: কমিটি খোলা আর code/QR দিয়ে join

**Files:**
- Create: `create_committee_screen.dart`, `join_screen.dart`
- Modify: `committee_repository.dart`
- Test: `test/create_committee_test.dart`, `test/join_code_test.dart`

**Interfaces:**
- Produces (repository):
  - `Future<String> createCommittee({required String name, required int installment, required Cadence cadence, required int cadenceValue, required DateTime firstDraw, required UnpaidRule unpaidRule})` → `rpc('create_committee', {p_name, p_installment, p_cadence, p_cadence_value, p_first_draw: 'YYYY-MM-DD', p_unpaid_rule})`, নতুন id
  - `Future<JoinPreview> previewJoinCode(String code)` (`committeeId, name, managerName, installment, status`); `Future<void> requestJoin(String code)`
  - `String normalizeJoinCode(String input)` (`join_screen.dart`-এর পাশে `committee_models.dart`-এ): বড় হাতের, space/dash বাদ দিয়ে, `DRW` prefix না থাকলে যোগ করে `DRW-XXXX` বানায়
  - `String? validateCreateForm({name, installmentText, cadence, cadenceValueText, firstDraw})` → translation key বা `null`
- QR-এর ভেতরে শুধু join code (`DRW-4K7P`), কোনো URL না।

- [ ] **Step 1: failing test লিখুন**

```dart
for (final s in ['DRW-4K7P', 'drw-4k7p ', 'DRW4K7P', '4k7p', ' drw 4k7p'])
  expect(normalizeJoinCode(s), 'DRW-4K7P');           // Review Focus ২
expect(validateCreateForm(name: '', ...), 'create.errors.name');
expect(validateCreateForm(installmentText: '0', ...), 'create.errors.installment');
expect(validateCreateForm(installmentText: '৫০০০', ...), isNull);   // বাংলা অঙ্ক চলবে
expect(validateCreateForm(cadence: Cadence.monthlyDay, cadenceValueText: '32', ...), 'create.errors.cadence');
expect(validateCreateForm(cadence: Cadence.everyNDays, cadenceValueText: '0', ...), 'create.errors.cadence');
expect(validateCreateForm(firstDraw: yesterday, ...), 'create.errors.firstDraw');
```
- [ ] **Step 2:** FAIL দেখুন।
- [ ] **Step 3:** লিখুন। Create screen design F2 #৬ (নাম, কিস্তি ৳, "প্রতি N দিন" / "প্রতি মাসের নির্দিষ্ট তারিখ" toggle, মাসের তারিখ বা N, প্রথম ড্র date picker আজ থেকে, কিস্তি বাকি নিয়ম radio default "চাকায় থাকবে না (সুপারিশ)"); সফল হলে `/c/<id>/invite` (replace), আর `myCommitteesProvider` invalidate। Join screen design F1 #৪: code field + "QR স্ক্যান করুন" (`mobile_scanner`, camera permission নাকচ হলে বার্তা) → `previewJoinCode` → "কোড মিলেছে" card (নাম, ম্যানেজার, প্রতি নাম কিস্তি) → "যোগ দেওয়ার অনুরোধ পাঠান" → home-এ ফেরে, কার্ডে "অনুমোদনের অপেক্ষায়"। `ALREADY_MEMBER`, `INVALID_CODE`, `COMMITTEE_BLOCKED` বার্তায়।
- [ ] **Step 4:** PASS + analyze। **Step 5: হাতে দেখা** — দুই account: A কমিটি খোলে, B code লিখে অনুরোধ পাঠায়, A push পায়। **Step 6: Commit** — `feat(mobile): create committee and join by code or QR`

---

### Task 8: কমিটির ভেতর — shell, সারাংশ, সদস্য tab

**Files:**
- Create: `committee_shell.dart`, `summary_tab.dart`, `members_tab.dart`
- Modify: `committee_repository.dart`, `providers.dart`
- Test: `test/summary_test.dart`, `test/committee_shell_test.dart`

**Interfaces:**
- Produces (repository): `Future<Committee> committee(String id)`; `Future<List<Member>> members(String committeeId)` (`committee_members` explicit column, status `approved`, + `shares(id, member_id, label)`, ম্যানেজার প্রথমে তারপর নাম অনুযায়ী); `Future<List<RoundLite>> rounds(String committeeId)` (`number, scheduled_date, status, pot, winner_share_id`); `Future<int> pendingRequestCount(String committeeId)` (ম্যানেজার হলে)
- `class SummaryData { installment, pot, nextRound, drawnCount, totalRounds, myShares, recentWinners; factory SummaryData.from(Committee, List<Member>, List<RoundLite>, String myUserId) }` — setup অবস্থায় `pot = installment × মোট নাম` (আনুমানিক, "শুরু হলে ঠিক হবে" লেখা), running-এ পরের round-এর `pot`
- Providers: `committeeProvider(id)`, `membersProvider(id)`, `roundsProvider(id)`, `myMembershipProvider(id)` (নিজের row: role, status)

- [ ] **Step 1: failing test লিখুন**

```dart
test('setup committee: pot is installment × shares, no next round', ...)   // ৫০০০ × ১২ = ৬০,০০০
test('running: next round is the lowest-numbered upcoming', ...)
test('my shares listed first, with labels', ...)
testWidgets('pending member sees waiting screen, no tabs', ...)            // Review Focus ৪
testWidgets('kisti and draw tabs show coming-soon', ...)
testWidgets('blocked committee shows banner "এই কমিটি সাময়িক বন্ধ"', ...)
testWidgets('manager sees requests banner with count; member does not', ...)
```
- [ ] **Step 2:** FAIL দেখুন।
- [ ] **Step 3:** লিখুন। Shell: AppBar-এ কমিটির নাম, ম্যানেজার হলে settings আর invite icon; ৪ tab (সারাংশ · কিস্তি · ড্র · সদস্য)। নিজের status pending/rejected হলে tab-এর বদলে "ম্যানেজারের অনুমোদনের অপেক্ষায়"। সারাংশ design F2 #৮ (প্রতি কিস্তি, প্রতি ড্রয়ে পাবে, পরের ড্র তারিখ, "১২টার মধ্যে ৪টা ড্র হয়েছে", আমার নাম; কিস্তির অবস্থা আর বিজয়ী অংশ ধাপ ২-এ, এখন লুকানো); setup অবস্থায় ম্যানেজারকে "সদস্য ডাকুন" card → invite। সদস্য tab design F5 #১৭ (অনুরোধ banner, "৯ জন সদস্য · ১২টা নাম", প্রতিটা সদস্য: avatar অক্ষর, নাম, "ম্যানেজার"/"অ্যাপ নেই" chip, নামের chip; ম্যানেজারের জন্য চাপলে member detail, নিচে "+ অ্যাপ ছাড়া সদস্য যোগ করুন")। সব tab pull-to-refresh।
- [ ] **Step 4:** PASS + analyze। **Step 5: Commit** — `feat(mobile): committee shell with summary and members`

---

### Task 9: ম্যানেজারের কাজ — অনুমোদন, সদস্য ও নাম, code/QR, settings, শুরু

**Files:**
- Create: `invite_screen.dart`, `join_requests_screen.dart`, `add_offline_member_screen.dart`, `member_detail_screen.dart`, `committee_settings_screen.dart`
- Modify: `committee_repository.dart`
- Test: `test/manager_screens_test.dart`

**Interfaces:**
- Produces (repository, প্রতিটা এক RPC; param নাম migration-এ যেমন):
  - `pendingJoinRequests(String committeeId)` → `List<JoinRequest>` (`pending_join_requests(p_committee)`)
  - `respondJoinRequest(String memberId, {required bool approve, int shares = 1, String? linkOfflineId})` (`respond_join_request(p_member, p_approve, p_shares, p_link_offline)`)
  - `addOfflineMember(String committeeId, {required String name, String? phone, int shares = 1})` → id (`add_offline_member`; phone `normalizePhone` দিয়ে, ভুল হলে local error)
  - `addShares(String memberId, int count)`, `renameShare(String shareId, String label)`, `removeShare(String shareId)`, `removeMember(String memberId)`
  - `memberContacts(String committeeId)` → `Map<String memberId, String phone>` (`committee_member_contacts(p_committee_id)`)
  - `regenerateJoinCode(String committeeId)` → নতুন code; `updateCommittee(String id, {required String name, required UnpaidRule unpaidRule})`; `deleteCommittee(String id)`; `startCommittee(String id)` → নাম সংখ্যা

- [ ] **Step 1: failing test লিখুন**

```dart
testWidgets('start button runs once even when tapped twice', ...)   // fake repo-তে startCommittee একবারই ডাকা; Review Focus ৫
testWidgets('start with NOT_ENOUGH_SHARES shows Bangla message', ...)
testWidgets('approve sheet: offline match shows link option and hides share stepper when linked', ...)
testWidgets('share stepper never goes below 1', ...)
testWidgets('running committee: member detail hides remove-share/remove-member', ...)
testWidgets('regenerate asks for confirmation first', ...)
testWidgets('delete committee only offered in setup', ...)
```
- [ ] **Step 2:** FAIL দেখুন।
- [ ] **Step 3:** লিখুন, design অনুযায়ী:
  - **Invite** (F2 #৭): অবস্থা লেখা, বড় code, QR (`qr_flutter`, সাদা পটভূমিতে), "শেয়ার করুন" (`share_plus`: "ড্র ম্যানেজার অ্যাপে '<নাম>' কমিটিতে যোগ দিতে এই কোড দিন: DRW-…"), "কোড কপি", "নতুন কোড বানান (পুরনোটা বাতিল)" confirm সহ; setup অবস্থায় "<n> জন সদস্য · <m>টা নাম" আর "কমিটি শুরু করুন ›" → confirm dialog ("শুরু করলে নামের সংখ্যা আর বদলানো যাবে না; <m>টা ড্র হবে, প্রতি ড্রয়ে <pot> ৳") → `startCommittee` → সারাংশে ফেরে।
  - **Join requests** (F5 #১৮): প্রতিটা অনুরোধ card (নাম, ফোন, কত আগে); `offlineMatchName` থাকলে "এই নম্বরে আগে থেকে '<নাম>' (অ্যাপ নেই) সদস্য আছে" + "তার সাথে যুক্ত করুন" checkbox (চালু থাকলে নাম-stepper লুকানো, "যুক্ত করলে আগের নামই থাকবে"); link করলে `p_shares: 0` পাঠান; running কমিটিতে সবসময় `p_shares: 0` (server ০-এর বেশি পেলে `COMMITTEE_RUNNING` দেয়), stepper লুকানো আর লেখা "চলমান কমিটিতে নতুন নাম দেওয়া যায় না; নাম হস্তান্তর করে দিতে পারবেন"; "প্রত্যাখ্যান" / "অনুমোদন দিন"।
  - **Add offline member** (F5 #১৯): নাম, ফোন (ঐচ্ছিক), কয়টা নাম stepper (setup-এ), যোগ করুন।
  - **Member detail** (F5 #২০, ধাপ ১-এর অংশ): নাম, ফোন (`memberContacts`) আর "ফোন করুন" (`tel:`), নামের তালিকা (rename; setup-এ নাম যোগ/মোছা আর সদস্য বাদ)। "হস্তান্তর" আর "পাসওয়ার্ড রিসেট" এই ধাপে নেই (ধাপ ২/৩)।
  - **Settings**: নাম আর কিস্তি-বাকি নিয়ম বদল (`updateCommittee`); setup-এ "কমিটি মুছে ফেলুন" (দুইবার confirm)।
  - সব কাজের পর সংশ্লিষ্ট provider invalidate।
- [ ] **Step 4:** PASS + analyze।
- [ ] **Step 5: হাতে দেখা** — A: B-কে ২টা নামে অনুমোদন, app-ছাড়া "রহিম" (নম্বরসহ) যোগ, নাম rename, শুরু → ড্রয়ের সংখ্যা ঠিক। C: রহিমের নম্বরে account খুলে join → A-র অনুরোধে "রহিম আছে" দেখায়, যুক্ত করলে C-র কার্ডে রহিমের নাম।
- [ ] **Step 6: Commit** — `feat(mobile): manager tools for requests, members, invite and start`

---

### Task 10: ফোনের জন্য APK আর পুরো পরীক্ষা

**Files:**
- Modify: `apps/mobile/README.md` (চালানো, build, env, কোন screen কোন ধাপে), root `README.md` (apps/mobile-এর এক লাইন)

- [ ] **Step 1:** `flutter test && flutter analyze` → সব PASS, কোনো issue নেই।
- [ ] **Step 2:** `flutter build apk --release --dart-define-from-file=env/dev.json` (release signing ধাপ ৩-এ; এখন debug key দিয়ে sign, মেস ম্যানেজারের `build.gradle.kts`-এর মতো `key.properties` না থাকলে debug signing) → `build/app/outputs/flutter-apk/app-release.apk`।
- [ ] **Step 3: পুরো flow হাতে** (ফোন বা emulator, দুই-তিন account): signup → login (বাংলা অঙ্কে) → কমিটি খোলা → QR দেখানো → অন্য ফোনে scan করে join → push → অনুমোদন → app-ছাড়া সদস্য → শুরু। Admin panel না থাকায় `must_change_password` পরীক্ষা: Supabase SQL-এ `update profiles set must_change_password = true where phone = '+8801…'` → login করলে বাধ্যতামূলক screen; পরীক্ষা শেষে test account মুছুন বা রেখে দিন (মালিককে জানান)।
- [ ] **Step 4: Commit** — `docs(mobile): run and build instructions for phase 1`
