# ড্র ম্যানেজার — Plan ২খ: Flutter app ধাপ ২ (কিস্তি ও ড্র) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** এই ধাপের শেষে কমিটির ভেতরের "কিস্তি" আর "ড্র" tab সত্যিই কাজ করবে, আর ফোনে চালানো যায় এমন একটা APK তৈরি হবে। এতে থাকবে:
- কিস্তি: দিয়েছে/বাকি দেখা, লেখা (একটা করে বা একসাথে অনেক), বদলানো, মোছা, আর বদলের ইতিহাস।
- ড্র: তারিখের তালিকা আর তারিখ বদল, ডোনাট চাকায় live ড্র, "আবার দেখুন", ড্র বাতিল, টাকা হাতে দেওয়ার চিহ্ন।
- নাম হস্তান্তর।

**Architecture:**
- Backend-এ কোনো বদল নেই। সব নিয়ম Plan ১-এর RPC/RLS-এ আছে। App শুধু ডাকে, ফল দেখায়, আর server-এর `hint` বাংলা/English বার্তায় দেখায় (`friendlyError`, যা আগেই আছে)।
- দুটো নতুন feature folder, `lib/features/kisti/` আর `lib/features/draw/`। প্রতিটার নিজের Remote interface (Supabase call) + Repository + Riverpod provider + UI। এটা Phase 1-এর `CommitteeRemote`/`CommitteeRepository` pattern-এর মতো।
- ড্রয়ের ফল server ঠিক করে। ফোন শুধু চাকা ঘুরিয়ে ঠিক সেই নামে থামায়।
- অন্য ফোনে live ড্র আসে Supabase Realtime-এর `rounds` UPDATE থেকে।

**Tech Stack:** Phase 1-এর মতোই (Flutter 3.47, Riverpod 3, go_router, easy_localization, supabase_flutter, Realtime সহ)। **নতুন package লাগবে না।** চাকা হবে `CustomPainter` দিয়ে।

**Spec:** [docs/superpowers/specs/2026-12-10-mobile-app-phases-design.md](../specs/2026-12-10-mobile-app-phases-design.md) (ধাপ ২)। মূল design: [2026-12-09-draw-manager-design.md](../specs/2026-12-09-draw-manager-design.md), §6 (তারিখ), §7 (হস্তান্তর), §8 (কিস্তি, টাকা দেওয়া), §9 (ড্র), §10 (screen), §11 (push)।

**Design:** নিচের ক্যানভাসগুলো browser-এ খুলে দেখুন। লেখা (copy) আর layout এগুলো থেকে নিন।
- `docs/design/F3-Kisti.dc.html`
- `docs/design/F4-Draw.dc.html`
- `docs/design/F6-Itihas.dc.html`

তবে চেহারা হবে এখনকার app-এর style B (`AppSurfaces`, `SoftCard`, `InsetBox`), Anek Bangla font, আর dark/light দুই theme। ক্যানভাসের পুরোনো রং বা font নেবেন না।

**Backend reference:**
- RPC-র signature, hint আর side effect `supabase/migrations/*.sql`-এ আছে। একই নামের function পরের migration-এ বদলে থাকলে শেষেরটাই সত্যি।
- ব্যবহার হবে এগুলো: `round_payment_status`, `record_payment`, `record_payments_bulk`, `update_payment`, `delete_payment`, `set_round_date`, `draw_preview`, `draw_round`, `cancel_draw`, `mark_payout`, `transfer_share`।
- পড়ার জন্য table/view: `payments_public`, `payments`, `payment_log`, `cancelled_draws`, `rounds`।

## Global Constraints

**ভূমিকা আর চেহারা**
- সদস্য শুধু দেখবে। লেখার সব বোতাম (কিস্তি লেখা/বদল/মোছা, ড্র, বাতিল, তারিখ বদল, টাকা দেওয়া, হস্তান্তর) শুধু ম্যানেজার দেখবে (`MyMembership.isManager`)।
- কমিটি block (`Committee.isBlocked`) থাকলে ম্যানেজারও এগুলো দেখবে না।
- কোনো stock Flutter UI চলবে না (`test/no_stock_widgets_test.dart`)। Dialog, sheet, toast, loader, calendar সব `lib/widgets`-এরটা। রং শুধু `context.palette` থেকে। Motion `lib/core/motion.dart`-এর token দিয়ে। দুই theme-এ ঠিক দেখাতে হবে।
- সব লেখা `assets/translations/{bn,en}.json`-এ, `kisti.*` আর `draw.*` key-তে। কোডে বাংলা লেখা hard-code করা চলবে না।

**টাকা, তারিখ, মাধ্যম**
- টাকা সবসময় পুরো কিস্তি (`committees.installment`), আংশিক নেই। দেখানো হবে `money()` দিয়ে (`৫,০০০ ৳`)।
- অঙ্ক `bnDigits` দিয়ে, ভাষা অনুযায়ী।
- তারিখ RPC-তে যাবে `yyyy-MM-dd` আকারে।
- "আজ" মানে Asia/Dhaka (UTC+6) সময়ের আজ: `dhakaToday(DateTime.now().toUtc())`।
- পেমেন্টের মাধ্যম ঠিক এই ছয়টা wire value: `cash, bkash, nagad, rocket, bank, other`। বাংলা নাম: নগদ, bKash, Nagad, Rocket, ব্যাংক, অন্য।

**ড্র**
- ফোনে কোনো random নেই। চাকা ঘোরে ৫২০০ ms, আর থামে ঠিক server-এর `winner_share_id`-এ।
- একটাই যোগ্য নাম থাকলে চাকা ঘুরবে না, সরাসরি ফল দেখাবে।
- `MediaQuery.disableAnimations` চালু থাকলে ঘোরা হবে না, সরাসরি ফল দেখাবে।

