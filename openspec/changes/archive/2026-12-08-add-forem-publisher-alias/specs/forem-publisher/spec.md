## MODIFIED Requirements

### Requirement: Generate a Forem export from an English post

The command SHALL write a `forem.toml` beside the selected post's English source, but only for posts whose `publisher` frontmatter names `dev.to` or its alias `forem`. With no selector it SHALL use the most recently updated eligible post. A selector MAY be a post slug, a post directory, or a path to the English source, and `--all` SHALL export every eligible post. Generation SHALL NOT make any network request.

#### Scenario: Default generation selects the latest English post

- **WHEN** the command runs with no selector and no mode flag
- **THEN** it writes one `forem.toml` for the most recently updated English post
  that declares `dev.to` or `forem`
- **AND** it does not contact the instance

#### Scenario: One post is selected explicitly

- **WHEN** a slug, post path, or English source path is supplied
- **THEN** that post's `forem.toml` is written and no other post is touched

#### Scenario: The whole catalog is selected

- **WHEN** `--all` is supplied without a selector
- **THEN** a `forem.toml` is written for every post with an English source that
  declares `dev.to` or `forem`
- **AND** posts without an English source or without the declaration are skipped

#### Scenario: The Forem alias authorizes generation

- **WHEN** a post's `publisher` frontmatter names `forem` instead of `dev.to`
- **THEN** generation writes its `forem.toml` exactly as if `dev.to` were named

#### Scenario: An undeclared post is selected explicitly

- **WHEN** a selected post has an English source but names neither `dev.to` nor
  `forem` in its `publisher` frontmatter
- **THEN** the command reports that the publisher is not declared
- **AND** no `forem.toml` is written

#### Scenario: Unknown or conflicting arguments are rejected

- **WHEN** `--all` is combined with a selector, two selectors are given, or an unknown option is used
- **THEN** the command reports the error and prints usage without writing any file

### Requirement: Publication creates or updates the article

Publication SHALL use an already-generated file without regenerating it and SHALL only send files whose post still declares `dev.to` or `forem`. With no selector it SHALL use the most recently updated eligible post, matching generation. A file with no article id SHALL create a new article; a file with an id SHALL update that article. The id returned on creation SHALL be stored back in the file.

#### Scenario: First publication creates an article

- **WHEN** a generated file has no article id and a valid key is available
- **THEN** the command creates a new article and writes the returned id into the file

#### Scenario: Later publication updates the same article

- **WHEN** a generated file already has an article id
- **THEN** the command updates that article and leaves the stored id unchanged

#### Scenario: Default publication selects the latest eligible post

- **WHEN** `--publish` runs with no selector or `--all`
- **THEN** it publishes the most recently updated post that declares `dev.to` or
  `forem`

#### Scenario: Publication never regenerates

- **WHEN** `--publish` runs for a post whose djot source has changed since generation
- **THEN** the stored `forem.toml` body is sent as-is

#### Scenario: A stale export is not published

- **WHEN** a post's `publisher` frontmatter no longer names `dev.to` or `forem`
  but an older `forem.toml` remains
- **THEN** the file is not sent to the instance

#### Scenario: Missing key or rejected request is reported

- **WHEN** no API key is available or the instance rejects the request
- **THEN** the command reports the failure and does not store an article id
