# Tasks

## 1. Navbar blog current-page marker

- [x] 1.1 Add the `on_blog` labeled argument to `masthead` in `src/site.gleam`, thread it into `site_nav`, and render the blog link with `attribute.aria_current("page")` beside its fixed `href="/blog"` when the flag is set.
- [x] 1.2 Pass `on_blog: True` from the blog-section templates — the post template and `blog_index_page` — and `on_blog: False` from the not-found view and the home views in `src/ninjas/home.gleam`, and verify the site still compiles with `gleam test`.

## 2. Current-page marking tests

- [x] 2.1 Update `post_template_renders_masthead_test` — its no-marker assertion predates the blog marking — to assert the blog link carries `aria-current="page"` and the home link does not, and verify with `gleam test`.
- [x] 2.2 Add a test asserting the blog link is marked and the home link is not on the default and a translated blog index page, and that the home view leaves the blog link unmarked while the not-found page keeps no marker at all, and verify with `gleam test`.

## 3. Verification

- [x] 3.1 Run `gleam format src test` and `gleam format --check src test` so formatting stays green in CI.
- [x] 3.2 Run `gleam test` and confirm the whole suite passes.
- [x] 3.3 Run `openspec validate 2026-12-01-blog-nav-current-page` and confirm the change artifacts are valid.

## Workflow follow-up

- Sync the delta spec into main specs.
- Archive the change after verification.
