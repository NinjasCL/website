import forem
import gleam/bit_array
import gleam/http
import gleam/option
import gleam/string
import simplifile

const sample_source = "---\ntitle: \"Deploying a Gleam site\"\nslug: deploying-gleam\ndate: 2026-11-16 00:00:00 -03:00\ndescription: A small walkthrough of a Gleam deployment.\nfeatured_image: /blog/deploying-gleam/cover-1280x720.png\ntags: gleam, dev-to, programación, objective-c, gleam\npublisher: ninjas.cl, dev.to\n---\n\n## *Título* con _énfasis_\n\n![Diagrama](/blog/deploying-gleam/diagram.png)\n"

fn source_with_date(date: String) -> String {
  string.replace(sample_source, "2026-11-16 00:00:00 -03:00", date)
}

fn create_post(root: String, slug: String, date: String) -> String {
  let directory = root <> "/" <> slug
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let assert Ok(Nil) =
    simplifile.write(directory <> "/index-en.djot", source_with_date(date))
  directory
}

/// The same post, but authorized through the `forem` alias instead of `dev.to`.
fn create_alias_post(root: String, slug: String, date: String) -> String {
  let directory = root <> "/" <> slug
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let source =
    sample_source
    |> string.replace(
      "publisher: ninjas.cl, dev.to",
      "publisher: ninjas.cl, forem",
    )
    |> string.replace("2026-11-16 00:00:00 -03:00", date)
  let assert Ok(Nil) = simplifile.write(directory <> "/index-en.djot", source)
  directory
}

fn write_image(directory: String, name: String) -> Nil {
  let assert Ok(Nil) =
    simplifile.write_bits(directory <> "/" <> name, <<1, 2, 3>>)
  Nil
}

fn remove_root(root: String) -> Nil {
  let _ = simplifile.delete(root)
  Nil
}

// ---------------------------------------------------------------------------
// Command line
// ---------------------------------------------------------------------------

pub fn forem_command_defaults_to_generating_the_latest_post_test() {
  assert forem.parse_command([]) == Ok(forem.Run(forem.Generate, forem.Latest))
}

pub fn forem_command_accepts_generate_as_an_explicit_mode_test() {
  assert forem.parse_command(["--generate"])
    == Ok(forem.Run(forem.Generate, forem.Latest))
  assert forem.parse_command(["--generate", "my-post"])
    == Ok(forem.Run(forem.Generate, forem.Selected("my-post")))
}

pub fn forem_command_accepts_a_single_post_test() {
  assert forem.parse_command(["my-post"])
    == Ok(forem.Run(forem.Generate, forem.Selected("my-post")))
}

pub fn forem_command_accepts_the_catalog_option_test() {
  assert forem.parse_command(["--all"])
    == Ok(forem.Run(forem.Generate, forem.All))
}

pub fn forem_command_accepts_publication_as_a_separate_mode_test() {
  assert forem.parse_command(["--publish"])
    == Ok(forem.Run(forem.Publish, forem.Latest))
  assert forem.parse_command(["--publish", "--all"])
    == Ok(forem.Run(forem.Publish, forem.All))
}

pub fn forem_command_rejects_conflicting_modes_test() {
  assert forem.parse_command(["--generate", "--publish"])
    == Error(forem.InvalidArguments("Choose one mode: --generate or --publish"))
}

pub fn forem_command_rejects_unknown_options_test() {
  assert forem.parse_command(["--nope"])
    == Error(forem.InvalidArguments("Unknown option: --nope"))
}

pub fn forem_command_rejects_the_catalog_plus_a_selector_test() {
  assert forem.parse_command(["--all", "my-post"])
    == Error(forem.InvalidArguments("Choose a post or --all, not both"))
}

pub fn forem_command_rejects_a_second_selector_test() {
  assert forem.parse_command(["one-post", "other-post"])
    == Error(forem.InvalidArguments("Only one post can be selected"))
}

// ---------------------------------------------------------------------------
// Metadata
// ---------------------------------------------------------------------------

pub fn forem_metadata_is_read_from_the_english_source_test() {
  let assert Ok(metadata) = forem.parse_metadata("index-en.djot", sample_source)

  assert metadata.title == "Deploying a Gleam site"
  assert metadata.slug == "deploying-gleam"
  assert metadata.description == "A small walkthrough of a Gleam deployment."
  assert metadata.last_updated_at == "2026-11-16T03:00:00Z"
  assert metadata.featured_image == "/blog/deploying-gleam/cover-1280x720.png"
  assert metadata.tags == ["gleam", "dev-to", "programacin", "objective-c"]
}

