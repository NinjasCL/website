# Tasks

## 1. Draft selection

- [x] 1.1 Add `most_recent_draft` ranking drafts by source mtime with directory mtime fallback, with `NoDraftsFound` and `CouldNotReadDrafts` errors — verified by `draft_preview_defaults_to_the_latest_draft_test` and `draft_preview_without_arguments_reports_missing_drafts_test` in `test/drafts_test.gleam`
- [x] 1.2 Make `preview_from_arguments` accept an empty argument list and select the latest draft, keeping the explicit-slug path unchanged — verified by `gleam test`
- [x] 1.3 Report an empty drafts root instead of a usage error — verified by `draft_preview_without_arguments_reports_missing_drafts_test`

## 2. Preview landing

- [x] 2.1 Add the `/` landing route to the preview build in `src/ninjas/blog.gleam` — verified by `draft_preview_blog_config_test` asserting the registered route
- [x] 2.2 Add `preview_redirect_view` to `src/site.gleam`: meta refresh to the default-language post, falling back to the first variant — verified by `gleam test`

## 3. Surfaces and docs

- [x] 3.1 Pass the optional slug through `src/preview.gleam` and `src/preview_local.gleam` — verified by running the preview commands
- [x] 3.2 Update the `draft.preview` task description and the AGENTS.md usage to `[slug]` — verified by reading Taskfile.yml and AGENTS.md

## 4. Verification

- [x] 4.1 `gleam format src test` passes
- [x] 4.2 `gleam test` passes
