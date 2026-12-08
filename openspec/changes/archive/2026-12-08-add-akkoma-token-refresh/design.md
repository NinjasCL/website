# Design

## Context

See proposal.md — Why for motivation. The shaping facts, verified against the
vendored Akkoma source:

- The password grant is `POST /oauth/token` with `grant_type=password`, the
  app's `client_id`/`client_secret`, `username`, `password`, and `scope`
  (`o_auth_controller.ex:303`). The OAuth endpoint parses **form bodies**,
  not JSON. A password grant creates a new token; it revokes nothing.
- The refresh grant is the same endpoint with `grant_type=refresh_token` and
  the stored refresh token (`o_auth_controller.ex:277`), app-scoped
  (`token.ex:52`). A successful refresh **revokes the old access token** and
  on a stock instance issues a **new refresh token** (`token.ex:90-96`),
  which must replace the stored one.
- Both responses carry `access_token`, `refresh_token`, `expires_in`
  (seconds), and `created_at` (unix seconds, `token/utils.ex:49-53`).
- Access tokens live 100 years on stock config (`config.exs:688`), so these
  flows are recovery paths — they exist so a stopped token never requires the
  manual curl again.

## Goals / Non-Goals

**Goals:**

- `task akkoma.auth` answering "is my token good?" offline, and fixing a
  missing/expired token with one command using stored credentials.
- `task akkoma.auth.refresh` renewing without the password, with a
  password-grant fallback when the refresh chain is empty.
- One tracked expiry value in `.env`: the full date.

**Non-Goals:**

- No automatic refresh inside `--publish`; authentication stays explicit.
- No token revocation or app management.
- No other credential source: the account password lives only in `.env`
  (git-ignored, like the FTP credentials already there).

## Decisions

### Two modes, split by grant type

`--auth` and `--auth-refresh` map one-to-one onto the two grants, instead of
one mode with a `--force` modifier. Each task ends in either a report or a
stored, usable token:

- `--auth` reports a stored token whose recorded expiry is in the future.
  It re-issues through the password grant only when no usable token exists —
  none stored, or the recorded date has passed. A token with an unrecorded
  expiry is *reported* (pointing at `--auth-refresh`, which renews and
  records) rather than blindly re-issued, because re-issuing a possibly
  good token on every invocation would churn tokens.
- `--auth-refresh` always renews: the refresh grant when a refresh token is
  stored, the password grant when one is not ("issue a new token if not
  found"), so the mode has no dead end.

### One expiry field: `AKKOMA_EXPIRES_AT`

`.env` records the token's death as a full UTC date (RFC 3339) rather than
the response's raw pair. The command computes it — `created_at + expires_in`
from the grant response — so `.env` stays a human-readable record: one
glance shows when the token stops working. The report parses the stored date
with `timestamp.parse_rfc3339` and compares it against the current unix
seconds. A hand-filled value is honored as stored; any grant replaces it
with the computed form.

### The status decision is a pure function of `.env` and the clock

`token_status(dotenv, now)` classifies the stored token — valid, expired,
expiry unrecorded or invalid, or absent — and returns either the report
message or the reason to re-issue, so every branch is an offline unit test.
`auth` and `auth_refresh` consume it, read their inputs by name (a
`MissingAuthInput(key)` error names the exact `.env` line), and print their
own messages instead of the count-based success line.

### The instance comes from AKKOMA_URL, recorded per export

`.env`'s `AKKOMA_URL` is the single source of truth for the target instance,
defaulting to the previous constant (genserver.social) so zero-config
behavior is unchanged. Generation records the instance in force into every
`akkoma.toml` — the export carries its own destination — and the auth modes
address their grants to the same value. Publication deliberately follows the
file's recorded instance instead of the live environment, so a stored export
keeps pointing at the instance it was generated for, and regenerating
retargets it. The value is trimmed and stripped of a trailing slash; an empty
or missing key falls back to the default.

### Grant requests as data, dispatched once

`password_grant_request` and `refresh_grant_request` build form-encoded
bodies — `grant_type`, the client pair, the mode's own fields, and
`scope=write%3Astatuses` for the password grant (percent-encoded with
`gleam/uri.percent_encode`; the OAuth endpoint decodes it back) — as plain
`PublishRequest` data. One `send_grant` dispatcher posts them without a
bearer header, since the OAuth endpoint authenticates the app by the form
fields, and decodes the response into the four grant fields. Writing back
goes through `set_dotenv_field`, a dotenv sibling of the TOML line rewriter:
replace the `AKKOMA_TOKEN`, `AKKOMA_REFRESH_TOKEN`, and `AKKOMA_EXPIRES_AT`
lines in place, appending any that are missing — the write happens once,
after a successful grant, so a rejected grant can never leave a
half-updated file.

## Risks / Trade-offs

- [The account password sits in `.env`] → the file is git-ignored and already
  holds equally sensitive FTP credentials; the committed `env.txt` keeps
  placeholders only. The password is never printed by the command.
- [The stored date drifts from the instance's truth] → any successful grant
  recomputes it from the response; the report treats a hand-pasted date as
  authoritative until then, which is the documented bootstrap.
- [A password-grant fallback masks a broken refresh chain] → the fallback
  message says no refresh token was stored, so the operator knows the
  renewal was a re-issue.
- [The 100-year lifetime makes this feel unnecessary] → it is the recovery
  path for revocation or rotation, and the one-command answer to "is the
  token still good?" before debugging a rejected publish.
