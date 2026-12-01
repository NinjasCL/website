# Proposal

## Why

Opening the draft preview server's root URL answered 404, and every preview invocation demanded a typed slug even though the draft being worked on is almost always the newest one. Both belong to the same preview flow: the server should land somewhere useful, and its default target should be the draft in progress.

## What Changes

- The preview commands (`task draft.preview`, the one-shot build, and the live server) select the most recently modified draft when no slug is passed. The draft source's modification time decides; a draft with no readable source falls back to its directory's time.
- The preview build serves a root landing route that redirects to the selected draft's default-language post page. The redirect is an HTML meta refresh with a visible fallback link, because the preview is static output behind the reload server. When the draft has no default-language source, the landing links its first available variant.
- Previewing with no drafts present reports that no drafts were found instead of a usage error.

Out of scope: the production build and its routes, the draft creation flow, promotion, and any change to the production dev server.

## Capabilities

### New Capabilities

(None.)

### Modified Capabilities
- `draft-workflow`: preview selection defaults to the most recently modified draft, and the preview build serves a landing route that redirects to it.

## Impact

- `src/ninjas/drafts.gleam`: `preview_from_arguments` accepts an empty argument list; new `most_recent_draft`; new `NoDraftsFound` and `CouldNotReadDrafts` errors.
- `src/ninjas/blog.gleam`: the preview config registers the `/` landing route.
- `src/site.gleam`: new `preview_url` constant and `preview_redirect_view`.
- `src/preview.gleam` and `src/preview_local.gleam`: the optional slug passes through.
- `Taskfile.yml` and `AGENTS.md`: the `draft.preview` usage becomes `[slug]`.
- `test/drafts_test.gleam` covers the default selection and the empty case; `test/ninjas_test.gleam` asserts the registered route.
