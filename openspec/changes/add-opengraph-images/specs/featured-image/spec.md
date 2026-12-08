# Spec Delta

## RENAMED Requirements

- FROM: `### Requirement: The image lands as two size-named derivatives`
- TO: `### Requirement: The image lands as size-named derivatives`

## MODIFIED Requirements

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
