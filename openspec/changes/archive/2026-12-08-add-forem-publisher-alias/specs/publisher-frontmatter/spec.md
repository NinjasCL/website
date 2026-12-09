## ADDED Requirements

### Requirement: Destination aliases name the same publisher

The system SHALL accept an alias anywhere a publisher name is used. `forem`
SHALL be an alias of `dev.to`, so a post declaring either name authorizes the
same Forem destination, and both spellings SHALL resolve to the same language,
body format, config filename, and source variant.

#### Scenario: A post declares the Forem alias

- **WHEN** a post's `publisher` frontmatter names `forem`
- **THEN** it authorizes the `dev.to` destination
- **AND** `is_declared` reports `dev.to` as declared
- **AND** it does not report an unknown destination

#### Scenario: Aliases resolve to the same rules

- **WHEN** `for_name` is asked for `forem` and for `dev.to`
- **THEN** both return the same destination rules
- **AND** the config filename is `forem.toml` and the source variant is
  `index-en.djot` for both

#### Scenario: Alias matching stays case-insensitive

- **WHEN** a post declares `ForeM` and the command asks for `FOREM`
- **THEN** the destination is treated as declared

## MODIFIED Requirements

### Requirement: Each external destination fixes its config rules

The system SHALL associate every supported external destination with one language, one body format, one config filename, and one source variant. Qiita SHALL be Japanese Markdown from `index-ja.djot`; dev.to SHALL be the full English article named `forem.toml` from `index-en.djot` and SHALL answer to the alias `forem`; Medium SHALL be English Markdown from `index-en.djot`; akkoma SHALL be an English Markdown announcement from `index-en.djot` into `akkoma.toml`. The site itself SHALL require no config file.

#### Scenario: Qiita config rules

- **WHEN** a destination named `qiita` is declared
- **THEN** its config is Japanese Markdown named `qiita.toml`
- **AND** its metadata comes from `index-ja.djot`

#### Scenario: English platform config rules

- **WHEN** `dev.to`, `forem`, or `medium` is declared
- **THEN** its config is English content from `index-en.djot`
- **AND** `dev.to` and `forem` name it `forem.toml` and export the full article
  body

#### Scenario: Akkoma config rules

- **WHEN** a destination named `akkoma` is declared
- **THEN** its config is an English Markdown announcement named `akkoma.toml`
- **AND** its metadata comes from `index-en.djot`

#### Scenario: Site-only destination

- **WHEN** only `ninjas.cl` is declared
- **THEN** no external config file is authorized
