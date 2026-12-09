# Spec Delta

## ADDED Requirements

### Requirement: Featured images gain an OpenGraph derivative
The image catalog SHALL render an OpenGraph derivative for every post with a featured image: `opengraph-1200x630.<ext>`, a 1200x630 center crop from the original uncropped image when it exists, and from the cover when a featured download left only size-named derivatives. The derivative SHALL be recorded in the root manifest, skipped on later runs while the recorded state matches, and shared by every language variant of its post.

#### Scenario: A raster featured image gains its derivative
- **WHEN** the catalog run processes a post whose featured image is a raster
- **THEN** the post directory contains `opengraph-1200x630.<ext>` cropped from the original image
- **AND** the root manifest records the derivative

#### Scenario: A post without an original crops its cover
- **WHEN** a post's directory holds the cover derivative and no original — the state a featured download leaves behind
- **THEN** the OpenGraph derivative is rendered from that cover

#### Scenario: An SVG featured image is rasterized
- **WHEN** a post's featured image is an SVG
- **THEN** its OpenGraph derivative is a rasterized PNG while the SVG original remains unchanged

#### Scenario: Repeat runs skip recorded derivatives
- **WHEN** the catalog run reaches a post whose OpenGraph derivative is already recorded and unchanged
- **THEN** the derivative is left unchanged and no new bytes are written

#### Scenario: A changed image is rendered again
- **WHEN** a recorded image's bytes change so its hash no longer matches the manifest
- **THEN** the OpenGraph derivative is rendered again and the manifest is updated

#### Scenario: Language variants share one derivative
- **WHEN** a post ships several language variants
- **THEN** every variant's rendered page references the same per-post derivative

### Requirement: OpenGraph derivatives regenerate on demand
The OpenGraph derivative SHALL be regenerable on demand: a post selector renders that one post's derivative, no selector renders the most recently updated published post's, and `--all` is the explicit opt-in for every post with a featured image. A selector naming no post directory SHALL be reported as not found, writing nothing.

#### Scenario: The latest post is the default target
- **WHEN** the command runs with no post selector
- **THEN** the most recently updated published post's derivative is rendered

#### Scenario: A slug regenerates one post's derivative
- **WHEN** the command runs with a bare slug
- **THEN** that post's OpenGraph derivative is rendered beside its featured image

#### Scenario: --all regenerates the whole catalog
- **WHEN** the command runs with `--all`
- **THEN** every published post with a featured image gets its derivative rendered

#### Scenario: An unknown post is rejected
- **WHEN** the post selector names no post directory
- **THEN** the command reports that no post was found and writes nothing
