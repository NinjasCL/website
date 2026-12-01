# Proposal

## Why

Posts currently have no way to declare where they may be published: the Qiita exporter treats every Japanese variant as eligible. The owner wants an opt-in `publisher` frontmatter tag so a post is site-only by default and external destinations are chosen explicitly.

## What Changes

- Add an optional `publisher` frontmatter tag holding a comma-separated list of destinations, for example `publisher: ninjas.cl, qiita, dev.to, medium`. An absent or empty tag means `ninjas.cl` only. **BREAKING:** posts without the tag are no longer exported to Qiita by catalog or latest-post selection.
- Normalize tag values (trim, lowercase, deduplicate) and record each external destination's language, body format, config filename, and source variant.
- **BREAKING:** gate Qiita generation and publication on the tag. Catalog scans skip undeclared posts; an explicit selector for an undeclared post reports an error.
- Leave the generated `qiita.toml` schema and the Qiita API flow unchanged.

Out of scope: publishing implementations and network clients for dev.to or Medium, changes to the site's rendered pages, and changes to the draft workflow.

## Capabilities

### New Capabilities
- `publisher-frontmatter`: declares which destinations a post authorizes and the fixed rules those destinations impose on generated configs.

### Modified Capabilities
- `qiita-publisher`: post eligibility now comes from the `publisher` tag instead of the presence of a Japanese source.

## Impact

- New `src/ninjas/publishers.gleam` and `test/publishers_test.gleam`.
- `src/qiita.gleam` gains a `PublisherNotDeclared` error and eligibility checks in generation, latest selection, catalog selection, and publication.
- `test/qiita_test.gleam` fixtures declare the tag and cover skipped and rejected posts.
- `AGENTS.md` documents the tag and the new eligibility rule.
- No new dependency: blogatto already exposes frontmatter extras, and the exporter reads the flat djot frontmatter directly.
