# AGENTS.md

Guidance for AI coding agents working in this repository.

## What this project is

`website` is the Gleam source for the **ninjas.cl** site, built with
**blogatto**, a Lustre/mist-based static site generator. The site is fully
implemented:

- `src/site.gleam` — site identity, shared chrome (layout, masthead, navbar,
  footer, icon helpers), and the non-home views: the single post page
  (masthead cover, language options row, machine-translation and staleness
  warnings), the blog index, the `/blog` landing redirects, and the 404
  page.
- The `/blog` landing pages — `dist/blog/index.html` and its
  `dist/blog/{lang}/index.html` siblings, rendered by
  `site.blog_redirect_view` in `src/site.gleam` and registered by
  `src/ninjas/blog_pages.gleam` — are redirect fallbacks that keep the old
  site's URL contract: Apache's 301 rules in `static/.htaccess` serve
  first, and the page's meta-refresh plus a plain link only covers hosts
  that ignore `.htaccess`. A redirect must load fast, so keep the page
  lean — no stylesheets, scripts, fonts, or OpenGraph suite; its single
  flourish is one inline `<style>` carrying the site background (the
  cosmic body rule from `static/style.css` with the no-JavaScript fallback
  tile, kept in sync by hand and pinned by
  `blog_redirect_view_background_test`). Anything beyond the refresh meta,
  the fallback link, and that inline background needs a strong reason.
- `src/ninjas/home.gleam` — the home page: hero, marquee, and the about,
  posts, projects, books, games, and banner-wall sections.
- `src/ninjas.gleam` — production build entrypoint; writes the site to `dist/`.
- `src/dev.gleam` — dev-URL build entrypoint (used by the live server).
- `src/ninjas/blog.gleam` — the shared blogatto configuration (posts, feeds,
  sitemap, robots).
- `src/ninjas/local.gleam` — live-reload dev server at `http://127.0.0.1:3000`.
- `src/ninjas/extra_pages.gleam` — writes the root-level `404.html` that
  blogatto's route system cannot express.
- `src/qiita.gleam` — Qiita publisher command. By default (also `--generate`) it
  generates one `qiita.toml` for the most recent Japanese post; a positional
  selector chooses one post and `--all` opts into the whole catalog. `--publish`
  sends an already-generated file using `QIITA_TOKEN` read from `.env`.
- `src/akkoma.gleam` — Akkoma publisher command. It composes an English
  announcement — bold title, description, `Read more:` link to the post's
  English page, one hashtag per line — from the most recent English post's
  frontmatter into an `akkoma.toml` beside its sources, capped at the
  instance character limit (default 5000, Akkoma's own; `--limit N` for a
  tighter instance), truncated over the limit by default or refused with
  `--strict`. A positional selector chooses one post and `--all` opts into
  the whole catalog. `--publish` sends an already-generated file through the
  instance's Mastodon-compatible API using `AKKOMA_TOKEN` read from `.env`,
  creating the status first and editing it from the stored
  `akkoma_status_id` afterwards.
- `src/forem.gleam` — Forem (dev.to) publisher command. It exports an English
  post as a `forem.toml` beside its sources: the djot body as CommonMark, the
  `description`, a sanitized `tags` array, `canonical_url` pointing at the
  post's English page, `main_image`, `published = true`, and the target
  `instance`. Generation is offline; `--publish` rehosts the post's images on
  the instance through `POST /api/images`, then creates the article with
  `POST /api/articles` (or updates it with `PUT /api/articles/{id}` once the
  returned id is stored), using `FOREM_API_KEY` read from `.env`. A positional
  selector chooses one post and `--all` opts into the whole catalog.
- `src/ninjas/publisher_support.gleam` — shared helpers behind the Qiita,
  Akkoma, and Forem commands: frontmatter parsing, `.env` and token lookup,
  date normalization, TOML rendering/rewriting, most-recent selection, djot to
  CommonMark conversion, and site-root path absolutization.
- `src/tools/featured.gleam` — featured-image command. It downloads a
  Wikimedia Commons image — a random picture of the day by default, a file
  search with `--search WORDS`, or one exact image with `--url URL` — into a
  post directory as the width-capped `featured-<W>x<H>.<ext>` (at most 1280
  pixels wide, proportions kept) plus the 1280x720 center-crop cover
  `cover-1280x720.<ext>`, both rendered by the tools/optimize pipeline, then
  updates `featured_image` and the `featured_image_meta` attribution string in
  every djot variant and opens the default variant's body with the figure and
  its attribution. The target defaults to the most recently modified draft
  (`--blog` scopes it to the published posts), and replacing images from an
  earlier run asks first unless `--force` is given.
- `src/featured_ffi.erl` — Erlang shim exposing shell command output and one
  standard-input line to the featured-image command.
- `src/drafts.gleam` — draft creation command; derives a slug from the title
  unless an explicit slug is supplied.
- `src/ninjas/drafts.gleam` — slug validation, draft paths, frontmatter creation,
  and shared CLI argument parsing for the draft workflow.
- `src/drafts_ffi.erl` — Erlang shim exposing plain CLI arguments to draft commands.
- `src/preview.gleam` — one-shot draft preview build into `.preview/`.
- `src/preview_local.gleam` — live-reloading draft preview server on port 4000.
- `src/promote.gleam` — promotion target command; prints the explicit slug
  argument or, with none, the most recently modified draft for the
  `draft.publish` script.
- `src/publisher_ffi.erl` — Erlang shim exposing plain CLI arguments and
  environment variables to the publisher commands.
