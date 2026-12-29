# JW Fusion

Cross-platform merger for `.jwlibrary` backup files. Select multiple backups,
merge them without losing data, export one unified backup.

Targets: **Windows Desktop** and **Android** now; iOS/macOS later (the engine
is pure Dart and already platform-agnostic).

📲 **Available on Google Play:** https://play.google.com/store/apps/details?id=com.b4r34l.jwfusion

## Project layout

```
lib/
  domain/            Pure Dart business logic - no Flutter imports
    merge/
      jw_merge_engine.dart    The Smart Merge engine (core of the app)
      backup_manifest.dart    manifest.json parsing/generation
      merge_report.dart       Result/statistics types
    explore/
      backup_reader.dart      Read-only note extraction from one backup
      note_entry.dart         Note model for Explore
      note_exporter.dart      Markdown/CSV/JSON export of notes
      note_search.dart        Word-boundary note search + highlighting
    settings/
      app_settings.dart       Persisted preferences (theme, walkthrough, ...)
  infrastructure/    Adapters touching the platform
    archive/
      jwlibrary_archive.dart  ZIP extract/repack for .jwlibrary files
                                (size/entry limits, zip-slip protection)
    platform/
      backup_io.dart          File picking and saving. Android save uses
                                its own SAF MethodChannel (see the comment
                                there - do not route it back through
                                file_picker without on-device QA)
      play_review.dart        One-time Google Play review card, requested
                                after the first saved merge (Android only)
  presentation/
    screens/         dashboard (merge), explore (browse/export notes),
                     settings, first-launch walkthrough
    state/           merge_controller, explore_controller
    widgets/         highlighted_text
  main.dart          App entry point
bin/
  jw_fusion_cli.dart Console merge harness (same engine, no UI)
test/                Merge-engine, archive-safety, security and schema
                     tests on synthetic fixture backups (no real data)
```

## Features

- **Merge** multiple `.jwlibrary` backups into one (see below), with
  drag-and-drop on desktop, a live progress/cancel UI, and a per-category
  result breakdown. Original backup files are never modified.
- **Explore Notes**: open a single backup read-only, browse and search its
  notes (word-boundary search with highlighting), and export the filtered
  list as Markdown, CSV, or JSON.
- First-launch walkthrough, settings (theme follows the OS by default),
  merging fully offline, no data collected.
- **Update alert (Windows only)**: when it opens, the app reads
  `https://jwfusion.org/windows-version.json` and offers a download if there
  is a newer version. "Check for updates" in Settings does the same on
  request, and also says when this version is the latest. Nothing about the user or their backups is sent, and
  without internet the check is skipped. The Android app makes no network
  calls; Google Play updates it, and "Check on Google Play" in Settings opens
  the app's page there.

## How the Smart Merge works

1. Every input archive is unzipped to an isolated temp folder.
2. The **newest** backup (its database `LastModified` value) becomes the
   base and is copied verbatim - so the output always starts from a
   byte-perfect official database.
3. Each remaining backup is merged into the base, newest first. Records are
   matched by **natural keys**, never raw integer ids:
   Note -> `Guid`, UserMark -> `UserMarkGuid`, Tag -> `(Type, Name)`,
   Location -> its schema UNIQUE tuples, IndependentMedia -> content `Hash`,
   Bookmark -> `(PublicationLocationId, Slot)`, InputField ->
   `(LocationId, TextTag)`, PlaylistItem -> full content signature.
4. New records get freshly incremented primary keys with all foreign keys
   remapped. Conflicts resolve by **latest timestamp wins**
   (`Note.LastModified`, `UserMark.Version`; otherwise the newer backup).
5. Bookmark slot collisions move the older bookmark to a free slot (0-9)
   instead of deleting it.
6. Orphaned rows that JW Library itself sometimes leaves in real backups
   (dangling BlockRange/TagMap references) are repaired, so the merged file
   is healthier than its inputs.
7. The database passes `foreign_key_check` + `integrity_check`, gets
   VACUUMed, a fresh `manifest.json` with the correct SHA-256 hash is
   generated, and everything (including playlist media files) is zipped
   into a valid `.jwlibrary`.

