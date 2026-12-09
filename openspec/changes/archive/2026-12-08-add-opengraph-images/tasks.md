# Tasks

## 1. Optimizer: the 1200x630 render path and image-level command

- [x] 1.1 Generalize the cover fit to take the target size; add the
      1200x630 size constant and the `opengraph-1200x630.<ext>` derivative
      path helper; verify with `task -d tools/optimize test` that the new
      render tests pass (a raster crop lands exactly 1200x630 from the
      original's center, an SVG source rasterizes to PNG, a small original
      fills the frame)
- [x] 1.2 Add the `opengraph ORIGINAL [DERIVATIVE]` CLI subcommand mirroring
      `cover`'s argument shape; verify with `task -d tools/optimize test`
      that a new command test renders a fixture derivative and prints its
      path

## 2. Optimizer: the catalog step and the manifest section

- [x] 2.1 Add the `ensure_opengraph` catalog step beside `ensure_covers`:
      resolve each post's original through the manifest `covers` map, render
      the derivative, and record it in a new manifest `opengraph` section
      while preserving the `ftp`, `posts`, and `latest_post` sections;
      verify with `task -d tools/optimize test` that a first run records, a
      second run skips, changed bytes render again, and the FTP cache
      survives the manifest rewrite
- [x] 2.2 Document the derivative, the manifest section, and the subcommand
      in `tools/optimize/README.md`; verify the documented commands run as
      written with `task -d tools/optimize dry-run`

## 3. On-demand regeneration and the root task

- [x] 3.1 Extend the `opengraph` subcommand with mutually exclusive
      `--post SLUG` and `--all` modes — no argument means the most recently
      modified published post, and an unknown slug is reported with nothing
      written; verify with `task -d tools/optimize test` that the selector
      tests pass (latest default, one slug, `--all`, unknown rejected)
- [x] 3.2 Expose the post-level mode in the nested Taskfile and add the root
      `task images.opengraph [POST]` (alias `og`) to `Taskfile.yml`
      delegating `{{.CLI_ARGS}}`; verify `task --list` shows the task and
      `task -n images.opengraph` resolves to the nested command
- [x] 3.3 Document the task in `AGENTS.md`'s commands block and aliases
      line; verify `task --list` matches the documented name and alias

## 4. Site: the per-post og image in the shared head

- [x] 4.1 Thread the page's og image through the shared `page` layout (the
      absolute URL plus the fixed 1200x630 dimensions when it is the
      derivative) and emit `og:image:width`/`og:image:height`; post pages
      derive `opengraph-1200x630.<ext>` beside the cover from
      `featured_image`, probe the post's source directory with
      `simplifile`, and fall back to `logo_og.png`, while the home and 404
      pages keep the logo; verify with `gleam test` that a post with the
      derivative carries its absolute URL and dimensions in `og:image`,
      `twitter:image`, and the two dimension metas, a post without one
      keeps the logo, every language variant shares the image, and the
      home and 404 pages keep the logo
- [x] 4.2 Run `gleam format src test` and `gleam format --check src test`
      after the head changes; verify both pass

## 5. Site: per-post JSON-LD

- [x] 5.1 Turn the JSON-LD const into a builder: a post page's BlogPosting
      carries the post's headline, description, og image, canonical URL, and
      last-update date (`datePublished` and `dateModified` both), with a
      JSON string escaper for interpolated fields, while the home and 404
      pages keep the site-level block; verify with `gleam test` that a post
      page's JSON-LD parses and mirrors the post, a title containing a
      double quote stays parseable, and the home keeps the site-level block

## 6. Featured-image command integration

- [x] 6.1 Render the third derivative in `src/tools/featured.gleam` — an
      `opengraph` shell-out mirroring `render_cover`, with the output file
      as the success signal — and add `opengraph-1200x630.` to the
      previous-images detection so re-runs replace it after the same
      prompt; verify with `gleam test` that `test/featured_test.gleam`
      covers the new derivative name in the report and the replacement set
- [x] 6.2 Run `gleam format src test` and `gleam test`; verify both pass
      with the featured changes included

## 7. Backfill and integration verification

- [x] 7.1 Run the catalog once (`task images.optimize`) to backfill every
      existing post's derivative and update `website-manifest.json`; verify
      with a `find` over `blog/` that every post holding a
      `cover-1280x720.*` also holds an `opengraph-1200x630.*`, and commit
      the derivatives with the manifest
- [x] 7.2 Build the site (`task build`) and inspect a sample post page's
      head in `dist/`: its `og:image`/`twitter:image` carry the derivative
      with the dimension metas and its JSON-LD mirrors the post; verify the
      home page still carries the logo and the site-level JSON-LD
- [x] 7.3 Run the full check set — `gleam format --check src test`,
      `gleam test`, `task -d tools/optimize test`, and
      `openspec validate add-opengraph-images` — and verify all four pass