- `tools/ftp/ftp-sync` — executable Erlang escript that plans uploads with MD5
  hashes from `website-manifest.json`; `ftp_sync.erl` holds the shared logic.
- `tools/ftp/ftp-upload` — executable Erlang escript that uploads only changed
  `dist/` files to the configured SFTP route via OTP's `ssh_sftp` client;
  `ftp_upload.erl` holds the logic and `ftp_upload_sftp.erl` is the backend.
- `tools/optimize/` — Python 3.14+ / Pillow tool that localizes, optimizes, and
  standardizes blog images; has its own Taskfile and unit tests.

## Tech stack

| Area | Choice | Notes |
| --- | --- | --- |
| Language | Gleam 1.18.1 | CI pins `gleam-version: 1.18.1` |
| Runtime | Erlang/OTP 29 | CI pins OTP 29 |
| Build tool | rebar3 3 | CI sets `rebar3-version: 3` for native deps |
| Static site generator | blogatto | Declared `>= 8.0.0 and < 9.0.0`; locked at 8.0.0 |
| Blog content syntax | djot | Posts under `blog/` are djot (`.djot` sources); markdown, asciidoc, or any other format is converted to djot, not added. Language variants are `index-{lang}.djot` files beside the default `index.djot`. Syntax reference at `examples/djot/doc`; blogatto docs at `examples/blogatto/docs` |
| Site languages | es (default), en, ja, pt — every post ships all four | Spanish is human-written (`index.djot`, `language: None`); English, Japanese, and Portuguese (Brazil) are machine-translated variants (`index-en.djot`, `index-ja.djot`, `index-pt.djot`) routed to `/blog/{lang}/{slug}/` |
| Date/time | gleam_time | Direct dependency; the build clock feeds `format_date`, the footer's current copyright year, and the 365-day staleness day count |
| UI / HTTP (via blogatto) | Lustre 5.7.1, mist 6.0.3 | Transitive, locked in `manifest.toml` |
| Standard library | gleam_stdlib | Declared `>= 1.0.0 and < 2.0.0`; locked at 1.0.5 |
| Tests | gleeunit | Declared `>= 1.0.0 and < 2.0.0`; locked at 1.11.0 |
| CI | GitHub Actions | `.github/workflows/test.yml` on pushes to `main`/`master` and all PRs |
| Deployment | `tools/ftp/ftp-sync` and `tools/ftp/ftp-upload` (Erlang escripts) | OTP `ssh_sftp` client; credentials from `.env` loaded by the Taskfile; hashes decide which files changed since the last successful deploy |
| Image pipeline | Python 3.14+ / Pillow in `tools/optimize/` | Localizes remote post images, optimizes `blog/` images once per content hash, and writes 1280x720 center-cropped cover derivatives; `static/` stays verbatim |
| Spec workflow | OpenSpec 2.0.0 | `spec-driven` schema; workflow skills in `.agents/skills/` |

blogatto brings in `lustre`, `mist`, `maud`, `smalto`, `smalto_lustre`, `mork`,
`marceau`, `houdini`, `jot`, `frontmatter`, `gtempo`, `webls`, `simplifile`,
`filepath`, and other transitive packages. Prefer existing blogatto/Lustre features
over adding new dependencies.

`manifest.toml` is generated by Gleam. Add or remove dependencies in `gleam.toml`
(for example with `gleam add <package>`) and let `gleam deps download` update the
lock file; do not hand-edit `manifest.toml`. Keep the blogatto range and the
Gleam/OTP versions in CI unless the task explicitly calls for a bump.

## Repository layout

```text
src/site.gleam               Site identity, shared chrome, and the post/blog/404 views
src/ninjas.gleam             Production build entrypoint (writes ./dist)
src/dev.gleam                Dev-URL build entrypoint (used by the live server)
src/ninjas/blog.gleam        Shared blogatto configuration (posts, feeds, sitemap, robots)
src/ninjas/blog_pages.gleam  Paginated /blog index routes and the lean landing redirects
src/ninjas/home.gleam        The home page (hero, sections, showcase cards, banner wall)
src/ninjas/local.gleam       Live-reload dev server at http://127.0.0.1:3000
src/ninjas/extra_pages.gleam Root-level 404.html writer (outside blogatto routes)
src/ninjas/publishers.gleam  `publisher` frontmatter tag and destination rules
src/qiita.gleam              Qiita publisher: generate/publish Japanese variants
src/akkoma.gleam             Akkoma publisher: generate/publish English announcements
src/forem.gleam              Forem (dev.to) publisher: generate/publish English articles
src/ninjas/publisher_support.gleam Shared publisher helpers (frontmatter, TOML, djot, dates)
src/publisher_ffi.erl        Erlang shim for publisher CLI arguments and environment variables
src/tools/featured.gleam     Featured-image command: a Commons image as a post's cover
src/featured_ffi.erl         Erlang shim for shell commands and stdin reads
test/ninjas_test.gleam       gleeunit entrypoint; test functions end with `_test`
test/publishers_test.gleam   Publisher tag parsing and destination rules
test/qiita_test.gleam        Qiita conversion, selection, and request tests
test/akkoma_test.gleam       Akkoma announcement, selection, and request tests
test/forem_test.gleam        Forem conversion, image, request, and publication tests
drafts/                      Unpublished djot drafts: one directory per post; never read by publishers
blog/                        Djot post sources: one directory per published post
static/                      Static assets copied into dist/ (icons, patterns, banners, cursors, style.css)
dist/                        Generated site output (git-ignored; rebuilt by `task build`)
.preview/                    Single-draft preview output (git-ignored; rebuilt by the preview commands)
tools/ftp/ftp-sync           Erlang escript: MD5 planner against the manifest's ftp cache
tools/ftp/ftp-upload         Erlang escript: uploads only changed dist/ files over SFTP
tools/ftp/ftp_sync.erl       Shared planner module used by ftp-sync and EUnit tests
tools/ftp/ftp_upload.erl     Shared uploader module used by ftp-upload and EUnit tests
tools/ftp/ftp_upload_sftp.erl Production SFTP backend for ftp_upload
tools/ftp/tests/             EUnit tests for the FTP planner and uploader
tools/ftp/README.md          Usage guide for ftp-sync and ftp-upload
tools/optimize/              Python image optimizer with its own Taskfile and tests
website-manifest.json        Committed content-hash manifest for images and the FTP upload cache
.env                         Local FTP and publisher credentials (git-ignored; copy of env.txt)
env.txt                      Example .env template (FTP_*, publisher tokens, and instance URLs)
Taskfile.yml                 Task runner: `task setup` / `task build` / `task images.optimize` / `task dev` / `task upload`
gleam.toml                   Project metadata and declared dependency ranges
manifest.toml                Locked dependency versions (generated by Gleam)
build/                       Gleam build output (git-ignored)
openspec/                    Specs, change proposals, and OpenSpec config
  config.yaml                Schema, project context, artifact rules
  specs/                     Main specs (source of truth)
  changes/                   Active changes, plus changes/archive/
.agents/skills/              Generated OpenSpec workflow skills
.github/workflows/test.yml   CI pipeline
examples/                    Vendored djot and blogatto documentation
old/                         Legacy ninjas.cl site archives, kept for reference
```

