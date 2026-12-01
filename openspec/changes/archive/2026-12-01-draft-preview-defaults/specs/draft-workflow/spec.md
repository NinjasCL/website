# Spec Delta

## MODIFIED Requirements

### Requirement: A single draft can be previewed in isolation

A preview command SHALL render only the selected draft using the site's post template, code components, embed components, and static assets, writing the result to a dedicated git-ignored preview directory outside the production output. With no slug argument, the preview SHALL select the most recently modified draft under the drafts root. The preview build SHALL serve a root landing route that redirects to the selected draft's post page.

#### Scenario: Draft preview uses the site's post page
- **WHEN** a draft containing a Spanish source is previewed
- **THEN** the preview output contains that draft's post page with the site's masthead, article layout, highlights, and styles

#### Scenario: No published pages are added to the preview
- **WHEN** the published catalog contains many posts and one draft is previewed
- **THEN** the preview output contains no home page, blog index, feed, sitemap, or published post page from the catalog

#### Scenario: Preview output stays out of version control
- **WHEN** the preview command runs
- **THEN** its output directory is git-ignored and the production output directory is unchanged

#### Scenario: Preview defaults to the most recently modified draft
- **WHEN** the preview command runs with no slug argument and several drafts exist
- **THEN** the rendered draft is the one whose source was most recently modified
- **AND** a draft with no readable source is ranked by its directory's modification time

#### Scenario: An empty drafts root is reported
- **WHEN** the preview command runs with no slug argument and the drafts root has no drafts
- **THEN** the command reports that no drafts were found and builds nothing

#### Scenario: The preview root redirects to the draft
- **WHEN** the preview server's root URL is opened after a successful preview build
- **THEN** it redirects to the selected draft's default-language post page instead of answering 404

#### Scenario: A draft without a default variant still lands somewhere
- **WHEN** the selected draft has no default-language source
- **THEN** the landing route redirects to its first available variant
