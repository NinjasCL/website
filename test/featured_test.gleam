import gleam/list
import gleam/option
import gleam/string
import tools/featured

const draft_source = "---\n"
  <> "title: Mi entrada\n"
  <> "slug: mi-entrada\n"
  <> "date: 2026-12-01 13:30:15 +00:00\n"
  <> "description: Descripción pendiente.\n"
  <> "featured_image: /img/Ninjas.png\n"
  <> "tags: general\n"
  <> "---\n\n"
  <> "Escribe aquí el contenido en djot.\n"

pub fn parse_defaults_to_the_latest_draft_and_a_random_potd_test() {
  assert featured.parse_command([])
    == Ok(featured.Run(option.None, False, False, featured.RandomPotd))
}

pub fn parse_accepts_a_post_and_search_words_test() {
  assert featured.parse_command(["mi-entrada", "--search", "lago", "niebla"])
    == Ok(featured.Run(
      option.Some("mi-entrada"),
      False,
      False,
      featured.Search("lago niebla"),
    ))
  assert featured.parse_command(["blog/otra", "--search", "castillo"])
    == Ok(featured.Run(
      option.Some("blog/otra"),
      False,
      False,
      featured.Search("castillo"),
    ))
}

pub fn parse_accepts_one_exact_url_test() {
  assert featured.parse_command([
      "--url",
      "https://commons.wikimedia.org/wiki/File:A.jpg",
    ])
    == Ok(featured.Run(
      option.None,
      False,
      False,
      featured.FromUrl("https://commons.wikimedia.org/wiki/File:A.jpg"),
    ))
}

pub fn parse_scopes_the_target_to_published_posts_with_blog_test() {
  assert featured.parse_command(["--blog"])
    == Ok(featured.Run(option.None, True, False, featured.RandomPotd))
  assert featured.parse_command(["mi-post", "--blog", "--force"])
    == Ok(featured.Run(option.Some("mi-post"), True, True, featured.RandomPotd))
  assert featured.parse_command(["--blog", "--blog"]) |> is_invalid_arguments
}

pub fn parse_accepts_force_alone_test() {
  assert featured.parse_command(["--force"])
    == Ok(featured.Run(option.None, False, True, featured.RandomPotd))
  assert featured.parse_command(["--force", "--force"]) |> is_invalid_arguments
}

pub fn parse_rejects_conflicting_or_incomplete_options_test() {
  assert featured.parse_command([
      "--search",
      "lago",
      "--url",
      "https://example.org/a.png",
    ])
    |> is_invalid_arguments
  assert featured.parse_command(["--search"]) |> is_invalid_arguments
  assert featured.parse_command(["--url"]) |> is_invalid_arguments
  assert featured.parse_command(["--nope", "lago"]) |> is_invalid_arguments
  assert featured.parse_command(["a", "b", "--search", "x"])
    |> is_invalid_arguments
}

pub fn parse_supports_help_test() {
  assert featured.parse_command(["--help"]) == Ok(featured.Help)
}

pub fn potd_template_yields_its_filename_test() {
  // The shape Commons returns for Template:Potd/YYYY-MM-DD.
  assert featured.extract_potd_filename(
      "{{Potd filename|1=Lago del Rey, Alemania, 2019-05-17, DD 53-57 PAN.jpg <!-- FILENAME HERE, e.g. Foo.jpg  -->\n<!--DON'T EDIT BELOW THIS LINE. IT FILLS OUT THE REST FOR YOU. \n-->|2=2026|3=12|4=01}}",
    )
    == Ok("Lago del Rey, Alemania, 2019-05-17, DD 53-57 PAN.jpg")
  assert featured.extract_potd_filename(
      "{{Potd filename|1=Foo.jpg|2=2026|3=12|4=01}}",
    )
    == Ok("Foo.jpg")
  assert featured.extract_potd_filename("{{Potd filename}}") == Error(Nil)
}

