# Website parity notes — PrimeTestLab QA report Nº5142

The Android app (Flutter/Dart) and jwfusion.org (separate stack, separate
repo) share a merge engine *concept* but not a codebase - nothing here is
code to port. This is a plain-English rundown of what a real QA pass found
on the app and what changed, so whoever's maintaining the website can apply
the same *underlying* UX principles in whatever way fits that stack. Not
every finding transfers - some were caused by native-Android specifics
that don't exist in a browser. Each item below says which is which.

---

## Applies directly - worth checking/fixing on the site too

**Raw technical errors instead of plain messages.**
The app was showing things like `FormatException: Not a valid .jwlibrary
(ZIP) file: /data/user/0/...` when a bad file was included - a developer
error, not something a person can act on. Fixed by catching known failure
cases and showing a short human sentence instead ("One of your files isn't
a valid JW Library backup. Remove it and try again."), never a raw
exception name or file path. **Check the site's merge tool:** if the WASM
SQLite layer or the zip-reading step throws on a bad file, make sure
whatever reaches the browser UI is the friendly version, not a raw
JS error or stack trace in the DOM.

**Files not validated until the merge actually ran.**
A non-ZIP file renamed to `.jwlibrary` sat in the list looking fine right
up until Merge was pressed, then failed. Fixed by checking for the ZIP
signature (first few bytes) the moment a file is added, so bad files get
rejected immediately with a clear reason. **Check the site:** validate each
file's structure right after it's chosen via the file input, not only when
the merge button is clicked.

**A failed merge cleared the whole file list.**
"Try again" after a failure was wiping every selected file, forcing the
user to re-add everything just to swap out the one bad one. Fixed by
keeping the file list intact on retry - only the failed attempt's state
resets. **Check the site:** same principle - a failed merge shouldn't
force the user to re-pick files that were fine.

**Landscape / narrow layouts hid content instead of scrolling to it.**
On the phone, rotating to landscape after picking files made the file list
and the Merge button disappear entirely (a fixed-height layout was
silently squeezing them out, not showing an error, just nothing). Fixed by
making the whole screen scroll instead of relying on a rigid layout.
**Check the site:** resize the browser window narrow/short and confirm the
file list and merge button are always reachable (scroll into view), never
just gone.

**A non-functional setting could be turned on.**
Settings had an "Ask me before resolving conflicts" toggle that does
nothing yet (a placeholder for a future feature) but could still be
flipped on, misleadingly implying it worked. Fixed by disabling the
control (visible, greyed out) rather than letting it be toggled. **Check
the site:** if there's any similar "coming soon" control anywhere, same
fix applies - visible is fine, interactive-but-fake isn't.

**File picker wasn't reliably multi-select.**
Testers reported adding backups one at a time even though multi-select was
assumed to be the default. Fixed by explicitly requesting multi-select
rather than relying on an assumed default. **Check the site:** confirm the
`<input type="file">` (or whatever's used) has `multiple` set and actually
lets someone select several `.jwlibrary` files in one picker session.

---

## Doesn't really apply - native-platform-specific, browser doesn't have this problem

**Internal cache paths shown instead of the real file location.**
On Android, the file picker copies whatever you pick into the app's own
private cache and only ever hands back that cache path
(`/data/user/0/com.b4r34l.jwfusion/...`) - there's no way to recover the
real folder the file came from. Showing that path looked like a bug. **On
the web this can't happen**: browsers never expose a file's filesystem
path to a page at all, for security reasons - `file.name` is genuinely all
that's available, so there's nothing to accidentally leak. Nothing to fix,
just worth confirming the site only ever shows the filename, never
attempts to show a "location."

**Double file extension on save (`...jwlibrary.zip.jwlibrary`) and a raw
content-URI shown as the save confirmation.**
Root cause was Android's Storage Access Framework inferring a MIME type
from the file's bytes (which are a real ZIP) and appending its own
extension on top of what the user typed, then returning an opaque
`/document/raw:/...` URI as the "saved to" location. Fixed by being
explicit about the file type/extension with the OS picker instead of
leaving it to infer one. **The web download flow is a different
mechanism** (a `download` attribute or the File System Access API sets the
exact filename you specify, with no OS-level MIME inference step in the
way), so this specific failure mode shouldn't exist on the site. Still
worth a quick manual check after downloading a merged file: confirm the
saved filename is exactly `whatever-you-named-it.jwlibrary`, not doubled
up, and that any "download complete" message shows a filename, never a
raw blob URL or internal path.

**System Back button closing the app from the results screen.**
On Android, a single hardware/gesture Back press from the "merge ready"
screen closed the whole app instead of staying put. Fixed by intercepting
Back on that one screen and treating it like "start a new merge." **A
website doesn't "close"** the way a native app does - browser Back just
navigates to whatever was there before, which is normal, expected web
behavior. There's no direct equivalent to port. If it ever comes up that
someone loses an unsaved merge result by hitting Back, a `beforeunload`
confirmation prompt would be the web-native way to handle it, but that's a
new consideration, not a parity fix.

**"Click" vs. "Tap" wording.**
The app's "Click to add your backup files" read oddly on a touchscreen-
only device, so it's now "Tap to add..." on Android/iOS and stays "Click
to add..." on Windows. **Not applicable to the site** - "click" is the
standard, correct term across the web regardless of mouse or touch input
(touchscreens fire click events too), so there's no equivalent wording
problem to fix there.

---

## Bottom line

Nine of the eleven findings are genuine UX principles worth double-checking
on jwfusion.org regardless of stack: honest error messages, validate early
not late, don't destroy user input on a retryable failure, never let
layout silently hide content, don't let dead controls look live, and make
sure multi-select actually works. The other two were caused by Android-
specific plumbing (SAF cache paths and content URIs) that a browser's
security model doesn't allow to happen in the first place - nothing to
port, just confirm the site's own file-name/download-confirmation display
is already clean (it almost certainly is, since the browser leaves it
little room to be otherwise).
