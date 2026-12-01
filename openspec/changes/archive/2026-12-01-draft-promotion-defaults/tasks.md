# Tasks

## 1. Draft selection for promotion

- [x] 1.1 Add `promote_from_arguments` to `src/ninjas/drafts.gleam`: empty arguments select `most_recent_draft("./drafts")`, one argument validates the slug, more report `usage: task draft.publish -- [slug]` — verified by new tests in `test/drafts_test.gleam` covering the default, the explicit slug, and the usage error
- [x] 1.2 Add the `src/promote.gleam` entrypoint printing the resolved slug on stdout (errors via `describe_error` on stderr) — verified by `gleam run -m promote` printing the latest draft's slug and by an empty drafts root printing the `NoDraftsFound` message

## 2. Promotion surface

- [x] 2.1 Make the `draft.publish` Taskfile script default to the printed slug when `CLI_ARGS` is empty, abort on empty output, and echo the resolved draft — verified by running `task draft.publish` with no arguments against a scratch drafts tree (checking that it resolves the newest draft and still refuses an existing `blog/` target)
- [x] 2.2 Update the `draft.publish` task description and the AGENTS.md usage to `[slug]` — verified by reading Taskfile.yml and AGENTS.md

## 3. Verification

- [x] 3.1 `gleam format --check src test` passes
- [x] 3.2 `gleam test` passes
- [x] 3.3 `openspec validate draft-promotion-defaults` passes