**ড্র হয়ে যাওয়া রাউন্ড আর দুই রকম পেমেন্ট view**
- ড্র হয়ে যাওয়া রাউন্ডের কিস্তি বদলানো বা মোছার বোতাম দেখাবে না। নতুন কিস্তি লেখা যাবে।
- সদস্যরা সবার দিয়েছে/বাকি দেখবে। Transaction ID আর নোট দেখবে শুধু ম্যানেজার আর ওই নামের মালিক। এই দুটো আসে শুধু `payments` (RLS) থেকে, কখনো `payments_public` থেকে না।

**Server আর Realtime**
- Server error সবসময় `friendlyError()` দিয়ে। এই ধাপের সব hint code আগেই `hintCodes` আর দুই translation file-এ আছে, তাই নতুন code যোগ করবেন না।
- Realtime শুধু `rounds` table-এর UPDATE, `committee_id=eq.<id>` filter দিয়ে। Channel খোলা থাকবে শুধু ড্র tab দেখা গেলে। dispose হলে বা app background-এ গেলে বন্ধ হবে। ফিরে এলে আবার খুলবে আর rounds refetch করবে।

**Test আর commit**
- Test কখনো live backend ডাকবে না। Fake Remote দিয়ে করতে হবে।
- প্রতিটা task শেষে `flutter analyze` পরিষ্কার আর `flutter test` সবুজ থাকতে হবে। Commit message `feat(mobile): …`, শেষে `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`।

## Review Focus

1. **ম্যানেজার "চাকা ঘোরান" দুইবার চাপলে বা ঘোরার মাঝে আবার চাপলে** একবারই ড্র হবে আর চাকা একবারই ঘুরবে। নিজের ফোনের ড্র Realtime-এ ফিরে এলে আবার ঘুরবে না।
   - Task 7: button busy-lock আর "নিজের ড্র" dedupe-এর widget test।
2. **ড্র tab খোলার আগেই ড্র হয়ে গেলে, বা ফোন background থেকে ফিরলে**, চাকা ঘুরবে না, শুধু ফল দেখাবে। শুধু চোখের সামনে আসা live event-এ ঘুরবে।
   - Task 7: "আগে থেকে drawn রাউন্ড খুললে spin হয় না" test।
3. **অন্য ফোনে কেউ আগেই কিস্তি লিখে দিলে, তারপর bulk-এ সেই নাম থাকলে**, ভুল দেখাবে না। Toast-এ সত্যিকার জমার সংখ্যা দেখাবে (server যত ফেরত দেয়), আর তালিকা refresh হবে।
   - Task 4: bulk result count test।
4. **তারিখের আগে, আগের রাউন্ড বাকি থাকলে, কেউ যোগ্য না থাকলে বা কমিটি block হলে** "চাকা ঘোরান" বন্ধ থাকবে, সঙ্গে কারণ লেখা থাকবে।
   - Task 5: `drawGate` unit test (প্রতিটা কারণ)।
   - Task 7: disabled button + কারণ widget test।
5. **বাতিল করার সময় পার হলে (২৪ ঘণ্টা), আগে একবার বাতিল হয়ে থাকলে, বা পরের ড্র হয়ে গেলে** "ড্র বাতিল" দেখাবে না।
   - Task 5: `canCancel` unit test।

## File Structure

```
apps/mobile/lib/
  core/fmt.dart                          + dateShort(), timeAgo(), ordinal()
  features/committees/committee_models.dart   RoundLite-এ id + ড্রয়ের বাকি column (Task 1)
  features/kisti/
    kisti_models.dart                    PayMethod, PaymentInfo, ShareKisti, PaymentLogEntry
    kisti_repository.dart                KistiRemote, SupabaseKistiRemote, KistiRepository
    kisti_providers.dart                 kistiRepositoryProvider, roundKistiProvider, paymentLogProvider
    kisti_tab.dart                       KistiTab (রাউন্ড বাছাই, তালিকা, ম্যানেজারের নির্বাচন/bulk)
    payment_sheet.dart                   showPaymentSheet / showPaymentDetailSheet
    payment_log_sheet.dart               showPaymentLogSheet
  features/draw/
    draw_models.dart                     PoolEntry, CancelledDraw, DrawGate
    draw_logic.dart                      currentRound, drawGate, canCancel, dhakaToday, wheel math
    draw_repository.dart                 DrawRemote, SupabaseDrawRemote, DrawRepository
    draw_providers.dart                  drawRepositoryProvider, drawPreviewProvider, cancelledDrawsProvider, roundUpdatesProvider
    donut_wheel.dart                     DonutWheel (painter), WheelSpinner (controller widget)
    draw_tab.dart                        DrawTab (চলতি রাউন্ড, চাকা, ফল, তারিখের তালিকা)
    round_actions.dart                   তারিখ বদল, বাতিল, টাকা দেওয়া, আবার দেখুন sheet
  features/committees/committee_shell.dart    placeholder-এর জায়গায় KistiTab/DrawTab, ?tab=
  features/committees/member_detail_screen.dart  নাম হস্তান্তর (Task 9)
  features/notifications/push_service.dart    push kind → tab (Task 7)
```

---

### Task 1: RoundLite-এ ড্রয়ের সব column আর format helper

**Files:**
- Modify: `apps/mobile/lib/features/committees/committee_models.dart` (RoundLite)
- Modify: `apps/mobile/lib/core/fmt.dart`
- Test: `apps/mobile/test/committee_models_test.dart`, `apps/mobile/test/fmt_test.dart`, `apps/mobile/test/summary_test.dart` (helper-এ id)

**Interfaces:**
- Produces:
  - `RoundLite` fields:
    - `id: String`, `number: int`, `scheduledDate: DateTime?`, `status: String`, `pot: int?`
    - `winnerShareId: String?`, `winnerMemberId: String?`, `drawnAt: DateTime?`
    - `eligibleShareIds: List<String>` (null হলে `[]`)
    - `cancelCount: int` (default 0)
    - `payoutGivenAt: DateTime?`, `payoutMethod: String?`
  - RoundLite getters: `isDrawn`, `isPaidOut` (= `payoutGivenAt != null`)
  - `RoundLite.columns = 'id, number, scheduled_date, status, pot, winner_share_id, winner_member_id, drawn_at, eligible_share_ids, cancel_count, payout_given_at, payout_method'`
  - `String dateShort(DateTime d, {required bool bangla})`: যেমন `৫ জানু`, `5 Jan`
  - `String timeAgo(DateTime at, DateTime now, {required bool bangla})`: `এইমাত্র` (<১ মিনিট), `৫ মিনিট আগে`, `২ ঘণ্টা আগে`, `৩ দিন আগে`; ৭ দিন বা বেশি হলে `dateShort`
  - `String ordinal(int n, {required bool bangla})`: `১ম, ২য়, ৩য়, ৪র্থ, ৫ম … ১০ম, ১১তম…`; English-এ `1st, 2nd, 3rd, 4th`

