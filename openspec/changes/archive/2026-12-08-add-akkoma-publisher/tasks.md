# Tasks

## 1. Publisher registry

- [x] 1.1 Add the `akkoma` destination to `src/ninjas/publishers.gleam` — a `Publisher` with language `en`, format `markdown`, config file `akkoma.toml`, source file `index-en.djot`, appended to `external` and `known` — and extend `test/publishers_test.gleam` with akkoma assertions (lookup, config rules, known-tag validation); verify with `gleam test`

## 2. Akkoma command: generation

- [x] 2.1 Create `src/akkoma_ffi.erl` copying the `qiita_ffi.erl` boundary shim (plain CLI arguments and one environment variable) and the `src/akkoma.gleam` skeleton with its `main`, usage text, and error taxonomy; verify `gleam build` compiles
- [x] 2.2 Implement CLI parsing (generate default, `--publish`, `--all`, one selector, `--help`) with `parse_command` tests in `test/akkoma_test.gleam` covering unknown options, duplicate selectors, and `--all` plus a selector
- [x] 2.3 Implement English-source metadata parsing in `src/akkoma.gleam` (title, slug, `description`, date normalized to UTC RFC 3339, tags) with tests for missing fields and invalid dates
- [x] 2.4 Implement the announcement composer — bold title, description, `Read more:` link to the English page, one sanitized hashtag per line with deduplication — and the 750-character limit check, with tests covering sanitization (`objective-c` → `#objectivec`), empty tags, collisions, and over-limit refusal
- [x] 2.5 Implement `akkoma.toml` rendering (multiline `status`, `language`, `visibility`, `content_type`, `instance`, `last_updated_at`, `slug`, `source_url`, empty `akkoma_status_id`) plus the generation flow that selects eligible posts and writes the file without network access; verify with round-trip tests in `test/akkoma_test.gleam` and `gleam test`

## 3. Publication

- [x] 3.1 Implement `akkoma.toml` parsing and token resolution (`.env` first, environment fallback) with tests for missing files, invalid TOML, and token precedence
- [x] 3.2 Implement request building — `POST /api/v1/statuses` with `status`, `language`, `visibility`, `content_type` when no id is stored; `PUT /api/v1/statuses/:id` with `status` and `content_type` otherwise; instance URL from the file — with tests asserting both bodies, headers, and URLs
- [x] 3.3 Implement response handling — success on 200/201, status id read from the JSON, rejection errors carrying HTTP status and body, and the id stored back into the file only when it was empty — with tests using the same fake-request pattern as `test/qiita_test.gleam`
- [x] 3.4 Wire the publish flow (publisher declaration re-checked, stored file sent as-is, `httpc` dispatch with a 30-second timeout) and the `MissingToken` path; verify with `gleam test`, keeping every test offline

## 4. Tasks, environment, documentation

- [x] 4.1 Add `akkoma` (alias `ak`) and `akkoma.publish` (alias `akp`) to `Taskfile.yml` mirroring the qiita tasks; verify `task akkoma` runs and reports that no eligible post exists
- [x] 4.2 Add `AKKOMA_TOKEN` to `env.txt` with a comment naming the `write:statuses` scope; verify the file stays a placeholder-only template
- [x] 4.3 Document the command in AGENTS.md (the `gleam run -m akkoma` forms, the two tasks and aliases, and an "Akkoma publisher" conventions section including how to obtain the token); verify the documented commands match the Taskfile and the module's usage text

## 5. Verification

- [x] 5.1 Run `gleam format src test` and confirm `gleam format --check src test` passes
- [x] 5.2 Run `gleam test` and confirm the full suite passes
- [x] 5.3 Run `openspec validate add-akkoma-publisher` and confirm it validates

## 6. Configurable instance character limit

- [x] 6.1 Parse `--limit N` (a positive integer; missing, non-numeric, sub-one, or duplicate values are rejected) and the `--strict` flag in `parse_command`, defaulting the effective limit to Akkoma's upstream 5000; verify with new CLI tests in `test/akkoma_test.gleam`
- [x] 6.2 Make generation cap announcements at the effective limit — truncated by default, cut to exactly the limit with an ellipsis marking the cut, and refused under `--strict` with an error naming the post, composed length, and limit — replacing the constant-750 refusal; verify with updated truncation, strict-refusal, and generate-writes-file tests plus `gleam test`
- [x] 6.3 Document `--limit` and `--strict` in the module's usage text and in AGENTS.md's Akkoma publisher section (default 5000 from the vendored reference; `--limit 750` fits genserver.social); verify the documented commands match the implementation
- [x] 6.4 Run `gleam format src test`, `gleam test`, and `openspec validate add-akkoma-publisher` and confirm all three pass

## Workflow follow-up

- Archive the change after review, with `openspec archive add-akkoma-publisher`.
- Verify the archived result with `openspec validate --all`.
