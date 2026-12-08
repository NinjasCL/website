# Proposal

## Why

The site owner wants each new post announced on their ActivityPub account,
`clsource@genserver.social`, so fediverse followers see it when it ships. The
site already has a publisher framework — the `publisher` frontmatter tag, the
Qiita command, and the generate-then-publish TOML contract — and Akkoma exposes
a Mastodon-compatible REST API that turns an authenticated request into a
federated ActivityPub note. Akkoma has no client-to-server ActivityPub
endpoint, so the Mastodon API is the only supported path; it wraps the payload
in the ActivityPub envelope and federates it.

A status cannot carry a full article: genserver.social caps statuses at 750
characters and the catalog's posts range from ~0.7 KB to ~33 KB. The status is
therefore an announcement — bold title, frontmatter description, link to the
post, hashtags — the standard blog-to-fediverse pattern.

## What Changes

- Add `akkoma` as a publishing destination in the publisher registry:
  an English announcement in Markdown, generated from `index-en.djot` into an
  `akkoma.toml` beside the post's sources.
- Add a standalone `gleam run -m akkoma` command mirroring the Qiita command,
  with two modes:
  - **generate** (default): compose the announcement status, cap it at the
    instance character limit — default 5000, Akkoma's own upstream default,
    overridable with `--limit` — truncating over-limit announcements by
    default (an ellipsis marks the cut) or refusing them with `--strict`,
    and write `akkoma.toml` with flat request fields plus source-tracking
    fields and an empty `akkoma_status_id`. No network access.
  - **publish** (`--publish`): read `AKKOMA_TOKEN` from `.env` (falling back
    to the environment), then `POST /api/v1/statuses` to create a status, or
    `PUT /api/v1/statuses/:id` to edit the status named by a stored
    `akkoma_status_id`. The id returned on first publication is stored back in
    the TOML file, exactly like `qiita_item_id`.
- A post is eligible only when its `publisher` frontmatter names `akkoma`;
  the tag must be repeated on every language variant, as with `qiita`.
- Add `task akkoma [POST]` (alias `ak`) and `task akkoma.publish [POST]`
  (alias `akp`) to the Taskfile, and document `AKKOMA_TOKEN` in `env.txt`.

Out of scope:

- Sending full article bodies, or threading a post across multiple statuses.
- Uploading media (attaching the cover image via `/api/v1/media`), custom
  emoji, or polls.
- Publishing to any Akkoma instance other than the configured default, or
  discovering an instance's limits at runtime.
- dev.to and Medium publishers; they stay future destinations.
- Any change to the blogatto dependency range, the site build, or the site's
  rendered pages.

## Capabilities

### New Capabilities

- `akkoma-publisher`: generates an English announcement status from a post's
  `index-en.djot` into `akkoma.toml`, and publishes it to the configured
  Akkoma instance as a public Markdown status, creating it on first
  publication and editing it afterwards.

### Modified Capabilities

- `publisher-frontmatter`: the requirement "Each external destination fixes
  its config rules" gains akkoma's rules — English Markdown from
  `index-en.djot` into `akkoma.toml` — and `akkoma` becomes a known tag value.

## Impact

- Code: `src/ninjas/publishers.gleam` (registry entry and known list), new
  `src/akkoma.gleam`, new `src/akkoma_ffi.erl` (same boundary shim pattern as
  `qiita_ffi.erl`: plain CLI arguments and environment variables).
- Commands: two new Taskfile tasks with aliases `ak` and `akp`, and a new
  `gleam run -m akkoma` entrypoint documented in AGENTS.md.
- Configuration: `AKKOMA_TOKEN` (OAuth token, scope `write:statuses`) in
  `.env`, templated in `env.txt`.
- External API: `https://genserver.social` Mastodon-compatible endpoints
  `POST /api/v1/statuses` and `PUT /api/v1/statuses/:id`; Akkoma validates
  `language` as ISO 639-1 and restricts content types to `text/plain`,
  `text/markdown`, and `text/x.misskeymarkdown` — the publisher uses
  `text/markdown` with `language: "en"` and `visibility: "public"`. The
  instance enforces its own 750-character status cap server-side; the
  command's default cap is Akkoma's upstream 5000, and `--limit` encodes the
  instance's real cap so generation fits it.
- Dependencies: none. The command uses the same pinned libraries as the Qiita
  publisher (`gleam/httpc`, `gleam/json`, `tom`, `simplifile`); blogatto is
  not involved because, like Qiita generation, this is a standalone module
  reading djot sources directly, not a site-build feature.
- Tests: extend `test/publishers_test.gleam` for the registry entry; add
  `test/akkoma_test.gleam` covering conversion, TOML round-trip, request
  building, and response parsing, with no network in tests.
