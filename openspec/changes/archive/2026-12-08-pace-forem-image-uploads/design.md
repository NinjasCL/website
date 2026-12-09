# Design

## Where pacing and retries belong

`ensure_uploaded` already deduplicates references, but it is shared by the fake
and real transports, and it knows nothing about HTTP statuses. Tests call the
whole publication flow through a fake transport, so a sleep placed there would
slow every test run.

Instead, the pacing wraps the live image uploader only: `real_transport`
builds its `image` call from a new `upload_image_paced`, which delegates to
`upload_with_retry`. The article call is untouched. Fake transports in tests
never reach the sleep, and they can still exercise the retry helper directly by
passing a no-op wait.

## Retry policy

- Three attempts per image (`upload_attempts`), matching the request for "at
  least 3 tries".
- Each attempt already has the uploader's 60-second HTTP timeout, so a large
  image has time to finish sending.
- After a successful upload, wait `upload_settle_milliseconds` (1500 ms) before
  returning the URL. The next upload, or the article request after the cover,
  then starts only after the instance has had a moment to process the file.
- After `HTTP 429`, wait `upload_retry_milliseconds * attempt` (5000 ms after
  the first failure, 10000 ms after the second) and try again. The growing
  pause gives the limiter time to reset instead of hammering it.
- Any other error returns immediately. A rejected format (`422`), a bad
  request, or a missing file will not succeed on a retry.

If the third attempt is still rate-limited, the command fails with the same
`ImageRejected(path, 429, body)` error as before and stores nothing, preserving
the existing rule that a failed publication never half-rewrites `forem.toml`.

## Why not honor `Retry-After`

Forem's responses do not reliably carry it, and parsing it would add a header
the command otherwise ignores. Fixed backoff is deterministic and enough for
the observed failure. It can be upgraded later without changing the file shape.

## Alternatives

- Sleep inside `ensure_uploaded`: rejected because it also runs for the fake
  transport, slowing tests.
- Retry every error: rejected because permanent rejections would waste time and
  still fail.
- Retry in the article request too: out of scope; the rate limit is hit by the
  image endpoint.
