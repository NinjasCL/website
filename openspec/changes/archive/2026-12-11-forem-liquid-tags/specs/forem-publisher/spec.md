## MODIFIED Requirements

### Requirement: The body is converted from the English djot source

The generated body SHALL be CommonMark converted from the English djot source, with fenced code preserved and site-root link destinations made absolute. The site's embed fences SHALL become Forem liquid tags: a `github` fence becomes `{% embed https://github.com/owner/repo %}`, a `youtube` fence becomes `{% embed https://www.youtube.com/watch?v=ID %}`, an `embed` fence becomes `{% embed url %}`, and a `ninjas` fence becomes `{% embed https://ninjas.cl/blog/en/slug/ %}`. djot attribute blocks SHALL be dropped. Local image references SHALL remain post-local image paths at generation so generation stays offline.

#### Scenario: The body is converted for Forem

- **WHEN** the English source contains djot emphasis, strong text, and fenced code with attributes
- **THEN** the generated body uses CommonMark delimiters and drops fence attributes Forem cannot render
- **AND** site-root link destinations are absolute URLs under the production site

#### Scenario: Post images stay local at generation

- **WHEN** the English body references an image stored beside the post
- **THEN** the generated body keeps that image as a post-local reference
- **AND** generation makes no network request

#### Scenario: A GitHub fence becomes a GitHub embed

- **WHEN** the English source contains a `github` fence with `owner/repo` and a description
- **THEN** the generated body carries `{% embed https://github.com/owner/repo %}`
- **AND** neither the fence nor the description remains

#### Scenario: A GitHub fence with a deeper path is trimmed

- **WHEN** a `github` fence's target carries a path below the repository, such as `owner/repo/tree/branch`
- **THEN** the liquid tag embeds the repository itself

#### Scenario: A YouTube fence becomes a watch URL

- **WHEN** the English source contains a `youtube` fence with a bare video id
- **THEN** the generated body carries `{% embed https://www.youtube.com/watch?v=ID %}`

#### Scenario: A YouTube fence with a URL keeps it

- **WHEN** a `youtube` fence carries a full URL instead of a bare id
- **THEN** the liquid tag embeds that URL unchanged

#### Scenario: An embed fence passes its URL through

- **WHEN** the English source contains an `embed` fence for an external website
- **THEN** the generated body carries `{% embed url %}`
- **AND** the fence's title, description, and image fields are dropped

#### Scenario: A ninjas fence embeds the site's post page

- **WHEN** the English source contains a `ninjas` fence for one of the site's posts
- **THEN** the generated body carries `{% embed https://ninjas.cl/blog/en/slug/ %}`

#### Scenario: A fence without a target is dropped

- **WHEN** an embed fence carries no target at all
- **THEN** nothing renders in its place

#### Scenario: Figure attributes are dropped

- **WHEN** an image carries a trailing djot attribute such as `{.post-figure}`, or a standalone `{.post-figure-caption}` marker precedes the caption text
- **THEN** the generated body keeps the image and the caption text
- **AND** neither attribute appears in the body

#### Scenario: Braces inside fenced code are preserved

- **WHEN** a fenced code block contains djot-shaped braces, such as `{.nombre = "Camilo"}` or `{#for entry <- @entries}`
- **THEN** the generated body keeps them verbatim
