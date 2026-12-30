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