- [ ] **Step 1: Failing tests**
  - `RoundLite.fromJson` সব নতুন field পড়ে। `eligible_share_ids` null হলে `[]`, `cancel_count` না থাকলে 0।
  - `drawn_at` timestamptz string থেকে UTC `DateTime` হয়।
  - `ordinal(1..4,10,11,21)`: বাংলায় `১ম ২য় ৩য় ৪র্থ ১০ম ১১তম ২১তম`, English-এ `1st 2nd 3rd 4th 10th 11th 21st`।
  - `timeAgo` চারটা সীমা: 30s, 5m, 2h, 3d। 8d হলে `dateShort` দেয়।
- [ ] **Step 2:** `flutter test test/committee_models_test.dart test/fmt_test.dart` চালান। FAIL হবে।
- [ ] **Step 3: Implement**
  - home আর summary এখন বাড়তি column পড়বে। আচরণ বদলাবে না।
  - summary/home test-এর round helper-এ `id` যোগ করুন।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। সব PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): rounds carry draw details; short date, time-ago, ordinal formats`

### Task 2: কিস্তির data layer

**Files:**
- Create: `apps/mobile/lib/features/kisti/kisti_models.dart`, `kisti_repository.dart`, `kisti_providers.dart`
- Test: `apps/mobile/test/kisti_repository_test.dart`

**Interfaces:**
- Consumes: `RoundLite.id` (Task 1), `compareShareLabels` (committee_repository.dart), `sessionProvider`
- Produces:
  - **`enum PayMethod { cash, bkash, nagad, rocket, bank, other }`**: `String get wire`, `String get labelKey` (`kisti.method.<wire>`), `static PayMethod? parse(String?)`
  - **`class PaymentInfo`** `{ String id; DateTime paidOn; PayMethod method; String? txnId; String? note; }`
  - **`class ShareKisti`** `{ String shareId; String label; String memberId; bool paid; PaymentInfo? payment; }`
  - **`class PaymentLogEntry`**:
    - fields `{ String action /* insert|update|delete */; String roundId; String shareId; int amount; DateTime? paidOn; DateTime? oldPaidOn; String? method; String actorId; DateTime at; }`
  - **`abstract class KistiRemote`**:
    - `Future<List<Map<String, dynamic>>> roundStatus(String roundId)`: rpc `round_payment_status`
    - `Future<List<Map<String, dynamic>>> publicPayments(String roundId)`: `payments_public` select `id, share_id, paid_on, method`, where `round_id`
    - `Future<List<Map<String, dynamic>>> privatePayments(String roundId)`: `payments` select `id, share_id, txn_id, note`, where `round_id` (RLS শুধু ম্যানেজার/মালিকের row দেয়)
    - `Future<List<Map<String, dynamic>>> paymentLog(String committeeId, {int limit = 200})`: `payment_log` select `action, round_id, share_id, amount, paid_on, old_paid_on, method, actor_id, at`, order by `at desc`
    - `Future<dynamic> rpc(String fn, Map<String, dynamic> params)`
  - **`class KistiRepository`**:
    - `KistiRepository(KistiRemote)` আর `KistiRepository.forClient(SupabaseClient)`
    - `Future<List<ShareKisti>> roundKisti(String roundId, {String? myMemberId})`:
      - তিনটা read একসাথে চালাবে।
      - নিজের নাম আগে, তারপর `compareShareLabels`।
      - txn/note মিলবে payment id ধরে।
    - `Future<String> recordPayment({required String roundId, required String shareId, required DateTime paidOn, required PayMethod method, String? txn, String? note})`:
      - ফাঁকা string হলে null পাঠাবে।
    - `Future<int> recordBulk({required String roundId, required List<String> shareIds, required DateTime paidOn, required PayMethod method})`
    - `Future<void> updatePayment({required String paymentId, required DateTime paidOn, required PayMethod method, String? txn, String? note})`
    - `Future<void> deletePayment(String paymentId)`
    - `Future<List<PaymentLogEntry>> paymentLog(String committeeId)`
  - **Providers:**
    - `kistiRepositoryProvider`
    - `roundKistiProvider`: `FutureProvider.autoDispose.family<List<ShareKisti>, ({String committeeId, String roundId})>`। এটা `myMembershipProvider` থেকে `myMemberId` নেয়।
    - `paymentLogProvider`: `FutureProvider.autoDispose.family<List<PaymentLogEntry>, String>`

- [ ] **Step 1: Failing tests** (`CapRemote extends Fake implements KistiRemote`, call record করবে)
  - `roundKisti` তিন উৎস মেলায়: unpaid-এ `payment == null`; paid-এ `method`/`paidOn` থাকে; শুধু private row থাকলে txn/note বসে।
  - `myMemberId` দিলে নিজের নাম আগে আসে, বাকিগুলো `-২` তারপর `-১০`।
  - `recordPayment` পাঠায় `{'p_round','p_share','p_paid_on':'2027-01-05','p_method':'bkash','p_txn':null,'p_note':null}` (txn `'  '` দিলেও null যায়)।
  - `recordBulk` server-এর int ফেরত দেয়।
  - `updatePayment`/`deletePayment` ঠিক RPC নাম আর param পাঠায়।
  - `PayMethod.parse('nagad') == PayMethod.nagad`, আর `parse('x') == null`।
- [ ] **Step 2:** test FAIL হবে।
- [ ] **Step 3: Implement।** Supabase remote phase 1-এর `SupabaseCommitteeRemote`-এর মতো।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): instalment data layer`

