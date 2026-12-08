import akkoma
import gleam/http
import gleam/option
import gleam/string
import simplifile

const sample_source = "---\ntitle: \"Applying MVVM in Phoenix LiveView\"\nslug: applying-mvvm\ndate: 2026-11-16 00:00:00 -03:00\ndescription: We build a small Hacker News client with Phoenix and Surface, applying MVVM concepts to its architecture.\ntags: elixir, objective-c, MVVM, live_view\npublisher: ninjas.cl, akkoma\n---\n\nWe build a small client for _Hacker News_.\n"

const sample_announcement = "**Applying MVVM in Phoenix LiveView**\n\nWe build a small Hacker News client with Phoenix and Surface, applying MVVM concepts to its architecture.\n\nRead more: https://ninjas.cl/blog/en/applying-mvvm/\n\n#elixir\n#objectivec\n#mvvm\n#live_view"

fn source_with_date(date: String) -> String {
  string.replace(sample_source, "2026-11-16 00:00:00 -03:00", date)
}

/// Akkoma's own default limit, with truncation as the over-limit policy.
fn default_limits() -> akkoma.Limits {
  akkoma.Limits(akkoma.default_character_limit, akkoma.Truncate)
}

/// A description long enough to push any announcement past 750 characters.
fn long_description() -> String {
  string.repeat("Lorem ipsum dolor sit amet ", 40)
}

fn long_source(description: String) -> String {
  "---\ntitle: Largo\nslug: largo\ndate: 2026-01-01 00:00:00 +00:00\ndescription: "
  <> description
  <> "\n---\n\nCuerpo\n"
}

fn create_post(root: String, slug: String, date: String) -> String {
  let directory = root <> "/" <> slug
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let assert Ok(Nil) =
    simplifile.write(directory <> "/index-en.djot", source_with_date(date))
  directory
}

pub fn akkoma_metadata_is_read_from_the_english_source_test() {
  let assert Ok(metadata) =
    akkoma.parse_metadata("index-en.djot", sample_source)

  assert metadata.title == "Applying MVVM in Phoenix LiveView"
  assert metadata.slug == "applying-mvvm"
  assert metadata.description
    == "We build a small Hacker News client with Phoenix and Surface, applying MVVM concepts to its architecture."
  assert metadata.last_updated_at == "2026-11-16T03:00:00Z"
  assert metadata.tags == ["elixir", "objective-c", "MVVM", "live_view"]
}

pub fn akkoma_metadata_defaults_the_date_and_tags_test() {
  let source =
    "---\ntitle: Sin zona\nslug: sin-zona\ndate: 2025-01-15 00:00:00\ndescription: Hello.\n---\n\nHello\n"
  let assert Ok(metadata) = akkoma.parse_metadata("index-en.djot", source)

  assert metadata.last_updated_at == "2025-01-15T00:00:00Z"
  assert metadata.tags == ["ninjas.cl"]
}

pub fn akkoma_rejects_a_source_without_frontmatter_test() {
  assert akkoma.parse_metadata("index-en.djot", "# Sin frontmatter")
    == Error(akkoma.MissingFrontmatter("index-en.djot"))
}

pub fn akkoma_rejects_a_source_without_description_test() {
  let source =
    "---\ntitle: Sin descripcion\nslug: sin-descripcion\ndate: 2025-01-15 00:00:00 +00:00\n---\n\nHola\n"

  assert akkoma.parse_metadata("index-en.djot", source)
    == Error(akkoma.MissingField("index-en.djot", "description"))
}

pub fn akkoma_rejects_an_invalid_date_test() {
  let source =
    "---\ntitle: Fecha\nslug: fecha\ndate: not-a-date\ndescription: Hello.\n---\n\nHola\n"

  assert akkoma.parse_metadata("index-en.djot", source)
    == Error(akkoma.InvalidDate("index-en.djot", "not-a-date"))
}

pub fn akkoma_default_limit_is_akkomas_upstream_default_test() {
  assert akkoma.default_character_limit == 5000
}

pub fn akkoma_command_defaults_to_generating_the_latest_post_test() {
  assert akkoma.parse_command([])
    == Ok(akkoma.Run(akkoma.Generate, akkoma.Latest, default_limits()))
}