pub fn forem_metadata_defaults_the_cover_test() {
  let source =
    "---\ntitle: Sin portada\nslug: sin-portada\ndate: 2025-01-15 00:00:00 +00:00\ndescription: Hello.\n---\n\nHello\n"
  let assert Ok(metadata) = forem.parse_metadata("index-en.djot", source)

  assert metadata.featured_image == forem.default_cover
  assert metadata.tags == ["ninjascl"]
}

pub fn forem_rejects_a_source_without_frontmatter_test() {
  assert forem.parse_metadata("index-en.djot", "# Sin frontmatter")
    == Error(forem.MissingFrontmatter("index-en.djot"))
}

pub fn forem_rejects_a_source_without_description_test() {
  let source =
    "---\ntitle: Sin descripcion\nslug: sin-descripcion\ndate: 2025-01-15 00:00:00 +00:00\n---\n\nHola\n"

  assert forem.parse_metadata("index-en.djot", source)
    == Error(forem.MissingField("index-en.djot", "description"))
}

pub fn forem_rejects_an_invalid_date_test() {
  let source =
    "---\ntitle: Fecha\nslug: fecha\ndate: not-a-date\ndescription: Hello.\n---\n\nHola\n"

  assert forem.parse_metadata("index-en.djot", source)
    == Error(forem.InvalidDate("index-en.djot", "not-a-date"))
}

// ---------------------------------------------------------------------------
// Tags
// ---------------------------------------------------------------------------

pub fn forem_drops_accents_and_unsupported_characters_test() {
  assert forem.sanitize_tags(["programación", "!!!"]) == ["programacin"]
}

pub fn forem_preserves_hyphens_test() {
  assert forem.sanitize_tags(["objective-c"]) == ["objective-c"]
}

pub fn forem_keeps_at_most_four_tags_test() {
  assert forem.sanitize_tags(["one", "two", "three", "four", "five"])
    == ["one", "two", "three", "four"]
}

pub fn forem_removes_duplicate_tags_test() {
  assert forem.sanitize_tags(["Gleam", "gleam", "dev-to"])
    == ["gleam", "dev-to"]
}

// ---------------------------------------------------------------------------
// Instance and token
// ---------------------------------------------------------------------------

pub fn forem_default_instance_is_dev_to_test() {
  assert forem.default_instance == "https://dev.to"
  assert forem.instance_from("", "") == "https://dev.to"
}

pub fn forem_instance_comes_from_dotenv_test() {
  assert forem.instance_from("FOREM_URL=https://forem.example\n", "")
    == "https://forem.example"
  assert forem.instance_from("FOREM_URL=https://forem.example/\n", "")
    == "https://forem.example"
}

pub fn forem_instance_falls_back_to_the_environment_test() {
  assert forem.instance_from("OTHER=1\n", "https://env.example/")
    == "https://env.example"
  assert forem.instance_from("FOREM_URL=\n", "https://env.example")
    == "https://env.example"
}

pub fn forem_blank_dotenv_value_is_ignored_for_the_instance_test() {
  assert forem.instance_from("FOREM_URL=   \n", "https://env.example")
    == "https://env.example"
}

pub fn forem_token_prefers_the_dotenv_file_test() {
  assert forem.token_from_sources("FOREM_API_KEY=file-key\n", "env-key")
    == Ok("file-key")
}

pub fn forem_token_ignores_a_blank_dotenv_value_test() {
  assert forem.token_from_sources("FOREM_API_KEY=\n", "env-key")
    == Ok("env-key")
  assert forem.token_from_sources("FOREM_API_KEY=   \n", "env-key")
    == Ok("env-key")
}

pub fn forem_token_falls_back_to_the_environment_test() {
  assert forem.token_from_sources("OTHER=1\n", "env-key") == Ok("env-key")
}

pub fn forem_missing_token_is_reported_test() {
  assert forem.token_from_sources("OTHER=1\n", "") == Error(forem.MissingToken)
}

// ---------------------------------------------------------------------------
// Rendering and parsing
// ---------------------------------------------------------------------------

fn sample_metadata() -> forem.Metadata {
  forem.Metadata(
    title: "Deploying a Gleam site",
    slug: "deploying-gleam",
    description: "A small walkthrough.",
    last_updated_at: "2026-11-16T03:00:00Z",
    tags: ["gleam", "dev-to"],
    featured_image: "/blog/deploying-gleam/cover-1280x720.png",
  )
}

