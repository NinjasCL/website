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

pub fn draft_preview_defaults_to_the_latest_draft_test() {
  let drafts_dir = "./build/drafts-preview-latest"
  let _ = simplifile.delete(drafts_dir)
  let assert Ok(Nil) = simplifile.create_directory_all(drafts_dir <> "/old")
  let assert Ok(Nil) = simplifile.create_directory_all(drafts_dir <> "/new")
  let assert Ok(Nil) =
    simplifile.write(drafts_dir <> "/old/index.djot", "---\ntitle: old\n---\n")
  let assert Ok(Nil) =
    simplifile.write(drafts_dir <> "/new/index.djot", "---\ntitle: new\n---\n")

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