## Commands

```sh
gleam deps download         # Install/update dependencies
gleam run                   # Build the production site into ./dist
gleam run -m dev            # Build with the dev URL (used by the live server)
gleam run -m qiita                     # Generate qiita.toml for the latest Japanese post
gleam run -m qiita <slug>              # Generate qiita.toml for one post
gleam run -m qiita -- --all            # Generate qiita.toml for every Japanese post
gleam run -m qiita -- --publish        # Publish the generated file(s) with QIITA_TOKEN
gleam run -m akkoma                    # Generate akkoma.toml for the latest English post
gleam run -m akkoma <slug>             # Generate akkoma.toml for one post
gleam run -m akkoma -- --all           # Generate akkoma.toml for every English post
gleam run -m akkoma -- --publish       # Publish the generated file(s) with AKKOMA_TOKEN
gleam run -m akkoma <slug> --limit 750 # Generate capped at the instance's character limit
gleam run -m akkoma <slug> --strict    # Generate refusing over-limit announcements
gleam run -m akkoma -- --auth          # Report the token's remaining time, or issue a new one
gleam run -m akkoma -- --auth-refresh  # Renew the access token with the stored refresh token
gleam run -m forem                    # Generate forem.toml for the latest English post
gleam run -m forem <slug>             # Generate forem.toml for one post
gleam run -m forem -- --all           # Generate forem.toml for every declared post
gleam run -m forem -- --publish       # Publish the generated file(s) with FOREM_API_KEY
gleam run -m ninjas/local   # Start the live-reload dev server at http://127.0.0.1:3000
gleam run -m drafts -- "Title" [slug]  # Create a draft with a generated or explicit slug
gleam run -m preview -- [slug]         # Build one draft into ./.preview (defaults to the latest draft)
gleam run -m preview_local -- [slug]   # Preview one draft with live reload on port 4000 (defaults to the latest)
gleam run -m tools/featured -- [post] [--blog] [--force] [--search WORDS | --url URL]
                                      # Download a Commons image as a post's featured image
gleam test                  # Run tests
gleam format src test       # Format all source and test files
gleam format --check src test  # Verify formatting (used by CI)
gleam add <package>         # Add a dependency and update gleam.toml

task setup                   # Verify Gleam/Erlang and install dependencies
task build                   # Clean dist/ and build the production site
task images.optimize         # Localize, optimize, and normalize blog images
task qiita [POST]            # Generate qiita.toml for a post (latest by default)
task qiita.publish [POST]    # Publish a generated qiita.toml (latest by default)
task akkoma [POST]           # Generate akkoma.toml for a post (latest by default, capped at the instance's 750-character limit)
task akkoma.publish [POST]   # Publish a generated akkoma.toml (latest by default)
task akkoma.auth              # Report the access token's time left, or issue a new one
task akkoma.auth.refresh      # Renew the access token from the stored refresh token
task forem [POST]            # Generate forem.toml for a post (latest by default)
task forem.publish [POST]    # Publish a generated forem.toml to dev.to (latest by default)
task translate [POST]        # Translate the latest post, or one post, to en/ja/pt with OpenCode
                             # (TRANSLATE_MODEL selects the model; default opencode/big-pickle,
                             # falling back on failure to TRANSLATE_FALLBACK_MODEL, default opencode-go/glm-5.3)
task draft -- "Title" [slug] # Create a draft from a title and optional explicit slug
task draft.preview -- [slug] # Preview one draft with live reload at http://127.0.0.1:4000 (defaults to the latest draft)
task draft.publish -- [slug] # Translate and promote the latest draft (or one draft) into blog/<slug>
task images.featured [POST] [--search WORDS | --url URL] [--blog] [--force]
                              # Download a Commons image as a post's featured image
task images.opengraph [POST]  # Render a post's 1200x630 OpenGraph derivative (latest by default, --all for every post)
task dev                     # Clean dist/ and start the live server
task upload                  # Optimize, build, and upload changed dist/ files over SFTP
```

