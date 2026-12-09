# featured-image Specification

## Purpose

Defines how a post's featured image is chosen, downloaded, rendered as post-local size-named derivatives, recorded in frontmatter, and attributed on the page, so every cover the site shows carries honest, linked attribution.

## Requirements

### Requirement: The command selects one attributable image

The featured-image command SHALL select exactly one image: a random Wikimedia Commons picture of the day by default, a Commons file search with `--search WORDS`, or one exact image with `--url URL`. A Commons file page or upload URL SHALL have its title, file page, author, and license read from the Commons API; any other image URL SHALL be accepted directly with its author and license marked unknown. Every failure SHALL report a distinct error and write nothing.

#### Scenario: A random picture of the day is selected by default
- **WHEN** the command runs with no selection flags
- **THEN** one Commons picture of the day is chosen and its metadata is read from the Commons API

#### Scenario: A search picks one supported result
- **WHEN** the command runs with `--search WORDS` and the search returns several files
- **THEN** one supported image is chosen and unsupported results are ignored

#### Scenario: A Commons URL records its attribution
- **WHEN** the command runs with the URL of a Commons file page or upload
- **THEN** the image is downloaded and its title, file page, author, and license are recorded from the Commons API

#### Scenario: A non-Commons URL marks unknowns
- **WHEN** the command runs with a direct image URL from another host
- **THEN** the image is downloaded with author and license marked unknown

#### Scenario: No usable search result is reported
- **WHEN** a search returns no supported image
- **THEN** the command reports that no usable image was found and writes nothing

### Requirement: The image lands as size-named derivatives
The selected image SHALL land in the target post directory as three derivatives rendered by the repository's own image pipeline: the cover `cover-1280x720.<ext>` — a 1280x720 center crop — the featured `featured-<W>x<H>.<ext>`, capped at 1280 pixels wide, never upscaled, and named with the size it actually is, and the OpenGraph `opengraph-1200x630.<ext>` — a 1200x630 center crop from the original image. No intermediate download file SHALL be left behind in the post directory.

#### Scenario: A wide raster image lands capped and cropped
- **WHEN** the selected image is wider than 1280 pixels
- **THEN** the post directory contains `featured-1280x<H>.<ext>` resized to 1280 pixels wide, `cover-1280x720.<ext>`, and `opengraph-1200x630.<ext>`

#### Scenario: A narrow image is never upscaled
- **WHEN** the selected image is narrower than the cap
- **THEN** the featured derivative keeps the image's own dimensions and its name carries those dimensions

#### Scenario: An SVG keeps its vector bytes
- **WHEN** the selected image is an SVG
- **THEN** the featured derivative stays vector and its name carries the intrinsic size
- **AND** the cover and the OpenGraph derivative are rasterized PNGs

### Requirement: The target post is selected by slug, path, or recency

The command SHALL write into one post directory: the most recently modified draft by default, a slug or directory path argument for any other post, and the published catalog instead of the drafts root with `--blog`. A post argument that names no directory SHALL be reported as not found, writing nothing.

#### Scenario: The latest draft is the default target
- **WHEN** the command runs with no post argument
- **THEN** the most recently modified draft receives the image

#### Scenario: A slug selects a published post with --blog
- **WHEN** the command runs with a bare slug and `--blog`
- **THEN** the published post with that slug is the target

#### Scenario: An unknown post is rejected
- **WHEN** the post argument names no directory
- **THEN** the command reports that no post directory was found and writes nothing

### Requirement: Frontmatter records the cover and the attribution

Every djot variant of the target post SHALL carry `featured_image` pointing at the cover derivative and `featured_image_meta` holding one JSON string with the image's title, its file page, the author, the license, and the license's own URL when known; an unknown author or license SHALL be recorded as unknown rather than omitted. Everything outside the frontmatter block of each variant SHALL keep its bytes.

#### Scenario: Every variant is updated
- **WHEN** the command succeeds on a post with four language variants
- **THEN** each variant's frontmatter carries the cover as `featured_image` and the attribution as `featured_image_meta`

#### Scenario: An existing field is replaced
- **WHEN** a variant already carries a `featured_image` from an earlier run
- **THEN** the new cover replaces the old value and no duplicate field is left

### Requirement: The default variant's body opens with the attributed figure

The default-language variant's body SHALL open with the featured derivative as a block image at the post column's full width, followed by the attribution as a quoted caption naming the image, its author, its license, and linking the image's file page. A figure an earlier run left at the top of the body SHALL be replaced, an unrelated opening image SHALL be kept below the new figure, and the rest of the body SHALL keep its bytes.

#### Scenario: A fresh body receives the figure
- **WHEN** the command succeeds on a draft whose body starts with prose
- **THEN** the body opens with the figure image and the attribution caption, followed by the original prose

#### Scenario: An earlier figure is replaced
- **WHEN** the body already opens with the figure of a previous run
- **THEN** the new figure replaces the old one and the prose after it is unchanged

#### Scenario: An unrelated opening image is kept
- **WHEN** the body opens with an image that is not the post's featured or cover asset
- **THEN** the figure is inserted above it and the image stays in the body

### Requirement: Re-running replaces the previous images after asking
Images an earlier run left in the post directory — the cover, the OpenGraph derivative, any size-named featured derivative, and the legacy unnamed original — SHALL be deleted by a new successful run. A run SHALL ask before replacing them, with an empty answer or end-of-file declining, unless `--force` is given. When no previous image exists, the run SHALL proceed without asking.

#### Scenario: The prompt declines to overwrite
- **WHEN** a previous run's images exist and the prompt is answered with anything but an affirmative
- **THEN** the run stops, reporting that the existing images are kept, and writes nothing

#### Scenario: --force replaces without asking
- **WHEN** `--force` is given and previous images exist
- **THEN** the run replaces them without prompting

#### Scenario: A first run does not ask
- **WHEN** the post directory has no previous images
- **THEN** the run proceeds without prompting
