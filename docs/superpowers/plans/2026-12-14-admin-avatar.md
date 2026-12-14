# Admin own profile photo Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** An admin uploads, replaces and removes their own photo on "আমার অ্যাকাউন্ট"; the top bar shows it.

**Architecture:** Panel-only change in `apps/admin`. A small `features/account` module: a shared profile query hook, a photo API (same flow as `apps/mobile/lib/features/profile/profile_repository.dart`), a browser image shrinker, and a `MyPhoto` card. Backend is reused unchanged (`avatars` bucket + `update_my_profile`).

**Tech Stack:** Next.js (static export), React Query, supabase-js storage, Vitest + Testing Library (jsdom).

**Spec:** `docs/superpowers/specs/2026-12-14-admin-avatar-design.md`

## Global Constraints

- No migration, no Edge Function. Bucket `avatars`, object path `<uid>/<Date.now()>.jpg`, `upsert: false`, contentType `image/jpeg`.
- `update_my_profile({ p_full_name, p_avatar_url })`: always send the current `profiles.full_name`; `null` clears the photo.
- Output image: centred square crop, 512×512, JPEG quality 0.8.
- Accept any `image/*`; refuse non-images with `ছবির ফাইল বাছুন` and files over 15 MB with `ছবি ১৫ MB-এর চেয়ে ছোট হতে হবে`.
- Copy: buttons `ছবি বদলান`, `ছবি সরান`; hint `JPG, PNG বা WebP`; toasts `ছবি বদলানো হয়েছে`, `ছবি সরানো হয়েছে`; confirm title `ছবি সরাবেন?`, confirmLabel `ছবি সরান`, tone `danger`, no typing.
- Errors go through `friendlyError`; add hint `INVALID_AVATAR: 'ছবি সেভ হয়নি, আবার চেষ্টা করুন'` to `src/lib/errors.ts`.
- No Flutter/browser-default UI: custom toast and ConfirmDialog only; the file input is visually hidden and opened by the button.

## Review Focus

