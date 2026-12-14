# Admin panel: own profile photo — short design

Date: 2026-12-14 · Branch: `admin-panel` · Approved by the owner in chat.

## Intent
An admin can upload, change and remove their own profile photo from the panel, so the panel
feels personal. The photo shows on "আমার অ্যাকাউন্ট" and in the top bar.

## Goals / non-goals
- Goal: upload, replace, remove own photo; top bar shows it at once.
- Non-goal: editing other admins' or users' photos; changing the name; a separate panel-only photo.
- Anti-goal: any database change; a photo flow that differs from the app's.

## Constraints (from the live backend, no change needed)
- Admins are app users: one `profiles` row, so the panel and the app share the same photo.
- Storage bucket `avatars` (public, 2 MB, jpeg/png/webp), writes only in `<uid>/`.
- `update_my_profile(p_full_name, p_avatar_url)` needs the real full name (send `profiles.full_name`),
  and the URL must be this project's public URL of an object that exists. Null clears the photo.

## Approaches
1. **Same flow as the app, in the browser (picked).** Crop to a centred square, scale to 512px,
   JPEG 0.8 on a canvas; upload `<uid>/<ms>.jpg` (no overwrite); `update_my_profile`; then delete
   the old object best-effort. Reuses the backend as is.
2. Upload the original file and let CSS crop. Rejected: phone photos are often over the 2 MB limit.
3. A server function that resizes. Rejected: more to deploy for no gain.

## Design
- Account page, above the identity card: 96px round photo (or the name's first letter), buttons
  "ছবি বদলান" and "ছবি সরান" (the second only when a photo exists), hint "JPG, PNG বা WebP".
- Pick → process → upload with a spinner over the photo and buttons disabled; success toast
  "ছবি বদলানো হয়েছে"; failure toast in Bangla, nothing changed. Files that are not images,
  or over 15 MB before processing, are refused with a Bangla message.
- Remove asks for confirmation (ConfirmDialog, no typing), then clears and deletes the object.
- Top bar avatar reads the same profile query, so it updates when the query is refreshed.
- Left to the builder: component split, query keys, test seams (image processing injected so
  jsdom tests need no canvas).

## Later (not in this change)
- Team list and admin rows could show each admin's photo; that needs the admin list RPC to return
  `avatar_url` (a migration).
