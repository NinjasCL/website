# publisher-frontmatter Specification

## Purpose
Declares where a blog post may be published and fixes the language, body format, config filename, and source variant for each external destination, so publishing tools act only on explicit author intent.

## Requirements

### Requirement: Posts are site-only unless another destination is declared

The system SHALL treat a missing, empty, or `ninjas.cl`-only `publisher` frontmatter tag as site-only. Declared names SHALL be read only from the frontmatter block and SHALL be trimmed, lowercased, and deduplicated.

#### Scenario: No publisher tag

- **WHEN** a post has no `publisher` frontmatter field
- **THEN** its declared destinations are exactly `ninjas.cl`

#### Scenario: Several destinations are declared

- **WHEN** a post declares `publisher: ninjas.cl, Qiita, DEV.TO, qiita`
- **THEN** its declared destinations are `ninjas.cl`, `qiita`, and `dev.to`

#### Scenario: A body mention is not a tag

- **WHEN** `publisher: qiita` appears only after the frontmatter block
- **THEN** the post remains site-only

### Requirement: Each external destination fixes its config rules

The system SHALL associate every supported external destination with one language, one body format, one config filename, and one source variant. Qiita SHALL be Japanese Markdown from `index-ja.djot`; dev.to and Medium SHALL be English Markdown from `index-en.djot`; akkoma SHALL be an English Markdown announcement from `index-en.djot` into `akkoma.toml`. The site itself SHALL require no config file.

#### Scenario: Qiita config rules

- **WHEN** a destination named `qiita` is declared
- **THEN** its config is Japanese Markdown named `qiita.toml`
- **AND** its metadata comes from `index-ja.djot`

#### Scenario: English platform config rules

- **WHEN** `dev.to` or `medium` is declared
- **THEN** its config is English Markdown from `index-en.djot`

#### Scenario: Akkoma config rules

- **WHEN** a destination named `akkoma` is declared
- **THEN** its config is an English Markdown announcement named `akkoma.toml`
- **AND** its metadata comes from `index-en.djot`

#### Scenario: Site-only destination

- **WHEN** only `ninjas.cl` is declared
- **THEN** no external config file is authorized
