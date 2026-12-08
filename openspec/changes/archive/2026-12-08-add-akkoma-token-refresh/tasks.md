# Tasks

## 1. Command-line parsing

- [x] 1.1 Add the `Auth` and `AuthRefresh` modes to `parse_command` (`--auth`, `--auth-refresh`), rejecting either combined with `--generate`/`--publish`/each other and rejecting a post, `--all`, `--limit`, or `--strict` alongside them; generalize the mode-conflict message; verify with CLI tests in `test/akkoma_test.gleam` covering each rejection and both acceptances
- [x] 1.2 Update the module's usage text with `--auth` and `--auth-refresh` lines and dispatch both modes in `main`; verify with `gleam build`

## 2. Token status

- [x] 2.1 Implement `token_status(dotenv, now)` classifying the stored token — valid (days remaining with the date), expired, expiry unrecorded or invalid, or absent — returning the report message or the re-issue reason; verify with offline tests for every classification
- [x] 2.2 Implement the expiry formatting helper that renders a unix date as UTC RFC 3339 from a grant response's `created_at + expires_in`; verify with fixed-date tests (the epoch and 2026-01-01)

## 3. The grants

- [x] 3.1 Implement `password_grant_request` and `refresh_grant_request` building form-encoded bodies against the instance's `/oauth/token` (the client pair, the mode's own fields, percent-encoded, and `scope=write%3Astatuses` on the password grant); verify with tests asserting URLs, bodies, and encoding
- [x] 3.2 Implement the grant response decoder (`access_token`, `refresh_token`, `expires_in`, `created_at`) and the shared `send_grant` dispatching without a bearer header, success on 200, rejections carrying the HTTP status and body; verify with decode tests using a sample token response
- [x] 3.3 Implement `set_dotenv_field` and `apply_grant` rewriting `AKKOMA_TOKEN`, `AKKOMA_REFRESH_TOKEN`, and `AKKOMA_EXPIRES_AT` in place or appending missing keys, plus the `MissingAuthInput` error naming any absent input; verify with offline rewriting tests
- [x] 3.4 Wire `auth(env_path, now)` (report; re-issue through the password grant when no usable token is stored) and `auth_refresh(env_path, now)` (refresh grant with a password-grant fallback when no refresh token is stored), writing `.env` only after a successful grant; verify with offline tests against a temporary `.env` that stop before the network, then `gleam test`

## 4. Tasks, environment, documentation

- [x] 4.1 Add `akkoma.auth` (alias `aa`) and `akkoma.auth.refresh` (alias `ar`) to `Taskfile.yml` running `gleam run -m akkoma -- --auth` and `-- --auth-refresh`; verify `task akkoma.auth` prints the missing-credentials report on the current `.env`
- [x] 4.2 Add `AKKOMA_USER`, `AKKOMA_PASSWORD`, and `AKKOMA_EXPIRES_AT` to `env.txt` beside `AKKOMA_REFRESH_TOKEN`, documenting the two tasks as the primary token flow and the curl as the manual fallback; add the empty keys to the local `.env`; verify the committed template stays placeholder-only
- [x] 4.3 Document both modes in AGENTS.md — the `gleam run -m akkoma -- --auth` and `-- --auth-refresh` forms, the two task lines with their aliases, and the Akkoma publisher section covering the report, the re-issue, the renewal fallback, and the rotation note; verify the documented commands match the implementation

## 5. Verification

- [x] 5.1 Run `gleam format src test` and confirm `gleam format --check src test` passes
- [x] 5.2 Run `gleam test` and confirm the full suite passes
- [x] 5.3 Run `openspec validate add-akkoma-token-refresh` and confirm it validates

## 6. Configurable target instance

- [x] 6.1 Add `instance_from(dotenv)` reading `AKKOMA_URL` (trimmed, trailing slash dropped, defaulting to the current instance) and thread the instance through generation so every `akkoma.toml` records the one in force; verify with tests for the default, an override, and a trailing slash
- [x] 6.2 Point the password and refresh grant requests at the instance from `.env` instead of the module constant; verify with tests asserting both grant URLs follow `AKKOMA_URL` and existing generation tests keep passing
- [x] 6.3 Document `AKKOMA_URL` in `env.txt`, the local `.env`, and AGENTS.md (default genserver.social; generated files record the instance in force so publication always targets the file's own); verify the documented keys match the implementation
- [x] 6.4 Run `gleam format src test`, `gleam test`, and `openspec validate add-akkoma-token-refresh` and confirm all three pass
