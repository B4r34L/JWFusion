# JW Fusion — Agent Handoff

Last updated: 2026-08-14. Read this first, then follow the links — don't duplicate what's already documented elsewhere in this repo.

## What this project is

Flutter/Dart app (Windows desktop + Android, single codebase) that merges multiple `.jwlibrary` (JW Library) backup files into one, without losing notes/highlights/bookmarks/tags. Companion website at jwfusion.org is a **separate repo/stack**, not this one.

## Where things stand right now

- **Latest version:** `0.3.0+7` (`pubspec.yaml`). Android `0.3.0+6` is live/approved on Google Play. `0.3.0+7` (one-time "rate the app" prompt after first successful merge, Android-only) is built and mid-device-testing — **not yet uploaded to Play Console**.
- **Windows installer:** `.iss` script at `windows/installer/jwfusion_installer.iss`, version bumped to match `0.3.0`, `CloseApplications=yes`/`RestartApplications=no` added to fix an in-place-upgrade bug (confirmed fixed by user).
- **Working tree is dirty** (see `git status`) — lots of modified/untracked files, including a full new `lib/domain/explore/` feature, `lib/presentation/screens/explore_screen.dart`, `walkthrough_screen.dart`, `rate_app_dialog.dart`. **Nothing from this session has been committed.** Do not assume `git log` reflects current code — it doesn't.

## Known quirk: nested git repo

`JWFusion_Local/JWFusion_Local/` (inside the working folder) has its own independent `.git`. This is why `git status` at the top level shows `modified: JWFusion_Local (untracked content)` instead of normal file-level diffs. Nobody has investigated why this nesting exists. **Don't blindly delete or `git rm` it** — confirm with Pedro first whether it's leftover cruft or intentional (e.g. an old clone-inside-a-clone from setup). Flagging, not fixing.

## Untracked test fixtures

`.jwlibrary_testbackups/` contains real `.jwlibrary` sample files (2023–2026, various devices) used for manual merge testing. Not committed (correctly — likely contains real personal data). If you need to test merges, they're already there.

## Read these before touching code

- [`DECISIONS.md`](DECISIONS.md) — project decision log. Includes an explicit "flagged, not fixed" list — check before assuming something's a bug.
- [`ROADMAP.md`](ROADMAP.md) — post-launch feature roadmap, effort/risk/value rated, in recommended release order.
- [`EXPLORE_FEATURE_SCOPE.md`](EXPLORE_FEATURE_SCOPE.md) — architecture of the "Explore Notes" feature (status: built).
- [`WEBSITE_QA_PARITY_NOTES.md`](WEBSITE_QA_PARITY_NOTES.md) — maps native QA fixes to the (different-stack) website team.
- [`WEB_TOOL_ROADMAP.md`](WEB_TOOL_ROADMAP.md) — companion website roadmap.
- [`TESTER_GUIDE.md`](TESTER_GUIDE.md) — what closed-testing testers were told.
- [`RELEASE_NOTES.md`](RELEASE_NOTES.md) — Play Console release notes history.
- [`BUGS.md`](BUGS.md) — **new, this handoff** — open/deferred bugs and known issues.

## Hard rules established this project (don't relitigate without asking)

1. **Never edit `lib/domain/merge/jw_merge_engine.dart`'s core dedup/FK-remap logic without explicit permission.** It's the load-bearing piece — a bug here can silently corrupt someone's JW Library data. New features (Explore Notes) were deliberately built with zero imports of/calls into this file.
2. **No toolchain in the agent sandbox.** No Flutter/Dart/Windows/Android/Play-Console access. Every build, `flutter analyze`/`flutter run`, and Play Console action must be run by Pedro locally and pasted back. Don't claim something "works" — say what should happen and ask for confirmation.
3. **`file_picker` is pinned** via `dependency_overrides: file_picker: 12.0.0-beta.7` in `pubspec.yaml`, for Kotlin/KGP build compatibility. This causes known, accepted `deprecated_member_use` lint noise on `allowMultiple`. Documented as "remove override when 12.0.0 stable ships" — don't try to fix this by changing the pin without checking pub.dev first.
4. **Release cadence: batch fixes, don't ship singular-fix updates.** See project memory `jw-fusion-release-cadence.md` (agent memory, not in-repo).
5. **Play Store version codes are global and permanent** — once used, never reusable even for deleted/archived uploads. Always confirm the actual highest version code in Play Console before bumping, don't trust repo history alone (this bit us once: `0.3.0+5` collided with an untracked prior upload).
6. **iOS/macOS is architecturally kept open but explicitly not a target** — per project memory, no iOS App Store ever (Pedro's call, not a technical constraint).

## Immediate next steps (in order)

1. Finish device-testing `0.3.0+7`'s rate-prompt feature: trigger a real merge → confirm dialog shows once → confirm Play Store link opens → second merge → confirm no repeat.
2. If clean: `flutter build appbundle --release`, upload to Play Console as `0.3.0+7`.
3. Get the new Windows `.exe` onto jwfusion.org — blocked on the website repo/folder not being connected in-session; needs Pedro to connect it or do the swap himself.
4. Commit the current dirty working tree in logical chunks (Explore feature, QA fixes, rate-prompt feature, installer fix) rather than one giant commit — nothing this session has been committed yet.
5. See [`BUGS.md`](BUGS.md) for open items, and [`ROADMAP.md`](ROADMAP.md) for what's next after that.

## Environment notes

- Windows 11, Node 20, use `npm` not `yarn` (only relevant if touching the website tooling, not this Flutter app).
- Pedro is non-technical-adjacent but hands-on: he compiles/runs everything himself, pastes output back, and will push back if something feels rushed or under-explained. Explain *why*, not just *what*, and flag confidence level on unverifiable fixes.