pub fn forem_render_and_parse_round_trip_test() {
  let content =
    forem.render_toml(
      sample_metadata(),
      "## Título\n\nCuerpo\n\n![Diagrama](/blog/deploying-gleam/diagram.png)",
      "https://dev.to",
    )
  let assert Ok(article) = forem.parse_publisher_toml(content)

  assert article.title == "Deploying a Gleam site"
  assert article.description == "A small walkthrough."
  assert article.tags == ["gleam", "dev-to"]
  assert article.canonical_url == "https://ninjas.cl/blog/en/deploying-gleam/"
  assert article.main_image
    == option.Some("/blog/deploying-gleam/cover-1280x720.png")
  assert article.published
  assert article.instance == "https://dev.to"
  assert article.article_id == option.None
  assert string.contains(article.body, "Cuerpo")
}

pub fn forem_generated_file_records_the_metadata_test() {
  let assert Ok(content) =
    forem.source_to_toml(
      "./blog/deploying-gleam/index-en.djot",
      sample_source,
      "https://dev.to",
    )
  let assert Ok(article) = forem.parse_publisher_toml(content)

  assert article.canonical_url == "https://ninjas.cl/blog/en/deploying-gleam/"
  assert article.main_image
    == option.Some("/blog/deploying-gleam/cover-1280x720.png")
  assert article.published
  assert article.article_id == option.None
}

pub fn forem_body_is_converted_to_commonmark_test() {
  let assert Ok(content) =
    forem.source_to_toml(
      "./blog/deploying-gleam/index-en.djot",
      sample_source,
      "https://dev.to",
    )
  let assert Ok(article) = forem.parse_publisher_toml(content)

  assert string.contains(article.body, "**Título**")
  assert string.contains(article.body, "*énfasis*")
  assert string.contains(article.body, "/blog/deploying-gleam/diagram.png")
}

pub fn forem_fence_attributes_are_dropped_test() {
  let source =
    "---\ntitle: T\nslug: t\ndate: 2026-01-01 00:00:00 +00:00\ndescription: D\n---\n\n```go {summary=\"Mostrar\"}\npackage main\n```\n"
  let assert Ok(content) =
    forem.source_to_toml("./blog/t/index-en.djot", source, "https://dev.to")
  let assert Ok(article) = forem.parse_publisher_toml(content)

  assert string.contains(article.body, "```go\npackage main")
  assert !string.contains(article.body, "summary")
}

// ---------------------------------------------------------------------------
// Liquid tags and figure attributes
// ---------------------------------------------------------------------------

/// One body fragment's generated export, parsed back out.
fn generated_body(body: String) -> String {
  let source =
    "---\ntitle: T\nslug: t\ndate: 2026-01-01 00:00:00 +00:00\ndescription: D\n---\n\n"
    <> body
  let assert Ok(content) =
    forem.source_to_toml("./blog/t/index-en.djot", source, "https://dev.to")
  let assert Ok(article) = forem.parse_publisher_toml(content)
  article.body
}

pub fn forem_github_fences_become_embeds_test() {
  let body =
    generated_body(
      "```github\nNinjasCL/spinners | Frases para LLMs - Spinner Verbs\n```\n",
    )

  assert string.contains(
    body,
    "{% embed https://github.com/NinjasCL/spinners %}",
  )
  assert !string.contains(body, "```github")
  assert !string.contains(body, "Frases para LLMs")
}

pub fn forem_github_fence_deeper_paths_are_trimmed_test() {
  let body =
    generated_body(
      "```github\nNinjasCL-archive/wren-cli/tree/golang | Un servidor en Go\n```\n",
    )

  assert string.contains(
    body,
    "{% embed https://github.com/NinjasCL-archive/wren-cli %}",
  )
  assert !string.contains(body, "tree/golang")
}

pub fn forem_youtube_fences_become_watch_urls_test() {
  let body =
    generated_body(
      "```youtube\nJNWPsaO4PNM\n```\n\n```youtube\nhttps://youtu.be/K1rUXtmQZE8\n```\n",
    )

  assert string.contains(
    body,
    "{% embed https://www.youtube.com/watch?v=JNWPsaO4PNM %}",
  )
  assert string.contains(body, "{% embed https://youtu.be/K1rUXtmQZE8 %}")
  assert !string.contains(body, "```youtube")
}