### Task 3: কিস্তি tab, দেখার অংশ (সবার জন্য) আর বদলের ইতিহাস

**Files:**
- Create: `apps/mobile/lib/features/kisti/kisti_tab.dart`, `payment_log_sheet.dart`
- Modify: `apps/mobile/lib/features/committees/committee_shell.dart` (২য় `_ComingSoon` → `KistiTab`), `assets/translations/{bn,en}.json`
- Test: `apps/mobile/test/kisti_tab_test.dart`

**Interfaces:**
- Consumes: Task 2 providers, `roundsProvider`, `membersProvider` (সদস্যের নাম, userId → নাম), `committeeProvider`
- Produces:
  - `KistiTab({required Committee committee, required bool isManager})`
  - `Future<void> showPaymentLogSheet(BuildContext, {required String committeeId, String? roundId})`

**কী থাকবে:**
- **রাউন্ড বাছাই:**
  - ওপরে আড়াআড়ি scroll হওয়া chip: `ordinal(n) ড্র`। ড্র হয়ে যাওয়া রাউন্ডে ছোট ✓।
  - শুরুতে চলতি রাউন্ড বাছা থাকবে (সবচেয়ে ছোট number-এর upcoming)। কমিটি শেষ হলে শেষ রাউন্ড।
- **Header card:**
  - "দিয়েছে ১২/২০", সঙ্গে progress bar (animated)।
  - রাউন্ডের তারিখ (`dateLong`) আর প্রতি নামের কিস্তি।
  - ড্র হয়ে গেলে একটা লাইন: "ড্র হয়ে গেছে · নতুন কিস্তি লেখা যাবে, বদলানো বা মোছা যাবে না"।
  - ডানে "বদলের ইতিহাস" বোতাম।
- **তালিকা:**
  - প্রতিটা নাম: label, মালিকের নাম, আর chip। দিয়েছে হলে `দিয়েছে · ৫ জানু · bKash`, বাকি হলে `বাকি` (danger tone)।
  - নিজের নাম আগে, তার পাশে ছোট "আমার" tag।
  - Pull-to-refresh।
  - প্রথমবার লোড হলে `StaggerGroup`।
  - লোড হওয়ার সময় `SkeletonList`, error হলে `TabError`।
- **দিয়েছে row চাপলে** `showPaymentDetailSheet` (Task 4) খুলবে। Task 3-এ শুধু দেখার অংশ: তারিখ, মাধ্যম; txn/note থাকলে সেগুলোও।
- **কমিটি setup অবস্থায়:** `EmptyState`, "কমিটি শুরু হলে কিস্তি দেখা যাবে"।
- **ইতিহাস sheet:**
  - `payment_log` থেকে নতুন আগে। প্রতিটা লাইন: "{label} · {ordinal} ড্র · {জমা|বদল|মোছা} {money}"।
  - বদলের লাইনে `{old_paid_on} → {paid_on}`।
  - নিচে "{actor name} · {timeAgo}"। actor_id → নাম আসে `membersProvider`-এর `userId` থেকে। না পেলে "ম্যানেজার"।
  - উপরে toggle: "এই ড্র" / "সব"।

