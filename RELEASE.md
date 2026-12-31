# Moss 2.4.2 · Crash-on-open fix (prerelease)

WARNING: Moss 2.4.1 (Build 9) crashes on opening ("App stop
working") - do not install it. 2.4.2 fixes that crash and installs
over 2.4.1 / 2.4.0 / v2.3.0-unstable.1 with data preserved; package
ID, signing certificate, vault encryption and storage formats are
unchanged. Back up important vault contents before upgrading.

Cause: 2.4.1 added Android WorkManager for scheduled background
jobs, and work-runtime 2.10 auto-initialized itself at process
start (androidx.startup InitializationProvider), before any Moss
code ran. On affected devices that initialization throws inside
the content provider and Android kills the process on every open.
2.4.2 removes the auto-initializer: WorkManager now initializes
lazily and guarded, only when a background job is scheduled or
cancelled, and a scheduling failure is reported in-app instead of
crashing. Optional startup steps (background result import,
backdrop image) are likewise isolated so they can never stop the
app opening.

Everything below is the 2.4.1 polish content, unchanged:

- Theme preview tiles have rounded corners, and changing theme or mode
  plays a circle-growing reveal from the tap point (skipped with
  reduced motion).
- The home-folder filter banner hides itself a few seconds after
  applying; the filter icon badge stays as the indicator.
- Settings: About shows the current Moss logo, the Grid size row no
  longer wraps badly, and there are new Notifications and
  "App lock with Android" settings (fingerprint/face/device PIN,
  lock after immediately / 1 min / 5 min, separate from the
  locked-folder PIN).
- Search: Browse by month is now a grid of month cards with counts,
  grouped by year.
- Duplicate scan and photo indexing run in batches (100/250/500/All,
  default 250) with pause, resume and cancel. Progress is saved after
  every batch, so closing or crashing resumes instead of restarting.
  Either job can also be scheduled to run in the background at a
  chosen time (Android WorkManager, inexact: Android may start later,
  optional charging/idle constraints, no exact-alarm permission).
  Background results are imported when Moss next opens.
- Notifications: Moss already sent local notifications for finished
  duplicate scans, saved exports and library load failures (offline,
  no server). 2.4.1 adds a Settings toggle and job
  completion/failure notifications; permission is asked only when the
  toggle is turned on or a job is scheduled.
- Memories: "On this day" carousel on Photos with years-ago labels;
  nearby days ("Around this day") only when there is no exact-date
  memory. It respects the home-folder filter.
- Floating semi-transparent navigation dock with content scrolling
  behind it.
- Per-theme moss artwork background behind ALL screens (Emerald, Stone,
  Ocean, Dusk, Sand; original generated variations, 720px WebP, about
  230 KB total for all five). Mode-aware scrim keeps text readable;
  near-off under Pure black; never in the viewer (always pure black).
  Settings > Appearance > Moss background turns it off. Static image,
  no animation or repaint timers.
- Failed video thumbnails now show a placeholder without retry storms
  or diagnostics-log spam, repeated log lines are collapsed, and
  overlapping library refreshes are coalesced into one load.

Not yet verified on a real phone: the new dock/backdrop/reveal visuals,
banner timing, month grid, batch pause/resume and scheduled background
runs (including Doze behaviour), notification permission flow, Android
app lock and its picker/camera grace, memories carousel, and updating
over 2.4.0 with locked items. Treat this as a prerelease for testing.
