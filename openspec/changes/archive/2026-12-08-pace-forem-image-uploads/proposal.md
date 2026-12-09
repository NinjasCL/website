# Proposal

## Why

Publishing a post with several images uploads them back to back, and a Forem
instance answers burst uploads with `HTTP 429 Too Many Requests`. The command
then stops, leaving `forem.toml` unchanged and the article unpublished. Pacing
each upload and retrying a rate-limited one makes publication survive the
instance's limiter without asking the author to run the command again.

## What Changes

- The live Forem transport SHALL pause briefly after every accepted image
  upload, giving the instance time to finish processing the file before the
  next upload starts. The article request follows the last upload, so the same
  pause keeps the article from racing the CDN.
- An image upload answered with `HTTP 429` SHALL be retried, up to three
  attempts in total per image, with a longer pause before each retry.
- Other failures (missing file, rejected format, other statuses) SHALL still
  fail immediately: retrying them cannot help.
- The paced and retried uploader SHALL wrap only the real HTTP transport, so
  tests keep driving a fake transport without sleeping.
- AGENTS.md and the `forem-publisher` spec SHALL document the pacing and retry
  behavior.

Out of scope: pacing the article request, retrying article requests, retrying
other publishers, configurable delay/attempt values, and honoring a
`Retry-After` header.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `forem-publisher`: image rehosting gains a settle pause between uploads and
  retries a rate-limited upload up to three attempts before failing.

## Impact

- `src/forem.gleam` (paced transport, retry helper, delay constants).
- `src/publisher_ffi.erl` (a `sleep` shim for the real pause).
- `test/forem_test.gleam` (retry, exhaustion, pause, and immediate-failure
  cases driven with a no-op wait).
- `AGENTS.md` Forem section.
- No new dependency; no change to generated file shape or the request bodies.
