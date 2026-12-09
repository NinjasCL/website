## MODIFIED Requirements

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
