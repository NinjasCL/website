## 1. Conversion

- [x] 1.1 Add `djot_to_forem_markdown` to `src/ninjas/publisher_support.gleam`: the four embed fences render as `{% embed ... %}` liquid tags, djot attribute blocks are dropped, fenced code is untouched
- [x] 1.2 Generate `forem.toml` bodies through the Forem conversion in `src/forem.gleam`

## 2. Tests

- [x] 2.1 Test each fence's liquid tag (github, youtube id, youtube URL, embed, ninjas) and that the fences and their descriptions are gone
- [x] 2.2 Test the deeper-path GitHub trim and the target-less fence drop
- [x] 2.3 Test figure attributes are dropped while the image and caption survive
- [x] 2.4 Test braces inside fenced code are preserved

## 3. Documentation and verification

- [x] 3.1 Document the liquid tags and the attribute dropping in `AGENTS.md`'s Forem publisher section
- [x] 3.2 Run `gleam format --check src test` and `gleam test`
- [x] 3.3 Validate with `openspec validate forem-liquid-tags`