pub fn forem_embed_fences_pass_urls_through_test() {
  let body =
    generated_body(
      "```embed\nhttps://codeberg.org/ninjas/point-of-sale | ninjas/point-of-sale | Un POS\n```\n",
    )

  assert string.contains(
    body,
    "{% embed https://codeberg.org/ninjas/point-of-sale %}",
  )
  assert !string.contains(body, "Un POS")
}

pub fn forem_ninjas_fences_embed_the_site_post_test() {
  let body =
    generated_body(
      "```ninjas\naventuras-con-emacs | Aventuras con Emacs | Un post | /blog/aventuras-con-emacs/cover.jpg\n```\n",
    )

  assert string.contains(
    body,
    "{% embed https://ninjas.cl/blog/en/aventuras-con-emacs/ %}",
  )
  assert !string.contains(body, "cover.jpg")
}

pub fn forem_untargeted_embed_fences_are_dropped_test() {
  let body = generated_body("```github\n```\n")

  assert !string.contains(body, "```github")
  assert !string.contains(body, "{% embed")
}

pub fn forem_figure_attributes_are_dropped_test() {
  let body =
    generated_body(
      "![Carmen](/blog/t/featured-1280x1152.jpg){.post-figure}\n\n"
      <> "{.post-figure-caption}\n"
      <> "> *\"Carmen Sandiego Floppy.jpg\" — Jason Scott, [CC BY 2.0](https://creativecommons.org/licenses/by/2.0)*\n",
    )

  assert string.contains(
    body,
    "![Carmen](https://ninjas.cl/blog/t/featured-1280x1152.jpg)",
  )
  assert !string.contains(body, "post-figure")
  assert string.contains(body, "Jason Scott")
}

pub fn forem_code_braces_are_preserved_test() {
  let body =
    generated_body(
      "```zig\ntry personas.put(1, Persona{.nombre = \"Camilo\"});\n```\n\n"
      <> "```heex\n{#for entry <- @entries}\n```\n",
    )

  assert string.contains(body, "Persona{.nombre = \"Camilo\"}")
  assert string.contains(body, "{#for entry <- @entries}")
}

// ---------------------------------------------------------------------------
// Image references
// ---------------------------------------------------------------------------

const post_directory = "blog/deploying-gleam"

pub fn forem_resolves_site_root_post_images_test() {
  assert forem.resolve_image(
      post_directory,
      "/blog/deploying-gleam/diagram.png",
    )
    == forem.Upload("blog/deploying-gleam/diagram.png")
}

pub fn forem_resolves_other_site_root_images_under_static_test() {
  assert forem.resolve_image(post_directory, "/img/Ninjas.png")
    == forem.Upload("static/img/Ninjas.png")
}

pub fn forem_resolves_production_urls_as_local_test() {
  assert forem.resolve_image(
      post_directory,
      "https://ninjas.cl/blog/deploying-gleam/diagram.png",
    )
    == forem.Upload("blog/deploying-gleam/diagram.png")
}

pub fn forem_leaves_external_images_unchanged_test() {
  assert forem.resolve_image(
      post_directory,
      "https://cdn.example.com/diagram.png",
    )
    == forem.Hosted("https://cdn.example.com/diagram.png")
}

pub fn forem_resolves_relative_images_against_the_post_test() {
  assert forem.resolve_image(post_directory, "diagram.png")
    == forem.Upload("blog/deploying-gleam/diagram.png")
  assert forem.resolve_image(post_directory, "./diagram.png")
    == forem.Upload("blog/deploying-gleam/diagram.png")
}

pub fn forem_does_not_upload_svg_images_test() {
  assert forem.resolve_image(post_directory, "diagram.svg")
    == forem.Hosted("https://ninjas.cl/blog/deploying-gleam/diagram.svg")
  assert forem.resolve_image(post_directory, "/img/feed.svg")
    == forem.Hosted("https://ninjas.cl/img/feed.svg")
}

pub fn forem_extracts_image_destinations_test() {
  let body =
    "![One](/blog/a/one.png)\nText\n![Two](https://cdn.example/two.png)\n"

  assert forem.image_destinations(body)
    == ["/blog/a/one.png", "https://cdn.example/two.png"]
}

pub fn forem_rewrites_image_destinations_test() {
  let body = "![One](/blog/a/one.png) and ![Two](https://cdn.example/two.png)"

  assert forem.map_image_destinations(body, fn(destination) {
      case destination {
        "/blog/a/one.png" -> "https://cdn.example/one.png"
        other -> other
      }
    })
    == "![One](https://cdn.example/one.png) and ![Two](https://cdn.example/two.png)"
}

