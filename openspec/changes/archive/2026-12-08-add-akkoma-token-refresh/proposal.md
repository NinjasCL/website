# Proposal

## Why

Minting `AKKOMA_TOKEN` currently means running a curl by hand and pasting
three values into `.env`. Akkoma's OAuth gives everything needed to automate
that: a password grant (an app's client pair plus the account's username and
password) and a refresh grant that renews without the password. The publisher
should manage its own authentication end to end — report how much time the
stored token has left, issue a new token when none is usable, and renew one
without any manual pasting.

## What Changes

- Add two authentication modes to `gleam run -m akkoma`, exposed as tasks:
  - **`task akkoma.auth` (alias `aa`, `--auth`)**: report the stored token's
    status from `AKKOMA_EXPIRES_AT` — the days remaining and the date — and,
    when no usable token is stored (missing or expired), issue a new one
    through the password grant using `AKKOMA_USER`/`AKKOMA_PASSWORD` and the
    registered app, storing the new tokens and expiry in `.env`. A stored
    token whose expiry is not recorded is reported with a pointer at the
    refresh task rather than blindly re-issued.
  - **`task akkoma.auth.refresh` (alias `ar`, `--auth-refresh`)**: renew the
    stored token through the refresh grant with the app credentials and
    `AKKOMA_REFRESH_TOKEN`; when no refresh token is stored, issue a new
    token through the password grant instead.
- Track the expiry in `.env` as one field, `AKKOMA_EXPIRES_AT` — the full UTC
  date the token stops working — written automatically by both flows from
  the grant response's `created_at` and `expires_in`.
- Make the target instance configurable: `.env`'s `AKKOMA_URL` names the
  Akkoma instance, defaulting to genserver.social when absent. Generation
  records the instance in force into every `akkoma.toml`, the auth modes
  address their grants to it, and publication always follows the instance
  recorded in the file it sends.
- Add `AKKOMA_USER` and `AKKOMA_PASSWORD` to `.env` (git-ignored, like the
  existing FTP credentials) and document all five new keys in `env.txt`,
  making the manual mint curl a fallback instead of the primary flow.

Out of scope:

- Refreshing automatically during `--publish`; authentication stays an
  explicit, separate invocation.
- Revoking tokens or managing OAuth apps beyond the registered publisher.
- Reading the account password from anywhere but `.env`.

## Capabilities

### New Capabilities

### Modified Capabilities

- `akkoma-publisher`: gains three requirements — the auth mode that reports
  the stored token's remaining validity and issues a new token when none is
  usable, the auth-refresh mode that renews through the refresh grant with a
  password-grant fallback, and the configurable target instance read from
  `AKKOMA_URL` — all recording their state in `.env`.

## Impact

- Code: `src/akkoma.gleam` gains the two modes (CLI parsing, token-status
  reporting, the two grant requests, response decoding, and a dotenv line
  rewriter). No new dependencies: it uses the pinned `gleam/httpc`,
  `gleam/json`, `gleam/time/timestamp`, and `gleam/uri.percent_encode` from
  the standard library.
- External API: `POST <instance>/oauth/token`, form-encoded, where the
  instance comes from `.env`'s `AKKOMA_URL` (default genserver.social) —
  `grant_type=password` with the app pair, `AKKOMA_USER`, `AKKOMA_PASSWORD`,
  and the `write:statuses` scope; or `grant_type=refresh_token` with the app
  pair and the stored refresh token (app-scoped). A refresh revokes the old
  access token and, on a stock instance, issues a new refresh token that
  must replace the stored one; both responses carry `access_token`,
  `refresh_token`, `expires_in`, and `created_at`.
- Configuration: `AKKOMA_USER`, `AKKOMA_PASSWORD`, and `AKKOMA_EXPIRES_AT` in
  `.env` beside the existing `AKKOMA_*` keys, templated in `env.txt`.
- Tests: the token-status report is a pure function of `.env` content and the
  current time; the grant requests, response decoding, and `.env` rewriting
  are offline data tests, matching the existing publisher suite's approach.
