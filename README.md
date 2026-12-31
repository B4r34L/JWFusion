# JW Fusion

Cross-platform merger for `.jwlibrary` backup files. Select multiple backups,
merge them without losing data, export one unified backup.

Targets: **Windows** and **Android**. iPhone, iPad and other computers use the
web app at https://jwfusion.org.

📲 **Available on Google Play:** https://play.google.com/store/apps/details?id=com.b4r34l.jwfusion

## Project layout

```
lib/
  domain/            Business rules, no Flutter imports
    merge/           The merge engine (jw_merge_engine.dart), its report,
                     the manifest
    explore/         Reading, searching and exporting the notes of one backup
    settings/        Saved preferences
  infrastructure/    Files and the platform: ZIP reading/writing with size
                     limits, pickers, sharing in and out, temporary copies,
                     Google Play, Windows updates
  l10n/              Every text on screen: English, Spanish, Portuguese
  presentation/      Screens, their state, shared widgets
  main.dart
bin/
  jw_fusion_cli.dart The same engine from a terminal
test/                Made-up backups only, never real ones
  merge_cases.json   Cases the website's merge engine must pass too
```

The website and web app are in their own repository. The rules for merging
and Explore exist there a second time, in JavaScript: change both, and keep
`merge_cases.json` the same in both.

## Features

- **Merge** two or more backups into one. The original files are never
  changed. The result says what was added and which choices were made.
- **Share into the app (Android)**: share or send backups from another app
  to JW Fusion, and they are added to the list.
- **Explore Notes**: open one backup to read, search and export its notes
  (Markdown, CSV, JSON). Nothing in it is changed.
- English, Spanish and Portuguese, following the device or set in Settings.
- Nothing is uploaded. The unpacked copies of backups are deleted when a
  merge is finished or cancelled, or else when the app next starts.
- **Update alert (Windows only)**: when it opens, the app reads
  `https://jwfusion.org/windows-version.json` and offers a download if there
  is a newer version. "Check for updates" in Settings does the same on
  request. Nothing about the user or their backups is sent. The Android app
  makes no network calls; Google Play updates it.

## How the Smart Merge works

1. Every input archive is unzipped to an isolated temp folder.
2. The **newest** backup (its database `LastModified` value) becomes the
   base and is copied verbatim - so the output always starts from a
   byte-perfect official database.
3. Each remaining backup is merged into the base, newest first. Records are
   matched by **natural keys**, never raw integer ids:
   Note -> `Guid`, UserMark -> `UserMarkGuid`, Tag -> `(Type, Name)`,
   Location -> its schema UNIQUE tuples, IndependentMedia -> content `Hash`,
   Bookmark -> the place it marks, InputField ->
   `(LocationId, TextTag)`, PlaylistItem -> full content signature.
4. New records get freshly incremented primary keys with all foreign keys
   remapped. Conflicts resolve by **latest timestamp wins**
   (`Note.LastModified`, `UserMark.Version`; otherwise the newer backup). An
   empty text box never replaces an answer typed on another device.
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

## Releasing

- Google Play version codes are permanent: check the highest one in Play
  Console before raising the number in `pubspec.yaml`.
- Upload an `.aab` (`flutter build appbundle`), and check its signer first:
  without `android/key.properties` the build silently uses the debug key.
- Android must save through our own code in `MainActivity.kt`, not through
  file_picker, which adds a second `.zip` to the name.
- Windows: raise `MyAppVersion` in `windows/installer/jwfusion_installer.iss`
  too. The website's `windows-version.json` and download links change only
  once the new installer is there.
- Release notes: [RELEASE_NOTES.md](RELEASE_NOTES.md). Keep `privacy.md` where
  it is, Google Play links to it.

## Legal

JW Fusion is an independent, unofficial tool. "JW Library" and associated
marks are the property of Watch Tower Bible and Tract Society of
Pennsylvania. JW Fusion is not produced, affiliated with, or endorsed by
that organization. All merging happens locally on the user's own device;
no backup data is uploaded or transmitted anywhere.