Aliases: `task s` (setup), `task b` (build), `task o` (images.optimize), `task q` (qiita),
`task qp` (qiita.publish), `task ak` (akkoma), `task akp` (akkoma.publish),
`task aa` (akkoma.auth), `task ar` (akkoma.auth.refresh),
`task fm` (forem), `task fp` (forem.publish),
`task n` (draft), `task dp` (draft.preview),
`task promote` (draft.publish), `task t` (translate), `task f` (images.featured),
`task og` (images.opengraph),
`task d` (dev), `task u` (upload).

## Conventions

- Write idiomatic, formatted Gleam. Run `gleam format src test` before finishing.
- Put tests in `test/`; test functions must end with `_test`.
- Do not commit `build/` or `dist/` output, `.beam`/`.ez` files, `erl_crash.dump`,
  or a running dev server's output.
- Keep `gleam test` and `gleam format --check src test` passing; these are the exact
  checks CI runs on every push and pull request.
- Prefer small, focused changes over broad refactors mixed with feature work.
- Unpublished posts belong in `drafts/<slug>/`. They are outside every
  production consumer and are promoted with `task draft.publish`, which
  generates en/ja/pt variants before moving the directory into `blog/<slug>/`.
  `.preview/` is generated output and is never committed.
- Do not commit `.env` (real credentials); keep `env.txt` as an empty template.
  Never run `task dev` or `task upload` as part of verification; they start a
  long-lived server or deploy to a remote host.
- Files under `static/` are verbatim: do not optimize, resize, rename, or
  rewrite them. Post images are localized under `blog/<slug>/`, optimized once
  per content hash, and tracked in the committed `website-manifest.json`.
  Run `task images.optimize` before building when post images change.

### Deployment tools

- Copy `env.txt` to `.env` and fill in `FTP_USER`, `FTP_PASSWORD`, `FTP_HOST`,
  `FTP_PORT`, and `FTP_ROUTE`. `FTP_ROUTE` is an absolute remote directory.
  `.env` is git-ignored; never commit real credentials. Leave `FTP_PASSWORD`
  empty to use key-based authentication.
- `tools/ftp/README.md` documents both escripts, their manifest cache, their
  stdin contract, and manual usage beyond `task upload`.
- `Taskfile.yml` loads `.env` via its root `dotenv` setting. `task upload`
  (alias `u`) runs `images.optimize` and then `build` in order. The planner
  (`tools/ftp/ftp-sync plan`) compares the fresh `dist/` with the MD5 hashes
  in the manifest's `ftp.files` cache and passes only added/modified/deleted
  paths to `tools/ftp/ftp-upload`. Post pages hash per language with the random
  `post-others` section removed; home pages drop only their random picks — the
  `posts-featured` and `posts-more` asides — so deterministic rows inside the
  posts section (including the latest-post row) still hash as changes; and
  feeds drop the build timestamp, so a rebuild's new random sample is not
  an upload. The cache is advanced with `ftp-sync commit` only after a
  successful upload, so failures are retried. `ftp-sync seed` imports a
  legacy `.ftp-upload-dist/` snapshot once; the snapshot is no longer used.
  Run `tools/ftp/tests/run_tests.escript` for the FTP EUnit suite.
- `tools/ftp/ftp-upload` is an executable Erlang escript using OTP's `ssh_sftp`
  client. Its logic lives in `ftp_upload.erl`, with `ftp_upload_sftp.erl` as
  the production backend and a fake backend in `tools/ftp/tests/`. Keep it
  executable and keep its stdin contract (`A|M|T|D<TAB>relative/path`) in sync
  with the planner's output. It creates missing remote directories, streams
  files in chunks, overwrites existing files, and deletes removed files. Do not
  replace it with shell-based `sftp`/`curl` calls.

### Image optimization

- `tools/optimize/` uses Python 3.14+ and Pillow. Its nested Taskfile installs
  pinned dependencies with `uv`, runs the tool, and runs the Python tests:
  `task -d tools/optimize test`, `task -d tools/optimize check`, and
  `task -d tools/optimize dry-run`. A single image's 1280x720 cover derivative
  can be rendered on demand with
  `task -d tools/optimize cover -- ORIGINAL [DERIVATIVE]` — the same
  center-crop the catalog run writes, reused by `task images.featured` — and a
  width-capped proportional derivative with
  `task -d tools/optimize resize -- ORIGINAL WIDTH [--name-prefix PREFIX]`,
  which writes `PREFIX-<W>x<H>.<ext>` with the rendered size, never upscales,
  and keeps SVG bytes vector; `task images.featured` uses it for the
  `featured-<W>x<H>.<ext>` body figure.
- The tool downloads remote post images into `blog/<slug>/`, optimizes every
  supported raster image under `blog/` in place, and writes
  `<stem>-1280x720.<ext>` center-cropped cover derivatives. `featured_image`
  points at the derivative; inline images keep the uncropped original. SVG
  covers get a PNG derivative via `resvg-py`.
- `website-manifest.json` at the repository root records image content hashes,
  downloaded URLs, cover mappings, and the FTP upload cache. Recorded images
  are skipped; changed bytes are optimized again. Keep the manifest committed.

