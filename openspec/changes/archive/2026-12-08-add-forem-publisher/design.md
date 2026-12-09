# Design

## Context

See `proposal.md` for motivation. Two publisher commands already exist, `qiita` and `akkoma`, and they establish the pattern this change follows: an offline `generate` mode that writes a per-post TOML beside the source, and a `--publish` mode that reads a token from `.env` and creates or updates a remote record using an id stored back in the TOML. Both commands carry ~600 lines of nearly identical scaffolding. `publishers.gleam` already declares a `dev_to` destination, but its `config_file` is the placeholder `dev-to.toml` and no command exists.

Constraints that shape the approach:

- Gleam 1.18 / OTP 29, no new dependency; CI runs `gleam test` and `gleam format --check src test`.
- Generation for the existing publishers makes no network request, and this design keeps that invariant for Forem.
- One published post currently declares `akkoma`, so the shared-code extraction must not change Qiita or Akkoma behavior.
- Routing, content files, and templates are not affected: this is an out-of-band CLI publisher. The blogatto build output is unchanged. Blogatto has no publishing or HTTP-client feature, so a command module is the right home, matching Qiita and Akkoma.

## Goals / Non-Goals

**Goals:**

- A third publisher, `gleam run -m forem`, that exports an English post as a complete dev.to article and rehosts its images on the target Forem instance.
- One shared publisher-support module used by Qiita, Akkoma, and Forem, with existing behavior unchanged.
- Keep generation offline and token-free so `forem.toml` is always rebuildable from the djot source.

**Non-Goals:**

- Medium or any destination other than Forem/dev.to.
- Converting djot embed fences into dev.to cards or Liquid tags.
- SVG upload, retry/backoff on rate limits, or manual tag selection.

## Decisions

### D1. A `forem` command writing `forem.toml`

Forem is the software; dev.to is its default instance, the same relationship Akkoma has with its instance. The command is `gleam run -m forem`, the module is `src/forem.gleam`, the file is `forem.toml`, and `publishers.gleam`'s `dev_to.config_file` changes from `dev-to.toml` to `forem.toml`. The remote id field is `forem_article_id` and the token is `FOREM_API_KEY`; the instance is read from `FOREM_URL` (default `https://dev.to`) and recorded in every file as `instance`, mirroring Akkoma.

Alternatives considered: keep `dev-to.toml`/`devto` (rejected; the placeholder name is not used anywhere yet), or `FOREM_API_KEY` with no instance override (rejected; a recorded instance keeps publication following the file).

### D2. Generation is offline; publication does all network work

Generation writes the body with post-local image references and `main_image` as a site path. `--publish` reads `FOREM_API_KEY`, uploads images, rewrites references, sends the article, and stores the id. This preserves the existing "generate never touches the network" invariant, keeps the token out of generation, and lets `forem.toml` be regenerated from the source at any time.

Alternatives considered: upload during generation (rejected; couples generation to the token and leaves partial state on failure).

### D3. Shared `src/ninjas/publisher_support.gleam`

Move the scaffolding the three commands share, without changing behavior:

- frontmatter split/parse, required-field lookup, quote stripping;
- `dotenv_value`;
- `normalize_date` / RFC 3339 input conversion;
- TOML string and multiline escaping, and line/field rewriters;
- TOML parse/get error descriptions;
- `djot_to_markdown` and its delimiter/code-span helpers;
- `absolutize_local_paths` (made public);
- `most_recent` latest-post selection.

Each command keeps its own `Error` type because the variants differ; shared helpers return `Result(_, String)` or plain values and each command maps failures to its own variants. A single shared Erlang shim, `src/publisher_ffi.erl`, exposes `arguments/0` and `environment/1`; the three commands' `@external` annotations point at it, and the per-command shims are removed. Extraction is the first task group and `gleam test` must stay green after each move, since one post already depends on Akkoma behavior.

Alternatives considered: a third copy of the scaffolding (rejected; the duplication is already the main maintenance cost); a separate change for the refactor (rejected by the user; kept as the first task group instead).

### D4. Forem API contract (verified against Forem's source)

The base URL is the file's `instance` plus `/api`. Requests send `api-key: <key>` and `accept: application/vnd.forem.api-v1+json`; JSON requests send `content-type: application/json`.

- Create: `POST /api/articles` with `{ "article": { title, body_markdown, description, tags, canonical_url, main_image, published } }`, expecting 201.
- Update: `PUT /api/articles/{id}` with the same body, expecting 200.
- Image: `POST /api/images` as `multipart/form-data` with a part named `image`, expecting 201 and `{ "url": "..." }`.
- The create response's integer `id` is stored as the string `forem_article_id`.

