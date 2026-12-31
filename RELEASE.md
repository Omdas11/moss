# Moss 2.4.0 · UI overhaul (prerelease)

Moss 2.4.0 reworks the interface in four phases and adds home folder
visibility. Back up important vault contents before upgrading. This build
installs over v2.3.0-unstable.1; the package ID, signing certificate, vault
encryption and storage formats are unchanged. Version 1.x remains a
separate installation.

- Phase 1: the Albums/Search catalog is cached across tab switches, tab
  loading shows placeholders instead of a full-screen spinner, Albums
  counts are computed once per catalog change, and the animated Meadow
  strip and Build badge are gone from Photos (version is in Settings).
- Phase 2: five explicit-token themes (Moss, Stone, Ocean, Dusk, Sand),
  System/Light/Dark modes with a Pure black switch under Dark, and a
  preview-card theme picker. Old forest/meadow settings map to Moss;
  an old AMOLED setting maps to Dark with Pure black on.
- Phase 3: bottom bar is Photos, Albums, Tools, Search. The Tools tab
  groups every tool under Clean up, Create, Private and Organise, each
  within two taps. Tools that need photos open a picker first, and long
  per-photo jobs show progress with Cancel.
- Phase 4: Photos header hides while scrolling, Albums covers are ordered
  Camera, Screenshots, Downloads, then recent, the viewer gains an overflow
  menu with slideshow, Search gains filter chips, recent searches and
  months grouped by year, and Settings is reordered.
- Home folders: the Photos home can show the Camera folder only, selected
  folders, or all folders (Photos sort/filter menu or Settings > Library).
  Fresh installs default to Camera only; upgrading from 2.3.0 defaults to
  all folders so photos do not appear to vanish. Albums, Search and Tools
  always see the full library.

Not yet verified on a real phone: idle heat and scrolling feel, tab
switches, a 10,000+ item library, permission flows, theme visuals,
home-folder filtering, and updating over 2.3.0 with locked items. PERF.md
numbers and final screenshots are still pending. Treat this as a prerelease
for testing, not a phone-verified release.