pub fn akkoma_command_accepts_generate_as_an_explicit_mode_test() {
  assert akkoma.parse_command(["--generate"])
    == Ok(akkoma.Run(akkoma.Generate, akkoma.Latest, default_limits()))
  assert akkoma.parse_command(["--generate", "my-post"])
    == Ok(akkoma.Run(
      akkoma.Generate,
      akkoma.Selected("my-post"),
      default_limits(),
    ))
}

pub fn akkoma_command_accepts_a_single_post_test() {
  assert akkoma.parse_command(["my-post"])
    == Ok(akkoma.Run(
      akkoma.Generate,
      akkoma.Selected("my-post"),
      default_limits(),
    ))
}

pub fn akkoma_command_accepts_the_catalog_option_test() {
  assert akkoma.parse_command(["--all"])
    == Ok(akkoma.Run(akkoma.Generate, akkoma.All, default_limits()))
}

pub fn akkoma_command_accepts_publication_as_a_separate_mode_test() {
  assert akkoma.parse_command(["--publish"])
    == Ok(akkoma.Run(akkoma.Publish, akkoma.Latest, default_limits()))
  assert akkoma.parse_command(["--publish", "--all"])
    == Ok(akkoma.Run(akkoma.Publish, akkoma.All, default_limits()))
}

pub fn akkoma_command_accepts_an_instance_limit_test() {
  assert akkoma.parse_command(["--limit", "750"])
    == Ok(akkoma.Run(
      akkoma.Generate,
      akkoma.Latest,
      akkoma.Limits(750, akkoma.Truncate),
    ))
}

pub fn akkoma_command_accepts_strict_as_the_over_limit_policy_test() {
  assert akkoma.parse_command(["--strict", "--limit", "750", "my-post"])
    == Ok(akkoma.Run(
      akkoma.Generate,
      akkoma.Selected("my-post"),
      akkoma.Limits(750, akkoma.Strict),
    ))
}

pub fn akkoma_command_rejects_an_invalid_instance_limit_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["--limit"])

  assert reason == "--limit needs a positive number, e.g. --limit 750"

  assert akkoma.parse_command(["--limit", "seven"])
    == Error(akkoma.InvalidArguments(reason))
  assert akkoma.parse_command(["--limit", "0"])
    == Error(akkoma.InvalidArguments(reason))
  assert akkoma.parse_command(["--limit", "-5"])
    == Error(akkoma.InvalidArguments(reason))
  assert akkoma.parse_command(["--limit", "--strict"])
    == Error(akkoma.InvalidArguments(reason))
}

pub fn akkoma_command_rejects_a_second_instance_limit_test() {
  assert akkoma.parse_command(["--limit", "750", "--limit", "300"])
    == Error(akkoma.InvalidArguments("Only one instance limit can be given"))
}

pub fn akkoma_command_rejects_conflicting_modes_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["--generate", "--publish"])

  assert reason
    == "Choose one mode: --generate, --publish, --auth, or --auth-refresh"
}

pub fn akkoma_command_rejects_unknown_options_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["--nope"])

  assert reason == "Unknown option: --nope"
}

pub fn akkoma_command_rejects_the_catalog_plus_a_selector_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["--all", "my-post"])

  assert reason == "Choose a post or --all, not both"
}

pub fn akkoma_command_rejects_a_second_selector_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["one-post", "other-post"])

  assert reason == "Only one post can be selected"
}

pub fn akkoma_hashtags_are_sanitized_test() {
  assert akkoma.sanitize_hashtag("objective-c") == "objectivec"
  assert akkoma.sanitize_hashtag("Parse.com") == "parsecom"
  assert akkoma.sanitize_hashtag("MVVM") == "mvvm"
  assert akkoma.sanitize_hashtag("live_view") == "live_view"
  assert akkoma.sanitize_hashtag("!!!") == ""
}

pub fn akkoma_announcement_is_composed_test() {
  let metadata =
    akkoma.Metadata(
      title: "Applying MVVM in Phoenix LiveView",
      slug: "applying-mvvm",
      description: "We build a small Hacker News client.",
      last_updated_at: "2026-11-16T03:00:00Z",
      tags: ["elixir", "objective-c", "MVVM", "live_view"],
    )

  assert akkoma.compose_announcement(metadata)
    == "**Applying MVVM in Phoenix LiveView**\n\nWe build a small Hacker News client.\n\nRead more: https://ninjas.cl/blog/en/applying-mvvm/\n\n#elixir\n#objectivec\n#mvvm\n#live_view"
}