// ---------------------------------------------------------------------------
// Multipart framing
// ---------------------------------------------------------------------------

pub fn forem_multipart_framing_keeps_binary_bytes_test() {
  let bytes = <<0xFF, 0xD8, 0xFF, 0xE0>>
  let body = forem.multipart_body("BOUND", "pic.jpg", "image/jpeg", bytes)
  let encoded = bit_array.base16_encode(body)

  assert bit_array.starts_with(body, bit_array.from_string("--BOUND\r\n"))
  assert string.contains(encoded, "FFD8FFE0")
  assert string.contains(encoded, "696D6167652F6A706567")
  assert string.ends_with(encoded, "2D2D424F554E442D2D0D0A")
}

pub fn forem_multipart_does_not_require_utf8_test() {
  let bytes = <<0xC3, 0x28>>
  let body =
    forem.multipart_body("B", "x.bin", "application/octet-stream", bytes)

  assert bit_array.is_utf8(body) == False
  assert bit_array.byte_size(body) > 2
}

// ---------------------------------------------------------------------------
// Responses and requests
// ---------------------------------------------------------------------------

pub fn forem_reads_the_article_id_from_the_response_test() {
  assert forem.article_id_from_response("{\"id\": 123}") == Ok("123")
}

pub fn forem_rejects_an_invalid_article_id_test() {
  assert forem.article_id_from_response("{\"id\": 0}")
    == Error(forem.InvalidForemResponse("the article id was not positive"))
  assert forem.article_id_from_response("not json")
    == Error(forem.InvalidForemResponse("could not read the article id"))
}

pub fn forem_reads_the_image_url_from_the_response_test() {
  assert forem.image_url_from_response(
      "{\"url\": \"https://cdn.example/i.png\"}",
    )
    == Ok("https://cdn.example/i.png")
  assert forem.image_url_from_response("{\"url\": \"\"}")
    == Error(forem.InvalidForemResponse("the uploaded image URL was empty"))
}

fn sample_article(article_id: option.Option(String)) -> forem.PublisherArticle {
  forem.PublisherArticle(
    title: "Deploying a Gleam site",
    body: "Cuerpo",
    description: "A small walkthrough.",
    tags: ["gleam", "dev-to"],
    canonical_url: "https://ninjas.cl/blog/en/deploying-gleam/",
    main_image: option.Some("https://cdn.example/cover.png"),
    published: True,
    instance: "https://dev.to",
    article_id: article_id,
  )
}

pub fn forem_creation_request_posts_a_new_article_test() {
  let assert Ok(request_data) =
    forem.article_request(sample_article(option.None), "key")

  assert request_data.method == http.Post
  assert request_data.url == "https://dev.to/api/articles"
  assert string.contains(request_data.body, "\"tags\":[\"gleam\",\"dev-to\"]")
  assert string.contains(request_data.body, "\"published\":true")
  assert string.contains(
    request_data.body,
    "\"main_image\":\"https://cdn.example/cover.png\"",
  )
}

pub fn forem_update_request_puts_the_existing_article_test() {
  let assert Ok(request_data) =
    forem.article_request(sample_article(option.Some("42")), "key")

  assert request_data.method == http.Put
  assert request_data.url == "https://dev.to/api/articles/42"
}

pub fn forem_article_request_requires_a_token_test() {
  assert forem.article_request(sample_article(option.None), "")
    == Error(forem.MissingToken)
}

pub fn forem_follows_the_instance_recorded_in_the_file_test() {
  let article =
    forem.PublisherArticle(
      ..sample_article(option.None),
      instance: "https://forem.example",
    )
  let assert Ok(request_data) = forem.article_request(article, "key")

  assert request_data.url == "https://forem.example/api/articles"
}

// ---------------------------------------------------------------------------
// Generation end to end
// ---------------------------------------------------------------------------

pub fn forem_generation_writes_the_latest_post_test() {
  let root = "./build/forem-test-latest"
  remove_root(root)
  let _ = create_post(root, "older", "2025-01-01 00:00:00 +00:00")
  let newer = create_post(root, "newer", "2026-11-16 00:00:00 -03:00")

  assert forem.generate(root, forem.Latest, "https://dev.to") == Ok(1)
  assert simplifile.is_file(newer <> "/forem.toml") == Ok(True)

  remove_root(root)
  Nil
}

