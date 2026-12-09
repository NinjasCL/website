# Tasks

## 1. Alias support in the publisher registry

- [x] 1.1 Add an `aliases` list to `publishers.Publisher`, give `dev_to` the alias `forem`, and leave the other destinations alias-free.
- [x] 1.2 Teach `for_name` to match the canonical name or any alias, and add `forem` to the accepted names used by `unknown`.
- [x] 1.3 Make `is_declared` compare destinations rather than raw strings, so declaring either `dev.to` or `forem` authorizes the same destination in both directions.
- [x] 1.4 Add tests for alias resolution, alias authorization in both directions, case-insensitive matching, and `unknown` accepting `forem`; verify `gleam test` passes.

## 2. Forem command and documentation

- [x] 2.1 Verify the Forem command's generation and publication checks accept `forem` via the shared `is_declared`, and add Forem tests for a `publisher: ninjas.cl, forem` post (generation, default latest selection, and publication) .
- [x] 2.2 Update `AGENTS.md` so the Forem and `publisher` tag sections state that either `dev.to` or `forem` authorizes the destination.

## 3. Verification

- [x] 3.1 Run `gleam format src test`, then verify `gleam format --check src test` and `gleam test` pass together.
- [x] 3.2 Generate an export from a post declaring `publisher: ninjas.cl, forem` with no selector, confirm it writes the most recent post's `forem.toml`, then restore the source.
- [x] 3.3 Run `openspec validate add-forem-publisher-alias` and verify the change validates.

## Workflow follow-up

- Archive the change with `openspec archive add-forem-publisher-alias` once implementation and verification are complete.