pub fn akkoma_announcement_collapses_duplicate_hashtags_test() {
  let metadata =
    akkoma.Metadata(
      title: "T",
      slug: "t",
      description: "D",
      last_updated_at: "2026-11-16T03:00:00Z",
      tags: ["objective-c", "objectivec", ""],
    )

  assert akkoma.compose_announcement(metadata)
    == "**T**\n\nD\n\nRead more: https://ninjas.cl/blog/en/t/\n\n#objectivec"
}

pub fn akkoma_announcement_without_usable_tags_drops_the_hashtag_block_test() {
  let metadata =
    akkoma.Metadata(
      title: "T",
      slug: "t",
      description: "D",
      last_updated_at: "2026-11-16T03:00:00Z",
      tags: ["?!"],
    )

  assert akkoma.compose_announcement(metadata)
    == "**T**\n\nD\n\nRead more: https://ninjas.cl/blog/en/t/"
}

pub fn akkoma_truncate_status_marks_the_cut_with_an_ellipsis_test() {
  let status = string.repeat("a", 20)

  let truncated = akkoma.truncate_status(status, 10)

  assert string.length(truncated) == 10
  assert truncated == string.repeat("a", 9) <> "…"
}

pub fn akkoma_default_limit_allows_longer_announcements_test() {
  // Over the target instance's own 750-character cap but within Akkoma's
  // 5000 default: the announcement is written unchanged.
  let assert Ok(content) =
    akkoma.source_to_toml(
      "index-en.djot",
      long_source(long_description()),
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(content)

  assert string.length(status.status) > 750
  assert string.ends_with(status.status, "…") == False
}

pub fn akkoma_over_limit_announcement_is_truncated_by_default_test() {
  let limits = akkoma.Limits(750, akkoma.Truncate)

  let assert Ok(content) =
    akkoma.source_to_toml(
      "index-en.djot",
      long_source(long_description()),
      limits,
      akkoma.default_instance,
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(content)

  assert string.length(status.status) == 750
  assert string.ends_with(status.status, "…")
  assert status.status |> string.contains("**Largo**")
}

pub fn akkoma_strict_run_refuses_an_over_limit_announcement_test() {
  let limits = akkoma.Limits(750, akkoma.Strict)

  let assert Error(akkoma.AnnouncementTooLong("index-en.djot", length, 750)) =
    akkoma.source_to_toml(
      "index-en.djot",
      long_source(long_description()),
      limits,
      akkoma.default_instance,
    )

  assert length > 750
}

pub fn akkoma_generate_truncates_and_writes_the_file_test() {
  let root = "./build/akkoma-test-truncate"
  let _ = simplifile.delete(root)
  let directory = root <> "/largo"
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let assert Ok(Nil) =
    simplifile.write(
      directory <> "/index-en.djot",
      "---\ntitle: Largo\nslug: largo\ndate: 2026-01-01 00:00:00 +00:00\ndescription: "
        <> long_description()
        <> "\npublisher: ninjas.cl, akkoma\n---\n\nCuerpo\n",
    )

  let assert Ok(1) =
    akkoma.generate(
      root,
      akkoma.Selected("largo"),
      akkoma.Limits(750, akkoma.Truncate),
      akkoma.default_instance,
    )
  let assert Ok(content) = simplifile.read(directory <> "/akkoma.toml")
  let assert Ok(status) = akkoma.parse_publisher_toml(content)

  assert string.length(status.status) == 750

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_strict_generate_writes_no_file_when_over_limit_test() {
  let root = "./build/akkoma-test-limit"
  let _ = simplifile.delete(root)
  let directory = root <> "/largo"
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let assert Ok(Nil) =
    simplifile.write(
      directory <> "/index-en.djot",
      "---\ntitle: Largo\nslug: largo\ndate: 2026-01-01 00:00:00 +00:00\ndescription: "
        <> long_description()
        <> "\npublisher: ninjas.cl, akkoma\n---\n\nCuerpo\n",
    )

  let assert Error(akkoma.AnnouncementTooLong(_, _, 750)) =
    akkoma.generate(
      root,
      akkoma.Selected("largo"),
      akkoma.Limits(750, akkoma.Strict),
      akkoma.default_instance,
    )
  let assert Ok(False) = simplifile.is_file(directory <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_source_to_toml_carries_both_field_sets_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      akkoma.default_instance,
    )

  // Akkoma status request fields, verbatim.
  assert content |> string.contains("status = \"\"\"\n")
  assert content |> string.contains(sample_announcement)
  assert content |> string.contains("language = \"en\"")
  assert content |> string.contains("visibility = \"public\"")
  assert content |> string.contains("content_type = \"text/markdown\"")
  assert content |> string.contains("instance = \"https://genserver.social\"")
  // Tracking fields for this site's publisher flow.
  assert content
    |> string.contains("last_updated_at = \"2026-11-16T03:00:00Z\"")
  assert content |> string.contains("slug = \"applying-mvvm\"")
  assert content
    |> string.contains(
      "source_url = \"https://ninjas.cl/blog/en/applying-mvvm/\"",
    )
  assert content |> string.contains("akkoma_status_id = \"\"")
}

pub fn akkoma_toml_escapes_the_status_string_test() {
  let source =
    "---\ntitle: Dice \"hola\" y usa \\backslash\nslug: comillas\ndate: 2026-01-01 00:00:00 +00:00\ndescription: Body.\n---\n\nHola\n"
  let assert Ok(content) =
    akkoma.source_to_toml(
      "index-en.djot",
      source,
      default_limits(),
      akkoma.default_instance,
    )

  assert content
    |> string.contains(
      "status = \"\"\"\n**Dice \\\"hola\\\" y usa \\\\backslash**",
    )
}

pub fn akkoma_publisher_toml_is_parsed_for_publication_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(content)

  assert status.status == sample_announcement
  assert status.language == "en"
  assert status.visibility == "public"
  assert status.content_type == "text/markdown"
  assert status.instance == "https://genserver.social"
  assert status.status_id == option.None
}

pub fn akkoma_publisher_toml_rejects_invalid_content_test() {
  let assert Error(_) = akkoma.parse_publisher_toml("nope")
  let assert Error(reason) =
    akkoma.parse_publisher_toml("status = \"\"\"\nx\n\"\"\"\n")

  assert reason |> string.contains("language")
}

pub fn akkoma_publish_request_creates_a_new_status_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(content)
  let assert Ok(request) = akkoma.publish_request(status, "secret-token")

  assert request.method == http.Post
  assert request.url == "https://genserver.social/api/v1/statuses"
  assert request.body |> string.contains("\"status\":")
  assert request.body |> string.contains("\"language\":\"en\"")
  assert request.body |> string.contains("\"visibility\":\"public\"")
  assert request.body
    |> string.contains("\"content_type\":\"text/markdown\"")
  assert request.body |> string.contains("\"akkoma_status_id\"") == False
  assert request.body |> string.contains("\"last_updated_at\"") == False
}

pub fn akkoma_publish_request_updates_an_existing_status_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      akkoma.default_instance,
    )
  let with_id =
    string.replace(
      content,
      "akkoma_status_id = \"\"",
      "akkoma_status_id = \"abc123\"",
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(with_id)
  let assert Ok(request) = akkoma.publish_request(status, "secret-token")

  assert request.method == http.Put
  assert request.url == "https://genserver.social/api/v1/statuses/abc123"
  assert request.body |> string.contains("\"status\":")
  assert request.body
    |> string.contains("\"content_type\":\"text/markdown\"")
  assert request.body |> string.contains("\"language\"") == False
  assert request.body |> string.contains("\"visibility\"") == False
}

