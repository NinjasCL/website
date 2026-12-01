# Tasks

## 1. Shared publisher tag

- [x] 1.1 Add `src/ninjas/publishers.gleam` with the `publisher` frontmatter reader, `ninjas.cl` default, name normalization, destination rules, and unknown-name reporting; verified by `test/publishers_test.gleam` and `gleam test`.
- [x] 1.2 Document the tag and destination rules in `AGENTS.md`, verified by reading the Blog content and Qiita publisher sections.

## 2. Qiita eligibility

- [x] 2.1 Skip undeclared posts in catalog and latest-post selection and reject an undeclared explicit selector with `PublisherNotDeclared`; verified by generation tests in `test/qiita_test.gleam`.
- [x] 2.2 Gate publication on the same tag so a stale `qiita.toml` is not sent; verified by the shared eligibility helper and `gleam test`.
- [x] 2.3 Update the Qiita test fixtures to declare the tag and cover skipped and rejected posts, verified by `gleam test`.

## 3. Verification

- [x] 3.1 Run `gleam format src test` and confirm `gleam format --check src test` passes with no output.
- [x] 3.2 Run `gleam test` and confirm all tests pass.
- [x] 3.3 Run `openspec validate add-publisher-frontmatter-tag` and confirm the change validates.

## Workflow follow-up

- Archive the change after review; the delta specs update `publisher-frontmatter` and `qiita-publisher`.
