# Tasks

## 1. Labels and row renderer

- [x] 1.1 Add the `recent_heading` field to `HomeText` and all four language constants in `src/ninjas/home.gleam` ("Entrada más reciente" / "Latest post" / "最新の記事" / "Postagem mais recente"); verify with `gleam build`.
- [x] 1.2 Rename `featured_post` to `post_row` with a doc comment covering both rows and confirm `gleam build` passes.

## 2. Latest row and distinct featured pick

- [x] 2.1 Rework `post_list` in `src/ninjas/home.gleam`: empty list keeps the note, a lone post renders only the "Entrada más reciente" heading and row, and two or more posts render the latest row (list head) above the "Entrada destacada" heading, featured row (random pick from the tail), and more-posts list from the remainder; verify with `gleam build`.
- [x] 2.2 Update the one-post home-view fixtures in `test/ninjas_test.gleam` (`emojis_render_as_static_icons_test`, `featured_post_follows_about_row_test`, `featured_post_title_leads_with_the_posts_icon_test`) to render two posts and scope row assertions to each row's title or URL, and rework the random-pick expectations (`featured_post_is_a_random_pick_test`, `more_posts_list_is_trimmed_to_ten_test`, `posts_lists_lead_titles_with_their_icons_test`, `translated_home_lists_its_language_posts_test`) for the latest-row split; verify those tests pass via `gleam test`.

## 3. Behavior tests

- [x] 3.1 Add a latest-row test: with a three-post fixture the "Entrada más reciente" heading (led by `Timedate200_32x32_4.png`) precedes "Entrada destacada", the latest row shows the newest post's URL, and the featured row shows a different post's URL — asserted over several renders so the picks vary; verify with `gleam test`.
- [x] 3.2 Add a lone-post test: a single post renders the latest row and no "Entrada destacada" heading, no more-posts list, and no view-all button; verify with `gleam test`.
- [x] 3.3 Add a more-posts exclusion test: with three posts the star list shows exactly the one entry left after the latest and featured picks and never the latest one; verify with `gleam test`.
- [x] 3.4 Add a per-language heading test: each home (`es`/`en`/`ja`/`pt`) renders its own "Entrada más reciente" label with `home.view`; verify with `gleam test`.

## 4. Verification

- [x] 4.1 Run `gleam format src test` and confirm `gleam format --check src test` passes.
- [x] 4.2 Run `gleam test` and confirm the whole suite passes.
- [x] 4.3 Run `openspec validate add-home-latest-post` and confirm the change validates.

## Workflow follow-up

- Sync the change's delta specs into the main specs (`openspec sync` workflow).
- Archive the change (`openspec archive add-home-latest-post`) and verify the archived result.
