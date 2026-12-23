# JW Fusion — Bug & Issue Tracker

Last updated: 2026-12-23 (Phase 3 dependency/streamlining pass). Open items and known deviations that don't have a home elsewhere. When you fix one, move it to the bottom under "Resolved" with the build it shipped in — don't delete history.

## Open

### 1. `Location` dedup key drift (merge engine)
**Severity:** low-medium, unverified. **File:** `lib/domain/merge/jw_merge_engine.dart` (`_locationKey`).

Dart's dedup key for `Location` rows is `BookNumber, ChapterNumber, DocumentId, Track, IssueTagNumber, KeySymbol, MepsLanguage, Type`. The web engine's canonical key (`NATURAL_KEYS.Location`) is `KeySymbol, IssueTagNumber, MepsLanguage, DocumentId, Track, Type, Specialty, Edition` — different columns, notably missing `Specialty`/`Edition` and including `BookNumber`/`ChapterNumber`. There's a fallback (`_findLocationByUniqueKeys`) that checks JW Library's real schema UNIQUE constraints on conflict, which may make this equivalent or better in practice — **not confirmed either way**. Flagged per explicit instruction to revisit separately, not touched. Do not silently "fix" this without a side-by-side test against real backups containing `Specialty`/`Edition` variance.

### 2. `TagMap` dedup drift (merge engine)
**Severity:** low, unverified. **File:** `lib/domain/merge/jw_merge_engine.dart`.

Dedup uses one in-memory `Set` keyed on `tagId + target`. Actual schema has three separate UNIQUE constraints (`TagId+Position`, `TagId+NoteId`, `TagId+LocationId`) plus a CHECK that exactly one of Note/Location/PlaylistItem is set per row. Likely equivalent in effect; not verified against real data. Same caution as #1 — engine-core, don't touch without permission and a test pass.

### 5. Version-code / release discipline (process, not code)
**Severity:** low, process risk. Play Console version codes are global and permanent per app — once used, never reusable, even for deleted/archived uploads. Bit us once: `0.3.0+5` collided with an untracked prior upload live since 2026-08-03. **Always confirm the actual highest version code in Play Console itself before bumping `pubspec.yaml`'s `+build` number** — don't trust repo/`RELEASE_NOTES.md` history alone, it can drift from what's actually been uploaded.

### 6. Nested git repo inside working folder
**Severity:** unknown, needs Pedro's input, not a code bug. `JWFusion_Local/JWFusion_Local/` has its own independent `.git`, which makes top-level `git status` show it as a single opaque "modified: JWFusion_Local (untracked content)" entry instead of real file diffs. Origin unknown — could be an accidental clone-inside-a-clone from initial setup. See `HANDOFF.md`. Don't delete without confirming.

## Deferred by explicit product decision (not bugs)

- **Conflict resolution UI** (`askUserOnConflict` toggle) — disabled in Settings, subtitle says "Coming in a future update." Engine already supports the flag; no UI wired to it. Intentional, not a bug.
- **iOS/macOS support** — architecture kept platform-agnostic on purpose, but Pedro has said no iOS App Store ever. Don't build toward this without being asked.

## Resolved (kept for history — don't re-investigate)

- **Windows installer didn't update in place, left multiple installed versions.** Root cause: file-locking during overwrite if the app was running. Fixed by adding `CloseApplications=yes` / `RestartApplications=no` to `windows/installer/jwfusion_installer.iss`. User-confirmed fixed (build after `0.3.0`).
- **Android SAF double-extension bug on save.** First fix (0.3.0+6, `FileType.custom`) did not hold: file_picker 12.0.0-beta.7's Android `saveFile` ignored type/extensions and content-sniffed the bytes as `application/zip`, producing `...jwlibrary.zip.jwlibrary` (confirmed on-device Dec 2026). Real fix (Phase 1, Dec 2026): Android save bypasses file_picker via an own MethodChannel running `ACTION_CREATE_DOCUMENT` with `application/octet-stream`. **Do not route Android save back through file_picker without on-device QA** — whether stable file_picker still sniffs is unverified.
- **Explore search: naive substring match ("loss" matched "Colossians").** Replaced with word-boundary regex search (`note_search.dart`). Shipped in `0.3.0+6`.
- **Explore entry point too small to notice.** Changed from plain `IconButton` to `IconButton.filledTonal`. Shipped in `0.3.0+6`.
- **Duplicate file selection not detected across different paths to the same file.** Fixed via content-hash dedup in `merge_controller.dart`. Shipped `0.2.1+3`.
- **First-launch walkthrough Get Started/Skip buttons did nothing.** Fixed. Shipped `0.2.1+3`.
- **Crash merging pre-2023 backups** (older JW Library export schema layout). Fixed. Shipped `0.2.2+4`.
- **Play Console version code collision (`0.3.0+5`).** See open item #5 for the process fix; the immediate collision was resolved by bumping to `0.3.0+6` after confirming Play Console's actual max version code.

- **`desktop_drop` KGP build warning (was open #3).** desktop_drop 0.7.1 -> 0.8.4 (Phase 3, Dec 2026) applies KGP only when built-in Kotlin is off, and the template `android.builtInKotlin=false`/`android.newDsl=false` opt-outs were removed from android/gradle.properties; release APK builds clean on AGP 9. Flutter's tooling still prints the KGP warning (it detects the conditional plugin application), so treat the warning as known-noise until desktop_drop 0.9.x is unblocked. desktop_drop 0.9.x is blocked for now: it requires cross_file ^0.4, which file_picker 13.6.3 (cross_file ^0.3.5+4) cannot resolve with — revisit when file_picker moves to cross_file 0.4.
- **`file_picker` beta pin + deprecated `allowMultiple` (was open #4).** Fixed Phase 3 (Dec 2026): dependency_override removed, file_picker 13.6.3 stable, call sites migrated (`pickFiles`/`pickFile`/`saveFile` returning `Uri`, save extensions via platform options). Android merged-backup save still uses the own-MethodChannel bypass (see above).
- **Working tree not committed (was open #7).** Resolved: the Aug 2026 work is committed and merged; Phases 0-2 landed Dec 2026 with CI (analyze + test) on push/PR.
- **Dependency age / SDK floors (audit M6).** Phase 3 (Dec 2026): archive 4.8.0, sqlite3 3.9.3 (sqlite3_flutter_libs dropped), flutter_lints 6.0.0, pubspec floors Dart ^3.13 / Flutter >=3.47 to match what resolves. Remaining analyze infos (9) are Flutter 3.50's `material.dart` -> `package:material_ui` deprecation; material_ui is not in the SDK yet, so that migration waits.