pub fn commons_urls_resolve_to_file_titles_test() {
  assert featured.commons_file_title(
      "https://commons.wikimedia.org/wiki/File:Lago_del_Rey,_Alemania,_2019-05-17,_DD_53-57_PAN.jpg",
    )
    == option.Some("File:Lago del Rey, Alemania, 2019-05-17, DD 53-57 PAN.jpg")
  assert featured.commons_file_title(
      "https://upload.wikimedia.org/wikipedia/commons/b/b3/Example.jpg",
    )
    == option.Some("File:Example.jpg")
  // A thumbnail names the original, not the scaled copy.
  assert featured.commons_file_title(
      "https://upload.wikimedia.org/wikipedia/commons/thumb/b/b3/Example.jpg/500px-Example.jpg",
    )
    == option.Some("File:Example.jpg")
  // A share link from the media viewer: the #/media/File: fragment names
  // the file while the path names the gallery page carrying it.
  assert featured.commons_file_title(
      "https://commons.wikimedia.org/wiki/Commons:Explore/Pictures#/media/File:Blue-tailed_Bee-eater_&_dragonfly,_Keraniganj,_Narayanganj_district,_Bangladesh.jpg",
    )
    == option.Some(
      "File:Blue-tailed Bee-eater & dragonfly, Keraniganj, Narayanganj district, Bangladesh.jpg",
    )
  // The gallery page alone names no file.
  assert featured.commons_file_title(
      "https://commons.wikimedia.org/wiki/Commons:Explore/Pictures",
    )
    == option.None
  assert featured.upload_file_name(
      "thumb/b/b3/Lago_del_Rey%2C_Alemania.jpg/500px-Lago_del_Rey%2C_Alemania.jpg",
    )
    == "Lago del Rey, Alemania.jpg"
  assert featured.commons_file_title("https://example.org/pictures/cover.jpg")
    == option.None
}

pub fn percent_decode_restores_encoded_text_test() {
  assert featured.percent_decode("File:Lago%20del%20Rey%2C%20Alemania.jpg")
    == "File:Lago del Rey, Alemania.jpg"
  assert featured.percent_decode("Na%C3%AFve.jpg") == "Naïve.jpg"
  // A `%` that starts no valid escape stays literal.
  assert featured.percent_decode("100%") == "100%"
  assert featured.percent_decode("a b") == "a b"
}

pub fn artist_markup_strips_to_plain_text_test() {
  assert featured.strip_html(
      "<bdi><a href=\"https://www.wikidata.org/wiki/Q28147777\" class=\"extiw\" title=\"d:Q28147777\"><span title=\"Spanish photographer\">Diego Delso</span></a></bdi>",
    )
    == "Diego Delso"
  // Some files carry the markup entity-escaped.
  assert featured.strip_html(
      "&lt;a href=\"https://example.org\"&gt;Diego Delso&lt;/a&gt;",
    )
    == "Diego Delso"
  assert featured.strip_html("Tom &amp; Jerry") == "Tom & Jerry"
  assert featured.strip_html("") == ""
}

pub fn supported_extensions_test() {
  assert featured.supported_extension("File:Foto.JPG") == Ok("jpg")
  assert featured.supported_extension("foto.jpeg") == Ok("jpg")
  assert featured.supported_extension("foto.png") == Ok("png")
  assert featured.supported_extension("foto.webp") == Ok("webp")
  assert featured.supported_extension("logo.svg") == Ok("svg")
  assert featured.supported_extension("foto.tiff") == Error(Nil)
}

pub fn cover_filenames_follow_the_derivative_convention_test() {
  assert featured.cover_filename("jpg") == "cover-1280x720.jpg"
  assert featured.cover_filename("svg") == "cover-1280x720.png"
}

/// The OpenGraph derivative follows the same convention as the cover: the
/// fixed 1200x630 social-card stem with the source's own extension, and a
/// PNG when the source is an SVG the pipeline rasterizes.
pub fn opengraph_filenames_follow_the_derivative_convention_test() {
  assert featured.opengraph_filename("jpg") == "opengraph-1200x630.jpg"
  assert featured.opengraph_filename("svg") == "opengraph-1200x630.png"
}

/// A re-run replaces every image an earlier run left behind — the cover,
/// the OpenGraph derivative, the size-named featured family, and the
/// legacy unnamed original — and nothing else in the directory.
pub fn replaced_images_cover_all_derivatives_test() {
  assert featured.is_replaced_image("cover-1280x720.png")
  assert featured.is_replaced_image("opengraph-1200x630.jpg")
  assert featured.is_replaced_image("featured-1280x853.png")
  assert featured.is_replaced_image("featured.png")
  assert featured.is_replaced_image("photo.tiff") == False
  assert featured.is_replaced_image("notes.txt") == False
  assert featured.is_replaced_image("opengraph-1200x630.txt") == False
}

pub fn meta_titles_read_as_the_images_own_name_test() {
  assert featured.plain_file_title("File:Lago del Rey.jpg")
    == "Lago del Rey.jpg"
  assert featured.plain_file_title("Lago del Rey.jpg") == "Lago del Rey.jpg"
  assert featured.url_title("https://example.org/pics/a%20b.png?w=100")
    == "a b.png"
  assert featured.url_title("https://example.org/") == "Desconocido"
}

