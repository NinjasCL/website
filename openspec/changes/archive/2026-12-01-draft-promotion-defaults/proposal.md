# Proposal

## Why

`task draft.publish -- <slug>` (alias `task promote`) demands a typed slug even though the draft being finished is almost always the newest one. The preview commands already default to the most recently modified draft, so promotion is the one remaining step of the draft workflow that still requires the slug by hand.

## What Changes

- Promotion selects the most recently modified draft under `drafts/` when no slug argument is passed. The selection reuses the same rule as the preview default: the draft source's (`index.djot`) modification time decides, and a draft with no readable source falls back to its directory's time.
- The resolved default is printed by a small Gleam entrypoint so the selection logic stays in the tested `ninjas/drafts` module instead of being duplicated as Taskfile shell. The `draft.publish` script consumes it and reports which draft it picked.
- Promoting with no drafts present reports that no drafts were found instead of a usage error.

Out of scope: the promotion steps themselves (translation generation, variant verification, the move into `blog/`), the draft creation flow, the preview commands, and the production build.

## Capabilities

### New Capabilities

(None.)

### Modified Capabilities
- `draft-workflow`: the promotion requirement gains a default selection rule — with no slug argument, promotion targets the most recently modified draft, with an explicit slug still overriding it.

## Impact

- `src/ninjas/drafts.gleam`: new `promote_from_arguments` mirroring `preview_from_arguments` (empty arguments select the latest draft; one argument validates the slug).
- `src/promote.gleam`: new thin entrypoint that prints the resolved slug (errors go to stderr), consumed by the Taskfile script.
- `Taskfile.yml`: the `draft.publish` script defaults to the printed slug when `CLI_ARGS` is empty; the task description mentions the default.
- `AGENTS.md`: the `task draft.publish` usage becomes `[slug]`.
- `test/drafts_test.gleam` covers the default selection, the explicit-slug path, and the usage error.
