# Design

## Context

See proposal.md. The site already renders `featured_image` as the masthead cover and the home featured row, and `tools/optimize` already renders `cover-1280x720.<ext>` derivatives; what is missing is the selection, download, attribution, and body-figure flow. blogatto serves post-adjacent files by base name, so post-local images need no routing change.

## Goals / Non-Goals

- Goals: one command that lands an attributable Commons image with every file and field that uses it; deterministic re-runs; no new dependencies.
- Non-Goals: no change to the published site's templates or routes, no image search UI, no handling of images the site already hosts.

## Decisions

- **Commons metadata via the `imageinfo` API.** One request carries the file URL, the file page, the artist, the license, and the license's own page; extmetadata supplies the attribution. Alternative: scraping the file page — rejected as brittle and heavier than the API.
- **Two derivatives from a temporary download.** The bytes land in a hidden `.featured-download.<ext>`, the existing `cover` command renders the 1280x720 crop, the new `resize` command renders the width-capped derivative, and the temporary file is deleted afterwards — the post keeps only the two files it serves.
- **The featured derivative is named with its actual size** (`featured-<W>x<H>.<ext>`, mirroring `cover-1280x720.<ext>`), because the body figure should carry the size it claims to be. The resize command reports the path it wrote, which doubles as the success signal `os:cmd` cannot give. Width is capped at 1280 — the cover's own standard — and never upscaled, so a small image keeps its own dimensions.
- **The cover stays `featured_image`'s target; the figure uses the featured derivative.** The masthead and home row want the fixed crop; the body column wants the whole image at its natural proportions, styled `.post-figure` at the column's full width.
- **Attribution in the body as a djot quote** below the image (`.post-figure-caption`), with the Commons name and the license linked — the same information `featured_image_meta` records, readable on the page. Alternative: a raw HTML block — rejected: djot renders the quote natively and the source stays editable.
- **Only the default variant carries the figure**; translated variants get it in their own words from the translation workflow. `featured_image_meta` — a single-quoted JSON string, so blogatto's frontmatter parser keeps it whole — already carries the attribution on every variant.
- **Re-running replaces.** `previous_images` recognizes the whole `featured-` family, the cover, and the legacy unnamed `featured.<ext>` of the first implementation; the run asks before replacing (an empty answer or end-of-file declines, so unattended runs never overwrite), then deletes the old files so nothing orphaned stays.

## Risks / Trade-offs

- [Commons search returns unusable results (videos, unsupported types)] → Results are filtered to supported images and one is picked; a search with no usable result reports it and writes nothing.
- [A direct non-Commons URL has unknown authorship] → The meta and caption honestly read "Desconocido"/"Desconocida" instead of guessing.
- [SVG sources] → The cover rasterizes to PNG as before; `resize` keeps the vector bytes and names the intrinsic viewBox size.
- [Network use in a build tool] → The API and the download carry timeouts and typed errors; the shell pipelines only invoke local render commands.

## Migration Plan

Purely additive: no post changes until the command runs on it. A post that already carries the first implementation's unnamed `featured.<ext>` is cleaned up by the next run.

## Open Questions

None.