### Blog content

- Posts live one directory per post under `blog/`, written in djot with
  required frontmatter (`title`, `slug`, `date`, `description`).
- `featured_image` frontmatter is the post masthead's cover background on the
  post page and the figure on the home featured row; it defaults to
  `/img/Ninjas.png` when absent. Optimized posts point it at a post-local
  `<stem>-1280x720.<ext>` derivative; the uncropped original stays beside it
  for inline figures. Every post image is served from `blog/`, not an external
  host. `task images.featured` (alias `f`) lands a Wikimedia Commons image as
  the width-capped `featured-<W>x<H>.<ext>` derivative plus the
  `cover-1280x720.<ext>` cover, points `featured_image` at the cover, and
  opens the default variant's body with the figure and its attribution.
- Language variants are `index-{lang}.djot` files beside the default
  `index.djot`: Spanish (`index.djot`) is human-written and default
  (`language: None`); English (`index-en.djot`), Japanese
  (`index-ja.djot`), and Portuguese (Brazil) (`index-pt.djot`) are machine
  translated. Per the site owner's mandate, EVERY post ships all four
  variants — a post missing any of them is incomplete; the
  `every_post_ships_all_languages_test` enforces it. Variants MUST repeat
  the original's `slug` so the post page groups them into its language
  options row; blogatto routes them to `/blog/{lang}/{slug}/`.