Backups with older database schemas merge their notes, highlights, tags and
bookmarks; legacy-format playlists/tag-positions are skipped with a clear
warning rather than corrupted.

### Deletions come back (by design)

JW Fusion is a union merge: it keeps every record found in any of the
backups. If you deleted a note, highlight, or bookmark on one device but
it still exists in an older backup you merge, it will reappear in the
merged file. This is deliberate - the app never decides your data should
stay deleted. To make a deletion stick, delete it again after importing
the merged backup into JW Library, and avoid merging older backups after
that.

### Schema versions

Backups from JW Library database schema versions up to 16 are supported.
A backup from a newer schema is refused with a clear message rather than
merged partially, so a future JW Library update cannot cause silent data
loss. Unknown columns that exist in both backups are carried forward;
anything that cannot be carried is named in the merge report warnings.

## Merge from the terminal (CLI)

```powershell
cd jw_fusion
flutter pub get
dart run bin/jw_fusion_cli.dart -o merged.jwlibrary "backup1.jwlibrary" "backup2.jwlibrary"
```

(sqlite3 3.x bundles the native library via Dart build hooks - no
`sqlite3.dll` to place anywhere.)

The CLI prints progress, a per-table added/updated/skipped report, any
warnings, and the integrity check result. Exit code 0 = clean merge.

Import the merged file into JW Library to verify, or inspect it directly:

```powershell
tar -xf merged.jwlibrary -C temp_check   # .jwlibrary is a ZIP
```

## Run the app

Platform folders (android/, windows/) are in the repo:

```powershell
cd jw_fusion
flutter pub get
flutter run -d windows   # or -d <android-device>
flutter test             # merge-engine test suite
flutter analyze
```

The merge runs in a background isolate, so the window stays responsive.
Requires Dart ^3.13 / Flutter >=3.47 (CI pins Flutter 3.50.4).

## Roadmap

- [x] Phase 1 - Project structure & dependencies
- [x] Phase 2 - Pure Dart merge engine + CLI verification
- [x] Phase 3 - Windows desktop GUI (idle / processing / success states)
- [x] Phase 4 - Android build, storage permissions, responsive layout

### Efficiency & UI improvements (in progress)

- [x] Merge engine uses cached prepared statements for per-row inserts/updates
      instead of re-parsing SQL on every row
- [x] `VACUUM` only runs when the merge actually removed/changed enough data
      to be worth the full database rewrite
- [x] App follows the OS light/dark setting instead of always rendering light
- [x] Drag-and-drop: drop `.jwlibrary` files anywhere on the idle screen
- [x] Cancel button while a merge is processing (stops and discards, original
      backups untouched either way)
- [x] Settings screen (theme; the `askUserOnConflict` toggle is shown
      disabled - conflict-resolution UI is a future feature, merges always
      keep the most recently changed record)
- [x] Success screen shows a friendly per-category breakdown (Notes,
      Highlights, Bookmarks, Tags, Playlists) instead of one combined total

### Play Store release checklist

- [x] Real applicationId (`com.b4r34l.jwfusion`, was `com.example.jw_fusion`)
- [x] Generate upload keystore + `android/key.properties`
- [x] Replace the default Flutter launcher icon with real app branding
- [x] Build and upload an `.aab`, not the `.apk` (`flutter build appbundle`)
- [x] Privacy policy URL + Data Safety form (Android app makes no network calls /
      collects no data)
- [x] Store listing: screenshots, feature graphic, description (includes the
      "not affiliated with Watch Tower Bible and Tract Society" disclaimer
      from the Legal section below)

Live on Google Play since Nov 2026: https://play.google.com/store/apps/details?id=com.b4r34l.jwfusion

## Legal

JW Fusion is an independent, unofficial tool. "JW Library" and associated
marks are the property of Watch Tower Bible and Tract Society of
Pennsylvania. JW Fusion is not produced, affiliated with, or endorsed by
that organization. All merging happens locally on the user's own device;
no backup data is uploaded or transmitted anywhere.
