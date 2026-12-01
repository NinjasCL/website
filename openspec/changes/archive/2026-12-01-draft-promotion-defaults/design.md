# Design

## Context

See proposal.md — promotion demands a typed slug while every other draft command (preview, featured image) already defaults to the newest draft. `task draft.publish` is a Taskfile shell script because it orchestrates `task translate` (an `opencode run` invocation) and the final `mv`; it cannot become a thin `gleam run` wrapper. Meanwhile `ninjas/drafts` already owns the tested selection rule (`most_recent_draft`: source mtime preferred, directory mtime fallback) that the preview commands use.

## Goals / Non-Goals

- Goals: `task promote` with no argument targets the most recently modified draft, selected by the same tested rule the preview default uses, reported to the user.
- Non-Goals: no change to the promotion steps (translate, verify variants, move), no draft listing command, no new flags, no change to preview or featured-image selection.

## Decisions

- **Selection stays in `ninjas/drafts`, exposed through a new thin entrypoint.** A `promote_from_arguments` function mirrors `preview_from_arguments` (`[] -> most_recent_draft`, `[slug] -> validate_slug`, more -> usage error), and `src/promote.gleam` prints the resolved slug on stdout with errors on stderr. The Taskfile script captures stdout only; `gleam` build chatter goes to stderr, and an empty stdout (the error path) aborts before anything is translated. Alternative considered: duplicating the mtime ranking in Taskfile shell (`stat` plus `sort`) — rejected because it would fork the one selection rule three commands now share, untested, with `stat` portability shims (BSD vs GNU).
- **Gleam resolves only the default; the shell keeps explicit slugs.** When `CLI_ARGS` is non-empty the script skips Gleam entirely and keeps its existing lowercase-slug case validation, which also re-checks the slug coming back from Gleam as defense in depth.
- **Errors reuse the drafts module's `describe_error`.** No drafts (`NoDraftsFound`), a bad slug (`InvalidSlug`), and extra arguments report the same messages the preview commands already print; `task draft.publish -- [slug]` becomes the usage text.
- **The script echoes which draft it resolved** so a default promotion is auditable before the expensive translation step runs.

## Risks / Trade-offs

- [Mtime lies if a draft is touched without editing] → The default is a convenience; an explicit slug always overrides it.
- [A draft without a readable source can be selected] → It matches the preview default's ranking, and the script's existing `index.djot is missing` check stops the promotion with a clear message.
- [`gleam run` adds a startup step to a default promotion] → Negligible next to the `opencode` translation it precedes, and the build is cached.

## Migration Plan

Purely additive: with an explicit slug the script behaves exactly as before. Rollback is reverting the commit.

## Open Questions

None.
