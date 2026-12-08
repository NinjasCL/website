# Spec Delta

## ADDED Requirements

### Requirement: The auth mode reports the stored token or issues a new one

The auth mode SHALL report a stored token whose recorded `AKKOMA_EXPIRES_AT` lies in the future — the days remaining and the date — without contacting the instance. When no token is stored or the date has passed, it SHALL issue a new one through the password grant and store the response's tokens and computed expiry in `.env`. A token whose expiry is missing or invalid SHALL be reported with a pointer at the auth-refresh mode.

#### Scenario: A recorded future expiry is reported

- **WHEN** `.env` stores an access token and an `AKKOMA_EXPIRES_AT` date in the future
- **THEN** the command reports the days remaining and that date
- **AND** it does not contact the instance

#### Scenario: A missing token is issued

- **WHEN** `.env` stores no access token and the account credentials are present
- **THEN** the command issues a new token through the password grant
- **AND** stores the new access token, refresh token, and computed expiry in `.env`
- **AND** reports the new token's remaining time

#### Scenario: An expired token is replaced

- **WHEN** the recorded `AKKOMA_EXPIRES_AT` date has passed and the account credentials are present
- **THEN** the command issues a new token through the password grant and stores it

#### Scenario: An unrecorded expiry is reported, not re-issued

- **WHEN** `.env` stores a token but `AKKOMA_EXPIRES_AT` is missing or not a valid date
- **THEN** the command reports that the expiry is not recorded and points at the auth-refresh mode

#### Scenario: Missing credentials are reported

- **WHEN** a new token is needed and `AKKOMA_USER` or `AKKOMA_PASSWORD` is missing from `.env`
- **THEN** the command names the missing value and does not contact the instance

### Requirement: The auth-refresh mode renews the stored token

The auth-refresh mode SHALL send the OAuth refresh grant to the instance using the app credentials and the refresh token stored in `.env`, and SHALL store the response's new access token, new refresh token, and the expiry date — computed from the response's `created_at` and `expires_in` — back into `.env`. When no refresh token is stored, it SHALL issue a new token through the password grant instead. A rejected grant or a missing input SHALL leave `.env` unchanged and report the failure.

#### Scenario: The refresh grant renews the stored token

- **WHEN** the auth-refresh mode runs with the app credentials and refresh token present in `.env`
- **THEN** the command grants a new access token through the refresh grant
- **AND** stores the new access token, the new refresh token, and the computed expiry date in `.env`
- **AND** reports the renewed token's remaining time

#### Scenario: The rotation is preserved

- **WHEN** the refresh grant succeeds
- **THEN** the stored refresh token is replaced by the response's refresh token, because the instance issues a new one on every renewal

#### Scenario: A missing refresh token falls back to the password grant

- **WHEN** no refresh token is stored but `AKKOMA_USER`/`AKKOMA_PASSWORD` are
- **THEN** the command issues a new token through the password grant and stores it, saying no refresh token was stored

#### Scenario: A rejected grant leaves .env unchanged

- **WHEN** the instance rejects a grant
- **THEN** the failure is reported with the HTTP status and body
- **AND** `.env` is unchanged

#### Scenario: A missing input is reported

- **WHEN** the app credentials, the account credentials needed by a fallback, or another required value is missing from `.env`
- **THEN** the command reports which value is missing and does not contact the instance

### Requirement: The target instance is configurable through AKKOMA_URL

Generation and the auth modes SHALL read the target instance from `.env`'s `AKKOMA_URL`, defaulting to the configured default instance when the key is absent or empty. A generated file SHALL record the instance in force, and publication SHALL use the instance recorded in the file it sends.

#### Scenario: The default instance applies when AKKOMA_URL is unset

- **WHEN** `.env` carries no `AKKOMA_URL`
- **THEN** generation records the default instance and the auth modes address their grants to it

#### Scenario: AKKOMA_URL retargets the publisher

- **WHEN** `.env` sets `AKKOMA_URL` to another Akkoma instance
- **THEN** generated files record that instance and the auth modes address their grants to it

#### Scenario: Publication follows the file, not the environment

- **WHEN** a stored `akkoma.toml` records an instance
- **THEN** publication sends the status to that instance regardless of the current `AKKOMA_URL`

### Requirement: The auth modes reject post-selection arguments

Both auth modes SHALL reject a post selector, `--all`, `--limit`, `--strict`, or a second mode on the same command line, reporting the error and printing usage.

#### Scenario: The auth modes take no post selection

- **WHEN** `--auth` or `--auth-refresh` is combined with a post, `--all`, `--limit`, or `--strict`
- **THEN** the command reports the error and prints usage

#### Scenario: Two modes are rejected

- **WHEN** `--auth` or `--auth-refresh` is combined with `--generate`, `--publish`, or each other
- **THEN** the command reports the error and prints usage
