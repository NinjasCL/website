# Design

## Context

See proposal.md — the why. The machinery this builds on:

- `tools/optimize/optimize.py` renders every cover with Pillow's
  `ImageOps.fit(source, COVER_SIZE, LANCZOS, centering=(0.5, 0.5))` — a fill
  crop that scales the source to cover the frame — and rasterizes SVG sources
  to PNG via the pinned `resvg-py`. Two CLI subcommands already exist:
  `cover ORIGINAL [DERIVATIVE]` and `resize ORIGINAL WIDTH`, both invoked by
  `src/tools/featured.gleam` through the nested Taskfile
  (`task -d tools/optimize cover -- …`), where the output file's existence is
  the success signal. The catalog run's `ensure_covers` step records
  original-to-derivative mappings in the manifest's `covers` section.
- `src/site.gleam` renders every page through one shared layout,
  `page(title, description, url, language, og_locale, body)`, with
  `og:image`/`twitter:image` hardcoded to `logo_og.png` and the JSON-LD block
  a compile-time `const` string that splices the site description. Post pages
  come from `post_template(post, all_posts)`, which already holds the full
  blogatto `Post(Nil)` record: `title`, `description`, `url`, `date`, `slug`,
  `language`, and `featured_image: Option(String)`.
- No routing is involved: blogatto serves post-adjacent files by base name, so
  a new file in `blog/<slug>/` needs no route, and `tools/ftp/ftp-sync`
  uploads it automatically once built.

## Goals / Non-Goals

**Goals:**

- One 1200x630 derivative per post, generated wherever a featured image is
  downloaded, catalog-scanned, or regenerated on demand.
- Post pages (all language variants) unfurl their own image; every page keeps
  a valid og image through the logo fallback.
- Per-post JSON-LD that stays parseable for arbitrary titles.

**Non-Goals:** per-language derivatives, `og:image:alt`, Twitter-specific
sizes, JSON-LD `@type` changes, home/404 JSON-LD content changes, and any new
post content.

## Decisions

**1200x630 (1.91:1), cropped from the original uncropped image.**
The cross-platform social-card de facto — Facebook, LinkedIn, WhatsApp,
Slack, Discord render it edge-to-edge; X accepts it with a slight crop.
Cropping from the original (as covers do) gives the 1.91:1 frame its own
slice; cropping the existing 16:9 cover would compound crops and lose extra
vertical context. Posts whose original a featured download replaced with
size-named derivatives have no original to crop, so the step falls back to
the cover — the same image content, one crop compounded. The render follows
cover semantics exactly — fill the frame, upscaling a small original rather
than letterboxing — because a social card must fill its box, and that is
already the cover's established behavior. Alternative rejected: 1200x675 to
match the cover's shape, which under-renders on the primary share targets.

**Derivative name `opengraph-1200x630.<ext>` beside the cover.**
Follows the `cover-1280x720.<ext>` convention. The frame is always exactly
1200x630 (a fill crop), so unlike `featured-<W>x<H>` the name carries no
variable size.

**Optimizer: one size constant, one render path, one subcommand, one catalog step.**
Generalize the cover machinery rather than duplicating it: the fit function
takes the target size, with `COVER_SIZE` and a new `OPENGRAPH_SIZE` as
callers. The `opengraph ORIGINAL [DERIVATIVE]` subcommand mirrors `cover`
argument-for-argument, so `src/tools/featured.gleam` renders the third
derivative with the same `task -d tools/optimize opengraph -- …` shell-out
and the same file-existence success signal. The catalog run gains
`ensure_opengraph` beside `ensure_covers`, recording original-to-derivative
pairs in a new manifest `opengraph` section with the same skip-when-unchanged
semantics — so `task images.optimize` (and therefore `task upload`) keeps
every post's derivative in sync exactly as it keeps covers today. The FTP
planner whitelists manifest sections when it rewrites the file, so
`tools/ftp/ftp_sync.erl` carries the new section through its `commit` —
without that passthrough every deploy would wipe the record and force a
re-render of every derivative.

**The on-demand command lives in Python, not Gleam.**
`task images.opengraph [POST]` needs post selection (latest by default, a
slug, `--all`) and must resolve each post's crop source from the cover its
frontmatter names — the original when it still exists, the cover otherwise.
The optimizer already owns both halves — frontmatter parsing and the
manifest `covers` map that reverses cover-to-original — while a Gleam
command would need a new module and FFI shims to reach them. The
`opengraph` subcommand therefore takes a positional image path (image-level,
used by `tools/featured`) or the mutually exclusive flags `--post SLUG` and
`--all` (post-level); no argument and no flag means the most recently
modified published post directory.

**The head threads one new input; the build probes, then falls back.**
`page()` gains the page's og image: the absolute URL plus, when it is the
derivative, the fixed 1200x630 dimensions. Post pages derive the path from
`featured_image` — same directory, `opengraph-1200x630.<ext>` swapped for
the cover's filename — and probe the source directory with `simplifile`
before emitting it; a missing derivative falls back to `logo_og.png`, as do
the home and 404 pages. Why blogatto is insufficient: the `Post(Nil)` record
carries frontmatter but no "derivative exists" field or filesystem-probe API,
and site views already read disk during builds (`github_opengraph`'s cache,
`ninjas/manifest` scanning `blog/`), so `simplifile` — already a transitive
blogatto dependency used across `src/` — is the established pattern. The
absolute URL is built from `production_url`, matching today's hardcoded logo
URL; dev builds pointing scrapers at production is the status quo.

**JSON-LD becomes a function with a small escaper.**
The site-level `const` stays for the home and 404 pages. Post pages call a
builder taking headline, description, image, URL, and date — `datePublished`
and `dateModified` both carry the post's `date`, which is by convention the
last-update date — with author and publisher blocks shared. Every
interpolated string passes a JSON escaper (double quote, backslash, control
characters): the const could rely on the site description being quote-free,
but post titles and descriptions cannot. The script still ships through
`unsafe_raw_html` so the JSON parses in place.

**No new dependencies.** Pillow and `resvg-py` are pinned already;
`simplifile` is transitive via blogatto and already imported by the modules
this change touches.

## Risks / Trade-offs

- [Small originals upscale to fill 1200x630] → same semantics as covers;
  Commons sources are typically far wider than 1200.
- [Rendered og:image depends on filesystem state] → the derivative is
  committed content like the cover; the probe only guards a repo that has
  not run the catalog, and the fallback keeps every page valid either way.
- [A replaced cover leaves a stale derivative until the next catalog run] →
  identical to covers' staleness semantics today; `task upload` runs the
  catalog before every deploy, and the on-demand command closes the gap
  manually.
- [One more committed file per post, uploaded once] → the manifest cache
  keeps unchanged derivatives out of later uploads, exactly as covers.

## Migration Plan

1. Land the optimizer changes and run the catalog once: every existing post's
   derivative is rendered and committed beside its cover, with the manifest
   updated — the same one-time backfill covers got.
2. Land the site changes: the probe finds the already-committed derivatives,
   so og:image switches per post with no window of 404s.
3. Rollback: reverting the site change restores the logo everywhere; leftover
   derivative files are inert post-adjacent assets, harmless to serve.
