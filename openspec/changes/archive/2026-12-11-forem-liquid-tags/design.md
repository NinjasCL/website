## Context

`support.djot_to_markdown` converts djot into the Markdown Qiita accepts and
keeps every fenced block byte-for-byte apart from its info string. Forem is
different: its editor accepts liquid tags, and dev.to's editor guide
documents `{% embed URL %}` as the universal form for GitHub, YouTube, and
any other reachable URL.

## Decisions

### `{% embed URL %}` for every fence, never `{% link %}`

- GitHub and YouTube are natively supported by the universal embed; the
  guide's YouTube example is the full watch URL, so bare video ids are
  rendered into `https://www.youtube.com/watch?v=ID`.
- Forem's `link_tag.rb` resolves only articles hosted on the instance's own
  domains — `{% link https://ninjas.cl/... %}` raises — so the `ninjas`
  fence uses `{% embed %}` too. `UnifiedEmbed::Tag` falls back to an
  OpenGraph card for URLs without a registered handler, and the site's
  post pages emit OpenGraph metadata; unreachable URLs fall back to a link
  card, so no fence output can fail publication.
- GitHub fence targets are trimmed to `owner/repo`: one post's fence
  carries a deeper path (`wren-cli/tree/golang`), and the embed wants the
  repository itself.

### A Forem-specific converter beside the shared one

The shared converter stays byte-identical for Qiita; the new
`djot_to_forem_markdown` lives beside it and reuses the private line
helpers. Its walker tracks three states: outside fences, inside a real
code fence (kept verbatim, attributes in the info string still dropped),
and inside an embed fence collecting content until the closing fence
renders the liquid tag.

### Conservative attribute stripping

Only attribute-shaped braces are touched: a block starting `{.` or `{#`,
ending `}`, and — for the trailing form — directly following the image's
closing parenthesis. The `{.nombre = "Camilo"}` and `{#for ...}` braces in
real posts live inside fenced code, which the walker never transforms.

## Risks / Trade-offs

- An embed fence without a target renders nothing rather than emitting an
  invalid liquid tag.
- The first content line carries the fence's fields; a multi-line embed
  fence would lose its second line. Every post's embed fences are
  single-line.