- [ ] **Step 1: Failing widget tests** (FakeKistiRepo আর FakeRepo, mocktail; pump pattern `committee_shell_test.dart`-এর মতো)
  - `kisti tab defaults to the current round and lists own share first`
  - `paid row shows date and method chip; unpaid shows বাকি`
  - `header counts paid/total`: ৩টার মধ্যে ২টা দিয়েছে হলে key `kisti.paidCount`, args `২`, `৩`।
  - `switching round chip loads that round`: provider-এ সেই roundId যায়।
  - `drawn round shows the locked note`
  - `member sees no manager actions`: tick/+ কিছু নেই।
  - `log sheet maps actor ids to member names and shows old→new date for updates`
  - `setup committee shows empty state`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।** Copy নিন F3-Kisti আর F6 ক্যানভাস থেকে।
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): instalment tab and change history`

### Task 4: কিস্তি tab, ম্যানেজারের লেখা/bulk/বদল/মোছা

**Files:**
- Create: `apps/mobile/lib/features/kisti/payment_sheet.dart`
- Modify: `apps/mobile/lib/features/kisti/kisti_tab.dart`, translations
- Test: `apps/mobile/test/kisti_actions_test.dart`

**Interfaces:**
- Consumes: Task 2 repository, `showCalendarSheet`, `OptionCard`, `AppDialog`
- Produces:
  - `class PaymentForm { DateTime paidOn; PayMethod method; String? txn; String? note; }`
  - `Future<PaymentForm?> showPaymentSheet(BuildContext, {required String title, PaymentInfo? existing, bool withDetails = true, required DateTime today})`
    - `withDetails: false` হলে txn/note field থাকবে না (bulk-এর জন্য)।
  - `Future<void> showPaymentDetailSheet(BuildContext, {required ShareKisti item, required bool canEdit, required Future<void> Function() onEdit, required Future<void> Function() onDelete})`

**কী থাকবে (শুধু ম্যানেজার, কমিটি block না থাকলে):**
- **নির্বাচন:**
  - বাকি row চাপলে নির্বাচিত হয় (`ToggleRow`-এর টিক)।
  - প্রতিটা সদস্যের প্রথম নামের পাশে "সবগুলো" টিক থাকবে, যাতে ওই সদস্যের সব বাকি নাম একসাথে বাছা যায়।
  - ওপরে "সব বাকি বাছুন" / "বাছাই মুছুন"।
- **নিচে sticky action bar:** ভেতরে "N টা জমা করুন" বোতাম।
  - চাপলে `showPaymentSheet(withDetails:false)` খুলবে।
  - তারপর `recordBulk` চলবে।
  - শেষে toast `kisti.bulkDone` (n = server count), বাছাই মুছে যাবে, আর provider আর log invalidate হবে।
- **একটা নাম txn/নোট সহ লিখতে:** বাকি row-এর ডানে ছোট `+`। চাপলে full sheet খুলবে, তারপর `recordPayment`।
- **Sheet-এর ভেতর:**
  - তারিখ field। শুরুতে আজ থাকবে। Calendar sheet খুলবে, ভবিষ্যতের তারিখ বাছা যাবে না।
  - মাধ্যম: ৬টা `OptionCard` grid-এ, শুরুতে "নগদ" বাছা।
  - txn আর নোট field (ঐচ্ছিক)।
  - "সেভ করুন" বোতাম (`AppButton` busy-lock)।
- **দিয়েছে row চাপলে detail sheet:**
  - রাউন্ড ড্র না হলে ম্যানেজার "বদলান" আর "মুছুন" দেখবে। ড্র হয়ে গেলে দুটোর কোনোটাই না।
  - "বদলান" চাপলে existing মান দিয়ে sheet খুলবে, তারপর `updatePayment`।
  - "মুছুন" চাপলে danger `AppDialog` আসবে: "{label}-এর কিস্তি মুছবেন? সবাই ইতিহাসে দেখতে পাবে।" তারপর `deletePayment`।
- **Error:** `friendlyError` toast দেখাবে, যেমন ALREADY_PAID, ROUND_DRAWN।

- [ ] **Step 1: Failing widget tests**
  - `manager taps unpaid rows to select and bulk-records with chosen method`: `recordBulk(shareIds:[a,b], method: PayMethod.bkash)` call হয়।
  - `bulk toast shows the server count, not the selection size`: ৩টা বাছা, server 2 ফেরত দেয়, toast-এ args-এ `২` থাকে।
  - `member select-all ticks all of that member's unpaid shares`
  - `plus opens the full sheet and records with txn and note`
  - `blank txn is sent as null`
  - `detail sheet hides edit/delete when the round is drawn`
  - `delete asks for confirmation; cancel does not call delete`
  - `record button busy-locks`: দ্রুত দুইবার চাপলে repo একবার call হয়।
  - `server hint ALREADY_PAID shows its translated message`
  - `blocked committee shows no manager actions`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।**
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): managers record, bulk-record, edit and delete instalments`

### Task 5: ড্রয়ের data layer আর pure logic

**Files:**
- Create: `apps/mobile/lib/features/draw/draw_models.dart`, `draw_logic.dart`, `draw_repository.dart`, `draw_providers.dart`
- Test: `apps/mobile/test/draw_logic_test.dart`, `apps/mobile/test/draw_repository_test.dart`

**Interfaces:**
- Consumes: `RoundLite` (Task 1), `CommitteeStatus`, `PayMethod` (Task 2)
- Produces:
  - **Models:**
    - `class PoolEntry { String shareId; String label; bool eligible; bool unpaid; }`
    - `class CancelledDraw { String roundId; String? winnerShareId; DateTime? drawnAt; DateTime cancelledAt; String reason; List<String> eligibleShareIds; }`
    - `enum DrawGate { ready, blocked, notRunning, notNext, tooEarly, noEligible, drawn }`। প্রতিটার `String get reasonKey` = `draw.gate.<name>` (`ready`-এর জন্য ফাঁকা)।
  - **Pure functions:**
    - `DateTime dhakaToday(DateTime nowUtc)`: `nowUtc + 6h`-এর তারিখ (বছর, মাস, দিন), local midnight হিসেবে।
    - `RoundLite? currentRound(List<RoundLite> rounds)`: সবচেয়ে ছোট number-এর upcoming।
    - `DrawGate drawGate({required RoundLite round, required List<RoundLite> rounds, required CommitteeStatus status, required bool blocked, required int eligibleCount, required DateTime today})`
      - check হবে server-এর ক্রমে: blocked → notRunning → drawn → notNext → tooEarly (`scheduledDate > today`) → noEligible (`eligibleCount == 0`) → ready।
    - `bool canCancel(RoundLite r, List<RoundLite> rounds, DateTime nowUtc)`: সত্য হবে যদি সব কয়টা মেলে:
      - `r.isDrawn`
      - `cancelCount == 0`
      - এর পরের কোনো রাউন্ড drawn না
      - `nowUtc.difference(drawnAt) < 24h`
  - **চাকার অঙ্ক:**
    - `double segmentSweep(int n)` = `2π / n`
    - `double wheelTarget({required int segments, required int winnerIndex, required String seed, int turns = 6})`:
      - এটা clockwise rotation (radian) দেয়, যাতে ঘোরার পর winner segment-এর মাঝখান থেকে ±0.3·sweep-এর মধ্যে কোনো বিন্দু ওপরের pointer-এর নিচে থাকে।
      - Segment `i` আঁকা হয় ওপর থেকে clockwise `[i·sweep, (i+1)·sweep)`।
      - সূত্র: `θ = 2π·turns − (i + 0.5)·sweep + jitter`।
      - `jitter = (hash(seed) mod 1000 / 1000 − 0.5) · 0.6 · sweep`। এটা deterministic, তাই সব ফোনে একই।
  - **`abstract class DrawRemote`:**
    - `Future<List<Map<String, dynamic>>> preview(String roundId)`: rpc `draw_preview`
    - `Future<List<Map<String, dynamic>>> cancelledDraws(String committeeId)`: select `round_id, winner_share_id, drawn_at, cancelled_at, reason, eligible_share_ids`, order by `cancelled_at desc`
    - `Stream<Map<String, dynamic>> roundUpdates(String committeeId)`: Realtime channel `rounds:<committeeId>`, `postgres_changes` UPDATE, schema public, table rounds, filter `committee_id=eq.<id>`। এটা `newRecord` emit করে। Cancel হলে channel unsubscribe হয়।
    - `Future<dynamic> rpc(String fn, Map<String, dynamic> params)`
  - **`class DrawRepository`:**
    - `preview(roundId) → List<PoolEntry>`, `compareShareLabels` ক্রমে।
    - `drawRound(roundId) → String` (winner share id)
    - `cancelDraw(roundId, reason)` (reason trim করে)
    - `setRoundDate(roundId, DateTime)`
    - `markPayout(roundId, PayMethod, DateTime on)`
    - `transferShare(shareId, toMemberId)`
    - `cancelledDraws(committeeId)`
    - `Stream<RoundLite> roundUpdates(committeeId)`
  - **Providers:**
    - `drawRepositoryProvider`
    - `drawPreviewProvider`: `FutureProvider.autoDispose.family<List<PoolEntry>, String /*roundId*/>`
    - `cancelledDrawsProvider`: `.family<List<CancelledDraw>, String>`
    - `roundUpdatesProvider`: `StreamProvider.autoDispose.family<RoundLite, String>`

- [ ] **Step 1: Failing tests**
  - `dhakaToday`: `2027-01-09T18:30Z` → `2027-01-10`, আর `2027-01-09T17:59Z` → `2027-01-09`।
  - `drawGate`: প্রতিটা ফলের জন্য একটা করে case, আর ক্রম ঠিক কি না। যেমন blocked আর tooEarly দুটোই সত্য হলে ফল `blocked`।
  - `canCancel`:
    - 23h59m আগে ড্র → true
    - 24h → false
    - `cancelCount` 1 → false
    - পরের রাউন্ড drawn → false
  - `wheelTarget`: n ∈ {2, 5, 13, 40} আর প্রতিটা i-এর জন্য, `normalize((i + 0.5)·sweep + θ)` হবে ±0.3·sweep-এর মধ্যে। একই seed দিলে একই θ। আর `θ ≥ 2π·5`।
  - Repository:
    - `preview` label ক্রমে সাজায়।
    - `drawRound` ঠিক param পাঠায় আর id ফেরত দেয়।
    - `markPayout` পাঠায় `p_method:'cash'`, `p_on:'2027-01-11'`।
    - `cancelDraw` reason trim করে পাঠায়।
    - `roundUpdates` fake stream-এর map → `RoundLite` বানায়।
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।**
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): draw data layer, gate rules and wheel math`