Two documentation gaps are resolved by following the code, not the generated OpenAPI: the spec omits `/api/images` (it exists in `Api::V1::ImagesController`), and it documents `tags` as a comma-separated string while the article controller's strong params require an array (`tags: []`) and silently drop a string. Tests pin the request shape so a regression is caught.

### D5. Tags are sanitized to the target's limits

Start from the English frontmatter tags, lowercase, keep only ASCII letters, digits, and hyphens, drop values that become empty, deduplicate, and keep the first four. Forem validates tags against `[[:alnum:]\-]` and dev.to accepts at most four, so this guarantees acceptance at the cost of losing accented letters (`programación` becomes `programacin`).

Alternatives considered: transliterating accents (nicer output, more code and edge cases; not required), or sending tags unsanitized (rejected; a 422 or silently dropped tags).

### D6. Image identification, upload, and persistence

The body is converted with the shared `djot_to_markdown`, then `absolutize_local_paths` turns every `](/...)` destination into a `https://ninjas.cl/...` URL. The image pass then rewrites inline `![alt](dest)` destinations:

- An absolute URL not under `site.production_url` is external: leave it untouched.
- A `https://ninjas.cl/...` URL or a site-root `/...` path is local: map `/blog/...` to `blog/...` and other site-root paths to `static/...`, read the file, and upload it.
- A relative path is resolved against the post directory.
- Covert references are deduplicated by resolved file path, so one image is uploaded once and every occurrence is replaced.
- A `.svg` local image is not uploaded (the Forem uploader's allowlist excludes it); its reference is made absolute to `https://ninjas.cl/...` so dev.to can still load it.
- `main_image` goes through the same resolution; the default cover `/img/Ninjas.png` maps to `static/img/Ninjas.png`.

Uploads happen in publication, sequentially. Each successful URL is substituted into the outgoing body and cover; after all uploads succeed, the new body and `main_image` are written back into `forem.toml` so a later publication reuses the hosted URLs and does not re-upload. If any upload fails, publication stops and writes nothing.

Multipart framing is a pure function that concatenates a boundary, the `Content-Disposition`/`Content-Type` headers, the raw file bytes, and the closing boundary. The file bytes are handled only through binary concatenation, never through grapheme functions, so arbitrary image bytes survive. If binary handling proves unreliable under `gleam/httpc`, the upload call moves into the Erlang shim, but the framing stays testable.

Alternatives considered: re-uploading on every publish (simpler but wasteful and leaves orphaned CDN copies), or rewriting only in-flight without persisting (rejected; chosen approach persists, matching how Qiita and Akkoma store the remote id).

### D7. Error model and tests

`src/forem.gleam` gets its own `Error` type covering file listing/read/write, missing frontmatter/fields, invalid dates and arguments, post not found, no eligible posts, publisher not declared, file not found/invalid, missing token, invalid URL, request failure, and rejections of both the article and image calls. Pure functions are unit-tested like the existing publishers: `parse_command`, metadata parsing, TOML render/parse, tag sanitization, djot conversion (moved), image extraction and resolution, multipart framing, `article_id_from_response`, `image_url_from_response`, and create-vs-update request selection. No test contacts the network.

## Risks / Trade-offs

- **Multipart bytes inside Gleam strings** → build the body with binary concatenation only and test the framing; fall back to the Erlang shim for the send if needed.
- **Forem's documentation drifts from its code** → follow the source (array tags, `/api/images`) and pin request shapes in tests.
- **Image upload rate limits** → upload sequentially and surface the rejection; retry/backoff is out of scope.
- **Regeneration resets hosted URLs** → a re-generated `forem.toml` points at local paths again and the next publish re-uploads; this is documented and acceptable because regeneration is explicit.
- **Accents are dropped from tags** → documented; the choice favors guaranteed acceptance over fidelity.
- **Embed fences render as code blocks on dev.to** → known gap, out of scope; noted for a follow-up.
- **Shared-code extraction touches working commands** → do it first, move one helper at a time, and keep `gleam test` green after each step; Akkoma has a live post depending on its behavior.
- **SVG images stay on ninjas.cl** → accepted trade-off; the Forem uploader rejects SVG.

## Migration Plan

No content migration is needed: no published post currently declares `dev.to`, and `dev-to.toml` was never written. Existing posts and the `akkoma`-declaring post keep working; the extraction is covered by the existing tests. Rollback is reverting the new module and the `publishers.gleam` filename change; existing publisher behavior is unaffected either way.