pub fn confirmation_answers_test() {
  assert featured.confirmed("y")
  assert featured.confirmed(" Y ")
  assert featured.confirmed("sí")
  assert featured.confirmed("si")
  assert !featured.confirmed("")
  assert !featured.confirmed("n")
  assert !featured.confirmed("nope")
}

pub fn update_frontmatter_replaces_the_cover_and_adds_the_meta_test() {
  let meta = "'{\"url\":\"https://commons.wikimedia.org/wiki/File:A.jpg\"}'"

  let assert Ok(updated) =
    featured.update_frontmatter(
      draft_source,
      "/blog/mi-entrada/cover-1280x720.jpg",
      meta,
    )

  assert updated
    |> has_line("featured_image: /blog/mi-entrada/cover-1280x720.jpg")
  assert updated
    |> has_line(
      "featured_image_meta: '{\"url\":\"https://commons.wikimedia.org/wiki/File:A.jpg\"}'",
    )
  // The placeholder line is gone; the body is kept.
  assert updated |> has_line("featured_image: /img/Ninjas.png") == False
  assert updated |> string.contains("Escribe aquí el contenido en djot.")
}

pub fn update_frontmatter_replaces_an_existing_meta_test() {
  let source =
    "---\n"
    <> "title: Otra\n"
    <> "featured_image: /blog/otra/cover-1280x720.png\n"
    <> "featured_image_meta: '{\"url\":\"old\"}'\n"
    <> "---\n"
  let assert Ok(updated) =
    featured.update_frontmatter(
      source,
      "/blog/otra/cover-1280x720.jpg",
      "'new'",
    )

  // One featured_image and one meta line, nothing duplicated.
  let assert [_, _, _, _, _, _] = string.split(updated, "\n")
  assert updated |> has_line("featured_image_meta: 'new'")
  assert updated |> has_line("featured_image_meta: '{\"url\":\"old\"}'")
    == False
}

pub fn update_frontmatter_requires_a_frontmatter_block_test() {
  assert featured.update_frontmatter("Just prose, no block.", "/x", "'y'")
    == Error(Nil)
  assert featured.update_frontmatter("---\nunclosed", "/x", "'y'") == Error(Nil)
}

pub fn meta_json_records_title_url_author_and_license_test() {
  let json =
    featured.meta_to_json(featured.Meta(
      title: "Lago del Rey.jpg",
      url: "https://commons.wikimedia.org/wiki/File:Lago_del_Rey.jpg",
      author: "Diego Delso",
      license: "CC BY-SA 4.0",
      license_url: option.Some("https://creativecommons.org/licenses/by-sa/4.0"),
    ))
  assert json |> string.contains("\"title\":\"Lago del Rey.jpg\"")
  assert json
    |> string.contains(
      "\"url\":\"https://commons.wikimedia.org/wiki/File:Lago_del_Rey.jpg\"",
    )
  assert json |> string.contains("\"author\":\"Diego Delso\"")
  assert json |> string.contains("\"license\":\"CC BY-SA 4.0\"")
  assert json
    |> string.contains(
      "\"license_url\":\"https://creativecommons.org/licenses/by-sa/4.0\"",
    )

  let without_url =
    featured.meta_to_json(featured.Meta(
      title: "a.png",
      url: "https://example.org/a.png",
      author: "Desconocido",
      license: "Desconocida",
      license_url: option.None,
    ))
  assert without_url |> string.contains("license_url") == False
}

// --- The body figure ---------------------------------------------------------

fn commons_meta() -> featured.Meta {
  featured.Meta(
    title: "Ada Lovelace portrait.jpg",
    url: "https://commons.wikimedia.org/wiki/File:Ada_Lovelace_portrait.jpg",
    author: "Alfred Edward Chalon",
    license: "Public domain",
    license_url: option.None,
  )
}

pub fn figure_block_renders_the_image_and_the_quote_test() {
  let block =
    featured.figure_block(
      "/blog/mi-entrada/featured-1280x853.jpg",
      commons_meta(),
    )
  let assert [image, "", attribute, quote] = string.split(block, "\n")

  assert image
    == "![Ada Lovelace portrait](/blog/mi-entrada/featured-1280x853.jpg){.post-figure}"
  assert attribute == "{.post-figure-caption}"
  assert quote
    == "> *\"Ada Lovelace portrait.jpg\" — Alfred Edward Chalon, Public domain"
    <> " — [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Ada_Lovelace_portrait.jpg)*"
}