pub fn forem_generation_accepts_the_forem_alias_test() {
  let root = "./build/forem-test-alias"
  remove_root(root)
  let directory =
    create_alias_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")

  assert forem.generate(
      root,
      forem.Selected("deploying-gleam"),
      "https://dev.to",
    )
    == Ok(1)
  assert simplifile.is_file(directory <> "/forem.toml") == Ok(True)

  remove_root(root)
  Nil
}

pub fn forem_default_generation_selects_the_latest_alias_post_test() {
  let root = "./build/forem-test-alias-latest"
  remove_root(root)
  let _ = create_alias_post(root, "older", "2025-01-01 00:00:00 +00:00")
  let newer = create_alias_post(root, "newer", "2026-11-16 00:00:00 -03:00")

  assert forem.generate(root, forem.Latest, "https://dev.to") == Ok(1)
  assert simplifile.is_file(newer <> "/forem.toml") == Ok(True)

  remove_root(root)
  Nil
}

pub fn forem_generation_selects_one_post_by_slug_test() {
  let root = "./build/forem-test-selected"
  remove_root(root)
  let directory =
    create_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")

  assert forem.generate(
      root,
      forem.Selected("deploying-gleam"),
      "https://dev.to",
    )
    == Ok(1)
  assert simplifile.is_file(directory <> "/forem.toml") == Ok(True)

  remove_root(root)
  Nil
}

pub fn forem_generation_selects_one_post_by_source_path_test() {
  let root = "./build/forem-test-source-path"
  remove_root(root)
  let directory =
    create_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")

  assert forem.generate(
      root,
      forem.Selected(directory <> "/index-en.djot"),
      "https://dev.to",
    )
    == Ok(1)
  assert simplifile.is_file(directory <> "/forem.toml") == Ok(True)

  remove_root(root)
  Nil
}

pub fn forem_generation_exports_every_declared_post_test() {
  let root = "./build/forem-test-all"
  remove_root(root)
  let first = create_post(root, "first", "2026-01-01 00:00:00 +00:00")
  let second = create_post(root, "second", "2026-02-01 00:00:00 +00:00")
  let undeclared = create_post(root, "undeclared", "2026-03-01 00:00:00 +00:00")
  let path = undeclared <> "/index-en.djot"
  let assert Ok(source) = simplifile.read(path)
  let assert Ok(Nil) =
    simplifile.write(
      path,
      string.replace(source, "publisher: ninjas.cl, dev.to\n", ""),
    )

  assert forem.generate(root, forem.All, "https://dev.to") == Ok(2)
  assert simplifile.is_file(first <> "/forem.toml") == Ok(True)
  assert simplifile.is_file(second <> "/forem.toml") == Ok(True)
  assert simplifile.is_file(undeclared <> "/forem.toml") == Ok(False)

  remove_root(root)
  Nil
}

pub fn forem_generation_rejects_an_undeclared_post_test() {
  let root = "./build/forem-test-undeclared"
  remove_root(root)
  let directory = create_post(root, "site-only", "2026-11-16 00:00:00 -03:00")
  let path = directory <> "/index-en.djot"
  let assert Ok(source) = simplifile.read(path)
  let assert Ok(Nil) =
    simplifile.write(
      path,
      string.replace(source, "publisher: ninjas.cl, dev.to\n", ""),
    )

  assert forem.generate(root, forem.Selected("site-only"), "https://dev.to")
    == Error(forem.PublisherNotDeclared(path))
  assert simplifile.is_file(directory <> "/forem.toml") == Ok(False)

  remove_root(root)
  Nil
}

pub fn forem_generation_reports_a_missing_post_test() {
  let root = "./build/forem-test-missing"
  remove_root(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)

  assert forem.generate(root, forem.Selected("no-existe"), "https://dev.to")
    == Error(forem.PostNotFound(root <> "/no-existe"))

  remove_root(root)
  Nil
}

pub fn forem_generation_without_eligible_posts_reports_none_test() {
  let root = "./build/forem-test-none"
  remove_root(root)
  let assert Ok(Nil) = simplifile.create_directory_all(root)

  assert forem.generate(root, forem.Latest, "https://dev.to")
    == Error(forem.NoEnglishPosts(root))

  remove_root(root)
  Nil
}

// ---------------------------------------------------------------------------
// Publication end to end with a fake transport
// ---------------------------------------------------------------------------

const image_prefix = "https://dev.to/uploads/"

