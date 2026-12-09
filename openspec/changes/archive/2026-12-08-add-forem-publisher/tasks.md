# Tasks

## 1. Shared publisher support

- [x] 1.1 Create `src/ninjas/publisher_support.gleam` with public frontmatter split/parse, required-field lookup, quote stripping, `dotenv_value`, date normalization to UTC RFC 3339, and `most_recent`; verify with `gleam test` after the module compiles.
- [x] 1.2 Move TOML rendering and rewriting helpers (string/multiline escaping, line and field rewriters, parse/get error descriptions) into `publisher_support`; verify `gleam test` stays green so Qiita/Akkoma output is unchanged.
- [x] 1.3 Move `djot_to_markdown`, its delimiter/code-span helpers, and `absolutize_local_paths` into `publisher_support` as public functions; verify the existing `qiita` and `akkoma` tests still pass with unchanged output.
- [x] 1.4 Replace `src/qiita_ffi.erl` and `src/akkoma_ffi.erl` with one `src/publisher_ffi.erl` exposing `arguments/0` and `environment/1`, update both commands' `@external` annotations, delete the old shims, and verify `gleam test` and `gleam run -m qiita -- --help` still behave.
- [x] 1.5 Refactor `src/qiita.gleam` and `src/akkoma.gleam` to call the shared helpers while keeping their own `Error` types; verify `gleam test` and `gleam format --check src test` pass with no behavior change.

## 2. Forem export generation

- [x] 2.1 Change `dev_to.config_file` in `src/ninjas/publishers.gleam` from `dev-to.toml` to `forem.toml` and update the publisher tests to assert the new filename.
- [x] 2.2 Add `src/forem.gleam` with its `Error` type, `parse_command` (default generate, `--generate`, `--publish`, one selector, `--all`, usage text, and rejection of conflicting or unknown arguments) and an entrypoint; verify with unit tests covering the accepted and rejected argument shapes.
- [x] 2.3 Implement English-source discovery and metadata extraction (title, slug, date, description, tags, featured image with the `/img/Ninjas.png` default), canonical/source URL under `https://ninjas.cl/blog/en/<slug>/`, and publisher-declaration filtering; verify tests for latest-post default, explicit selector, `--all`, and an undeclared post.
- [x] 2.4 Render `forem.toml` with the title, CommonMark body, description, sanitized tag array, `canonical_url`, `main_image`, `published = true`, `instance`, `last_updated_at`, `slug`, `source_url`, and empty `forem_article_id`; verify a render/parse round-trip test and an offline-generation test (no network call).
- [x] 2.5 Implement tag sanitization (lowercase, keep ASCII letters/digits/hyphens, drop empties, deduplicate, cap at four) and verify tests for accents, `objective-c`, over-limit input, and duplicates.
- [x] 2.6 Implement instance resolution: `FOREM_URL` from `.env` or the process environment, defaulting to `https://dev.to`, recorded as `instance`; verify tests for unset, explicit, and environment fallback values.

## 3. Forem publication

- [x] 3.1 Implement `FOREM_API_KEY` resolution (`.env` first, blank value ignored, then the process environment) and fail with a clear error when no key is available; verify tests for each resolution order.
- [x] 3.2 Implement image extraction from the converted body and cover, resolving relative paths against the post directory, `/blog/...` under `blog/`, other site-root paths under `static/`, absolute non-site URLs as external, and deduplicating by resolved file path; verify tests for each reference shape.
- [x] 3.3 Implement multipart framing as a pure function (boundary, part headers, raw bytes, closing boundary) and verify a test over binary image bytes, including a non-UTF-8 byte sequence.
- [x] 3.4 Implement `POST /api/images` using the framed body, parse `{ "url": ... }`, and skip SVG and external images while making local SVG references absolute; verify tests for the response parser and the SVG/external skip policy.
- [x] 3.5 Implement the article request builder and response parser: `POST /api/articles` when no id is stored, `PUT /api/articles/{id}` otherwise, `api-key` and `accept: application/vnd.forem.api-v1+json` headers, array tags, and storage of the returned integer `id`; verify request-shape tests for both verbs.
- [x] 3.6 Wire publication end to end in `--publish`: refuse posts that no longer declare `dev.to`, read the stored file without regenerating, upload and rewrite body and cover URLs, persist the rewritten body/`main_image`/`forem_article_id` only after all requests succeed, and report failures without storing an id; verify with a fake-transport test covering create, update, reuse of already-hosted URLs, and a failed upload.

## 4. Documentation and tooling

- [x] 4.1 Add `task forem [POST]` and `task forem.publish [POST]` with aliases to `Taskfile.yml`, following the Qiita/Akkoma task shape; verify `task --list` shows them and that the generated commands match the CLI.
- [x] 4.2 Document `FOREM_API_KEY` and optional `FOREM_URL` in `env.txt`, and add a Forem publisher section plus command, layout, and environment entries to `AGENTS.md`; verify the documented commands exist and the env placeholders contain no secrets.
- [x] 4.3 Add `test/forem_test.gleam` to the gleeunit entrypoint if needed and confirm every new test function ends with `_test`; verify `gleam test` runs them.

## 5. Integration verification

- [x] 5.1 Run `gleam format src test` then verify `gleam format --check src test` and `gleam test` pass together.
- [x] 5.2 Generate an export for a real English post with a temporary `dev.to` publisher declaration, inspect the `forem.toml` fields and sanitized tags, then restore the post; verify no network request occurs and the source is unchanged.
- [x] 5.3 Run `openspec validate add-forem-publisher` and verify every artifact validates.

## Workflow follow-up

- Archive the change with `openspec archive add-forem-publisher` once implementation and verification are complete.
