import ninjas/drafts
import simplifile

pub fn draft_slug_is_derived_from_the_title_test() {
  assert drafts.slug_from_title("Hola, Mundo!") == Ok("hola-mundo")
  assert drafts.slug_from_title("¿Cómo se hace un vídeo en JavaScript?")
    == Ok("como-se-hace-un-video-en-javascript")
}

pub fn draft_slug_rejects_titles_without_usable_words_test() {
  assert drafts.slug_from_title("¡¡¡") == Error(drafts.InvalidSlug(""))
}

pub fn draft_slug_accepts_explicit_lowercase_slugs_test() {
  assert drafts.validate_slug("mi-post-123") == Ok("mi-post-123")
  assert drafts.validate_slug("  mi-post  ") == Ok("mi-post")
}

pub fn draft_slug_rejects_unsafe_explicit_slugs_test() {
  assert drafts.validate_slug("Mi-Post") == Error(drafts.InvalidSlug("Mi-Post"))
  assert drafts.validate_slug("../otro") == Error(drafts.InvalidSlug("../otro"))
  assert drafts.validate_slug("-inicio") == Error(drafts.InvalidSlug("-inicio"))
  assert drafts.validate_slug("fin-") == Error(drafts.InvalidSlug("fin-"))
}

pub fn draft_arguments_accept_a_title_and_optional_slug_test() {
  assert drafts.preview_from_arguments(["mi-post"]) == Ok("mi-post")
  assert drafts.create_from_arguments([])
    == Error(drafts.InvalidArguments("usage: task draft -- \"Title\" [slug]"))
  assert drafts.create_from_arguments(["a", "b", "c"])
    == Error(drafts.InvalidArguments("usage: task draft -- \"Title\" [slug]"))
}

pub fn draft_promotion_resolves_an_explicit_slug_test() {
  assert drafts.promote_from_arguments(["mi-post"]) == Ok("mi-post")
  assert drafts.promote_from_arguments(["  mi-post  "]) == Ok("mi-post")
  assert drafts.promote_from_arguments(["Mi-Post"])
    == Error(drafts.InvalidSlug("Mi-Post"))
}

pub fn draft_promotion_rejects_extra_arguments_test() {
  assert drafts.promote_from_arguments(["a", "b"])
    == Error(drafts.InvalidArguments("usage: task draft.publish -- [slug]"))
  assert drafts.preview_from_arguments(["a", "b"])
    == Error(drafts.InvalidArguments("usage: task draft.preview -- [slug]"))
}

/// Pin a fixture file's modification time to a POSIX timestamp in seconds
/// through the drafts FFI shim, so latest-draft tests control their
/// fixtures' recency instead of racing the one-second mtime granularity
/// against the wall clock.
@external(erlang, "drafts_ffi", "set_mtime_seconds")
fn set_mtime_seconds(path: String, seconds: Int) -> Result(Nil, Nil)

/// Create one draft directory whose source carries the given mtime.
fn draft_with_mtime(drafts_dir: String, slug: String, seconds: Int) -> Nil {
  let directory = drafts_dir <> "/" <> slug
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let assert Ok(Nil) =
    simplifile.write(
      directory <> "/index.djot",
      "---\ntitle: " <> slug <> "\n---\n",
    )
  let assert Ok(Nil) = set_mtime_seconds(directory <> "/index.djot", seconds)
  Nil
}

pub fn draft_preview_defaults_to_the_latest_draft_test() {
  // The newest source mtime wins. The fixtures' recency is pinned rather
  // than raced against the wall clock, so the pick cannot depend on the
  // second the test happens to run in or on the directory listing order.
  let drafts_dir = "./build/drafts-preview-latest"
  let _ = simplifile.delete(drafts_dir)
  let assert Ok(Nil) = simplifile.create_directory_all(drafts_dir)
  draft_with_mtime(drafts_dir, "old", 1_000_000_000)
  draft_with_mtime(drafts_dir, "new", 1_000_000_100)

  assert drafts.most_recent_draft(drafts_dir) == Ok("new")
}

pub fn draft_preview_latest_beats_the_alphabetically_first_slug_test() {
  // Recency decides, not the tie-break: the alphabetically first slug is
  // the older draft here, and the pick still follows the mtime.
  let drafts_dir = "./build/drafts-preview-latest-order"
  let _ = simplifile.delete(drafts_dir)
  let assert Ok(Nil) = simplifile.create_directory_all(drafts_dir)
  draft_with_mtime(drafts_dir, "aaa", 1_000_000_000)
  draft_with_mtime(drafts_dir, "zzz", 1_000_000_100)

  assert drafts.most_recent_draft(drafts_dir) == Ok("zzz")
}

pub fn draft_preview_breaks_mtime_ties_alphabetically_test() {
  // Two drafts edited within the same second tie at the mtime granularity.
  // The pick is the alphabetically first slug — deterministic on every
  // filesystem, never the directory listing order that made CI flaky.
  let drafts_dir = "./build/drafts-preview-latest-tie"
  let _ = simplifile.delete(drafts_dir)
  let assert Ok(Nil) = simplifile.create_directory_all(drafts_dir)
  draft_with_mtime(drafts_dir, "old", 1_000_000_000)
  draft_with_mtime(drafts_dir, "new", 1_000_000_000)

  assert drafts.most_recent_draft(drafts_dir) == Ok("new")
}

pub fn draft_preview_without_arguments_reports_missing_drafts_test() {
  let drafts_dir = "./build/drafts-preview-empty"
  let _ = simplifile.delete(drafts_dir)
  let assert Ok(Nil) = simplifile.create_directory_all(drafts_dir)

  assert drafts.most_recent_draft(drafts_dir) == Error(drafts.NoDraftsFound)
}

pub fn draft_path_is_always_inside_the_drafts_directory_test() {
  assert drafts.draft_path("mi-post") == "./drafts/mi-post"
}

pub fn draft_frontmatter_includes_default_publishers_test() {
  let content =
    drafts.frontmatter("Hola Mundo", "hola-mundo", "2026-01-02 03:04:05 +00:00")

  assert content
    == "---\n"
    <> "title: Hola Mundo\n"
    <> "slug: hola-mundo\n"
    <> "date: 2026-01-02 03:04:05 +00:00\n"
    <> "description: Descripción pendiente.\n"
    <> "featured_image: /img/Ninjas.png\n"
    <> "tags: general\n"
    <> "publisher: ninjas.cl, qiita, akkoma, forem\n"
    <> "---\n\n"
    <> "Escribe aquí el contenido en djot.\n"
}
