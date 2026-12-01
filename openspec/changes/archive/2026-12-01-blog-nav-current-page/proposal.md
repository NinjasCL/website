# Proposal

## Why

The navbar marks the current page with retrostrap's sunken state: a link
carrying `aria-current="page"` renders with the inverted bevel, the same
look a button has while pressed. The home link already does this — the
`masthead` chrome marks it with `on_home` — but the Blog link never does,
so inside the blog section (the index pages and every post page) the
navbar gives no sign of where the reader is. The site owner wants the
Blog button to look "hundido" (sunken) on those pages, mirroring the
Inicio button's behavior on the home pages.

## What Changes

- The navbar's Blog link carries the current-page marker
  (`aria-current="page"`) — and so renders sunken — on the blog index
  pages (the default `/blog/page/{n}/` and every language version
  `/blog/{lang}/page/{n}/`) and on every single post page, in every
  language variant.
- The Blog link keeps its plain raised look on the home pages (all
  languages) and the not-found page, where the reader is outside the
  blog section; the home link keeps its existing `on_home` marking, so
  exactly one navbar link is sunken on any page.
- The blog link's target stays `/blog` everywhere; per-language targets
  are out of scope.

## Capabilities

### New Capabilities

(none)

### Modified Capabilities

- `site-masthead`: the "Navbar links resolve from any page" requirement
  gains the blog link's current-page marking — the navbar now marks the
  home link on the home pages and the blog link on the blog index and
  post pages, each page marking exactly the section it renders.

## Impact

- `src/site.gleam`: the `masthead` chrome gains an `on_blog` flag next to
  `on_home`, threaded into `site_nav`, which adds
  `attribute.aria_current("page")` to the blog link when set — the same
  Lustre element API the home link already uses. Call sites updated:
  the post template and the blog index pages pass `on_blog: True`; the
  not-found page keeps `False`.
- `src/ninjas/home.gleam`: the home views pass `on_blog: False`.
- `test/ninjas_test.gleam`: the post-template test that asserted no
  `aria-current` off the home page now asserts the blog link carries
  the marker; new coverage for the index pages, and the not-found
  assertion that no marker renders stays.
- No routing, content files, or dependencies change; retrostrap's
  `.rs-navbar a[aria-current=page]` style already provides the sunken
  look, so `static/style.css` is untouched.
