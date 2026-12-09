# Spec Delta

## MODIFIED Requirements

### Requirement: Each external destination fixes its config rules

The system SHALL associate every supported external destination with one language, one body format, one config filename, and one source variant. Qiita SHALL be Japanese Markdown from `index-ja.djot`; dev.to SHALL be the full English article named `forem.toml` from `index-en.djot`; Medium SHALL be English Markdown from `index-en.djot`; akkoma SHALL be an English Markdown announcement from `index-en.djot` into `akkoma.toml`. The site itself SHALL require no config file.

#### Scenario: Qiita config rules

- **WHEN** a destination named `qiita` is declared
- **THEN** its config is Japanese Markdown named `qiita.toml`
- **AND** its metadata comes from `index-ja.djot`

#### Scenario: English platform config rules

- **WHEN** `dev.to` or `medium` is declared
- **THEN** its config is English content from `index-en.djot`
- **AND** dev.to names it `forem.toml` and exports the full article body

#### Scenario: Akkoma config rules

- **WHEN** a destination named `akkoma` is declared
- **THEN** its config is an English Markdown announcement named `akkoma.toml`
- **AND** its metadata comes from `index-en.djot`

#### Scenario: Site-only destination

- **WHEN** only `ninjas.cl` is declared
- **THEN** no external config file is authorized
