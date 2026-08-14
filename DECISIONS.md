# JWFusion — Decisions & Project Log

## 2026-08-03 — Windows/Android merge-engine parity check (no fix applied)

**Context:** `Windows_Android_Parity_Prompt.md` asked to port a web merge-engine
performance fix (per-row dedup SELECTs were unindexed → O(n²) full table
scans; fixed on the web by creating/dropping temp indexes around the merge
loop) to the native Windows/Android apps.

**Decision:** No code change made. The premise doesn't apply to this
codebase.

**Reasoning:**
- JWFusion Windows and Android are **not** separate native implementations
  and do **not** wrap the web JS engine. They are a single Flutter/Dart
  codebase (`pubspec.yaml`, `lib/`, with `android/` and `windows/` as build
  targets only) using the `sqlite3` package (pure Dart FFI). One merge
  engine — `lib/domain/merge/jw_merge_engine.dart` — runs identically on
  both platforms.
- That engine does not have the bug being ported. It never does a per-row
  `SELECT ... WHERE <natural_key> = ?` against SQLite during the merge loop.
  `_MergeContext.loadBaseIndexes()` builds in-memory Dart hash maps/sets for
  every natural key once (`locationsByKey`, `userMarksByGuid`, `notesByGuid`,
  `tagsByKey`, `mediaByHash`, `playlistBySignature`, `tagMapTargets`,
  `bookmarkSlots`, `inputFieldKeys`), and the merge loop does O(1)
  average-case in-memory lookups against those, updating them incrementally
  — structurally not the same shape of bug as the web version had.
- The doc's secondary "UI freezes during merge" concern also doesn't apply:
  `merge_controller.dart` already runs the entire merge in a dedicated
  background `Isolate` (real OS-level isolation, not cooperative yielding on
  the same thread).

**Reversibility:** N/A — no code touched.

**Resource:** Claude (direct code review, no delegation needed — this was a
read-and-verify task, not a build).

---

## Flagged, not fixed (per user's explicit instruction — revisit separately)

1. **Location dedup key drift.** Dart's `_locationKey` (in
   `jw_merge_engine.dart`) dedups on
   `BookNumber, ChapterNumber, DocumentId, Track, IssueTagNumber, KeySymbol,
   MepsLanguage, Type`. The web engine's canonical `NATURAL_KEYS.Location` is
   `KeySymbol, IssueTagNumber, MepsLanguage, DocumentId, Track, Type,
   Specialty, Edition` — a different column set. The Dart engine does have a
   fallback (`_findLocationByUniqueKeys`) that checks JW Library's actual two
   schema UNIQUE constraints on conflict, so this may be equivalent or even
   more correct, but it's a genuine deviation from the "canonical" definition
   and wasn't confirmed either way.
2. **TagMap dedup drift.** Dart dedups TagMap rows with a single in-memory
   `Set` keyed on `tagId + target` (note/location/playlist). The actual
   schema has three separate UNIQUE constraints (`TagId+Position`,
   `TagId+NoteId`, `TagId+LocationId`) plus a CHECK that exactly one of
   Note/Location/PlaylistItem is set. Likely equivalent in effect, not
   verified.

## Problems & fixes (environment notes)

- **Could not run the Dart/Flutter engine in the Cowork sandbox.** No root
  access (`apt-get install dart` fails — no sudo, dpkg lock is
  root-owned), and the Dart SDK's official hosts
  (`storage.googleapis.com`, `dl.google.com`, `pub.dev`) are blocked by the
  sandbox's network allowlist. GitHub/npm/PyPI are reachable but none host a
  working Dart/Flutter SDK. Watch for this on any future task that needs to
  actually execute Dart/Flutter code — plan to hand off execution to the
  user's own machine instead of assuming an in-sandbox run is possible.
- Real test backups are available at
  `C:\JWFusion_Local\.jwlibrary_testbackups\` (4 files, 2023–2026,
  ~370KB–2.1MB) for whenever empirical timing/correctness testing is wanted.
  Not used this pass — user opted to skip empirical verification and accept
  the code-review conclusion.
