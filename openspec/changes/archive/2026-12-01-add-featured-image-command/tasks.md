# Tasks

## 1. Commons selection and metadata

- [x] 1.1 Fetch a random picture of the day, a file search, and exact image info from the Commons API with a declared user agent and timeouts — verified by the request-building tests in `test/featured_test.gleam`
- [x] 1.2 Decode `imageinfo` extmetadata into title, file page, author, license, and license URL, with markup stripped to plain text — verified by `artist_markup_strips_to_plain_text_test` and `meta_titles_read_as_the_images_own_name_test`
- [x] 1.3 Accept `--search WORDS` and `--url URL`, direct non-Commons URLs, and reject conflicting or incomplete options — verified by the `parse_command` tests

## 2. Landing the image

- [x] 2.1 Add `render_resize_bytes` and the `resize` command to `tools/optimize` — never upscales, names the derivative with its actual size, SVG keeps vector bytes — verified by `task -d tools/optimize test`
- [x] 2.2 Add the `resize` task to `tools/optimize/Taskfile.yml` — verified by `task -d tools/optimize resize -- ORIGINAL WIDTH` writing `featured-<W>x<H>.<ext>`
- [x] 2.3 Land the download in a hidden temporary file, render the cover and the featured derivative through the optimize pipeline, delete the temporary file, and report either render's failure — verified by the command-construction and output-parsing tests
- [x] 2.4 Delete the images an earlier run left behind (the `featured-` family, the cover, the legacy unnamed original) — verified by `cover_filenames_follow_the_derivative_convention_test` and the removal tests

## 3. Frontmatter and body figure

- [x] 3.1 Set `featured_image` and the single-quoted `featured_image_meta` JSON in every variant, preserving everything outside the frontmatter — verified by the `update_frontmatter` tests
- [x] 3.2 Write the figure at the top of the default variant's body and replace a previous run's figure — verified by the `insert_figure` tests
- [x] 3.3 Render the attribution quote with the file page link and the license link — verified by `figure_block_renders_the_image_and_the_quote_test` and `figure_quote_links_the_license_when_one_is_known_test`
- [x] 3.4 Style the figure with `.post-figure` and the caption with `.post-figure-caption` in `static/style.css` — verified by reading the styles

## 4. Command surface

- [x] 4.1 Add `src/featured_ffi.erl` for shell command output and the confirmation prompt's stdin line — verified by the running command
- [x] 4.2 Add the `images.featured` task (alias `f`) to `Taskfile.yml` — verified by `task images.featured`
- [x] 4.3 Target the latest draft by default, a slug or path argument, and `--blog`; ask before replacing and skip with `--force` — verified by the `parse_command` and `confirmation_answers` tests
- [x] 4.4 Document the command, the meta field, and the resize task in `AGENTS.md` — verified by reading AGENTS.md

## 5. Verification

- [x] 5.1 `gleam format src test` passes
- [x] 5.2 `gleam test` passes
- [x] 5.3 `task -d tools/optimize test` passes