- Non-Spanish variants automatically render the machine-translated warning
  (per-language text in `src/site.gleam`'s language configuration). Posts
  whose `date` is older than 365 days automatically render the staleness
  warning with the elapsed day count. Authors bump `date` when they revise
  a post — it is the last-update date.
- Old posts originally written in English migrate per the site owner's
  rule: the Spanish translation becomes the default `index.djot` (no
  translation warning), and the original English ships as
  `index-en.djot` with the standard machine-translated warning. Convert
  old `*.md.eex` bodies to djot; collapsible `<details>/<summary>`
  toggles become summary-carrying code fences
  (` ```go {summary="Mostrar solución"} `) — raw `=html` fences do NOT
  work, because blogatto wraps every raw block in its own `<div>` and
  the browser closes the `<details>` empty. Copy post-adjacent files
  flat into the post directory (blogatto serves them at the post's URL
  by base name), and preserve the original publication date.
- `featured_image_meta` is an optional frontmatter string a post carries
  beside `featured_image` when its cover comes from outside the site: one
  JSON object with the image's `title`, its source `url` (the Commons file
  page), the `author`, the `license`, and the license's own `license_url`
  when known — written as a single-quoted JSON string so blogatto's
  frontmatter parser keeps it whole. `task images.featured` records it
  automatically from the Commons API; unknown fields read "Desconocido".
- Fenced code blocks tagged with one of smalto's default languages
  (```go, ```elixir, …) are highlighted at build time: djot blocks reach
  the site's custom content-block component (`src/ninjas/highlight.gleam`),
  which tokenizes via blogatto's public `code.highlight` and renders
  `smalto-*` classed spans styled by `static/style.css`. Untagged blocks
  and unknown language tags render plain.
- The same content-block component renders the old Liquid-tag embeds
  from their fences, each a full OpenGraph card (image, title, text):
  ```` ```github ```` with `owner/repo | description` (a repository
  card linking GitHub, its image the repo's social card), ```` ```ninjas
  ```` with `slug | Post title | description | image` (a card linking
  the site's post with its cover), ```` ```embed ```` with `url | title
  | description | image` (a card for an external website, its site name
  derived from the URL's host), and ```` ```youtube ```` with a URL or
  video id (a full-width embedded player). Convert the old
  `{% github %}`, `{% ninjas %}`, `{% youtube %}`, `{% codeberg %}`,
  `{% devto %}`, and `{% embed %}` tags to these fences; embed fences
  never translate across variants.
- The footer's copyright year is always the build's current year; the home
  page lists default-language posts only.
- `publisher` is an optional frontmatter tag: a comma-separated list such as
  `publisher: ninjas.cl, qiita, akkoma, dev.to, medium`. An absent or empty
  tag means `ninjas.cl` only, so untagged posts stay site-only. Values are
  trimmed, lowercased, and deduplicated by `src/ninjas/publishers.gleam`,
  which also fixes each external destination's language, format, config
  filename, and source variant (Qiita: Japanese Markdown from `index-ja.djot`;
  Akkoma: an English Markdown announcement from `index-en.djot`; dev.to and
  Medium: English Markdown from `index-en.djot`). dev.to also answers to the
  alias `forem`, so either spelling authorizes the same destination. Repeat
  the tag on every language variant of a post, as with `slug`.

### Qiita publisher

- Generation and publication are separate. The default command and `--generate`
  only write local `qiita.toml` files; they never call Qiita. `--dry-run` is not
  a supported option.
- A positional post selector (slug, post path, or Japanese source path) exports
  one post. With no selector the command uses the most recently updated Japanese
  variant. `--all` is the explicit opt-in for the whole catalog; it cannot be
  combined with a selector.
- `task qiita [POST]` generates a post's `qiita.toml`, defaulting to the latest
  Japanese post; `task qiita.publish [POST]` publishes that generated file.
  Both tasks accept one positional post selector after `--` (for example,
  `task q -- mi-entrada`). The publish task does not regenerate first, so a
  stored `qiita_item_id` is preserved.
- `--publish` reads the generated `qiita.toml` files and requires `QIITA_TOKEN`
  in the repository-root `.env` file; an exported environment variable is used
  only as a fallback. It creates a new Qiita item on first publication, stores
  the returned `id` as `qiita_item_id`, and uses `PATCH` for later publications.
- Generated files carry Qiita's item fields, source-tracking fields, and an
  empty `qiita_item_id`. The body is CommonMark converted from the Japanese
  djot source, with site-root asset URLs made absolute.
- Only posts whose `publisher` frontmatter names `qiita` are eligible. Catalog
  scans and the latest-post default skip untagged posts; an explicit selector
  for an undeclared post fails with `PublisherNotDeclared`. Publication obeys
  the same tag, so removing it prevents a stale `qiita.toml` from being sent.

### Akkoma publisher

- Announces new posts on the owner's account, `clsource@genserver.social`.
  Akkoma has no client-to-server ActivityPub endpoint: `src/akkoma.gleam`
  posts through the instance's Mastodon-compatible API, and the server wraps
  the request into a federated ActivityPub note. The status is an
  announcement, never the article — composed from the English source's
  frontmatter: the title in Markdown strong text, the `description`,
  `Read more:` linking the post's English page
  (`https://ninjas.cl/blog/en/<slug>/`), and one hashtag per line derived
  from `tags`. Hashtags keep only lowercase ASCII letters, digits, and
  underscores (`objective-c` becomes `#objectivec`), are deduplicated after
  sanitization, and a tag that sanitizes to nothing is skipped. Generation
  caps the announcement at the instance character limit: the default is 5000,
  Akkoma's own upstream default from the vendored `examples/akkoma`
  reference, and `--limit N` encodes a tighter instance's cap —
  genserver.social advertises 750 via its `max_toot_chars`, so the
  `task akkoma` task passes `--limit 750` by default (override the task's
  `AKKOMA_LIMIT` variable for another cap; the bare `gleam run` form keeps
  Akkoma's 5000 default). An over-limit
  announcement is truncated by default, cut to exactly the limit with an
  ellipsis marking the cut; `--strict` refuses instead, failing with an
  error that names the post, the composed length, and the limit.
- Generation and publication are separate, as with Qiita. The default command
  and `--generate` only write local `akkoma.toml` files; they never contact
  the instance. `--dry-run` is not a supported option.
- A positional post selector (slug, post path, or English source path)
  exports one post. With no selector the command uses the most recently
  updated English variant. `--all` is the explicit opt-in for the whole
  catalog; it cannot be combined with a selector.
- `task akkoma [POST]` generates a post's `akkoma.toml`, defaulting to the
  latest English post; `task akkoma.publish [POST]` publishes that generated
  file. Both tasks accept one positional post selector after `--` (for
  example, `task ak -- mi-entrada`). The publish task does not regenerate
  first, so a stored `akkoma_status_id` is preserved.
- Generated files carry the request fields (`status`, `language` of `en`,
  `visibility` of `public`, `content_type` of `text/markdown`, `instance`),
  source-tracking fields, and an empty `akkoma_status_id`. Publication
  `POST`s to `/api/v1/statuses` to create the status, stores the returned
  `id` as `akkoma_status_id`, and `PUT`s to `/api/v1/statuses/:id` for later
  publications. Akkoma's update schema takes no `language` or `visibility`,
  so both are fixed at creation. The instance URL comes from the file itself.
- `--publish` requires `AKKOMA_TOKEN` in the repository-root `.env` file; an
  exported environment variable is used only as a fallback. The two auth
  modes manage the token end to end: `task akkoma.auth` (alias `aa`) reports
  the stored token's remaining time from the recorded `AKKOMA_EXPIRES_AT`
  date and issues a new one through the OAuth password grant whenever no
  usable token is stored; `task akkoma.auth.refresh` (alias `ar`) renews it
  through the refresh grant with the stored `AKKOMA_REFRESH_TOKEN`, issuing
  a new one through the password grant when no refresh token is stored.
  Both write `AKKOMA_TOKEN`, the rotated refresh token, and the computed
  expiry — the response's `created_at` plus `expires_in`, as a full UTC
  date — back into `.env`, and only after a successful grant, so a rejected
  request never leaves a half-updated file. The target instance comes from
  `.env`'s `AKKOMA_URL` (default genserver.social): generation records the
  instance in force into every `akkoma.toml`, the auth modes address their
  grants to it, and publication follows the instance recorded in the file it
  sends — so a stored export keeps pointing at the instance it was generated
  for until regenerated. `env.txt` documents the same grants as manual curl
  fallbacks beside the placeholder values; the config files never carry
  secrets, and the git-ignored `.env` holds the account credentials only for
  these tasks.
- Only posts whose `publisher` frontmatter names `akkoma` are eligible.
  Catalog scans and the latest-post default skip untagged posts; an explicit
  selector for an undeclared post fails with `PublisherNotDeclared`.
  Publication obeys the same tag, so removing it prevents a stale
  `akkoma.toml` from being sent.

### Forem publisher

- Publishes the English variant as a dev.to article. Forem is the software and
  dev.to is its default instance, the same relationship Akkoma has with its
  host. `src/forem.gleam` exports the djot body as CommonMark, the
  `description`, a `tags` array, `canonical_url` pointing at
  `https://ninjas.cl/blog/en/<slug>/`, `main_image`, `published = true`, and
  the target `instance`.
- Tags are lowercased, reduced to ASCII letters, digits, and hyphens (so
  `programación` becomes `programacin` and `objective-c` survives),
  deduplicated in first-seen order, and capped at four. Forem validates tags
  against `[[:alnum:]\-]` and dev.to accepts at most four, so this guarantees
  acceptance at the cost of dropping accents. They are sent as a JSON array;
  Forem silently drops a comma-separated string.
- The exported body is Forem-friendly Markdown: the site's embed fences
  become dev.to liquid tags — `github` →
  `{% embed https://github.com/owner/repo %}` (deeper paths trimmed to the
  repository), `youtube` → `{% embed https://www.youtube.com/watch?v=ID %}`
  (a bare id becomes a watch URL), `embed` → `{% embed url %}`, and
  `ninjas` → `{% embed https://ninjas.cl/blog/en/<slug>/ %}` — because
  dev.to's universal embed renders GitHub and YouTube natively and
  OpenGraph cards for other reachable URLs, while `{% link %}` rejects
  external sites. The fences' other fields are dropped; the embed renders
  them from the target. djot attribute blocks are deleted — a trailing
  `{.post-figure}` is stripped from the image and a standalone
  `{.post-figure-caption}` line is removed, keeping the image and the
  caption text — while braces inside fenced code stay untouched. The shared
  Qiita conversion is unchanged.
- Generation and publication are separate, as with Qiita and Akkoma. The
  default command and `--generate` only write local `forem.toml` files; they
  never contact the instance. `--dry-run` is not a supported option.
- A positional post selector (slug, post path, or English source path)
  exports one post. With no selector the command uses the most recently
  updated English variant. `--all` is the explicit opt-in for the whole
  catalog; it cannot be combined with a selector.
- `task forem [POST]` generates a post's `forem.toml`, defaulting to the
  latest English post; `task forem.publish [POST]` publishes that generated
  file. Both tasks accept one positional post selector after `--` (for
  example, `task fm -- mi-entrada`). The publish task does not regenerate
  first, so a stored `forem_article_id` is preserved.
- Generated files carry the request fields (`title`, `body`, `description`,
  `tags`, `canonical_url`, `main_image`, `published`, `instance`),
  source-tracking fields (`last_updated_at`, `slug`, `source_url`), and an
  empty `forem_article_id`. Publication reads the file without regenerating
  it, rehosts every local body image and the cover through
  `POST /api/images` (multipart, field `image`), rewrites the body and
  `main_image` with the returned URLs, then `POST`s to `/api/articles` to
  create the article or `PUT`s to `/api/articles/:id` when an id is stored.
  The rewritten body, `main_image`, and the returned integer id are written
  back only after every request succeeds, so a failure never leaves a
  half-rewritten file.
- Images referenced as external absolute URLs are sent as-is. Local SVGs are
  also sent as-is (made absolute under `https://ninjas.cl`) because Forem's
  uploader rejects SVG. Site-root references resolve `/blog/...` under
  `blog/` and every other root path under `static/`; relative paths resolve
  against the post directory. Uploads are deduplicated by resolved file path,
  so a cover also used in the body is uploaded once.
- Uploads are paced to respect the instance's rate limit: after every accepted
  image the command pauses briefly (1.5 s) before the next upload or the
  article request, and an upload answered with `HTTP 429` is retried with a
  growing pause (5 s, then 10 s), up to three attempts per image. Any other
  upload failure is final. The pause lives in the live transport, so tests
  drive the retry policy with a no-op wait.
- The `api-key` header carries `FOREM_API_KEY`, read from the repository-root
  `.env` file with the process environment as a fallback, and every request
  sends `accept: application/vnd.forem.api-v1+json`. Dev.to tokens do not
  expire, so there are no `--auth` modes. The target instance comes from
  `.env`'s `FOREM_URL` (default `https://dev.to`): generation records the
  instance in force into every `forem.toml`, and publication follows the
  instance recorded in the file it sends, so a stored export keeps pointing
  at the instance it was generated for until regenerated.
- Only posts whose `publisher` frontmatter names `dev.to` or its alias
  `forem` are eligible. Catalog scans and the latest-post default select the
  most recently updated eligible post and skip the rest; an explicit selector
  for an undeclared post fails with `PublisherNotDeclared`. Publication obeys
  the same tag, so removing both names prevents a stale `forem.toml` from
  being sent.

## OpenSpec 2.0

### How it is installed

- OpenSpec CLI **2.0.0** is available on `PATH`.
- The project uses the `spec-driven` schema, configured in `openspec/config.yaml`
  with project context, per-artifact rules, and apply/archive guidance.
- Workflows are installed as **skills only** in `.agents/skills/`. OpenSpec 2.0
  retired generated slash commands, so there are no `/opsx:*` commands. Invoke a
  workflow by asking for it in natural language or by using the agent's skill tool.
- Each workflow skill also has an OpenCode command wrapper in
  `.opencode/commands/openspec/` (e.g. `/openspec/propose add a post list`). The
  wrappers are thin: they load the matching skill and pass the arguments through,
  so the skills remain the source of truth. If `openspec update` adds, removes, or
  renames skills, update the wrappers to match.
- Skills are generated files. Do not edit them by hand; refresh them with
  `openspec update` after upgrading the CLI.
- Commands act on the nearest `openspec/` root. This repo has no external store
  configured, so no `--store` flag is needed.

Installed workflow skills:

| Skill | OpenCode command | Use it when |
| --- | --- | --- |
| `openspec-explore` | `/openspec/explore` | Thinking through an idea or problem before proposing a change |
| `openspec-propose` | `/openspec/propose` | Turning a described feature/fix into a complete change proposal |
| `openspec-apply-change` | `/openspec/apply` | Implementing the tasks in an approved change |
| `openspec-update-change` | `/openspec/update` | Revising an existing change's planning artifacts |
| `openspec-sync-specs` | `/openspec/sync` | Folding delta specs into main specs without archiving |
| `openspec-archive-change` | `/openspec/archive` | Archiving a completed change and updating main specs |

Examples of natural-language invocations:

- "Propose a change to add a paginated post list."
- "Apply the `add-post-list` change."
- "Update the `add-post-list` change: drop the RSS requirement and add pagination."
- "Archive `add-post-list`."

### Directory layout

```text
openspec/
├── config.yaml
├── specs/
│   └── <capability>/spec.md          # Current behavior (source of truth)
└── changes/
    ├── <change-name>/
    │   ├── .openspec.yaml            # Change metadata
    │   ├── proposal.md               # Why and what changes
    │   ├── specs/<capability>/spec.md # Delta spec (ADDED/MODIFIED/REMOVED)
    │   ├── design.md                 # How, when the change needs it
    │   └── tasks.md                  # Implementation checklist
    └── archive/                      # Completed, archived changes
```

- `openspec/specs/` is the committed, current truth. Do not edit it directly for
  new work; describe the change in a change directory and let archive/sync apply it.
- Specs under `openspec/changes/<change>/specs/` are **deltas**, not full specs.
- `design.md` is conditional: create it when the change has non-trivial design
  decisions. Follow the artifact instructions rather than assuming every change
  needs it.

### CLI quick reference

```sh
openspec list                                  # Active changes
openspec list --specs                          # Main specs
openspec list --all --json                     # Machine-readable inventory

openspec context --json                        # Resolved root + project brief
openspec status --change <change> --json       # Artifact completion + next steps
openspec instructions <artifact> --change <change> --json
                                               # Rules/template for one artifact
openspec show <change>                         # Inspect a change
openspec validate <change>                     # Validate one change
openspec validate --all                        # Validate all changes and specs
openspec validate --specs                      # Validate main specs

openspec archive <change>                      # Archive after completion
openspec doctor                                # Check OpenSpec root health
openspec update                                # Refresh generated skills/files
openspec config profile                        # Add optional workflows
```

Use `--json` whenever the output feeds automation or another tool. The artifact
ids for the `spec-driven` schema are `proposal`, `specs`, `design`, and `tasks`;
always confirm with `openspec status --change <change> --json` before writing.

### Example: create and implement a change

1. Describe the change to the agent:

   > Propose a change to add a paginated post list at `/posts`, using blogatto's
   > content loading. Out of scope: RSS feeds and tag pages.

   The `openspec-propose` skill creates `proposal.md`, the delta spec, `design.md`
   when needed, and `tasks.md`, then validates the result.

2. Or scaffold manually and let the instructions drive each artifact:

   ```sh
   openspec new change add-post-list
   openspec status --change add-post-list --json
   openspec instructions proposal --change add-post-list --json
   openspec instructions specs --change add-post-list --json
   openspec instructions design --change add-post-list --json
   openspec instructions tasks --change add-post-list --json
   openspec validate add-post-list
   ```

3. Implement it by asking "Apply the `add-post-list` change." The
   `openspec-apply-change` skill works through `tasks.md` in order, keeps code and
   specs consistent, and updates the checklist as tasks complete.

4. Finish and archive:

   ```sh
   gleam format src test
   gleam test
   openspec validate --all
   openspec archive add-post-list
   ```

   Archive moves the change under `openspec/changes/archive/` and applies its delta
   specs to `openspec/specs/`.

### Example delta spec

```markdown
## ADDED Requirements

### Requirement: Paginated post list
The site SHALL render a paginated list of posts at `/posts`.

#### Scenario: First page
- **WHEN** a visitor requests `/posts`
- **THEN** the site returns the newest posts, up to the page size
- **AND** the response includes a link to the next page
```

### Example task list

```markdown
## 1. Content and routing

- [ ] 1.1 Load posts from the blogatto content source
- [ ] 1.2 Add the `/posts` route with pagination parameters
- [ ] 1.3 Render the post list with previous/next links
- [ ] 1.4 Add tests for the first page, a middle page, and the last page

## 2. Verification

- [ ] 2.1 Run `gleam format src test`
- [ ] 2.2 Run `gleam test`
- [ ] 2.3 Run `openspec validate add-post-list`
```

### Project-specific OpenSpec rules

`openspec/config.yaml` defines these constraints for artifacts:

- **Proposal:** keep it to a single site feature or content change; state what is
  out of scope; reference the blogatto/Gleam APIs involved.
- **Design:** cover routing, content files, and templates; justify any new
  dependency and explain why an existing blogatto feature is insufficient.
- **Tasks:** use small, verifiable steps and include the checks
  (`gleam test`, `gleam format --check src test`) needed to close each task.
- **Apply:** run `gleam format src test` and `gleam test` before reporting work
  complete; keep the dev server (`gleam run`) out of committed changes.
- **Archive:** summarize what shipped and any follow-up gaps against the specs.

## Definition of done

Before reporting a coding task complete:

1. `gleam format --check src test` passes.
2. `gleam test` passes.
3. Any OpenSpec artifacts touched validate with `openspec validate --all`.
4. The relevant `tasks.md` items are checked off.
5. Completed changes are archived with `openspec archive <change>`.

## Examples

- see @examples/retrostrap/demos
