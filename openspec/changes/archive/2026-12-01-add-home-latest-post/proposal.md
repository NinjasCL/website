# Proposal

## Why

The home page spotlights a random "Entrada destacada", so the newest
post can go unnoticed — a visitor cannot tell what was published last.
The owner wants the newest entry surfaced as "Entrada más reciente"
above the featured one, with the two never being the same post.

## What Changes

- The home's posts section gains a "Entrada más reciente" row above
  the "Entrada destacada" one, rendering the newest entry of the
  home's language posts — blogatto hands every route view the posts
  sorted newest first, so the row takes that list's head. Each
  translated home shows its own language's newest variant, linking
  that variant's URL.
- The latest row reuses the featured row's presentation: the Sobre
  nosotros-style row (figure left with the placeholder fallback, text
  right), the icon-led linked title, the dated meta line, the
  description, and the large "Leer entrada" icon button. Its heading
  leads with a date-time icon.
- The featured pick excludes the latest entry: a lone post renders
  only the latest row (no featured heading, no featured row), and
  with two or more posts the random featured pick draws from the
  entries after the latest one, so the latest and featured rows are
  never the same post.
- "Más entradas" lists up to ten random entries from the remainder
  after both the latest and the featured picks, keeping its star list
  and view-all button presentation.
- The empty catalog keeps its "Todavía no hay entradas publicadas."
  note: no latest row, no featured row.

Out of scope:

- No changes to the featured row's own layout, figure, or button; no
  blog index, feed, or post page changes; no new dependency; no
  stylesheet changes.

## Capabilities

### New Capabilities

- `site-latest-post`: the home's "Entrada más reciente" row — which
  entry it shows, where it renders above the featured row, and its
  shared presentation and edge behavior.

### Modified Capabilities

- `site-featured-post`: the random pick excludes the latest entry (the
  featured row never repeats the latest row's post), the more-posts
  remainder excludes the latest entry too, a lone post renders no
  featured row, and the Sobre nosotros row structure applies to the
  latest row as well.

## Impact

- `src/ninjas/home.gleam`: `HomeText` gains a `recent_heading` label
  per language ("Entrada más reciente" / "Latest post" / "最新の記事" /
  "Postagem mais recente"); `post_list` splits the newest-first
  language posts into the latest entry and the rest, renders the
  latest row above the featured heading, and passes the entries after
  both picks to the more-posts list; the `featured_post` renderer
  serves both rows.
- `test/ninjas_test.gleam`: the one-post fixtures that today expect a
  featured row move to two posts, and new tests cover the latest row,
  its ordering above the featured row, and the never-the-same pick.
- No dependency or content changes; blogatto's newest-first route
  posts (`config.route` views) drive "latest" with no extra API.