### Task 6: ডোনাট চাকা

**Files:**
- Create: `apps/mobile/lib/features/draw/donut_wheel.dart`
- Test: `apps/mobile/test/donut_wheel_test.dart`

**Interfaces:**
- Consumes: `segmentSweep`, `wheelTarget` (Task 5)
- Produces:
  - `class WheelSegment { String shareId; String label; bool unpaid; }`
  - `class DonutWheel extends StatelessWidget` `({required List<WheelSegment> segments, required double rotation, String? highlightShareId, double size = 300})`
  - `class WheelSpinner extends StatefulWidget` `({required List<WheelSegment> segments, required String seed, String? restingWinner, ValueChanged<String>? onStopped, WheelSpinnerController? controller})`
  - `class WheelSpinnerController { Future<void> spinTo(String shareId); bool get spinning; }`

**চেহারা আর আচরণ:**
- **আঁকা:**
  - ডোনাট (ভেতরে ফাঁকা বৃত্ত)।
  - Segment-এর রং palette-এর primary-র ৩টা shade পালা করে। Dark আর light দুটোতেই contrast ঠিক থাকতে হবে।
  - `unpaid` segment-এর বাইরের কিনারে লাল (palette.danger) দাগ।
  - Segment ৩৬°-এর চেয়ে চওড়া হলে label লেখা থাকবে। না হলে শুধু ক্রমিক নম্বর (`bnDigits`), আর চাকার নিচে নম্বর→label legend।
  - ওপরে স্থির pointer (ত্রিভুজ, glow সহ)। মাঝখানে AppMark।
- **ঘোরা:**
  - `spinTo` ৫২০০ ms-এ `wheelTarget` পর্যন্ত ঘোরায়। Curve `Cubic(0.12, 0.8, 0.2, 1)`: দ্রুত শুরু, লম্বা ধীর থামা।
  - প্রতিটা segment-এর সীমা pointer পার হলে `HapticFeedback.selectionClick`। এটা ৬০ ms-এ একবারের বেশি হবে না।
  - থামলে winner segment `highlightShareId` হয়ে উঁচু আর উজ্জ্বল হবে (emphasis curve), তারপর `onStopped` ডাকবে।
- **সরাসরি ফল:**
  - Segment একটা হলে, বা `Motion.of(context).reduced` হলে, ঘোরা ছাড়াই highlight আর `onStopped`।
  - `restingWinner` দেওয়া থাকলে শুরুতেই চাকা সেই winner-এ থেমে থাকা অবস্থায় আঁকা হবে।
- **পারফরম্যান্স:**
  - `RepaintBoundary`। Painter শুধু rotation বদলালে repaint করবে।
  - Controller dispose করতে হবে।

- [ ] **Step 1: Failing tests**
  - `spinTo stops with the winner highlighted after 5.2s`: `pump(5200ms)`-এর পরে `onStopped(winner)` আসে, তার আগে না।
  - `single segment resolves immediately without spinning`
  - `reduced motion resolves immediately`: `MediaQuery(disableAnimations: true)`।
  - `resting winner renders the stopped wheel`: rotation ≠ 0, আর `highlightShareId == winner`।
  - `narrow segments show numbers and a legend`: ৪০ segment-এ legend-এ `১`…`৪০`।
  - `painter repaints only when rotation changes`: `shouldRepaint`।
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।**
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): donut wheel that spins to the server's winner`

### Task 7: ড্র tab: চলতি ড্র, live ঘোরা, তারিখের তালিকা, আবার দেখুন

**Files:**
- Create: `apps/mobile/lib/features/draw/draw_tab.dart`
- Modify: `committee_shell.dart` (৩য় `_ComingSoon` → `DrawTab`; `initialTab`), `router.dart` (`/c/:id?tab=kisti|draw`), `features/notifications/push_service.dart` (push kind → tab), translations
- Test: `apps/mobile/test/draw_tab_test.dart`, `apps/mobile/test/push_service_test.dart`, `apps/mobile/test/router_test.dart`

