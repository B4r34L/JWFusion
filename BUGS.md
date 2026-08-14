# JW Fusion — Bug & Issue Tracker

Last updated: 2026-08-14. Open items and known deviations that don't have a home elsewhere. When you fix one, move it to the bottom under "Resolved" with the build it shipped in — don't delete history.

## Open

### 1. `Location` dedup key drift (merge engine)
**Severity:** low-medium, unverified. **File:** `lib/domain/merge/jw_merge_engine.dart` (`_locationKey`).

Dart's dedup key for `Location` rows is `BookNumber, ChapterNumber, DocumentId, Track, IssueTagNumber, KeySymbol, MepsLanguage, Type`. The web engine's canonical key (`NATURAL_KEYS.Location`) is `KeySymbol, IssueTagNumber, MepsLanguage, DocumentId, Track, Type, Specialty, Edition` — different columns, notably missing `Specialty`/`Edition` and including `BookNumber`/`ChapterNumber`. There's a fallback (`_findLocationByUniqueKeys`) that checks JW Library's real schema UNIQUE constraints on conflict, which may make this equivalent or better in practice — **not confirmed either way**. Flagged per explicit instruction to revisit separately, not touched. Do not silently "fix" this without a side-by-side test against real backups containing `Specialty`/`Edition` variance.

### 2. `TagMap` dedup drift (merge engine)
**Severity:** low, unverified. **File:** `lib/domain/merge/jw_merge_engine.dart`.

Dedup uses one in-memory `Set` keyed on `tagId + target`. Actual schema has three separate UNIQUE constraints (`TagId+Position`, `TagId+NoteId`, `TagId+LocationId`) plus a CHECK that exactly one of Note/Location/PlaylistItem is set per row. Likely equivalent in effect; not verified against real data. Same caution as #1 — engine-core, don't touch without permission and a test pass.

### 3. `desktop_drop` KGP (Kotlin Gradle Plugin) build warning
**Severity:** none today — informational only. **File:** `pubspec.yaml` (`desktop_drop: ^0.7.1`).

`flutter run`/build emits: *"Your app uses the following plugins that apply Kotlin Gradle Plugin (KGP): desktop_drop. Future versions of Flutter will fail to build..."* Confirmed via pub.dev (2026-08-14): latest is 0.7.0/0.7.1 (already pinned), no newer version migrates to Flutter's "Built-in Kotlin" mode yet. Not a build failure. Re-check pub.dev when doing routine dependency bumps; if a future Flutter stable actually starts hard-failing on this, that's the trigger to act, not before.

### 4. `file_picker` deprecated `allowMultiple` usage
**Severity:** none today — lint noise only. **Files:** `lib/infrastructure/platform/backup_io.dart`, `lib/presentation/state/explore_controller.dart`.

Pinned to `file_picker: 12.0.0-beta.7` via `dependency_overrides` (for KGP/Built-in-Kotlin compatibility — see project history). This beta is mid-transition to a `pickFile()`/`List<PlatformFile>`-returning API and flags `allowMultiple` as deprecated, but the code still compiles and runs fine (returns `FilePickerResult?` as expected). 4 `deprecated_member_use` info-level notices in `flutter analyze`, deliberately deferred. Fix trigger: file_picker 12.0.0 ships stable — remove the override, migrate call sites, re-run full pick/save QA (this code was just hardened against a real SAF double-extension bug, so treat any touch here as high-care).

### 5. Version-code / release discipline (process, not code)
**Severity:** low, process risk. Play Console version codes are global and permanent per app — once used, never reusable, even for deleted/archived uploads. Bit us once: `0.3.0+5` collided with an untracked prior upload live since 2026-08-03. **Always confirm the actual highest version code in Play Console itself before bumping `pubspec.yaml`'s `+build` number** — don't trust repo/`RELEASE_NOTES.md` history alone, it can drift from what's actually been uploaded.

### 6. Nested git repo inside working folder
**Severity:** unknown, needs Pedro's input, not a code bug. `JWFusion_Local/JWFusion_Local/` has its own independent `.git`, which makes top-level `git status` show it as a single opaque "modified: JWFusion_Local (untracked content)" entry instead of real file diffs. Origin unknown — could be an accidental clone-inside-a-clone from initial setup. See `HANDOFF.md`. Don't delete without confirming.

### 7. Working tree not committed (this session)
**Severity:** process risk — large surface area of uncommitted work. As of 2026-08-14, everything from the Explore Notes feature, PrimeTestLab QA fixes, rate-prompt feature, walkthrough screen, and installer fix is sitting uncommitted in the working tree (see `git status` in `HANDOFF.md`). Commit in logical chunks before doing anything else destructive (dependency bumps, refactors) — right now a `git checkout .` would lose real, tested work.

## Deferred by explicit product decision (not bugs)

- **Conflict resolution UI** (`askUserOnConflict` toggle) — disabled in Settings, subtitle says "Coming in a future update." Engine already supports the flag; no UI wired to it. Intentional, not a bug.
- **iOS/macOS support** — architecture kept platform-agnostic on purpose, but Pedro has said no iOS App Store ever. Don't build toward this without being asked.

## Resolved (kept for history — don't re-investigate)

- **Windows installer didn't update in place, left multiple installed versions.** Root cause: file-locking during overwrite if the app was running. Fixed by adding `CloseApplications=yes` / `RestartApplications=no` to `windows/installer/jwfusion_installer.iss`. User-confirmed fixed (build after `0.3.0`).
- **Android SAF double-extension bug on save.** `saveMergedFile()` used `FileType.any` on Android/iOS, letting SAF's MIME inference append a wrong/duplicate extension. Fixed by switching to `FileType.custom, allowedExtensions: ['jwlibrary']`. Shipped in `0.3.0+6`. Flagged in the original fix as "the one I'd watch closest in testing" — worth a real-device sanity check if any related report comes in.
- **Explore search: naive substring match ("loss" matched "Colossians").** Replaced with word-boundary regex search (`note_search.dart`). Shipped in `0.3.0+6`.
- **Explore entry point too small to notice.** Changed from plain `IconButton` to `IconButton.filledTonal`. Shipped in `0.3.0+6`.
- **Duplicate file selection not detected across different paths to the same file.** Fixed via content-hash dedup in `merge_controller.dart`. Shipped `0.2.1+3`.
- **First-launch walkthrough Get Started/Skip buttons did nothing.** Fixed. Shipped `0.2.1+3`.
- **Crash merging pre-2023 backups** (older JW Library export schema layout). Fixed. Shipped `0.2.2+4`.
- **Play Console version code collision (`0.3.0+5`).** See open item #5 for the process fix; the immediate collision was resolved by bumping to `0.3.0+6` after confirming Play Console's actual max version code.
