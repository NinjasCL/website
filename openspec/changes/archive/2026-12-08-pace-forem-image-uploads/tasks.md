# Tasks

## 1. Paced and retried uploads

- [x] 1.1 Add the upload attempt limit, the settle pause, and the retry pause constants to `src/forem.gleam`.
- [x] 1.2 Add an `upload_with_retry` helper that pauses after a success, retries `HTTP 429` up to three attempts with a growing pause, and fails other errors immediately.
- [x] 1.3 Wire the real transport to the paced uploader and add a `sleep` shim to `src/publisher_ffi.erl`.

## 2. Tests

- [x] 2.1 Cover a rate-limited upload that succeeds on a retry, and one that exhausts all three attempts, using a no-op wait and an attempt counter.
- [x] 2.2 Cover the settle pause value and that a non-429 failure returns at once without pausing.

## 3. Documentation and specs

- [x] 3.1 Document the pacing and retry behavior in `AGENTS.md`'s Forem publisher section.

## 4. Verification

- [x] 4.1 Run `gleam format src test`, then verify `gleam format --check src test` and `gleam test` pass.
- [x] 4.2 Run `openspec validate pace-forem-image-uploads` and verify the change validates.
- [ ] 4.3 Archive the change with `openspec archive pace-forem-image-uploads`.