**Interfaces:**
- Consumes: Task 5 providers আর logic, Task 6 `WheelSpinner`, `roundsProvider`, `membersProvider`
- Produces:
  - `DrawTab({required Committee committee, required bool isManager})`
  - `CommitteeShell({required String committeeId, int initialTab = 0})`
  - `int tabForPushKind(String? kind)`:
    - `payment_recorded`, `reminder_due` → 1
    - `draw_result`, `draw_cancelled`, `draw_today`, `date_changed`, `payout_given`, `draw_excluded` → 2
    - বাকি সব → 0
  - `openPendingCommittee` এখন `/c/<id>?tab=kisti|draw`-এ যায়। Tab 0 হলে query থাকবে না।

**কী থাকবে:**
- **চলতি রাউন্ড card:**
  - `ordinal` ড্র, তারিখ, আর "আজ" / "N দিন বাকি"।
  - প্রতি ড্রয়ে কত টাকা।
  - নিচে `WheelSpinner`, যাতে থাকবে `drawPreview`-এর eligible নাম। `warn` নিয়মে unpaid নাম চাকায় থাকবে, লাল দাগসহ।
  - `exclude` নিয়মে চাকার বাইরে থাকা নামগুলো ছোট লাইনে: "কিস্তি বাকি, এবার চাকায় নেই: …"।
- **ম্যানেজারের বোতাম:**
  - বড় "চাকা ঘোরান" বোতাম, শুধু `drawGate == ready` হলে চালু।
  - অন্য সময় বোতাম বন্ধ, নিচে `draw.gate.<reason>` লেখা।
- **ঘোরানোর ধাপ:**
  - `AppButton` busy-lock।
  - `drawRound` → `controller.spinTo(id)`।
  - নিজের ড্রয়ের round id আর winner মনে রাখা হবে (`_ownDraw`), যাতে সেই Realtime event-এ আবার না ঘোরে।
- **ফল card** (চাকা থামার পরে, emphasis animation):
  - "{label} পেয়েছেন {money}" আর মালিকের নাম।
  - ম্যানেজার দেখবে "টাকা দেওয়ার চিহ্ন দিন", আর `canCancel` হলে "ড্র বাতিল" (Task 8)।
- **Live:**
  - Tab দেখা গেলে `roundUpdatesProvider` শোনা হবে।
  - Event চলতি রাউন্ডে upcoming→drawn হলে, আর সেটা `_ownDraw` না হলে, চাকা `eligibleShareIds`-এর নাম দিয়ে `spinTo(winnerShareId)` করবে।
  - drawn→upcoming (বাতিল) হলে `showInfo` "ড্র বাতিল হয়েছে", তারপর refresh।
  - যেকোনো event-এ `roundsProvider`, `drawPreviewProvider` আর `cancelledDrawsProvider` invalidate হবে।
  - App resume হলে আবার refetch।
- **আগে থেকেই drawn হলে** (tab খোলার সময়, বা কমিটি শেষ): চাকা `restingWinner` অবস্থায় থাকবে, ঘুরবে না। কমিটি শেষ হলে চাকার জায়গায় "সব ড্র শেষ" card।
- **ড্রয়ের তালিকা** (নিচে):
  - প্রতিটা রাউন্ড একটা row: `ordinal`, তারিখ, অবস্থার chip (বাকি / হয়েছে), বিজয়ী label আর মালিক।
  - টাকা দেওয়া হলে chip "টাকা দেওয়া · ৫ জানু · bKash"।
  - ওই রাউন্ডের বাতিল ড্র থাকলে লাইন: "বাতিল: {label} · কারণ: {reason}"।
  - Drawn row-এ "আবার দেখুন": sheet-এ নতুন `WheelSpinner` খুলবে, `eligibleShareIds`-এর নাম দিয়ে, যেটা winner-এ ঘুরে থামবে।
  - Upcoming row-এ ম্যানেজারের জন্য "তারিখ বদলান" (Task 8)।
- **Push:** push tap করলে ঠিক tab খুলবে।
- **Copy:** F4-Draw আর F6-Itihas থেকে।

- [ ] **Step 1: Failing tests** (fake `roundUpdates` হবে একটা `StreamController`)
  - `manager draw: button → drawRound once → wheel spins → result card`
  - `double tap draws once`
  - `own draw's realtime echo does not spin again`: event emit করলে `spinTo` আর একবারও call হয় না।
  - `live event from another device spins to the winner`
  - `opening an already drawn round shows the result without spinning`
  - `gate reasons`: tooEarly আর notNext হলে বোতাম disabled আর সঙ্গে key দেখায়।
  - `member sees the wheel but no draw button`
  - `exclude rule lists unpaid shares outside the wheel; warn rule marks them on the wheel`
  - `cancel event shows info toast and refreshes`
  - `round list shows payout chip, cancelled-draw line and replay`
  - `finished committee shows all-done card`
  - `tabForPushKind maps kinds`
  - `/c/x?tab=draw opens the draw tab`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।**
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): draw tab with live wheel, round list and replay`

### Task 8: ম্যানেজারের ড্র-কাজ: তারিখ বদল, ড্র বাতিল, টাকা দেওয়া

**Files:**
- Create: `apps/mobile/lib/features/draw/round_actions.dart`
- Modify: `draw_tab.dart`, translations
- Test: `apps/mobile/test/round_actions_test.dart`

**Interfaces:**
- Consumes: Task 5 repository আর `canCancel`, `showCalendarSheet`, `AppDialog` (field সহ), `OptionCard`, `PayMethod`
- Produces:
  - `Future<bool> changeRoundDate(BuildContext, WidgetRef, {required Committee committee, required RoundLite round})`
  - `Future<bool> cancelRoundDraw(BuildContext, WidgetRef, {required Committee committee, required RoundLite round, required String winnerLabel})`
  - `Future<bool> markRoundPayout(BuildContext, WidgetRef, {required Committee committee, required RoundLite round})`
  - প্রতিটা সফল হলে `true` ফেরত দেয়, আর `roundsProvider`/`cancelledDrawsProvider` invalidate করে।

**কী থাকবে:**
- **তারিখ বদল:**
  - Calendar sheet খুলবে, শুরুতে রাউন্ডের তারিখ। আজকের আগের তারিখ বাছা যাবে না।
  - তারপর confirm: "{ordinal} ড্রয়ের তারিখ {old} থেকে {new} হবে। সবাই জানতে পারবে। পরের ড্রগুলোর তারিখ বদলাবে না।"
  - তারপর `setRoundDate`, শেষে toast।
- **বাতিল:**
  - Danger `AppDialog`, ভেতরে কারণ লেখার field।
  - কারণ ফাঁকা থাকলে confirm বোতাম বন্ধ।
  - লেখা: "{label}-এর জয় বাতিল হবে। প্রতিটা ড্র মাত্র একবার বাতিল করা যায়, তাই পরের ফলই চূড়ান্ত। সবাই কারণসহ জানবে।"
  - তারপর `cancelDraw`।
- **টাকা দেওয়া:**
  - Sheet খুলবে: তারিখ (শুরুতে আজ) আর মাধ্যম (৬টা `OptionCard`)।
  - তারপর `markPayout`।
  - আগে দেওয়া হয়ে থাকলে sheet-এর শিরোনাম হবে "টাকা দেওয়ার তথ্য বদলান", আর আগের মান বসানো থাকবে।
- **Error:** `friendlyError` দেখাবে, যেমন CANCEL_WINDOW_PASSED, NOT_LATEST_DRAW।

- [ ] **Step 1: Failing tests**
  - `date change sends the chosen date and toasts`
  - `cancel needs a reason; empty keeps confirm disabled`
  - `cancel sends the trimmed reason`
  - `cancel button hidden when canCancel is false`
  - `payout sheet preselects existing values when already paid out`
  - `server hint CANCEL_WINDOW_PASSED shows its message`
  - `member sees none of these actions`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।**
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): change draw date, cancel a draw, mark payout`