pub fn akkoma_publish_request_requires_a_token_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(content)

  assert akkoma.publish_request(status, "") == Error(akkoma.MissingToken)
}

pub fn akkoma_dotenv_entries_are_parsed_test() {
  let dotenv =
    "# comment\nFTP_USER=ninjas\nexport AKKOMA_TOKEN=\"secret-token\"\nOTHER=value\n"

  assert akkoma.dotenv_value(dotenv, "AKKOMA_TOKEN")
    == option.Some("secret-token")
  assert akkoma.dotenv_value(dotenv, "OTHER") == option.Some("value")
  assert akkoma.dotenv_value(dotenv, "MISSING") == option.None
}

pub fn akkoma_token_prefers_dotenv_over_the_environment_test() {
  assert akkoma.token_from_sources("AKKOMA_TOKEN=dotenv-token\n", "env-token")
    == Ok("dotenv-token")
  assert akkoma.token_from_sources("AKKOMA_TOKEN=\n", "env-token")
    == Ok("env-token")
  assert akkoma.token_from_sources("", "env-token") == Ok("env-token")
  assert akkoma.token_from_sources("", "") == Error(akkoma.MissingToken)
}

pub fn akkoma_publish_response_yields_the_status_id_test() {
  assert akkoma.status_id_from_response(
      "{\"id\":\"A1bxT2ccIK2mfv0EX4\",\"url\":\"https://genserver.social/objects/A1bxT2ccIK2mfv0EX4\"}",
    )
    == Ok("A1bxT2ccIK2mfv0EX4")
}

