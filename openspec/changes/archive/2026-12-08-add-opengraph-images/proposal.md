# Proposal

## Why

Sharing a post link today unfurls the site logo: every page — home, posts, 404 —
carries a fixed `og:image`/`twitter:image` (`logo_og.png`) and one site-level
JSON-LD block, even though every published post already ships a locally
optimized cover. Posts deserve their own social card; the image exists, it just
never reaches the head.

## What Changes

- Every post with a `featured_image` gains an OpenGraph derivative
  `opengraph-1200x630.<ext>` — the cross-platform 1.91:1 social-card size —
  rendered beside the cover from the original uncropped image by
  `tools/optimize`:
  - an `opengraph` CLI subcommand (same shape as the existing `cover`),
  - a catalog step so `task images.optimize` renders it for every post, once
    per content hash, recorded in `website-manifest.json` like covers,
  - an on-demand `task images.opengraph [POST]` (defaults to the latest
    published post; `--all` opts into the whole catalog).
- `task images.featured` writes three size-named derivatives on download —
  the cover, the featured figure, and the OpenGraph image — and its
  re-run replacement flow deletes all three.
- Post pages point `og:image`/`twitter:image` at the post's derivative, with
  `og:image:width`/`og:image:height` (1200/630), falling back to
  `logo_og.png` when a post has no local derivative; the home page and the
  404 page keep the logo.
- The JSON-LD structured-data block goes per-page on post pages: headline,
  description, image, URL, and last-update date mirror the post, with proper
  JSON string escaping. The home page and the 404 page keep the current
  site-level block.

Out of scope: per-language derivatives (all four language variants share one
image per post), `og:image:alt` and Twitter-specific sizes, any JSON-LD `@type`
change (post pages stay `BlogPosting`), and the home/404 JSON-LD content.

## Capabilities

### New Capabilities

(none — the behavior extends three existing capabilities)

### Modified Capabilities

- `site-head-meta`: `og:image` and `twitter:image` stop being fixed
  site-level fields and mirror each post page — the post's derivative with
  logo fallback — and the structured-data block mirrors the page on post
  pages.
- `blog-site-generation`: the image catalog renders a manifest-recorded
  1200x630 OpenGraph derivative for every featured image, and the derivative
  can be regenerated on demand for one post or the whole catalog.
- `featured-image`: the download command lands three size-named derivatives
  (cover, featured, opengraph) and replaces all of them on re-runs.

## Impact

- `tools/optimize/optimize.py`, its nested Taskfile, and its tests: a second
  crop size, the `opengraph` subcommand, an `ensure_opengraph` catalog step,
  a manifest `opengraph` section, and a post-level selector mode.
- `src/site.gleam`: the shared `page` layout gains an og-image input; post
  pages derive the derivative path from `featured_image`, probe the source
  directory with `simplifile` at build time, and fall back to the logo; the
  JSON-LD `const` becomes a function with a JSON string escaper; two new
  `og:image` dimension metas.
- `src/tools/featured.gleam`: renders the third derivative and adds it to the
  replacement set.
- `Taskfile.yml` plus the task docs in `README.md`, `AGENTS.md`, and
  `tools/optimize/README.md`: the new `task images.opengraph`.
- No new dependencies: the crop reuses the pinned Pillow `ImageOps.fit`
  cover machinery and the existing SVG-to-PNG `resvg-py` path; `simplifile`
  is already used by build-time modules. blogatto APIs involved: the
  `Post(Nil)` record's `featured_image`, `slug`, `url`, `title`,
  `description`, and `date` fields, read through the existing
  `post.template` view hook — routing and content loading are untouched.
