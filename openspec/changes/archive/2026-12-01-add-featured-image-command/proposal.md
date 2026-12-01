# Proposal

## Why

A post's masthead cover and home-page figure need an image the site can legally re-publish with attribution, but landing one meant hand-editing `featured_image`, downloading files manually, and inventing attribution. Wikimedia Commons is a large catalog that carries exactly the attribution metadata the site needs, so one command can do the whole flow consistently.

## What Changes

- New `tools/featured` Gleam command — exposed as `task images.featured` (alias `f`) — that selects a Wikimedia Commons image: a random picture of the day by default, a Commons file search with `--search WORDS`, or one exact image with `--url URL`. A Commons file page or upload URL has its title, file page, author, and license read from the Commons API; any other image URL is downloaded with author and license marked unknown.
- The image lands in the target post directory as two derivatives rendered by the repository's own pipeline: the width-capped `featured-<W>x<H>.<ext>` (at most 1280 pixels wide, proportions kept, never upscaled, named with its actual size) and the 1280x720 center-crop cover `cover-1280x720.<ext>`.
- `featured_image` points at the cover and the new `featured_image_meta` field records the image's title, file page, author, and license as one JSON string — written in every `index*.djot` variant.
- The default variant's body opens with the figure: the featured derivative at the post column's full width with its attribution quoted below it, replacing the figure an earlier run left.
- The target post defaults to the most recently modified draft; a slug or path argument selects any other post, and `--blog` scopes the default and a bare slug to the published posts. Images an earlier run left behind are replaced only after a confirmation prompt, or without asking with `--force`.
- `tools/optimize` gains a `resize` command (and `task -d tools/optimize resize`) that renders the width-capped proportional derivative named with its actual size.

Out of scope: the existing image-optimization catalog run, translating the figure caption into the machine-translated variants (the translation workflow carries it), and any interactive image picker.

## Capabilities

### New Capabilities
- `featured-image`: how a post's featured image is selected, downloaded, rendered as post-local size-named derivatives, recorded in frontmatter, and attributed on the page.

### Modified Capabilities

(None — `featured_image_meta` and the body figure are new optional frontmatter and content; no existing requirement changes.)

## Impact

- New `src/tools/featured.gleam` (Commons API client, selection, file landing, frontmatter and figure writing), `src/featured_ffi.erl` (shell command output and one stdin line), and `test/featured_test.gleam`.
- `tools/optimize/optimize.py` gains `render_resize_bytes` and the `resize` command; `tools/optimize/Taskfile.yml` gains the `resize` task; `tools/optimize/tests/test_optimize.py` covers both.
- `Taskfile.yml` gains `images.featured` (alias `f`).
- `static/style.css` gains the `.post-figure` full-width image and `.post-figure-caption` attribution styles.
- `AGENTS.md` documents the command, the meta field, and the resize task.
- No new Gleam dependency: the Commons API is called with gleam_httpc and decoded with the existing stack.