pub fn akkoma_publish_response_requires_an_id_test() {
  assert akkoma.status_id_from_response("{\"url\":\"x\"")
    == Error(akkoma.InvalidAkkomaResponse("could not read the status id"))
  assert akkoma.status_id_from_response("{\"id\":\"\"}")
    == Error(akkoma.InvalidAkkomaResponse("the status id was empty"))
}

pub fn akkoma_status_id_is_stored_once_test() {
  let original = "status = \"\"\"x\"\"\"\nakkoma_status_id = \"\"\n"
  let stored = akkoma.apply_status_id(original, option.None, "abc123")

  assert string.contains(stored, "akkoma_status_id = \"abc123\"")
  assert akkoma.apply_status_id(stored, option.Some("abc123"), "other")
    == stored
  assert string.contains(
    akkoma.apply_status_id("status = \"\"\"x\"\"\"\n", option.None, "abc123"),
    "akkoma_status_id = \"abc123\"",
  )
}

pub fn akkoma_export_all_writes_one_file_per_english_post_test() {
  let root = "./build/akkoma-test-all"
  let _ = simplifile.delete(root)
  let first = create_post(root, "one-post", "2026-11-16 00:00:00 -03:00")
  let second = create_post(root, "other-post", "2025-01-15 00:00:00 +00:00")

  let assert Ok(2) =
    akkoma.generate(root, akkoma.All, default_limits(), akkoma.default_instance)
  let assert Ok(True) = simplifile.is_file(first <> "/akkoma.toml")
  let assert Ok(True) = simplifile.is_file(second <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_export_selected_writes_only_that_post_test() {
  let root = "./build/akkoma-test-selected"
  let _ = simplifile.delete(root)
  let first = create_post(root, "one-post", "2026-11-16 00:00:00 -03:00")
  let second = create_post(root, "other-post", "2025-01-15 00:00:00 +00:00")

  let assert Ok(1) =
    akkoma.generate(
      root,
      akkoma.Selected("one-post"),
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(True) = simplifile.is_file(first <> "/akkoma.toml")
  let assert Ok(False) = simplifile.is_file(second <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_export_selected_accepts_a_source_path_test() {
  let root = "./build/akkoma-test-path"
  let _ = simplifile.delete(root)
  let post = create_post(root, "one-post", "2026-11-16 00:00:00 -03:00")

  let assert Ok(1) =
    akkoma.generate(
      root,
      akkoma.Selected("one-post/index-en.djot"),
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(True) = simplifile.is_file(post <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_export_without_a_selection_uses_the_latest_post_test() {
  let root = "./build/akkoma-test-latest"
  let _ = simplifile.delete(root)
  let older = create_post(root, "older", "2020-01-01 00:00:00 +00:00")
  let newer = create_post(root, "recent", "2026-11-16 00:00:00 -03:00")

  let assert Ok(1) =
    akkoma.generate(
      root,
      akkoma.Latest,
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(False) = simplifile.is_file(older <> "/akkoma.toml")
  let assert Ok(True) = simplifile.is_file(newer <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_export_reports_a_missing_post_test() {
  let root = "./build/akkoma-test-missing"
  let _ = simplifile.delete(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)

  assert akkoma.generate(
      root,
      akkoma.Selected("no-existe"),
      default_limits(),
      akkoma.default_instance,
    )
    == Error(akkoma.PostNotFound(root <> "/no-existe"))

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_export_without_eligible_posts_reports_none_test() {
  let root = "./build/akkoma-test-none"
  let _ = simplifile.delete(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)

  assert akkoma.generate(
      root,
      akkoma.Latest,
      default_limits(),
      akkoma.default_instance,
    )
    == Error(akkoma.NoEnglishPosts(root))

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

fn create_site_only_post(root: String, slug: String, date: String) -> String {
  let directory = create_post(root, slug, date)
  let path = directory <> "/index-en.djot"
  let assert Ok(source) = simplifile.read(path)
  let assert Ok(Nil) =
    simplifile.write(
      path,
      string.replace(source, "publisher: ninjas.cl, akkoma\n", ""),
    )
  directory
}

pub fn akkoma_export_all_skips_undeclared_posts_test() {
  let root = "./build/akkoma-test-publisher"
  let _ = simplifile.delete(root)
  let declared = create_post(root, "declared", "2026-11-16 00:00:00 -03:00")
  let site_only =
    create_site_only_post(root, "site-only", "2026-11-15 00:00:00 -03:00")

  let assert Ok(1) =
    akkoma.generate(root, akkoma.All, default_limits(), akkoma.default_instance)
  let assert Ok(True) = simplifile.is_file(declared <> "/akkoma.toml")
  let assert Ok(False) = simplifile.is_file(site_only <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_export_selected_rejects_an_undeclared_post_test() {
  let root = "./build/akkoma-test-publisher-selected"
  let _ = simplifile.delete(root)
  let site_only =
    create_site_only_post(root, "site-only", "2026-11-16 00:00:00 -03:00")

  assert akkoma.generate(
      root,
      akkoma.Selected("site-only"),
      default_limits(),
      akkoma.default_instance,
    )
    == Error(akkoma.PublisherNotDeclared(site_only <> "/index-en.djot"))

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_latest_ignores_undeclared_posts_test() {
  let root = "./build/akkoma-test-publisher-latest"
  let _ = simplifile.delete(root)
  let older = create_post(root, "declared", "2020-01-01 00:00:00 +00:00")
  let newer =
    create_site_only_post(root, "recent", "2026-11-16 00:00:00 -03:00")

  let assert Ok(1) =
    akkoma.generate(
      root,
      akkoma.Latest,
      default_limits(),
      akkoma.default_instance,
    )
  let assert Ok(True) = simplifile.is_file(older <> "/akkoma.toml")
  let assert Ok(False) = simplifile.is_file(newer <> "/akkoma.toml")

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

// ---------------------------------------------------------------------------
// Authentication modes.
// ---------------------------------------------------------------------------

pub fn akkoma_command_accepts_the_auth_modes_test() {
  assert akkoma.parse_command(["--auth"]) == Ok(akkoma.Auth)
  assert akkoma.parse_command(["--auth-refresh"]) == Ok(akkoma.AuthRefresh)
}

pub fn akkoma_command_rejects_auth_with_a_post_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["--auth", "my-post"])

  assert reason == "The auth modes take no post, --all, --limit, or --strict"
  assert akkoma.parse_command(["--auth-refresh", "--all"])
    == Error(akkoma.InvalidArguments(reason))
  assert akkoma.parse_command(["--auth", "--limit", "750"])
    == Error(akkoma.InvalidArguments(reason))
  assert akkoma.parse_command(["--auth-refresh", "--strict"])
    == Error(akkoma.InvalidArguments(reason))
}

pub fn akkoma_command_rejects_auth_with_other_modes_test() {
  let assert Error(akkoma.InvalidArguments(reason)) =
    akkoma.parse_command(["--auth", "--generate"])

  assert reason
    == "Choose one mode: --generate, --publish, --auth, or --auth-refresh"
  assert akkoma.parse_command(["--publish", "--auth"])
    == Error(akkoma.InvalidArguments(reason))
  assert akkoma.parse_command(["--auth", "--auth-refresh"])
    == Error(akkoma.InvalidArguments(reason))
}

pub fn akkoma_token_status_reports_a_valid_token_test() {
  let dotenv = "AKKOMA_TOKEN=tok\nAKKOMA_EXPIRES_AT=2030-01-01T00:00:00Z\n"

  assert akkoma.token_status(dotenv, 1_767_225_600)
    == akkoma.Report(
      "AKKOMA_TOKEN is valid for another 1461 days, until 2030-01-01T00:00:00Z.",
    )
}

pub fn akkoma_token_status_flags_an_expired_token_test() {
  let dotenv = "AKKOMA_TOKEN=tok\nAKKOMA_EXPIRES_AT=2020-01-01T00:00:00Z\n"

  assert akkoma.token_status(dotenv, 1_767_225_600)
    == akkoma.Reissue(
      "The stored AKKOMA_TOKEN expired on 2020-01-01T00:00:00Z.",
    )
}

pub fn akkoma_token_status_reports_an_unrecorded_expiry_test() {
  assert akkoma.token_status("AKKOMA_TOKEN=tok\n", 1_767_225_600)
    == akkoma.Report(
      "AKKOMA_EXPIRES_AT is not recorded in .env; run `task akkoma.auth.refresh` to renew the token and record its expiry.",
    )
  assert akkoma.token_status(
      "AKKOMA_TOKEN=tok\nAKKOMA_EXPIRES_AT=soon\n",
      1_767_225_600,
    )
    == akkoma.Report(
      "AKKOMA_EXPIRES_AT is not a valid date; run `task akkoma.auth.refresh` to renew the token and record its expiry.",
    )
}

pub fn akkoma_token_status_requires_a_token_test() {
  assert akkoma.token_status(
      "AKKOMA_EXPIRES_AT=2030-01-01T00:00:00Z\n",
      1_767_225_600,
    )
    == akkoma.Reissue("No AKKOMA_TOKEN was stored.")
  assert akkoma.token_status("", 1_767_225_600)
    == akkoma.Reissue("No AKKOMA_TOKEN was stored.")
}

pub fn akkoma_expires_at_date_renders_utc_rfc3339_test() {
  assert akkoma.expires_at_date(0) == "1970-01-01T00:00:00Z"
  assert akkoma.expires_at_date(1_767_225_600) == "2026-01-01T00:00:00Z"
}

pub fn akkoma_password_grant_request_is_form_encoded_test() {
  let request =
    akkoma.password_grant_request(
      akkoma.default_instance,
      "client id",
      "secret",
      "clsource",
      "pw",
    )

  assert request.method == http.Post
  assert request.url == "https://genserver.social/oauth/token"
  assert request.body
    == "grant_type=password&client_id=client%20id&client_secret=secret&username=clsource&password=pw&scope=write%3Astatuses"
}

pub fn akkoma_refresh_grant_request_is_form_encoded_test() {
  let request =
    akkoma.refresh_grant_request(
      akkoma.default_instance,
      "id",
      "secret",
      "refresh me",
    )

  assert request.method == http.Post
  assert request.url == "https://genserver.social/oauth/token"
  assert request.body
    == "grant_type=refresh_token&client_id=id&client_secret=secret&refresh_token=refresh%20me"
}

pub fn akkoma_grant_from_response_test() {
  let assert Ok(grant) =
    akkoma.grant_from_response(
      "{\"access_token\":\"A\",\"refresh_token\":\"R\",\"expires_in\":3153600000,\"created_at\":1765200000}",
    )

  assert grant == akkoma.TokenGrant("A", "R", 3_153_600_000, 1_765_200_000)
  assert akkoma.grant_from_response("{\"error\":\"Invalid credentials\"}")
    == Error(akkoma.InvalidAkkomaResponse("could not read the token grant"))
}

pub fn akkoma_set_dotenv_field_replaces_and_appends_test() {
  assert akkoma.set_dotenv_field(
      "AKKOMA_TOKEN=old\nOTHER=x\n",
      "AKKOMA_TOKEN",
      "new",
    )
    == "AKKOMA_TOKEN=new\nOTHER=x\n"
  assert akkoma.set_dotenv_field("OTHER=x", "AKKOMA_TOKEN", "new")
    == "OTHER=x\nAKKOMA_TOKEN=new\n"
  assert akkoma.set_dotenv_field("", "AKKOMA_TOKEN", "new")
    == "AKKOMA_TOKEN=new\n"
}

pub fn akkoma_apply_grant_records_tokens_and_expiry_test() {
  let grant = akkoma.TokenGrant("A", "R", 86_400, 1_767_225_600)
  let dotenv =
    "AKKOMA_TOKEN=old\n# a comment\nAKKOMA_EXPIRES_AT=2000-01-01T00:00:00Z\n"

  assert akkoma.apply_grant(dotenv, grant)
    == "AKKOMA_TOKEN=A\n# a comment\nAKKOMA_EXPIRES_AT=2026-01-02T00:00:00Z\nAKKOMA_REFRESH_TOKEN=R\n"
}

pub fn akkoma_auth_reports_a_valid_token_offline_test() {
  let root = "./build/akkoma-test-auth"
  let _ = simplifile.delete(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)
  let env = root <> "/.env"
  let assert Ok(Nil) =
    simplifile.write(
      env,
      "AKKOMA_TOKEN=tok\nAKKOMA_EXPIRES_AT=2030-01-01T00:00:00Z\n",
    )

  let assert Ok(
    "AKKOMA_TOKEN is valid for another 1461 days, until 2030-01-01T00:00:00Z.",
  ) = akkoma.auth(env, 1_767_225_600)

  // The report path never rewrites the file.
  let assert Ok("AKKOMA_TOKEN=tok\nAKKOMA_EXPIRES_AT=2030-01-01T00:00:00Z\n") =
    simplifile.read(env)

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_auth_names_missing_credentials_offline_test() {
  let root = "./build/akkoma-test-auth-missing"
  let _ = simplifile.delete(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)
  let env = root <> "/.env"
  let assert Ok(Nil) = simplifile.write(env, "")

  // No token and no app credentials: the first missing value is named and
  // the failure stops before any request.
  assert akkoma.auth(env, 1_767_225_600)
    == Error(akkoma.MissingAuthInput("AKKOMA_CLIENT_ID"))

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

pub fn akkoma_auth_refresh_names_missing_inputs_offline_test() {
  let root = "./build/akkoma-test-auth-refresh"
  let _ = simplifile.delete(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)
  let env = root <> "/.env"
  let assert Ok(Nil) = simplifile.write(env, "")

  // No refresh token: the password-grant fallback runs and names its first
  // missing input without any request.
  assert akkoma.auth_refresh(env, 1_767_225_600)
    == Error(akkoma.MissingAuthInput("AKKOMA_CLIENT_ID"))

  // A stored refresh token takes the refresh-grant path, which still needs
  // the app's client pair.
  let assert Ok(Nil) = simplifile.write(env, "AKKOMA_REFRESH_TOKEN=stored\n")
  assert akkoma.auth_refresh(env, 1_767_225_600)
    == Error(akkoma.MissingAuthInput("AKKOMA_CLIENT_ID"))

  let assert Ok(Nil) = simplifile.delete(root)
  Nil
}

// ---------------------------------------------------------------------------
// Configurable target instance.
// ---------------------------------------------------------------------------

pub fn akkoma_instance_from_env_test() {
  // Absent, empty, and blank values fall back to the default instance.
  assert akkoma.instance_from("") == akkoma.default_instance
  assert akkoma.instance_from("OTHER=x\n") == akkoma.default_instance
  assert akkoma.instance_from("AKKOMA_URL=\n") == akkoma.default_instance
  assert akkoma.instance_from("AKKOMA_URL=   \n") == akkoma.default_instance

  // A named instance retargets generation and the auth modes, with the
  // trailing slash and surrounding whitespace normalized away.
  assert akkoma.instance_from("AKKOMA_URL=https://other.akkoma\n")
    == "https://other.akkoma"
  assert akkoma.instance_from("AKKOMA_URL= https://other.akkoma/ \n")
    == "https://other.akkoma"
}

pub fn akkoma_source_to_toml_records_the_instance_in_force_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      "https://other.akkoma",
    )

  assert content |> string.contains("instance = \"https://other.akkoma\"")
  assert content
    |> string.contains("instance = \"https://genserver.social\"")
    == False
}

pub fn akkoma_publish_request_follows_the_recorded_instance_test() {
  let assert Ok(content) =
    akkoma.source_to_toml(
      "./blog/applying-mvvm/index-en.djot",
      sample_source,
      default_limits(),
      "https://other.akkoma",
    )
  let assert Ok(status) = akkoma.parse_publisher_toml(content)
  let assert Ok(request) = akkoma.publish_request(status, "secret-token")

  assert request.url == "https://other.akkoma/api/v1/statuses"
}

pub fn akkoma_grant_requests_follow_the_instance_test() {
  let password =
    akkoma.password_grant_request(
      "https://other.akkoma",
      "id",
      "secret",
      "user",
      "pw",
    )
  assert password.url == "https://other.akkoma/oauth/token"

  let refresh =
    akkoma.refresh_grant_request(
      "https://other.akkoma",
      "id",
      "secret",
      "token",
    )
  assert refresh.url == "https://other.akkoma/oauth/token"
}
