# Moss 2.3.0-unstable.1 · Android · Build 7

Moss is an offline gallery. The Photos tab reads nearby pages of 48 items and keeps up to six pages. Its fern and firefly animation pauses when you scroll away or enable reduced motion. Manrope is bundled under the [SIL Open Font License](assets/fonts/OFL.txt).

<img src="docs/meadow/moss-photos.png" width="24%" alt="Photos and the animated meadow"> <img src="docs/meadow/moss-selection.png" width="24%" alt="Day selection"> <img src="docs/meadow/moss-albums.png" width="24%" alt="Albums and tools"> <img src="docs/meadow/moss-viewer.png" width="24%" alt="Viewer">

Flutter test renders with synthetic thumbnails. See [performance checks](PERF.md).

- Pinch the grid for 3, 4, 5 or 7 columns where space permits. Drag the right handle to jump through months. Use the sliders menu to sort, filter or switch views.
- Tap a date to select a day or long press and drag across tiles. Tap a photo to open it, tap again to toggle controls, swipe up for details and down to close.
- On Android 11 and later, restore recent deletions from the device gallery’s trash. Older private copies remain in Albums → Trash. On earlier Android versions, Moss still keeps its own trash.
- Use the gear for Settings, appearance, storage and diagnostics. The build number is also shown there.

Use disposable copies until Android migration, recovery and interrupted writes have passed device testing. Keep 1.x installed until you have recovered and verified all private media there. Version 2 cannot access the old private sandbox. Uninstalling clears private files and device keys.

- Long press items in Photos and open **More → Tools**. Try albums with paths such as Travel/Assam, tags, a journal entry or voice note. Browse them under Settings. Only text notes and tags are searchable. Voice recordings stay in app storage outside the vault.
- Select photos for a PIN-gated guest grid or slideshow, offline indexing, a clean JPEG share, compression, a printable PDF, a GPS map or a best-shot comparison. Guest mode restricts navigation inside Moss only. Indexing is opt-in and uses bundled Latin OCR, image labels and face counts. Face detection does not identify people. Search looks up words from indexed items. The map uses public domain Natural Earth 1:110m land polygons and depends on readable photo coordinates. Video trims snap to keyframes.
- Open the locked folder with a PIN. Enable device authentication or whole-app locking there. New vault files and the index use Tink streaming AEAD. The existing PIN is an application gate. Legacy media stays unencrypted until **Encrypt legacy files** is used. Protect the device itself. Playback and camera capture use temporary plaintext files in private storage.
- Export the vault as an AES ZIP with a unique high-entropy passphrase. Keep the passphrase separately. Test importing on a second device before removing anything. Only vault media and its catalog are included. The share sheet sends the archive to the destination you choose. Regular albums, tags and voice notes are local. Imports append items.
- Flutter 3.50.4, JDK 21. Run `flutter pub get`, `flutter analyze --no-fatal-infos`, `flutter test`, then `flutter build apk --release --target-platform android-arm64`. The v2 package com.moss.gallery.v2 installs beside 1.x. Set MOSS_KEYSTORE and MOSS_STORE_PASSWORD for distribution. CI builds without them use an ephemeral test signature. Verify the merged APK's permissions before distribution.

## 1.x reference

# Moss

A local, fully offline photo gallery for Android. No account, no cloud, no
analytics, no uploads — your photos never leave your phone.

## What it does (v1.1.1)

- **Photos** — timeline grid with date headers and uniform rounded-rect
  tiles. Pinch to change grid size. Sort by newest / oldest /
  largest / name / folder. Filter chips: All, Photos, Videos, Screenshots,
  Favourites, Duplicates. Filter by month (e.g. October 2026) and by size.
  Pull down at the top to expand the header (logo, counts, storage,
  Memories teaser). First page of photos appears immediately; the rest
  loads in the background, with skeleton tiles while the first page loads.
  Every state is visible: loading shows "Loading your photos…" with a
  progress bar, a load that fails shows an error with a retry button
  (and a notification), a denied permission shows an "Open settings"
  button, and an empty library says so.
- **Diagnostics & logs** — Profile → Diagnostics & logs shows a
  persistent log (last 500 entries: app start, permission results,
  library load progress and errors, duplicate scans, widget errors).
  View, copy, share/export as a text file, or clear it. Fully local.
