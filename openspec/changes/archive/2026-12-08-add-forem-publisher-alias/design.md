# Design

## Alias model

`publishers.Publisher` gains an `aliases: List(String)` field; every existing
constructor passes `[]` except `dev_to`, which carries `["forem"]`. The
canonical `name` stays `dev.to` so the config filename, the Fixture/text in
tests, and the existing call sites (`publishers.dev_to.name`) keep working.

Name resolution compares normalized names through the destination, not the
raw string:

- `for_name(name)` matches the canonical name or any alias.
- `is_declared(source, name)` resolves both the requested name and each
  declared entry to the destination's canonical name, then compares those.
  This makes `is_declared(source, "dev.to")` true when the tag says `forem`,
  and the reverse, without changing the raw `declared(source)` output.
- `known` lists every accepted spelling, so `unknown(["forem"])` is empty.

The alias is presentation only: no generated file changes shape, and selection
still sorts by the normalized `last_updated_at` date. Default (no-selector)
generation and publication keep using the most recent **eligible** post;
"eligible" now means either spelling is declared.

## Alternatives

- Rename the constant to `forem` and keep `dev.to` as the alias: rejected
  because `dev.to` is the historical name already used in `publisher` tags and
  documentation, and the change would touch more code for no behavior gain.
- Special-case `forem` inside `src/forem.gleam`: rejected because the alias
  belongs to the destination rules shared by every publisher command.
