# forem-publisher Specification

## Purpose
Publishes the site's English posts as complete articles on a Forem instance, generating a `forem.toml` per post and sending it through the Forem API while rehosting the post's images on the instance.

## Requirements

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

### Requirement: A generated export records the article metadata

A generated file SHALL record the title, description, canonical URL of the post's English page, the cover image reference, `published = true`, the target instance, the update time in UTC RFC 3339, the source URL, and an empty remote article id.

#### Scenario: Metadata is read from the English source

- **WHEN** the English source has title, slug, date, description, and a featured image in its frontmatter
- **THEN** the generated file records those values, with the date in UTC RFC 3339 form
- **AND** its canonical and source URLs point at that post's English page

#### Scenario: A post without a featured image uses the default cover

- **WHEN** the English source declares no featured image
- **THEN** the generated file records the site's default cover image

#### Scenario: A new export is published and has no remote identity

- **WHEN** a file is generated for a post that has never been published
- **THEN** its `published` flag is true and its remote article id is empty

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

### Requirement: Tags are sanitized to the target's limits

The command SHALL derive tags from the English frontmatter, lowercasing them and keeping only ASCII letters, digits, and hyphens. Values that sanitize to nothing SHALL be dropped, duplicates removed, and at most four kept.

#### Scenario: Accents and unsupported characters are dropped

- **WHEN** a frontmatter tag contains a character outside ASCII letters, digits, and hyphens, such as `programación`
- **THEN** the character is dropped from the exported tag
- **AND** a tag that sanitizes to nothing is omitted

#### Scenario: Hyphens are preserved

- **WHEN** a frontmatter tag is `objective-c`
- **THEN** the exported tag is `objective-c`

#### Scenario: At most four tags are exported

- **WHEN** the English frontmatter declares more than four usable tags
- **THEN** the generated file keeps the first four in order

#### Scenario: Duplicates are removed

- **WHEN** two frontmatter tags sanitize to the same value
- **THEN** the generated file contains that value once

### Requirement: Publication resolves the API key and target instance

Publication SHALL read `FOREM_API_KEY` from the repository `.env` first and fall back to the process environment; a blank `.env` value SHALL be ignored. It SHALL send to the instance recorded in the file, which generation records from `.env`'s `FOREM_URL` or `https://dev.to` when unset.

#### Scenario: Token resolution prefers the environment file

- **WHEN** `.env` has a non-empty `FOREM_API_KEY` and the environment also has one
- **THEN** the value from `.env` is used
- **AND** a blank `.env` value is ignored so the environment key can be used

#### Scenario: The default instance applies when FOREM_URL is unset

- **WHEN** `.env` carries no `FOREM_URL`
- **THEN** generation records `https://dev.to` as the instance

#### Scenario: FOREM_URL retargets the publisher

- **WHEN** `.env` sets `FOREM_URL` to another Forem instance
- **THEN** generated files record that instance

#### Scenario: Publication follows the file, not the environment

- **WHEN** a stored `forem.toml` records an instance
- **THEN** publication sends the article and its images to that instance regardless of the current `FOREM_URL`

### Requirement: Publication rehosts the post's images

Publication SHALL upload every local body image and the cover to the target instance's image endpoint, replace each outgoing reference with the returned URL, and persist the replacements in `forem.toml`. External absolute URLs and SVG images SHALL be left unchanged, and a reference already pointing at a hosted URL SHALL NOT be uploaded again. Uploads SHALL be paced: after every accepted image, publication SHALL pause briefly before the next upload or the article request, and an upload answered with `HTTP 429` SHALL be retried, up to three attempts per image, with a pause before each retry. Errors other than `HTTP 429` SHALL fail immediately.

#### Scenario: A body image is uploaded and replaced

- **WHEN** the generated body references a local post image
- **THEN** publication uploads that image to the target instance
- **AND** the body sent to the instance references the returned URL
- **AND** the replacement is written back into `forem.toml`

#### Scenario: The cover is uploaded as the article image

- **WHEN** the generated file records a local cover image
- **THEN** publication uploads it and sends the returned URL as the article's main image

#### Scenario: External images are left unchanged

- **WHEN** the body references an absolute URL on another host
- **THEN** publication does not upload it and leaves the reference as-is

#### Scenario: SVG images are not uploaded

- **WHEN** a local body image is an SVG
- **THEN** publication does not upload it and leaves the reference as-is

#### Scenario: A later publication reuses hosted URLs

- **WHEN** `forem.toml` already references images by their hosted URLs
- **THEN** publication does not upload them again

#### Scenario: Uploads are spaced out

- **WHEN** a post's body or cover needs more than one image uploaded
- **THEN** publication pauses after each accepted image before uploading the
  next one or sending the article

#### Scenario: A rate-limited upload is retried

- **WHEN** an image upload is answered with `HTTP 429`
- **THEN** publication pauses and retries the same image
- **AND** a later accepted attempt stores the returned URL as usual

#### Scenario: Upload retries are bounded

- **WHEN** every attempt for one image is answered with `HTTP 429`
- **THEN** publication makes three attempts in total, pausing before each retry
- **AND** it fails without changing `forem.toml`

#### Scenario: Other upload failures do not retry

- **WHEN** an image upload fails with a status other than `HTTP 429`
- **THEN** publication fails immediately without another attempt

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
