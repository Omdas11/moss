# Moss Phase 1 performance checks

## Reproducible request counts

The baseline used commit 1180c35. A Flutter test supplied 10,000 AssetEntity probes to ensureSizes, counted loadFile calls and listened for notifications. Each probe returned null without opening a real file. The new test mounts the gallery with 10,000 probes, scrolls the grid and switches to Profile. The storage channel is mocked. These tests count calls, not elapsed time or battery use.

| Operation | v2.0.0 | v2.1.0 |
|---|---:|---:|
| Per-file size reads for 10,000 items | 10,000 | 0 |
| Size-loop notifications | 41 | 0 |
| MediaStore size queries at launch and scroll | 0 | 0 |
| Size queries on first storage request | No bulk query | 1 |
| Additional queries for a cached snapshot | Not applicable | 0 |

The snapshot emits one completion notification. A separate test with three known sizes (100, 200, 200) and one unknown checks that only the two matching candidates are opened for hashing. The plugin uses the external Files collection and decimal row IDs. See photo_manager 3.12.0 IDBUtils.kt and CursorExtensions.kt.

Run `flutter test test/size_snapshot_test.dart` and `flutter test test/photos_repro_test.dart` for regression coverage. Full-library pagination, sorting, thumbnails and tab rebuilds remain unchanged for later phases.

## Phone measurements still needed

No physical Android device was attached. Startup time, fling frame times, memory, CPU after 10 seconds and idle CPU after 60 seconds are unmeasured for both versions. The near-idle target remains unverified. Profile both tags on the same mid-range phone with the same 10,000+ media library, permissions and cache state. Use Flutter profile mode and DevTools to record the first thumbnail, fast fling and idle trace. Separately check full, limited and denied access, and an in-place signed update with favourites, notes, tags, Trash and vault items.

# Phase 2 — viewport paging

From v2.1.0, the previous initial page of 100 plus all remaining pages has changed to a 48-item range and a six-page LRU (288 ordinary resident assets maximum). Selected records are retained separately. Android still scans lightweight metadata for day counts, media counts, anniversaries and per-page fingerprints. Custom orderings and ID filters can also return ordered IDs. No full AssetEntity list is requested on the initial Photos tab. Albums, Search and Profile explicitly request a complete secondary catalog in a worker isolate, discarded on returning to Photos. A running secondary worker can finish after leaving the tab, but a stale result is discarded.

## First decoded thumbnail

The Linux Flutter debug widget test produced these wall-clock results in milliseconds. Each row is a fresh test process. Each subsequent mount clears Flutter's image cache and live images.

| Process | First | Repeat 1 | Repeat 2 | Repeat 3 | Repeat 4 |
|---|---:|---:|---:|---:|---:|
| 1 | 1455 | 325 | 363 | 317 | 290 |
| 2 | 1419 | 386 | 298 | 260 | 282 |
| 3 | 1338 | 269 | 270 | 316 | 297 |

First-run median 1419 ms. Repeat median 297.5 ms. The first-run median exceeds the 1000 ms target. No comparable initial-thumbnail measurement exists for 2.1.0.

Run three times with Flutter 3.50.4 using
`flutter test --dart-define=MOSS_DISK_BENCH=true test/paging_test.dart -r expanded`.

Each process creates 10,000 separate files with a repeated synthetic 320×320 JPEG before timing begins. The test clock starts before local directory enumeration and bucketing (400 days), mounts the real gallery, reads thumbnail files from disk, decodes them and waits for a visible grid RawImage with a decoded frame and one further pump. Synthetic asset IDs and range reads stand in for Android. No OS cache flush, MediaStore, camera originals, Android GPU or physical-device timing is included. Widget test frames are manually pumped. These measurements cannot establish device fling smoothness.

Initial load used 48 records. Nine jumps across the timeline requested 11 distinct ranges in total including the first range, reaching offset 8976 without reading all intervening pages. A separate test covers the last partial page and bounded eviction. The initial decoded image cache held 2,457,600 bytes. The app uses a 48 MiB image-cache ceiling for headroom across multiple screens and densities. Android photo_manager 3.12.0 does not expose native cancellation for an active Glide fetch. The grid skips detached work where possible.

## Android validation

