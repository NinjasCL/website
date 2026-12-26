## Why

The generated `forem.toml` bodies carry two things dev.to cannot render:

- The site's embed fences (` ```github `, ` ```youtube `, ` ```ninjas `,
  ` ```embed `) pass through as plain fenced code, so a published article
  shows the raw fence text instead of a GitHub card or a YouTube player.
- djot attribute blocks — `{.post-figure}` on figure images and the
  `{.post-figure-caption}` marker — are printed verbatim as literal braces.

dev.to documents liquid tags for exactly these cases: the universal
`{% embed URL %}` renders GitHub and YouTube natively, and OpenGraph cards
for other reachable URLs.

## What Changes

- `source_to_toml` converts the body with a Forem-specific djot-to-Markdown
  conversion (`support.djot_to_forem_markdown`) instead of the shared one.
- The four embed fences become liquid tags: `github` becomes
  `{% embed https://github.com/owner/repo %}`, `youtube` becomes
  `{% embed https://www.youtube.com/watch?v=ID %}` (a bare id becomes a
  watch URL), `embed` becomes `{% embed url %}`, and `ninjas` becomes
  `{% embed https://ninjas.cl/blog/en/<slug>/ %}`. The fences' other fields
  (description, image) are dropped — the embed renders them from the target
  page itself.
- djot attribute blocks are dropped: a trailing `{.class}` after an
  image's closing parenthesis is stripped, and a standalone attribute line
  (the caption marker) is removed, keeping the image and the caption text.
  Braces inside fenced code are untouched.
- Qiita and Akkoma keep the shared conversion unchanged.

## Out of Scope

- No new dependencies; the conversion is line-based like the shared one.
- Qiita's and Akkoma's exports are not altered.
- Publication (image rehosting, pacing, retries) is unchanged: liquid tag
  URLs are absolute, so the image scan and `absolutize_local_paths` already
  ignore them.