### Task 9: নাম হস্তান্তর

**Files:**
- Modify: `apps/mobile/lib/features/committees/member_detail_screen.dart`, translations
- Test: `apps/mobile/test/share_transfer_test.dart`

**Interfaces:**
- Consumes: `DrawRepository.transferShare` (Task 5), `membersProvider`, `committeeProvider`
- Produces: কোনো নতুন public API নেই।

**কী থাকবে:**
- **কোথায় দেখাবে:** সদস্যের বিস্তারিত পাতায়। কমিটি `running` বা `finished` হলে আর block না থাকলে ম্যানেজার প্রতিটা নামের পাশে "হস্তান্তর" দেখবে। Setup অবস্থায় আগের মতো নাম বদল/মোছা থাকবে, হস্তান্তর না।
- **ধাপ:**
  1. চাপলে sheet খুলবে। তাতে এই সদস্য বাদে বাকি approved সদস্যরা `OptionCard`-এ (avatar, নাম)।
  2. একজনকে বাছলে confirm আসবে: "{label} নামটা {to}-এর কাছে যাবে। আগের কিস্তির ইতিহাস নামের সাথেই থাকবে, জয়ের ইতিহাসে আগের মালিকের নামই থাকবে।"
  3. তারপর `transferShare`। Toast দেখাবে, `membersProvider` invalidate হবে, আর পাতা থেকে ফিরে যাবে যদি এই সদস্যের আর কোনো নাম না থাকে।
- **হস্তান্তর করার মতো কেউ না থাকলে:** sheet-এ `EmptyState` "হস্তান্তর করার মতো আর কোনো সদস্য নেই। আগে সদস্য যোগ করুন।"

- [ ] **Step 1: Failing tests**
  - `manager on a running committee sees transfer; setup shows rename/delete instead`
  - `transfer lists other approved members only`
  - `confirm sends shareId and target member id`
  - `SAME_MEMBER hint shows its message`
  - `member sees no transfer`
- [ ] **Step 2:** FAIL হবে।
- [ ] **Step 3: Implement।**
- [ ] **Step 4:** `flutter test && flutter analyze` চালান। PASS হবে।
- [ ] **Step 5: Commit** — `feat(mobile): transfer a name to another member`

### Task 10: ফোনে পুরো পরীক্ষা আর APK

**Files:**
- Modify: `apps/mobile/README.md`। "কোন screen কোন ধাপে" অংশে ধাপ ২ যোগ করুন।

- [ ] **Step 1:** `flutter test && flutter analyze` চালান। সব PASS আর কোনো issue থাকবে না।
- [ ] **Step 2: হাতে পুরো flow, emulator-এ** (controller করবেন; live "Test Committee", TU1 ম্যানেজার, TU2 সদস্য)।
  1. TU1 হিসেবে কিস্তি tab-এ:
     - ১ম ড্রয়ে দুটো নাম bulk-এ জমা করুন।
     - একটায় txn সহ একটা জমা করুন।
     - একটা বদলান, একটা মুছুন।
     - ইতিহাসে চারটাই দেখা যাবে।
  2. ড্র tab-এ ১ম ড্রয়ের তারিখ আজ করুন। Push/notification row তৈরি হবে।
  3. Emulator-এ TU2 হিসেবে ড্র tab খোলা রাখুন। অন্যদিকে TU1-এর token দিয়ে `curl` করে `draw_round` ডাকুন। Emulator-এ চাকা নিজে ঘুরে সেই নামে থামবে।
     - TU1-এর token নিতে: `POST /auth/v1/token?grant_type=password`, phone-email আর password দিয়ে।
  4. TU1 হিসেবে:
     - "আবার দেখুন" চালান।
     - টাকা দেওয়ার চিহ্ন দিন।
     - ড্র বাতিল করুন (কারণসহ)। বাতিলের লাইন দেখা যাবে।
     - আবার ড্র করুন।
  5. TU2-এর একটা নাম Rahim-এর কাছে হস্তান্তর করুন।
  6. Light আর dark দুই theme-এ স্ক্রিনশট নিন।
- [ ] **Step 3:** `flutter build apk --release --dart-define-from-file=env/dev.json` চালান। APK হবে `build/app/outputs/flutter-apk/app-release.apk`-এ।
- [ ] **Step 4: Commit** — `docs(mobile): phase 2 screens in the README`
