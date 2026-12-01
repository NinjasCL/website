# Spec Delta

## MODIFIED Requirements

### Requirement: Promotion generates translations before publishing

Promotion SHALL validate the selected draft, generate its English, Japanese, and Brazilian Portuguese variants from the Spanish source, verify that all three files were written, and then move the complete directory into the published content root. Promotion SHALL NOT overwrite an existing published post. With no slug argument, promotion SHALL select the most recently modified draft under the drafts root, using the draft source's modification time with the directory's modification time as fallback.

#### Scenario: Promotion publishes a complete post
- **WHEN** a valid draft is promoted and translation succeeds
- **THEN** the published catalog contains the directory with Spanish, English, Japanese, and Portuguese sources and its post-local assets

#### Scenario: Translation failure leaves the draft intact
- **WHEN** translation fails or any expected translated variant is missing
- **THEN** the draft remains under the drafts root and no published directory is created

#### Scenario: Existing published slug is not overwritten
- **WHEN** a published post already uses the draft's slug
- **THEN** promotion reports an error and neither directory is changed

#### Scenario: Promotion defaults to the most recently modified draft
- **WHEN** promotion runs with no slug argument and several drafts exist
- **THEN** the promoted draft is the one whose source was most recently modified
- **AND** a draft with no readable source is ranked by its directory's modification time

#### Scenario: An empty drafts root is reported
- **WHEN** promotion runs with no slug argument and the drafts root has no drafts
- **THEN** promotion reports that no drafts were found and no draft is translated or moved
