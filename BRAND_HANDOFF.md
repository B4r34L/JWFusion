# JW Fusion — brand handoff briefs

Two standalone prompts, meant to be handed to two different agents/people
working independently (website build, marketing assets). Each one locks
down only the foundational brand elements — colors, typography, real
product facts, tone, legal constraints — and leaves every execution
decision (layout, copy details, illustration style, UX flow) to the
agent doing the work. Neither brief should be read as a spec to follow
literally; both are guardrails, not a cage.

---

## Brief 1: Website agent (jwfusion.org)

You are building the website for JW Fusion, a free, offline-first desktop
and mobile app that merges multiple JW Library (`.jwlibrary`) backup
files into one, without losing any data. You have full creative and
technical authority over layout, information architecture, copy (beyond
the fixed facts below), animations, illustration style, and UX flow.
The only things you must not change are the brand foundation and the
factual claims listed here.

**Brand foundation (fixed):**
- App name: "JW Fusion" (always both words, title case).
- Primary brand color: `#4A6DA7` (the seed color of the app's real
  Material 3 theme).
- Icon gradient (used in the real app icon): diagonal, `#1E3F80` (top
  left) to `#6B3AC3` (bottom right). The real icon file is in the
  project's `Images` folder — use it as-is, do not redesign it or
  generate a new one.
- Typeface: a clean geometric/humanist sans (Inter, Roboto, or
  equivalent) — match the app's own plain, uncluttered Material 3 feel.
  Do not use a display/script/novelty typeface; this product's whole
  pitch is trustworthy and simple.
- Voice: plain language, calm, reassuring, never hype-y. The app is
  explicitly built to be usable by "a kid or an 80-year-old." Prefer
  concrete statements ("your files never leave your device") over
  marketing abstractions ("seamless synergy").

**Facts that must not be misrepresented:**
- Platforms: Windows desktop and Android today. There is no iOS app and
  none is planned — this is a deliberate decision, not a gap to imply is
  "coming soon." The website itself (as an installable PWA) is the
  iOS/cross-platform strategy — frame it that way, not as a lesser
  fallback.
- 100% local processing. No backup file is ever uploaded to a server, no
  account or login exists or is planned, no cloud storage. This is the
  product's core trust pillar — don't undersell it.
- Not affiliated with the Watch Tower Bible and Tract Society of
  Pennsylvania. "JW Library" is their trademark. Required disclaimer
  (exact wording, place it somewhere reasonable — footer is fine):
  "JW Fusion is an independent, unofficial tool and is not affiliated
  with or endorsed by the Watch Tower Bible and Tract Society of
  Pennsylvania. 'JW Library' is their trademark. All merging happens
  locally on this device — nothing is uploaded."
- Currently free, with no monetization built in. Don't imply pricing,
  tiers, or "premium" features that don't exist.
- Merge categories the engine actually tracks: Notes, Highlights,
  Bookmarks, Tags, Playlists. Don't invent additional categories.

**Scope for this build:** a static landing page, an FAQ page, and the
merge tool itself (runs entirely client-side against a WASM SQLite
build — no backend). A PWA manifest so it's installable. Explicitly
out of scope, do not add: a community forum, note-sharing between
users, study-stats/note-organizing features, multi-language support, or
any account/login system — all of these were deliberately cut to keep
the project "as light as possible."

Beyond that: your call. Build something good.

---

## Brief 2: Marketing/store-listing agent

You are producing marketing and store-listing assets for JW Fusion (Play
Store feature graphic, screenshots, and any social/promotional graphics).
You have full creative authority over composition, illustration style,
whether and how to use device mockups, copy phrasing, and layout. The
only things fixed are the brand foundation and the facts below.

**Brand foundation (fixed):**
- Primary brand color: `#4A6DA7`.
- Icon gradient: `#1E3F80` to `#6B3AC3`, diagonal. The real icon file is
  provided — use it exactly as given. Do not redesign it, restyle it, or
  generate a replacement icon/logo/mascot. It's the only icon that
  should appear anywhere.
- Typeface: clean geometric/humanist sans (Inter, Roboto, or similar) —
  no display/script/novelty fonts.
- Tone: plain, calm, honest. No hype language, no overpromising.

**Facts that must not be misrepresented:**
- Two real platforms: Windows and Android. Do not depict, name, or imply
  iOS/App Store support, and do not use any official Windows or Android
  logo artwork (trademark risk) — plain text device labels are fine if a
  device needs to be identified at all.
- Merge categories: Notes, Highlights, Bookmarks, Tags, Playlists. Not
  "Favorites" or anything invented.
- 100% offline/local processing, no uploads, no account — this is the
  strongest honest selling point available; use it.
- Required disclaimer text (same as the website brief) must appear
  somewhere in the store listing description.

**One piece of hard-won context, offered as a tip, not a rule:** earlier
attempts at this (both hand-drawn and AI-generated) that tried to
illustrate devices and UI from scratch came out looking cheap and
inconsistent with the real product. What worked was using an actual
screenshot of the real app as the hero content, dressed with the real
icon, real gradient, and clean typography. That's a lesson learned, not
a mandate — if you have a better way to make this look premium, take it.

**Scope:** Play Store icon (512x512), feature graphic (1024x500), phone
screenshots, and any additional promotional graphics (social, video
thumbnail, etc.) requested. Source screenshots and the real icon file
are available in the project's `Images` folder.
