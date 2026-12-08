# akkoma-publisher Specification

## Purpose

Announces the site's English posts on the owner's Akkoma account by
generating a per-post `akkoma.toml` and later publishing it as a public
Markdown status through the instance's Mastodon-compatible API, keeping
generation and publication independent.

## Requirements

### Requirement: Generate an Akkoma export from an English post

The command SHALL write an `akkoma.toml` beside the selected post's English source, but only for posts whose `publisher` frontmatter names `akkoma`. With no selector it SHALL use the most recently updated eligible post. A selector MAY be a post slug, a post directory, or a path to the English source, and `--all` SHALL export every eligible post. Generation SHALL NOT make any network request.

#### Scenario: Default generation selects the latest English post

- **WHEN** the command runs with no selector and no mode flag
- **THEN** it writes one `akkoma.toml` for the most recently updated English post that declares `akkoma`
- **AND** it does not contact the instance

#### Scenario: One post is selected explicitly

- **WHEN** a slug, post path, or English source path is supplied
- **THEN** that post's `akkoma.toml` is written and no other post is touched

#### Scenario: The whole catalog is selected

- **WHEN** `--all` is supplied without a selector
- **THEN** an `akkoma.toml` is written for every post with an English source that declares `akkoma`
- **AND** posts without an English source or without the declaration are skipped

#### Scenario: An undeclared post is selected explicitly

- **WHEN** a selected post has an English source but does not declare `akkoma` in its `publisher` frontmatter
- **THEN** the command reports that the publisher is not declared
- **AND** no `akkoma.toml` is written

#### Scenario: Unknown or conflicting arguments are rejected

- **WHEN** `--all` is combined with a selector, two selectors are given, or an unknown option is used
- **THEN** the command reports the error and prints usage without writing any file

### Requirement: The announcement is composed from the English source

The status text SHALL be composed from the English source's frontmatter as a bold title, the description, a link to the post's English page, and one line of hashtags derived from the tags. It SHALL fit within the instance character limit, which SHALL default to 5000 — the Akkoma default — and MAY be overridden per invocation with `--limit`. An announcement over the limit SHALL be truncated by default or refused when `--strict` is given.

#### Scenario: The announcement is composed for Akkoma

- **WHEN** the English source has a title, description, slug, and tags
- **THEN** the status text begins with the title in Markdown strong text
- **AND** it contains the description and a link to `https://ninjas.cl/blog/en/<slug>/`
- **AND** each tag appears as a hashtag on its own line

#### Scenario: Tags become safe hashtags

- **WHEN** a frontmatter tag contains characters outside lowercase letters, digits, and underscores, such as `objective-c`
- **THEN** those characters are dropped from the hashtag, producing `#objectivec`
- **AND** a tag that sanitizes to nothing is skipped

#### Scenario: The default limit allows longer announcements

- **WHEN** the composed announcement is longer than the target instance's own 750-character cap but within the 5000 default
- **THEN** generation writes it unchanged

#### Scenario: An over-limit announcement is truncated by default

- **WHEN** the composed announcement exceeds the effective limit
- **THEN** the status text is cut to exactly the limit, with an ellipsis marking the cut
- **AND** generation writes the file

#### Scenario: A strict run refuses instead of truncating

- **WHEN** `--strict` is given and the composed announcement exceeds the effective limit
- **THEN** generation fails with an error naming the post, the composed length, and the limit
- **AND** no `akkoma.toml` is written

#### Scenario: The instance limit parameter overrides the default

- **WHEN** `--limit 750` is given and the composed announcement exceeds 750 characters
- **THEN** the effective limit is 750

#### Scenario: An invalid instance limit is rejected

- **WHEN** `--limit` is given without a value, with a non-numeric value, with a number below one, or twice
- **THEN** the command reports the error and prints usage without writing any file

### Requirement: A generated export carries request and tracking fields

A generated file SHALL record the request fields and the export's origin: the target instance, language `en`, visibility `public`, content type `text/markdown`, the source URL, the update time in UTC RFC 3339, and an empty Akkoma status id.

#### Scenario: Metadata is read from the English source

- **WHEN** the English source has title, slug, date, and tags in its frontmatter
- **THEN** the generated file records those values, with the date in UTC RFC 3339 form
- **AND** its source URL points at that post's English page

#### Scenario: A new export has no remote identity

- **WHEN** a file is generated for a post that has never been published
- **THEN** its Akkoma status id is empty

### Requirement: Publication sends an existing export to Akkoma

Publication SHALL read a token from the repository's `.env` file first and fall back to the process environment. It SHALL use an already-generated `akkoma.toml` without regenerating it, and SHALL only send files for posts whose `publisher` frontmatter still names `akkoma`. A file with no status id SHALL create a new public status on the configured instance; a file with a status id SHALL edit that status. The id returned by the instance SHALL be stored back in the file on first publication.

#### Scenario: Token resolution prefers the environment file

- **WHEN** `.env` has a non-empty `AKKOMA_TOKEN` and the environment also has one
- **THEN** the value from `.env` is used
- **AND** a blank `.env` value is ignored so the environment token can be used

#### Scenario: First publication creates a status

- **WHEN** a generated file has an empty status id and a valid token is available
- **THEN** the command creates a new public status on the configured instance and writes the returned id into the file

#### Scenario: Later publication edits the same status

- **WHEN** a generated file already has a status id
- **THEN** the command edits that status and leaves the stored id unchanged

#### Scenario: Publication never regenerates

- **WHEN** `--publish` runs for a post whose djot source has changed since generation
- **THEN** the stored `akkoma.toml` status text is sent as-is

#### Scenario: A stale export is not published

- **WHEN** a post's `publisher` frontmatter no longer names `akkoma` but an older `akkoma.toml` remains
- **THEN** the file is not sent to the instance

#### Scenario: Missing token or rejected request is reported

- **WHEN** no token is available or the instance rejects the request
- **THEN** the command reports the failure and does not store a status id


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