fn fake_transport() -> forem.Transport {
  forem.Transport(
    article: fn(_request, _token) { Ok("123") },
    image: fn(path, _token, _instance) { Ok(image_prefix <> path) },
  )
}

pub fn forem_publication_creates_and_persists_the_article_test() {
  let root = "./build/forem-test-publish"
  remove_root(root)
  let directory =
    create_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")
  write_image(directory, "diagram.png")
  assert forem.generate(
      root,
      forem.Selected("deploying-gleam"),
      "https://dev.to",
    )
    == Ok(1)

  assert forem.publish_with(
      root,
      forem.Selected("deploying-gleam"),
      "key",
      fake_transport(),
    )
    == Ok(1)

  let assert Ok(content) = simplifile.read(directory <> "/forem.toml")
  let assert Ok(article) = forem.parse_publisher_toml(content)

  assert article.article_id == option.Some("123")
  assert article.main_image
    == option.Some(image_prefix <> "blog/deploying-gleam/cover-1280x720.png")
  assert string.contains(
    article.body,
    image_prefix <> "blog/deploying-gleam/diagram.png",
  )

  remove_root(root)
  Nil
}

pub fn forem_publication_accepts_the_forem_alias_test() {
  let root = "./build/forem-test-publish-alias"
  remove_root(root)
  let directory =
    create_alias_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")
  assert forem.generate(
      root,
      forem.Selected("deploying-gleam"),
      "https://dev.to",
    )
    == Ok(1)

  assert forem.publish_with(root, forem.Latest, "key", fake_transport())
    == Ok(1)

  let assert Ok(content) = simplifile.read(directory <> "/forem.toml")
  let assert Ok(article) = forem.parse_publisher_toml(content)
  assert article.article_id == option.Some("123")

  remove_root(root)
  Nil
}

pub fn forem_publication_updates_a_stored_article_test() {
  let root = "./build/forem-test-update"
  remove_root(root)
  let directory =
    create_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")
  assert forem.generate(
      root,
      forem.Selected("deploying-gleam"),
      "https://dev.to",
    )
    == Ok(1)
  let path = directory <> "/forem.toml"
  let assert Ok(content) = simplifile.read(path)
  let assert Ok(Nil) =
    simplifile.write(
      path,
      string.replace(
        content,
        "forem_article_id = \"\"",
        "forem_article_id = \"42\"",
      ),
    )

  assert forem.publish_with(
      root,
      forem.Selected("deploying-gleam"),
      "key",
      fake_transport(),
    )
    == Ok(1)

  let assert Ok(updated) = simplifile.read(path)
  let assert Ok(article) = forem.parse_publisher_toml(updated)
  assert article.article_id == option.Some("42")

  remove_root(root)
  Nil
}

pub fn forem_publication_reuses_already_hosted_urls_test() {
  let root = "./build/forem-test-reuse"
  remove_root(root)
  let directory = root <> "/deploying-gleam"
  let assert Ok(Nil) = simplifile.create_directory_all(directory)
  let metadata =
    forem.Metadata(
      title: "T",
      slug: "deploying-gleam",
      description: "D",
      last_updated_at: "2026-11-16T03:00:00Z",
      tags: ["gleam"],
      featured_image: "https://dev.to/uploads/cover.png",
    )
  let content =
    forem.render_toml(
      metadata,
      "![Diagrama](https://dev.to/uploads/diagram.png)",
      "https://dev.to",
    )
  let assert Ok(Nil) =
    simplifile.write(directory <> "/index-en.djot", sample_source)
  let assert Ok(Nil) = simplifile.write(directory <> "/forem.toml", content)

  let failing_images =
    forem.Transport(
      article: fn(_request, _token) { Ok("1") },
      image: fn(path, _token, _instance) {
        Error(forem.ImageRejected(path, 400, "should not upload"))
      },
    )

  assert forem.publish_with(root, forem.All, "key", failing_images) == Ok(1)

  let assert Ok(updated) = simplifile.read(directory <> "/forem.toml")
  let assert Ok(article) = forem.parse_publisher_toml(updated)
  assert article.main_image == option.Some("https://dev.to/uploads/cover.png")
  assert string.contains(article.body, "https://dev.to/uploads/diagram.png")

  remove_root(root)
  Nil
}

