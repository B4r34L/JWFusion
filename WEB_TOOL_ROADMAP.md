# JW Fusion Web — proposed roadmap

Companion browser tool to the Windows/Android apps: same merge engine, same
trust story ("nothing ever leaves your device"), reachable without
installing anything. Goal stated by Pedro: cover Windows/Android/iOS
without ever going through Apple's App Store, stay as light as possible,
stay accessible to everyone. This doc exists to decide what's actually in
v1 versus what we're deliberately not building, before any code gets
written.

Same rating system as `ROADMAP.md`: **Effort** (one person, realistically),
**Risk** (technical, trust/privacy, or scope-creep risk), **Value**.

---

## Guiding principle

Don't chase feature parity with JW Sync (merge tool + Library Doctor +
Study Stats + Study Explorer + Note Share + Community + 12 languages).
That's a mature, multi-year product. JW Fusion's actual edge is "the one
that needs zero internet connection, on real native apps, built by someone
who'll answer your bug report" — the web tool should extend that story,
not try to out-feature a bigger competitor on its own turf. Every item
below is judged against: does this make the tool lighter and more
reachable, or does it add surface area we'd have to maintain forever?

---

## Proposed phases

- **Phase 1 — Headless TypeScript merge engine.**
  Effort: medium-high. Risk: low (pure logic, well-specified already).
  Value: high (everything else depends on it).
  Reimplement the natural-key-matching / latest-timestamp-wins / FK-remap
  logic from `jw_merge_engine.dart` in TypeScript, using the Dart engine as
  the spec, not the source. Runs on a WASM SQLite build (`sqlite-wasm` or
  `wa-sqlite`) plus `fflate`/`JSZip` for the archive, entirely in-memory —
  no server, ever. Cross-verify against the Dart engine using the same
  real anonymized backups already on hand, diffing row counts and
  integrity checks, before trusting it with anyone else's data.
  **Recommendation: build.** This is the one piece with no shortcut.

- **Phase 2 — Landing page + FAQ (static).**
  Effort: low. Risk: low. Value: high (this is most of what was originally
  asked for).
  Static-generated (Astro/SvelteKit static mode or even plain HTML) so it
  loads instantly and reads well in search results. Same brand blue, same
  icon motif, same plain-language tone as the app's walkthrough copy.
  Includes the Watch Tower disclaimer already added to the app.
  **Recommendation: build.**

- **Phase 3 — The merge tool itself, wired to Phase 1's engine.**
  Effort: medium. Risk: low-medium (this is where real user data flows
  through code for the first time on the web). Value: high.
  One page: add files, review a plain-language summary (mirrors the
  success screen's per-category breakdown), download the merged file.
  Runs the merge in a Web Worker so the tab never freezes on a big file.
  **Recommendation: build**, but don't ship until Phase 1's
  cross-verification passes clean.

- **Phase 4 — PWA installability.**
  Effort: low once Phase 3 exists. Risk: low. Value: high — this is the
  real iOS story.
  "Add to Home Screen" on iPhone gets Pedro an iPhone-resident version of
  JW Fusion with no Apple developer account, no App Store review, no Mac
  needed. Same trick gives Windows/Android browser users an "install as
  app" option too, alongside (not instead of) the native builds.
  **Recommendation: build.** Cheapest big win on this list.

Native iOS via Flutter (App Store, Apple developer account, Mac required
to build) is intentionally not on this list — Pedro's confirmed he has no
interest in going through Apple's App Store, ever. Phase 4's PWA is the
entire iOS strategy, not a stopgap for one.

---

## Explicitly out of scope for v1 (keeps this light)

- **Community forum.** Needs real backend infra (accounts, moderation,
  spam) to do responsibly — the opposite of "light."
- **Note sharing between users.** Requires some transport between two
  people; can't stay 100% local-only the way the merge tool can.
- **Study Stats / Study Explorer / bulk note editing.** This is the
  "personal study organization suite" direction (same territory as the
  tag-manager idea already on hold) — a real, separate product decision,
  not a web-tool feature. Worth its own conversation later, not bundled in
  here.
- **Multi-language site.** Same call already made for the app — English
  first, revisit if there's real demand for a specific second language.
- **Any account system / login / cloud storage.** Would undercut the
  entire "nothing leaves your device" pitch that's the actual product
  identity.

---

## Decisions (2026-07-29)

- [x] **Stack: Vite + React + TypeScript**, built as static files (no
      server, ever — nothing here needs one). Reasoning: React has the
      deepest coverage in every AI assistant's training and the largest
      pool of human help online, which matters most for a project where
      neither the owner nor (potentially) the assistant helping stays
      constant. Svelte is arguably a little lighter, but not enough to
      offset that. Plain Vite instead of a bigger framework (Next.js etc.)
      because there's no server-rendered content or backend to justify
      the extra complexity.
- [x] **Hosting: free, via Cloudflare Pages** (GitHub Pages is a fine
      backup choice). This is not a corner cut — Cloudflare Pages and
      GitHub Pages are the same CDN-backed infrastructure serious
      companies use for static sites; free here means "the right tool for
      a fully static site," not "the cheap option." Auto-deploys straight
      from the GitHub repo on every push.
- [x] **Domain: buy one** (~$10-15/year, e.g. via Cloudflare Registrar or
      Namecheap, at-cost/no markup). A real .org or .com matters for
      trust on a public tool in a way a free `something.pages.dev`
      subdomain doesn't — this is the one place worth spending the few
      dollars.
- [x] **Repo: separate from `JWFusion`.** Confirmed — keeps the Dart and
      TypeScript worlds from ever tangling, at the cost of nothing since
      there's no shared build tooling between them anyway.
- [x] **Timing: unchanged.** Waits behind Play Store approval and the
      current batch of app fixes, same cadence as everything else.

**Total recurring cost with these picks: the domain only (~$10-15/year).
Hosting, the framework, and every library involved are free and stay
that way at this project's scale.**
