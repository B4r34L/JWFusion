# Native "Explore Notes" screen — scope

**Status: built 2026-08-03, awaiting your local `flutter analyze` /
`flutter run` verification before it's considered done.** Files added:
`lib/domain/explore/{note_entry,backup_reader,note_exporter}.dart`,
`lib/presentation/state/explore_controller.dart`,
`lib/presentation/screens/explore_screen.dart`. The only existing file
touched: `dashboard_screen.dart`, by one new import line and one new
`IconButton` in the AppBar (search icon, next to Settings) — everything
else in that file is byte-identical to before.

Parity target: jwfusion.org's `/explore/` page ("Explore Your Notes"). Load
one `.jwlibrary` backup, browse/search its notes, export the visible set.
Read-only — no merge, no write to the source file. This has nothing to do
with the merge engine or its performance; it's a new, separate screen.

Confirmed live on the site (2026-08-03, via the actual rendered page):
choose a single backup file -> "Filter notes by keyword..." text field ->
Expand all / Collapse all -> Export Markdown / Export CSV / Export JSON,
with the note "Exports whatever's currently shown below — filter first to
export just a subset." The native app currently has no equivalent; its only
screens are Walkthrough, Dashboard (merge), and Settings.

**Effort:** medium. **Risk:** low — entirely new, isolated code path, zero
changes to `jw_merge_engine.dart` (the one piece of this project that stays
untouched unless there's no other option). **Value:** medium-high — closes a
real, now-visible gap between the two surfaces.

---

## New files (mirrors the existing domain/infrastructure/presentation split)

- `lib/domain/explore/note_entry.dart` — plain data class per Note row:
  Guid, Title, Content, a human-readable citation (from its Location row —
  publication/book/chapter, reusing the same column set `jw_merge_engine`
  already reads), tag names (via TagMap -> Tag), Created, LastModified.
  Scoped to `Note` rows only for v1, matching the site's own framing
  ("browse or search its notes") — not bookmarks or bare highlights. That
  could be a v2 extension, not now.

- `lib/domain/explore/backup_reader.dart` — `BackupReader`: extracts one
  archive (reuses `JwLibraryArchive.extract`, same as the merge engine),
  opens `userData.db` read-only, runs a handful of `SELECT`s (Note JOIN
  Location, JOIN TagMap/Tag aggregated per note), returns
  `List<NoteEntry>`, and cleans up its own temp dir when done. No dedup, no
  writes, no natural-key logic — much simpler than the merge engine.

- `lib/domain/explore/note_exporter.dart` — three pure functions,
  `toMarkdown`, `toCsv`, `toJson`, each taking the *currently filtered*
  `List<NoteEntry>` and returning a String. Plain formatting, consistent
  with the app's calm/uncluttered tone.

- `lib/presentation/state/explore_controller.dart` — `ChangeNotifier`,
  same shape as `MergeController`: idle/loading/loaded/error states, holds
  `allNotes`, `filterText`, a computed `filteredNotes` (case-insensitive
  substring match across title/content/tags/citation — matches the site's
  single-field filter, nothing fancier), `pickAndLoadBackup()`, and
  `exportAs(format)` which writes through `file_picker`'s save dialog.

- `lib/presentation/screens/explore_screen.dart` — UI: same empty-state
  pattern as the dashboard (big obvious "Select Backup File" action) ->
  once loaded, search field + Expand/Collapse all + a grouped, scrollable
  note list (grouped by publication, same grouping JW Library's own Notes
  view uses) -> three export buttons, enabled only when the current
  (filtered) list isn't empty.

## Wiring

Add an "Explore" icon button to `DashboardScreen`'s `AppBar.actions`,
alongside the existing Settings icon — matches the site's nav treating
Explore as a peer of the merge tool, not buried in Settings.

## Reused vs. new infrastructure — isolation is the point

Revised after Pedro flagged risk to existing code: **zero edits to any
file the merge flow depends on.** Every existing file stays untouched
except one additive line.

- `JwLibraryArchive.extract` — called as-is, read-only, no edits to that
  file. Same method the merge engine already calls; using it doesn't
  change it.
- `BackupIo` — **not touched at all.** Originally considered adding a
  `pickSingleBackupFile()` method there and generalizing
  `saveMergedFile()` into a shared save helper; dropped that in favor of
  giving Explore its own small, self-contained file-picker calls
  (`FilePicker.pickFiles(allowMultiple: false, ...)` and
  `FilePicker.saveFile(...)`) directly inside the new
  `explore_controller.dart`. A few extra lines of duplication, in
  exchange for the merge flow's file I/O never being touched by this
  work.
- `jw_merge_engine.dart`, `merge_controller.dart` — not referenced, not
  imported, not edited. The Explore feature and the merge feature don't
  call into each other.
- `dashboard_screen.dart` — the **only** existing file that changes, by
  exactly one addition: a second `IconButton` in `AppBar.actions` (next to
  the existing Settings button) that pushes the new `ExploreScreen`. Same
  one-line pattern the Settings button already uses. Nothing else on that
  screen moves.

**Verification limits, stated plainly:** there's no Dart/Flutter toolchain
in this environment, so none of this can be compiled or run here — that's
been true for every change made to this project. The safety plan is: (1)
new code only touches new files, (2) the one edit to `dashboard_screen.dart`
is additive and easy to eyeball-diff, (3) after it's written, run `flutter
pub get && flutter analyze` locally before doing anything else — that
catches type/import errors immediately — then `flutter run -d windows` to
click through it once before it goes anywhere near a release build.

## Open questions before writing code

1. **Exact export column/formatting parity.** I read the site's page
   structure but can't run its WASM export logic without feeding it a real
   backup file, which isn't something to do with your personal data
   without you there. If byte-for-byte matching output matters (e.g. for a
   guide/FAQ that shows a sample export), send me one real
   Markdown/CSV/JSON export from the live site and I'll match its exact
   column names/order/formatting — same way you gave me the canonical
   `NATURAL_KEYS` list for the merge fix.
2. **Grouping for notes with no attached Location** (freestanding notes,
   if JW Library allows them) — needs a decision on where they land in the
   grouped list (a top "Ungrouped" section is the obvious default, but
   worth confirming against what the site actually does).

Nothing here touches `jw_merge_engine.dart`, `merge_controller.dart`, or
any shipped/pending release (v0.2.2+4 fix + disclaimer are still batched
and on hold, unaffected by this).
