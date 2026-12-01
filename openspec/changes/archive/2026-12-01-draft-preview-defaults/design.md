# Design

## Context

See proposal.md — the preview server's root 404s and every preview invocation demanded a slug. The preview build is a blogatto config (`src/ninjas/blog.gleam`'s `preview`) that renders exactly one post source with the site's own views; blogatto's route system renders views into static output, so the route layer cannot answer an HTTP-level redirect.

## Goals / Non-Goals

- Goals: make `task draft.preview` with no argument preview the newest draft, and give the preview server a working landing URL.
- Non-Goals: no draft listing page, no change to production routes or the published site, no new HTTP behaviors beyond the static landing page.

## Decisions

- **Selection by source mtime, directory mtime as fallback.** `most_recent_draft` ranks drafts by `index.djot`'s modification time so editing a draft moves it to the top; a draft holding only assets falls back to its directory's time. Alternatives: sorting by name (carries no recency) or by frontmatter date (authors bump dates arbitrarily).
- **HTML meta-refresh landing, not an HTTP redirect.** The preview is static output behind the reload server, so the landing page redirects with `<meta http-equiv="Refresh">` plus a visible link; a browser that ignores the refresh still lands on the draft.
- **The landing prefers the default-language variant** and falls back to the first variant when a draft has no Spanish source, mirroring how the post page groups variants.
- **Errors typed in the drafts module** (`NoDraftsFound`, `CouldNotReadDrafts`) so the one-shot build and the live server report the same message through the existing `describe_error`.

## Risks / Trade-offs

- [Mtime lies if a draft is touched without editing] → The default is a convenience; an explicit slug always overrides it.
- [Meta refresh is a client-side redirect] → It carries a visible fallback link, so the root URL is useful either way.

## Migration Plan

Purely additive preview behavior: no content or data files change. Rollback is reverting the commit.

## Open Questions

None.
