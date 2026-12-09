# Proposal

## Why

The Forem publisher shipped with `dev.to` as its only frontmatter name, but the
publishing software and its instance are distinct: a post that targets another
Forem instance, or an author who thinks in terms of Forem rather than dev.to,
should be able to write `forem` in the `publisher` tag. Accepting both names
keeps the tag honest without making authors pick a vendor-specific spelling.

## What Changes

- `publisher` frontmatter SHALL accept `forem` as an alias of `dev.to`. Either
  name authorizes the same Forem destination, config file, and source variant.
- `publishers.known/1` (the names `unknown/1` accepts) SHALL include `forem`,
  and `publishers.for_name/1` SHALL resolve either spelling to the same
  `dev.to` destination rules.
- The Forem command's publisher-declaration checks (generation and publication)
  SHALL match either name.
- With no selector, generation and publication SHALL default to the most
  recently updated post that declares either name; the alias does not change
  which post is "most recent".
- AGENTS.md and the spec scenarios SHALL use "names `dev.to` or `forem`" in
  place of "names `dev.to`".

Out of scope: renaming the `dev_to` constant, the `forem.toml` filename, or the
`FOREM_API_KEY`/`FOREM_URL` variable names; adding aliases to other
destinations; changing which language or source variant is exported.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `publisher-frontmatter`: destination names gain aliases, starting with
  `forem` for `dev.to`, and both spellings must resolve to the same rules and
  be accepted by the known-name check.
- `forem-publisher`: eligibility and the default (no-selector) selection accept
  `dev.to` or `forem`.

## Impact

- `src/ninjas/publishers.gleam` (`Publisher` gains an alias list, `for_name`,
  `is_declared`, `known`).
- `src/forem.gleam` uses the alias-aware declaration check unchanged at its
  call sites.
- `test/publishers_test.gleam` and `test/forem_test.gleam` gain alias cases.
- `AGENTS.md` documentation of the `publisher` tag and the Forem section.
- No new dependencies; no change to generated file shape.
