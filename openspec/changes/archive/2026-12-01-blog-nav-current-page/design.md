# Design

## Context

The navbar is shared chrome built in `src/site.gleam`: `site_nav` renders
the six links and `masthead` threads it a single `on_home: Bool` that
adds `attribute.aria_current("page")` to the home link. Retrostrap
already styles `.rs-navbar a[aria-current=page]` with the inverted bevel
and content background — the same sunken look as a pressed button — so
the sunken Blog button needs no CSS of its own, only the marker. See
proposal.md for the motivation.

## Goals / Non-Goals

**Goals:**

- Mark the navbar's blog link as the current page on the blog index
  pages (default and translated, every page number) and on every single
  post page, so retrostrap renders it sunken there.
- Keep the marking mutually exclusive: home pages mark only the home
  link, blog pages mark only the blog link, the not-found page marks
  neither.

**Non-Goals:**

- Per-language blog link targets (the link keeps `/blog` everywhere).
- Marking any other navbar link (Nosotros, Proyectos, Libros, Juegos
  stay section anchors of the home page).
- Any CSS or cursor change; retrostrap supplies the sunken style.

## Decisions

- **Thread `on_blog: Bool` through `masthead` to `site_nav`**, mirroring
  the established `on_home` pattern: a labeled argument on the public
  `masthead` chrome, a `blog_attributes` case in `site_nav` that adds
  `attribute.aria_current("page")` beside the fixed
  `attribute.href("/blog")`. Alternatives rejected: deriving the marker
  from the page URL inside `site_nav` (the chrome never sees the URL, so
  it would need a new parameter anyway and the boolean keeps the
  call-site intent explicit), and a generic `current:` enum of navbar
  targets (over-engineered for exactly two marked links, and it would
  churn every call site for no behavioral gain).
- **Call sites pass the flag explicitly**: the post template and
  `blog_index_page` pass `on_blog: True`; the not-found page and the home
  views in `src/ninjas/home.gleam` pass `on_blog: False`. Templates and
  views are the only affected surfaces — routing, content files under
  `blog/`, and `static/` are untouched, and the blog landing redirect
  page (`blog_redirect_view`) renders no navbar at all, so it is not a
  call site.
- **No new dependency**: `attribute.aria_current` from Lustre (via
  blogatto's locked Lustre) is already in use for the home link and the
  language option rows; retrostrap's existing `[aria-current=page]`
  navbar rule is the styling hook.

## Risks / Trade-offs

- [Existing tests assert the absence of `aria-current` off the home
  page] → Update `post_template_renders_masthead_test` and the
  blog-index navbar test to assert the marker sits on the blog link
  specifically; the not-found test keeps asserting no marker renders.
- [Two flags (`on_home`, `on_blog`) could both be set True by a future
  call site] → No current page needs both; the flags stay independent
  Booleans rather than an enum, and the spec's "exactly the section the
  rendered page belongs to" wording documents the intent.