pub fn figure_quote_links_the_license_when_one_is_known_test() {
  let block =
    featured.figure_block(
      "/blog/mi-entrada/featured-1280x960.jpg",
      featured.Meta(
        title: "Lago del Rey.jpg",
        url: "https://commons.wikimedia.org/wiki/File:Lago_del_Rey.jpg",
        author: "Diego Delso",
        license: "CC BY-SA 4.0",
        license_url: option.Some(
          "https://creativecommons.org/licenses/by-sa/4.0",
        ),
      ),
    )

  assert block
    |> string.contains(
      ", [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) — ",
    )
}

pub fn insert_figure_opens_a_fresh_body_test() {
  let assert Ok(updated) =
    featured.insert_figure(
      draft_source,
      "mi-entrada",
      "/blog/mi-entrada/featured-1280x853.jpg",
      commons_meta(),
    )

  assert updated
    |> has_line(
      "![Ada Lovelace portrait](/blog/mi-entrada/featured-1280x853.jpg){.post-figure}",
    )
  assert updated
    |> has_line(
      "> *\"Ada Lovelace portrait.jpg\" — Alfred Edward Chalon, Public domain"
      <> " — [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Ada_Lovelace_portrait.jpg)*",
    )
  // The frontmatter keeps its fields and the body keeps its prose.
  assert updated |> has_line("title: Mi entrada")
  assert updated |> has_line("slug: mi-entrada")
  assert updated |> string.contains("Escribe aquí el contenido en djot.")
  // The figure sits before the body, separated by one blank line.
  assert updated |> string.contains(")*\n\nEscribe aquí el contenido en djot.")
}

pub fn insert_figure_replaces_the_previous_run_figure_test() {
  let assert Ok(first_run) =
    featured.insert_figure(
      draft_source,
      "mi-entrada",
      "/blog/mi-entrada/featured-1280x853.jpg",
      commons_meta(),
    )
  let assert Ok(second_run) =
    featured.insert_figure(
      first_run,
      "mi-entrada",
      "/blog/mi-entrada/featured-900x600.png",
      featured.Meta(
        title: "Otra imagen.png",
        url: "https://example.org/a/otra.png",
        author: "Desconocido",
        license: "Desconocida",
        license_url: option.None,
      ),
    )

  // Exactly one figure, the new one; the old asset and caption are gone.
  assert string.split(second_run, "{.post-figure}") |> list.length == 2
  assert second_run |> string.contains("featured-1280x853.jpg") == False
  assert second_run |> string.contains("Ada Lovelace") == False
  assert second_run
    |> has_line(
      "![Otra imagen](/blog/mi-entrada/featured-900x600.png){.post-figure}",
    )
  assert second_run |> string.contains("Escribe aquí el contenido en djot.")
}

pub fn insert_figure_keeps_unrelated_first_images_test() {
  let source =
    "---\n"
    <> "title: Mi entrada\n"
    <> "slug: mi-entrada\n"
    <> "---\n\n"
    <> "![Mi foto](/blog/mi-entrada/foto-personal.jpg)\n\n"
    <> "Cuerpo del post.\n"
  let assert Ok(updated) =
    featured.insert_figure(
      source,
      "mi-entrada",
      "/blog/mi-entrada/featured-1280x853.jpg",
      commons_meta(),
    )

  assert updated |> has_line("![Mi foto](/blog/mi-entrada/foto-personal.jpg)")
  assert updated |> has_line("Cuerpo del post.")
}

pub fn insert_figure_requires_a_frontmatter_block_test() {
  assert featured.insert_figure("Just prose.", "x", "/y", commons_meta())
    == Error(Nil)
  assert featured.insert_figure("---\nunclosed", "x", "/y", commons_meta())
    == Error(Nil)
}

pub fn alt_text_strips_the_extension_and_sanitizes_brackets_test() {
  assert featured.alt_text("Ada Lovelace portrait.jpg")
    == "Ada Lovelace portrait"
  assert featured.alt_text("Diagrama [v2] final.png") == "Diagrama (v2) final"
  assert featured.alt_text("sin extension") == "sin extension"
  assert featured.alt_text("a.b.c.webp") == "a.b.c"
}

pub fn source_labels_follow_the_embed_convention_test() {
  assert featured.source_label("https://commons.wikimedia.org/wiki/File:A.jpg")
    == "Wikimedia Commons"
  assert featured.source_label("https://www.example.org/a.png") == "example.org"
  assert featured.source_label("https://cdn.example.org/a.png")
    == "cdn.example.org"
}

fn has_line(source: String, line: String) -> Bool {
  list.contains(string.split(source, "\n"), line)
}

fn is_invalid_arguments(
  parsed: Result(featured.Command, featured.Error),
) -> Bool {
  case parsed {
    Error(featured.InvalidArguments(_)) -> True
    _ -> False
  }
}
