# Design

## Context

The home's posts section renders through `home.view` in
`src/ninjas/home.gleam`: `posts_section` filters the language's posts
(`language_posts`), then `post_list` takes a `site.shuffle` head as the
featured pick and hands the rest to the more-posts list. Blogatto's
builder hands every `config.route` view the full post list **sorted
newest first** (`sort_newest_first`, blogatto 8), so the head of the
language-filtered list is already the newest entry of that language —
the same contract the post templates document ("all posts, sorted
newest first"). See proposal.md for motivation.

## Goals / Non-Goals

**Goals:**

- Render the newest entry of the home's language as an "Entrada más
  reciente" row above the featured row, with the featured pick never
  repeating it.
- Keep the existing featured/more-posts presentation untouched; the
  latest row reuses it wholesale.

**Non-Goals:**

- No routing, feed, sitemap, blog-index, or post-page changes.
- No content (`blog/`, `drafts/`) or stylesheet changes.
- No new dependencies.

## Decisions

- **Latest = head of the newest-first language posts.** `post_list`
  matches on `language_posts(text, posts)`: `[]` keeps the empty note;
  a lone post renders only the latest row; otherwise the head is the
  latest entry and the tail is the featured pool. Alternative rejected:
  re-sorting or date-comparing in home code — blogatto already sorts
  the route input newest first, and `language_posts` preserves that
  order while filtering.
- **Distinct by construction.** The featured pick draws from the tail
  (`list.first(site.shuffle(rest))`), never from the full list, so the
  latest and featured rows cannot be the same post — no retry loops.
  `site.shuffle` on a single-element list returns it, so the two-post
  featured pick is deterministic.
- **One row renderer.** `featured_post` becomes `post_row` (same body,
  updated doc comment) serving both rows: figure with placeholder
  fallback, icon-led linked title, dated meta line, description, and
  the "Leer entrada" button.
- **A `recent_heading` label on `HomeText`.** Added right before
  `featured_heading` on the record and on all four language constants,
  following the site's machine-translation convention:
  "Entrada más reciente" / "Latest post" / "最新の記事" /
  "Postagem mais recente".
- **Heading icon:** `/icons/win95/Timedate200_32x32_4.png` — a
  date-time icon for recency, distinct from the inline calendar
  (`Timedate_32x32_4.png`) the rows' date meta already uses and from
  the featured star. The emoji-matches manifest only documents emoji
  replacements, so it is untouched — same as the "Más entradas"
  heading's `Files_32x32_4.png`.
- **Routing/content/templates unaffected.** The rows live inside the
  existing posts section; `src/ninjas/blog.gleam` route registrations
  and all templates stay as they are.

## Risks / Trade-offs

- [Risk] Existing home tests render one post and expect the featured
  row — they break by design → update their fixtures to two posts and
  scope first-occurrence assertions to a row (split on that row's
  title or URL); the spec's lone-post scenario pins the new edge.
- [Risk] "Latest" trusts blogatto's newest-first route input; a future
  blogatto bump changing that order would headline the wrong entry →
  the order is blogatto 8's documented route contract, posts bump
  `date` on revision, and the blogatto range stays pinned.
- [Trade-off] The latest row is deterministic — the same entry
  headlines until a new post ships. That is its purpose; the random
  featured row below keeps variety.
- [Trade-off] With exactly two posts the featured pick is forced (the
  only other entry). Acceptable: randomness only matters for larger
  pools.

## Migration Plan

Build-time only: rebuild the site and the four home pages regenerate.
No content or data migration; rollback is reverting the commit.

## Open Questions

- The en/ja/pt heading labels follow the site's machine-translation
  convention; the owner may revise the wording later — a label-string
  tweak only, no approach change.