- Old-object delete fails (network) → the new photo is still saved and success toast shows; delete is best-effort. Test in Task 1.
- `update_my_profile` fails after upload → the just-uploaded object is deleted and the error is shown; profile unchanged. Test in Task 1.
- Picking the same file twice in a row must open processing again (reset the input's value after each pick). Test in Task 2.
- A stored URL that is not our own bucket/uid (e.g. old or external) is never passed to `storage.remove`. Test in Task 1.
- Photo fails to load (deleted object) → the first-letter fallback shows (reuse `Avatar`, which handles `onError`). Covered by the existing Avatar; Task 3 test asserts the img is used when a url exists.

---

### Task 1: Photo API and image shrinker

**Files:**
- Create: `src/features/account/photo-api.ts`
- Create: `src/features/account/shrink-image.ts`
- Modify: `src/lib/errors.ts` (add `INVALID_AVATAR` hint)
- Test: `tests/account/photo-api.test.ts`

**Interfaces:**
- Produces:
  - `ownObjectPath(url: string | null, uid: string): string | null` — path inside `avatars` when the URL is `supabase.storage.from('avatars').getPublicUrl('').data.publicUrl` + `<uid>/<file>` (query/hash stripped, decoded, no `..`); else null.
  - `uploadPhoto(input: { uid: string; fullName: string; previousUrl: string | null; jpeg: Blob }): Promise<string>` — upload → rpc → best-effort delete old; on rpc failure delete the new object and rethrow. Returns the new public URL.
  - `removePhoto(input: { uid: string; fullName: string; currentUrl: string | null }): Promise<void>` — rpc with null, then best-effort delete.
  - `checkImageFile(f: File): string | null` — the Bangla refusal message, or null when OK.
  - `shrinkImage(f: File): Promise<Blob>` — `createImageBitmap` + canvas, centred square, 512px, `image/jpeg` 0.8. Not unit-tested (jsdom has no canvas); keep it tiny.

- [ ] **Step 1: Write failing tests** (mock `@/lib/supabase` with `storage.from()` returning `{ upload, getPublicUrl, remove }` and `rpc`; `getPublicUrl(p)` → `https://x.supabase.co/storage/v1/object/public/avatars/${p}`):
  - `uploadPhoto uploads <uid>/<ms>.jpg without upsert, saves the url with the full name, then deletes the old object` — expect `upload` called with path matching `/^u1\/\d+\.jpg$/`, `{ contentType: 'image/jpeg', upsert: false }`; `rpc('update_my_profile', { p_full_name: 'রহিম', p_avatar_url: <new url> })`; `remove(['u1/old.jpg'])`.
  - `uploadPhoto: a failed old delete still resolves` — `remove` rejects → resolves to the new url.
  - `uploadPhoto: a failed rpc deletes the new object and rethrows` — rpc returns `{ error }` → rejects; `remove` called with the new path, not the old.
  - `removePhoto sends null then deletes the current object`.
  - `ownObjectPath ignores other users, other hosts and ..` — `null` for `.../avatars/u2/a.jpg`, `https://evil.com/x.jpg`, `.../avatars/u1/../u2/a.jpg`; `'u1/a.jpg'` for `.../avatars/u1/a.jpg?t=1`.
  - `checkImageFile` — `text/plain` → `ছবির ফাইল বাছুন`; 16 MB `image/png` → `ছবি ১৫ MB-এর চেয়ে ছোট হতে হবে`; small `image/heic` → null.
- [ ] **Step 2:** Run `npx vitest run tests/account/photo-api.test.ts` — FAIL (module missing).
- [ ] **Step 3:** Implement the two files and the errors hint as per Interfaces.
- [ ] **Step 4:** Run the same command — PASS.
- [ ] **Step 5:** Commit `feat(admin): photo upload api for the admin's own profile`.

### Task 2: MyPhoto card on the account page

**Files:**
- Create: `src/features/account/use-my-profile.ts`
- Create: `src/features/account/my-photo.tsx`
- Modify: `src/app/(panel)/account/page.tsx` (use the hook; render `<MyPhoto />` above the identity card)
- Modify: `src/features/users/avatar.tsx` only if a larger size needs no change — it already takes `className`; reuse it as is.
- Test: `tests/account/my-photo.test.tsx`

**Interfaces:**
- Consumes: Task 1 (`uploadPhoto`, `removePhoto`, `checkImageFile`, `shrinkImage`).
- Produces: `MY_PROFILE_KEY = (uid: string) => ['admin', 'account', uid]`; `useMyProfile(): UseQueryResult<{ full_name: string; phone: string | null; avatar_url: string | null } | null>` selecting `full_name, phone, avatar_url` from `profiles` for `admin.user_id`. After upload/remove, `invalidateQueries({ queryKey: MY_PROFILE_KEY(uid) })`.

- [ ] **Step 1: Write failing tests** (mock `@/features/account/photo-api` and `shrink-image`; wrap with QueryClient + `AdminContext`; `profiles` via the `profileRow` pattern from `tests/auth/mocks.ts` plus `avatar_url`):
  - `shows the first letter and only ছবি বদলান when there is no photo`.
  - `shows the photo and ছবি সরান when there is one` — `img` with the url.
  - `picking a file uploads the shrunk jpeg with the full name and toasts` — `user.upload(hiddenInput, file)` → `uploadPhoto` called with `{ uid: 'u1', fullName: 'রহিম', previousUrl: null, jpeg: <blob from shrinkImage> }`; text `ছবি বদলানো হয়েছে`.
  - `a non-image shows the refusal and uploads nothing` (use `applyAccept: false`).
  - `the same file picked twice uploads twice` (input value reset).
  - `while uploading both buttons are disabled` (pending promise).
  - `upload failure shows the friendly Bangla error`.
  - `remove asks first, then calls removePhoto and toasts ছবি সরানো হয়েছে`.
- [ ] **Step 2:** Run `npx vitest run tests/account/my-photo.test.tsx` — FAIL.
- [ ] **Step 3:** Implement. Layout: 96px `Avatar` (`className="size-24 text-3xl"`), spinner overlay (`Loader2` animate-spin on `bg-ink/40` circle) while busy, buttons `secondary` size `sm`, hint `JPG, PNG বা WebP` in `text-[13px] text-soft`. Hidden input `type="file" accept="image/*" className="sr-only" tabIndex={-1}` with `aria-label="ছবি বাছুন"`.
- [ ] **Step 4:** Run the test — PASS; run `npx vitest run` — all pass.
- [ ] **Step 5:** Commit `feat(admin): upload and remove own photo on the account page`.

### Task 3: Top bar shows the photo

**Files:**
- Modify: `src/components/layout/topbar.tsx` (replace the initial `span` with `<Avatar name={admin.name} url={profile.data?.avatar_url ?? null} className="size-8 text-sm" />`)
- Test: `tests/layout/topbar.test.tsx` (create)

**Interfaces:**
- Consumes: `useMyProfile` from Task 2; `Avatar` from `src/features/users/avatar.tsx`.

- [ ] **Step 1: Write failing tests:** `top bar shows the photo when the profile has one` (img src = url) and `falls back to the first letter` (`avatar-fallback` test id with `র`).
- [ ] **Step 2:** Run `npx vitest run tests/layout/topbar.test.tsx` — FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run `npx vitest run && npx tsc --noEmit && npm run lint && npm run build` — all clean.
- [ ] **Step 5:** Commit `feat(admin): show the admin's photo in the top bar`.

### Task 4: Real-browser check

- [ ] With the dev server, log in as the Super Admin: upload a large phone JPEG, a PNG and a WebP; confirm the top bar and account page update; remove it; confirm the app shows the same photo after reopening the profile. Check 375px width. No commit unless something is fixed.