pub fn forem_failed_upload_persists_nothing_test() {
  let root = "./build/forem-test-failed-upload"
  remove_root(root)
  let directory =
    create_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")
  assert forem.generate(
      root,
      forem.Selected("deploying-gleam"),
      "https://dev.to",
    )
    == Ok(1)
  let path = directory <> "/forem.toml"
  let assert Ok(before) = simplifile.read(path)

  let failing_images =
    forem.Transport(
      article: fn(_request, _token) { Ok("1") },
      image: fn(image_path, _token, _instance) {
        Error(forem.ImageRejected(image_path, 422, "rejected"))
      },
    )

  assert forem.publish_with(
      root,
      forem.Selected("deploying-gleam"),
      "key",
      failing_images,
    )
    == Error(forem.ImageRejected(
      "blog/deploying-gleam/diagram.png",
      422,
      "rejected",
    ))

  let assert Ok(after) = simplifile.read(path)
  assert after == before

  remove_root(root)
  Nil
}

pub fn forem_publication_skips_undeclared_posts_test() {
  let root = "./build/forem-test-publish-undeclared"
  remove_root(root)
  let directory = create_post(root, "site-only", "2026-11-16 00:00:00 -03:00")
  assert forem.generate(root, forem.Selected("site-only"), "https://dev.to")
    == Ok(1)
  let path = directory <> "/index-en.djot"
  let assert Ok(source) = simplifile.read(path)
  let assert Ok(Nil) =
    simplifile.write(
      path,
      string.replace(source, "publisher: ninjas.cl, dev.to\n", ""),
    )

  assert forem.publish_with(
      root,
      forem.Selected("site-only"),
      "key",
      fake_transport(),
    )
    == Error(forem.PublisherNotDeclared(path))

  remove_root(root)
  Nil
}

pub fn forem_publication_reports_a_missing_file_test() {
  let root = "./build/forem-test-publish-missing"
  remove_root(root)
  let directory =
    create_post(root, "deploying-gleam", "2026-11-16 00:00:00 -03:00")

  assert forem.publish_with(
      root,
      forem.Selected("deploying-gleam"),
      "key",
      fake_transport(),
    )
    == Error(forem.ForemFileNotFound(directory <> "/forem.toml"))

  remove_root(root)
  Nil
}

// ---------------------------------------------------------------------------
// Upload pacing and retries
// ---------------------------------------------------------------------------

pub fn forem_upload_pauses_after_an_accepted_image_test() {
  let result =
    forem.upload_with_retry(
      1,
      fn(_attempt) { Ok("https://dev.to/uploads/diagram.png") },
      fn(milliseconds) {
        assert milliseconds == forem.upload_settle_milliseconds
        Nil
      },
    )

  assert result == Ok("https://dev.to/uploads/diagram.png")
}

pub fn forem_upload_retries_until_the_third_attempt_test() {
  let result =
    forem.upload_with_retry(
      1,
      fn(attempt) {
        case attempt < forem.upload_attempts {
          True ->
            Error(forem.ImageRejected(
              "blog/deploying-gleam/diagram.png",
              429,
              "slow down",
            ))
          False -> Ok("https://dev.to/uploads/diagram.png")
        }
      },
      fn(_milliseconds) { Nil },
    )

  assert result == Ok("https://dev.to/uploads/diagram.png")
}

pub fn forem_upload_stops_after_three_rate_limited_attempts_test() {
  let result =
    forem.upload_with_retry(
      1,
      fn(attempt) {
        case attempt <= forem.upload_attempts {
          True ->
            Error(forem.ImageRejected(
              "blog/deploying-gleam/diagram.png",
              429,
              "slow down",
            ))
          False -> Ok("unexpected fourth attempt")
        }
      },
      fn(_milliseconds) { Nil },
    )

  assert result
    == Error(forem.ImageRejected(
      "blog/deploying-gleam/diagram.png",
      429,
      "slow down",
    ))
}

pub fn forem_retry_pauses_grow_and_stop_test() {
  assert forem.retry_pause(1) == option.Some(forem.upload_retry_milliseconds)
  assert forem.retry_pause(2)
    == option.Some(forem.upload_retry_milliseconds * 2)
  assert forem.retry_pause(3) == option.None
}

pub fn forem_upload_does_not_retry_other_failures_test() {
  let result =
    forem.upload_with_retry(
      1,
      fn(_attempt) {
        Error(forem.ImageRejected(
          "blog/deploying-gleam/diagram.png",
          422,
          "rejected",
        ))
      },
      fn(_milliseconds) { panic as "a rejected upload must not pause" },
    )

  assert result
    == Error(forem.ImageRejected(
      "blog/deploying-gleam/diagram.png",
      422,
      "rejected",
    ))
}