The [Android 11 emulator run](https://github.com/Omdas11/moss/actions/runs/52905765898) used the Phase 2 implementation at 79af153, built in x86_64 release mode with extra timing logs. MediaStore confirmed 10,000 synthetic solid-colour 640×480 JPEGs in one folder. Each trial force-stopped Moss and started it with media permission already granted. The timer runs from the permitted library load to the end of the first Flutter frame containing a decoded thumbnail in the viewport. It excludes app launch, the permission dialog and system media indexing. OS and Glide caches were retained.

| Android test | Run 1 | Run 2 | Run 3 | Median |
|---|---:|---:|---:|---:|
| [Initial paging](https://github.com/Omdas11/moss/actions/runs/52904298216) | 1226 ms | 1025 ms | 973 ms | 1025 ms |
| Overlap first-row decode and reuse day boundaries | 745 ms | 542 ms | 850 ms | 745 ms |

All three final runs met the one-second target in this environment. Separate hosted runners can vary. The Linux widget benchmark above predates the last optimization and bypasses native startup.

Five scripted fast swipes yielded 679 Flutter frame samples. Build time had a 0.426 ms median and 3.687 ms p95. Raster time had a 16.537 ms median and 17.972 ms p95. 282 raster samples exceeded 16.67 ms, compared with zero builds. This is a rendering risk on the emulator. These timings do not establish how many frames missed display deadlines or whether a phone has sustained jank. The smoothness criterion remains open.

No physical Android phone was attached. Install the Phase 2 build on a test phone, grant permission and open Photos. Check Profile → Diagnostics & logs for the performance entry “First Photos thumbnail after permission”. It measures from starting the permitted library load until a decoded thumbnail in the viewport completes a Flutter frame. Use DevTools in profile mode to check fling jank and CPU on the same 10,000+ asset phone. Verify revocation, limited access, rotation, new media, filters and edits during scrolling.

## Phases 3 and 4 · Meadow build 7

Phase 3 moved edit decoding, transforms and JPEG encoding to an isolate. The viewer requests a screen preview before the original and warms at most one neighbour on each side. A three-item permanent delete went from three plugin calls to one. The mocked cancellation test retains all three items, selections and favourites. Android 11+ trash uses one system request. Locked files pass native authenticated readback before the deletion request. No physical-device vault, restore, permission or upgrade test was available.

Phase 4 replaced the 230 dp expanded header and filter row with a 56 dp toolbar and 56 dp scrolling illustration at standard scale. The default grid changed from three to four columns. The 390 × 844 Flutter test exercises day selection, long-press drag selection, month scrubbing, pinch, viewer controls, swipe dismissal and navigation.

The same Android 11 emulator procedure described above indexed 10,000 synthetic JPEGs for each run. Separate hosted machines and a small sample limit the comparison.

| Revision | First visible photo after permission (ms) | Median (ms) | Raster median (ms) | Raster samples above 16.67 ms |
|---|---|---:|---:|---:|
| Phase 2 | 745, 542, 850 | 745 | 16.537 | 282/679 |
| [Initial Meadow](https://github.com/Omdas11/moss/actions/runs/52915486633) | 1163, 937, 390 | 937 | 25.947 | 476/476 |
| [Final Meadow](https://github.com/Omdas11/moss/actions/runs/52916879179) | 1105, 930, 931 | 931 | 29.913 | 379/379 |

The final build reduced median Flutter build time from 1.063 to 0.341 ms versus initial Meadow, but p95 remained high at 25.859 ms. Raster p95 reached 38.431 ms. Scrolling performance regressed in this emulator test. One startup exceeded a second. Validate on physical Android hardware before a stable release.

The separate Linux widget benchmark recorded 1002, 1234 and 1267 ms on fresh processes, with a repeat median of 276.5 ms across 12 remounts. The initial grid still requested 48 assets and the decoded cache held 6,553,600 bytes. Nine jumps requested 13 ranges, ending at offset 8976.

[ARM64 build and offline manifest check](https://github.com/Omdas11/moss/actions/runs/52916894219) from a559aa4 passed. The locally signed test APK matches the v2.2.0-unstable.1 signing certificate. Its SHA-256 is `230cf3e365822b48cbdaa820ea3310d4c6e632bd3c516a6cb7ac8500d1cc58d1`.
