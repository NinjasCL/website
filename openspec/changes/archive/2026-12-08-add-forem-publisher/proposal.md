# Proposal

## Why

The site already recognizes `dev.to` as a publisher destination but has no command that generates or sends anything for it, so the promise in the `publisher` frontmatter cannot be fulfilled. Adding a Forem publisher exports each English post as a complete dev.to article and republishes the post's images to dev.to's CDN, so crossposting no longer depends on hotlinking images from ninjas.cl.

## What Changes

- Add `gleam run -m forem` with generation (default, also `--generate`) and `--publish`, a single post selector, and `--all`, mirroring the Qiita and Akkoma commands.
- Generation writes a `forem.toml` beside the post's `index-en.djot`, but only for posts whose `publisher` frontmatter names `dev.to`: title, CommonMark body converted from the English djot source, description, up to four sanitized tags, `canonical_url` pointing at the English page, `main_image`, `published = true`, the target instance, source-tracking fields, and an empty remote article id.
- Publication sends the generated file through the Forem API: it uploads each local body image and the cover with `POST /api/images` (multipart), rewrites and persists the returned URLs into `forem.toml`, then creates the article with `POST /api/articles` or updates it with `PUT /api/articles/{id}` using the `api-key` header.
- Read `FOREM_API_KEY` from the repository `.env` first and fall back to the process environment; read `FOREM_URL` (default `https://dev.to`) as the instance recorded in every file.
- Point `publishers.gleam`'s `dev.to` entry at `forem.toml` instead of the placeholder `dev-to.toml`.
- Extract the scaffolding Qiita, Akkoma, and Forem share — frontmatter parsing, dotenv lookup, date normalization, TOML rendering and field rewriting, the djot-to-Markdown converter, and latest-post selection — into one module reused by all three commands, with no behavior change to the existing publishers.
- Add Taskfile tasks, `env.txt` entries, and AGENTS.md documentation.

Out of scope:

- The Medium publisher and every non-Forem destination.
- Converting djot embed fences (`github`, `ninjas`, `embed`, `youtube`) into dev.to cards or Liquid tags; they remain code fences in the export.
- Uploading SVG images, which the Forem uploader rejects, and automatic retry or backoff on rate limits.
- Manual tag selection beyond the first four sanitized frontmatter tags.

## Capabilities

### New Capabilities

- `forem-publisher`: Generates a per-post `forem.toml` and publishes it as a complete article on a Forem instance (dev.to by default), rehosting the post's images on that instance and tracking the remote article id.

### Modified Capabilities

- `publisher-frontmatter`: `dev.to` now fixes `forem.toml` as its config file and is described as the full English article body rather than just "English Markdown".

## Impact

- New `src/forem.gleam`, an FFI shim for command-line arguments and environment variables, and `test/forem_test.gleam`.
- New shared `src/ninjas/publisher_support.gleam`, with `src/qiita.gleam` and `src/akkoma.gleam` refactored to use it.
- `src/ninjas/publishers.gleam`, `Taskfile.yml`, `env.txt`, and `AGENTS.md`.
- Uses `gleam/httpc` for the multipart image upload and the JSON article requests, plus existing `simplifile`, `tom`, `gleam/json`, and `gleam/time` dependencies. No new dependency.