- **View options** — grid, compact grid, and list (thumbnail + title +
  date + size), switchable from the AppBar and remembered separately for
  Photos and for folder views.
- **Multi-select** — long-press a photo to enter selection mode, tap to
  toggle. Copy, Move, Delete (to Trash), Favourite, Lock, and Share.
  Copy/Move open a destination picker: existing folders or a new folder.
- **Quick Share** — sharing lives in multi-select and in the viewer's
  overflow menu only. No per-photo share buttons. Opens the Android
  system share sheet (WhatsApp, Gmail, …) with the original file. Fully
  offline — no upload.
- **Albums** — smart albums (All photos, Videos, Screenshots, Favourites),
  by-month albums, folders from the device (each with the same view
  options and multi-select as Photos).
- **Search** — by name, folder, type, or date ("October 2026", "2026-10"),
  with the same view options and multi-select.
- **Viewer** — full-screen swipe, pinch zoom, and double-tap zoom that
  cycles 1x → 2x → 4x → 1x with a smooth animated transition. Video
  playback, info sheet (date, time, type, resolution, size, path,
  folder), favourite toggle. Share is in the overflow (⋮) menu.
- **Duplicates** — exact duplicates by file hash (SHA-256, hashed in
  batches inside isolates so the UI stays responsive), similar photos
  (same dimensions, size within 15%), possibly-blurry photos (heuristic:
  very few bytes per pixel — labelled as a guess, not a fact). A STOP
  button cancels the scan cleanly and keeps the results found so far.
  Nothing is ever deleted automatically; you choose what to delete.
- **Storage / Profile** — Profile tab shows the Moss logo and version, a
  theme picker, and a storage breakdown: total photo/video size, split by
  type (photos, videos, screenshots, downloads) with segmented bars,
  biggest folders (top 5), duplicate waste, trash size, and free space
  on the device when it can be read.
- **Trash** — deleted items kept 30 days with restore, then permanently
  deleted.
- **Locked folder** — PIN-protected (4 digits, stored only on-device as a
  hash). Items are hidden from the main grid and the system gallery.
  There is no PIN reset — no account, no cloud.
- **Light edit** — crop (preset ratios), straighten, rotate. Saved as a new
  copy; the original is never touched. No filters, no AI, natural look.
- **16:9 collage maker** — pick 2–6 photos, choose a layout, export one
  16:9 image to the gallery.
- **Memories / On this day** — photos from the same date in past years,
  with a slideshow mode.
- **Themes** — a custom "Moss" theme (organic, soft, nature-inspired;
  system fonts only, no downloads) in six flavours — Moss Emerald,
  Forest, Dusk, Sand, Midnight, Meadow — each with light and dark, plus
  an AMOLED black mode. Pick in Profile; the mode cycle button stays in
  the AppBar.
- **Notifications** — local only, no server: duplicate scan finished
  (with counts), collage / edited photo saved, and photo library failed
  to load. Permission is asked the first time one of these fires, never
  at first launch.
- **Floating nav** — Photos | Albums | Search | Profile in a floating
  pill dock; page content scrolls underneath it. All screen transitions
  are a shared fade + slight slide (280ms).

## Tech

Flutter, `photo_manager` for device media, `provider` for state,
`shared_preferences` + local JSON files for favourites / trash / locked
metadata, `share_plus` for the system share sheet, `image` for edits and
collage export, `video_player` for video playback, local notifications
via a small native MethodChannel in `MainActivity` (NotificationManager,
no extra dependency),
`flutter_launcher_icons` for the launcher icon (generated from
`assets/logo.png`, drawn with `tool/make_logo.py` — no stock images).

Everything is stored locally: favourites in SharedPreferences; trash and
locked files in the app's private documents folder. Free-space reading is
a tiny platform channel in `MainActivity` (`StatFs`, no network).

## Build

```sh
flutter pub get
flutter analyze
flutter test
flutter build apk --debug      # debug APK
flutter build apk --release    # release APK (signed with debug keys for now)
```

Package: `com.moss.gallery`. The manifest deliberately has **no**
`INTERNET` permission. Media permissions: `READ_MEDIA_IMAGES` /
`READ_MEDIA_VIDEO` (Android 13+) and `READ_EXTERNAL_STORAGE` (older).
