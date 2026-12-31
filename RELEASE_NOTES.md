# Release notes

Play Console release notes, kept here so there's a history outside the
console itself. Newest first. Keep each entry under ~500 characters (Play's
per-language limit on the release notes field).

## 0.4.3+11 — Not released yet (build 11)

• New: Spanish and Portuguese
• New: share your backups straight to JW Fusion from other apps
• Easier: see a backup's date and device, help finding it, and what to do after merging
• Fixed: an answer you typed is never replaced by an empty box
• Fixed: bookmarks are no longer doubled or left out
• Doubled highlights are combined
• If saving fails, you're told, and can try again
• Explore: longer notes open in full, and large text fits
Nothing leaves your device.

## 0.4.2+10 — Production since Dec 26, 2026 (build 10)

• New: see which version you have at the top of Settings. Tap it to copy.
• Fixed: a merge could put the same item in your JW Library favorites twice

## 0.4.1+9 — Submitted to production Dec 24, 2026 (build 9)

An important merge fix. Please update before your next merge.
• Fixed: some merges could move notes, highlights or bookmarks to the wrong Bible chapter
• If you merged with 0.4.0, check your notes, or merge your original backups again
• The merge summary now shows correct highlight, tag and playlist counts
• Clearer message when a backup comes from a newer JW Library version
Still 100% offline — nothing leaves your device.

## 0.4.0+8 — Production (build 8)

A big reliability update:
• Fixed saving: merged files no longer get a doubled ".zip" in the name
• Photos referenced by your notes are recovered from your other backups if one copy is missing them
• Clearer messages when a backup can't be read, and when it's from a newer JW Library version than this app supports yet
• Explore Notes fixes and faster, safer merging under the hood
Still 100% offline — nothing leaves your device.

## 0.3.0+7 — Production (build 7)

Added a one-time "enjoying JW Fusion?" prompt after your first successful
merge, with a link to rate the app on Google Play. Shows once, ever - never
repeats regardless of whether you rate it, dismiss it, or ignore it.
Android only.

## 0.3.0+6 — Closed testing (build 6, new feature + bug fixes)

New: an "Explore Notes" screen (search icon next to Settings) for browsing
a single backup without merging it - filter your notes by keyword, see
matches highlighted, and export them as Markdown, CSV, or JSON. Nothing is
changed or uploaded; it only reads the file you pick.

Also includes the previously-held crash fix for merging older (pre-2023)
backups, plus fixes from tester feedback: friendlier error messages
(no more raw technical text), fixed a file-saving bug that could add an
extra ".zip" to your merged file's name, backup files you pick are now
double-checked right away instead of only when you hit Merge, the file
list now stays in place if a merge fails, everything is reachable in
landscape mode, and Back no longer closes the app from the "merge ready"
screen.

## 0.2.2+4 — Closed testing (build 4, bug fix)

Fixed a crash when merging older backups (from around 2023 or earlier).
JW Library's backup format has changed slightly over the years, and one
of those older layouts was tripping up the merge step. Newer and older
backups can now be mixed together without issue.

## 0.2.1+3 — Closed testing (build 3, bug fixes)

Two fixes from tester feedback:

- On a first-time install, the tutorial's "Get started" and "Skip" buttons
  didn't do anything, leaving you stuck on the intro screens. Fixed.
- Picking the same backup file more than once added it to the list
  multiple times instead of recognizing it was already there. Fixed -
  duplicates are now detected even if the file was picked from a different
  path each time.

## 0.2.0+2 — Closed testing (build 2)

Thanks for all the feedback from the first build — here's what changed:

- New app icon and look
- Added a quick 3-screen intro that walks through how to use the app (find
  it again anytime in Settings > "Show the tutorial again")
- You can now set Light or Dark mode yourself in Settings, instead of only
  following your phone's setting
- When picking backups to merge, the newest file is now labeled so it's
  clear which one the app treats as the base copy

As always: your original backup files are never changed, and nothing
leaves your device. Keep the feedback coming!

## 0.1.0+1 — Internal testing (first build)

Initial internal test build of JW Fusion.

- Merge multiple .jwlibrary backups into one file — every note, highlight,
  bookmark, and tag is kept
- Conflicts between backups resolve automatically (most recent edit wins)
- Runs fully offline; nothing leaves your device

This is an early build for testing. Please report anything that looks off,
especially after importing the merged file back into JW Library. Thanks for
helping test!
