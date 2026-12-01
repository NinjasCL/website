# Design

## Context

Blogatto collects unknown frontmatter keys into `post.extras`, but the Qiita command is a standalone CLI that reads djot sources directly and has no access to blogatto's parsed post list. The existing exporter already writes a TOML config from the Japanese variant and keeps generation separate from publication. See `proposal.md` for why eligibility must move from "has a Japanese source" to "declares the destination".

## Goals / Non-Goals

**Goals:**
- One shared reader for the `publisher` tag that both the site build and publishing commands can use.
- Keep each destination's language, format, config filename, and source variant in one place.
- Preserve the generated `qiita.toml` schema and the create/update publication flow.

**Non-Goals:**
- Network clients or generated configs for dev.to and Medium.
- Rendering the tag into site pages or changing post routing.
- Translating the tag: every variant of a post repeats it like `slug`.

## Decisions

1. **Read the flat djot frontmatter instead of adding a blogatto dependency.**
   The tag is a simple `key: value` line, and the Qiita CLI already has a frontmatter reader. A shared helper in `src/ninjas/publishers.gleam` parses it from a source string; no YAML library and no blogatto API are needed. Rejected: threading `post.extras` through a build-time route, which would not help the standalone CLI.

2. **Represent destinations as immutable records with fixed rules.**
   Qiita, dev.to, and Medium each carry `language`, `format`, `config_file`, and `source_file`. This keeps the owner's "Qiita is always Japanese Markdown" rule as data rather than scattered conditionals. The site itself has no record because it needs no config file. Rejected: a plain string list alone, which leaves each consumer to hard-code its own rules.

3. **Default to `ninjas.cl` and skip undeclared posts in catalog scans.**
   Untagged posts stay valid and site-only. `--all` and the latest-post default silently skip them so a large catalog does not need a mass edit; an explicit selector fails with `PublisherNotDeclared` so a mistaken request is visible. Rejected: treating a missing tag as an error, which would break every existing post on upgrade.

4. **Gate publication with the same tag.**
   Removing a destination from the frontmatter also stops an older generated file from being sent. This makes the tag the single source of truth for authorization.

## Risks / Trade-offs

- **No post currently declares the tag** → catalog generation now writes no files until an owner adds `publisher: ninjas.cl, qiita` to the intended posts; documented in `AGENTS.md`.
- **Tag drift across language variants** → the reader only sees the source it is given; Qiita reads `index-ja.djot`, so authors must repeat the tag there. Mitigation: site conventions already require variants to repeat shared frontmatter such as `slug`.
- **Unknown destination names** → `unknown/1` exposes them for validation, but generation does not reject them yet; only destinations with a config implementation should be declared.

## Migration Plan

Add `publisher: ninjas.cl, qiita` to the frontmatter of each post intended for Qiita, including its Japanese variant. Posts left untouched keep publishing to ninjas.cl only. Rollback is a revert of the eligibility checks; generated TOML files are unchanged.

## Open Questions

None.
