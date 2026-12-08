//// Download a Wikimedia Commons image as a post's featured image.
////
//// The command selects one image — a random Commons picture of the day by
//// default, a Commons file search with `--search WORDS`, or an exact image
//// with `--url URL` — and lands it in a post directory as three derivatives
//// rendered by the tools/optimize pipeline: the width-capped original
//// `featured-<W>x<H>.<ext>` (1280 pixels wide at most, proportions kept),
//// the 1280x720 center-crop cover `cover-1280x720.<ext>`, and the
//// 1200x630 social-card OpenGraph derivative `opengraph-1200x630.<ext>`.
//// The cover becomes `featured_image` in every `index*.djot` variant's
//// frontmatter, and `featured_image_meta` records the image's title, its
//// file page, the author, and the license as one JSON string. The default
//// variant's body opens with the figure — the featured derivative at the
//// post column's full width, its attribution quoted below it.
////
//// The target post defaults to the most recently modified draft; a slug or
//// path argument selects any other post directory, and `--blog` scopes the
//// default and a bare slug to the published posts under `blog/`. Images a
//// previous run left behind are replaced only after a confirmation prompt,
//// or without asking with `--force`.
////
//// Usage: gleam run -m tools/featured -- [post] [--blog] [--force]
////   [--search WORDS | --url URL]

import gleam/bit_array
import gleam/dict
import gleam/dynamic/decode
import gleam/float
import gleam/http/request
import gleam/http/response
import gleam/httpc
import gleam/int
import gleam/io
import gleam/json
import gleam/list
import gleam/option.{type Option}
import gleam/result
import gleam/string
import gleam/time/calendar
import gleam/time/duration
import gleam/time/timestamp
import ninjas/drafts
import simplifile

/// The Commons API endpoint every metadata request goes through.
const commons_api = "https://commons.wikimedia.org/w/api.php"

/// Wikimedia rejects requests without a recognizable user agent, so every
/// request identifies the site and a contact.
const user_agent = "ninjas.cl-featured/1.0 (+https://ninjas.cl; @CLSource)"

const api_timeout_ms = 30_000

const download_timeout_ms = 120_000

/// How many random days to try before giving up on a picture of the day.
const potd_attempts = 8

/// The first day a random picture of the day may come from: 2010-01-01 UTC.
/// Older pictures are more often low-resolution scans.
const potd_epoch_unix_seconds = 1_262_304_000

pub type Error {
  InvalidArguments(reason: String)
  PostDirectoryNotFound(selector: String)
  PostSourceMissing(path: String)
  FrontmatterMissing(path: String)
  CouldNotRead(path: String, reason: simplifile.FileError)
  CouldNotWrite(path: String, reason: simplifile.FileError)
  OverwriteDeclined(directory: String)
  NoUsableResults(query: String)
  PotdExhausted
  ApiRequestFailed(reason: String)
  ApiResponseInvalid(reason: String)
  DownloadFailed(url: String, reason: String)
  CoverCommandFailed(command: String, output: String)
  OpengraphCommandFailed(command: String, output: String)
  ResizeCommandFailed(command: String, output: String)
}

/// How the image to download is chosen.
pub type Selection {
  /// A random Commons picture of the day.
  RandomPotd
  /// A Commons file search; one supported result is picked at random.
  Search(query: String)
  /// One exact image: a Commons file page, a Commons upload URL, or any
  /// direct image URL.
  FromUrl(url: String)
}

/// What the command was asked to do.
pub type Command {
  Help
  Run(post: Option(String), blog: Bool, force: Bool, selection: Selection)
}

/// One Commons file with the attribution the site must preserve.
type ImageInfo {
  ImageInfo(
    title: String,
    file_url: String,
    page_url: String,
    mime: String,
    attribution: String,
    license: String,
    license_url: Option(String),
  )
}

/// The image the run works with: one described Commons file, or a direct
/// URL whose author and license are unknown.
type Selected {
  Commons(info: ImageInfo)
  Direct(url: String, ext: String)
}

/// The attribution recorded in `featured_image_meta`.
pub type Meta {
  Meta(
    title: String,
    url: String,
    author: String,
    license: String,
    license_url: Option(String),
  )
}

/// The target post: its directory on disk and the slug its pages serve at.
type Post {
  Post(directory: String, slug: String)
}

/// Gleam strings are binaries, while the shell runs through Erlang. The FFI
/// returns the command's output; the exit status is checked by verifying the
/// command's effect on disk.
@external(erlang, "featured_ffi", "shell_command")
fn shell_command(command: String) -> String

/// One line from standard input, empty at end-of-file. The FFI is needed
/// because the standard library's io module only writes.
@external(erlang, "featured_ffi", "read_line")
fn read_line(prompt: String) -> String

/// Whether an answer to a confirmation prompt means yes. Spanish answers
/// are accepted with and without the accent; an empty answer — including
/// end-of-file — declines, so an unattended run never overwrites.
pub fn confirmed(answer: String) -> Bool {
  case string.lowercase(string.trim(answer)) {
    "y" | "yes" | "s" | "si" | "sí" -> True
    _ -> False
  }
}

/// A random integer in `1..max`, from the Erlang runtime's own `rand`
/// module — the same direct-FFI pattern the site's clock and shuffle use.
@external(erlang, "rand", "uniform")
fn random_uniform(max: Int) -> Int

pub fn main() {
  case drafts.command_line_arguments() |> parse_command {
    Ok(Help) -> print_usage()
    Error(error) -> {
      io.println_error("featured: " <> describe_error(error))
      print_usage()
    }
    Ok(Run(post, blog, force, selection)) ->
      case run(post, blog, force, selection) {
        Ok(Nil) -> Nil
        Error(error) -> io.println_error("featured: " <> describe_error(error))
      }
  }
}

/// Parse the command line into a target post and an image selection.
///
/// The post selector comes first, then the options: `--blog` and `--force`
/// are standalone flags, `--search` takes every following word up to the
/// next option, `--url` takes exactly one argument, and no selection option
/// at all means a random picture of the day.
pub fn parse_command(arguments: List(String)) -> Result(Command, Error) {
  do_parse_command(
    arguments,
    option.None,
    False,
    False,
    option.None,
    option.None,
  )
}

fn do_parse_command(
  arguments: List(String),
  post: Option(String),
  blog: Bool,
  force: Bool,
  search: Option(String),
  url: Option(String),
) -> Result(Command, Error) {
  case arguments {
    [] ->
      case search, url {
        option.Some(_), option.Some(_) ->
          Error(InvalidArguments("choose either --search or --url, not both"))
        option.None, option.None -> Ok(Run(post, blog, force, RandomPotd))
        option.Some(words), option.None ->
          Ok(Run(post, blog, force, Search(words)))
        option.None, option.Some(link) ->
          Ok(Run(post, blog, force, FromUrl(link)))
      }
    ["--help", ..] -> Ok(Help)
    ["--blog", ..rest] ->
      case blog {
        True -> Error(InvalidArguments("--blog can only be given once"))
        False -> do_parse_command(rest, post, True, force, search, url)
      }
    ["--force", ..rest] ->
      case force {
        True -> Error(InvalidArguments("--force can only be given once"))
        False -> do_parse_command(rest, post, blog, True, search, url)
      }
    ["--search", ..rest] ->
      case search {
        option.Some(_) ->
          Error(InvalidArguments("--search can only be given once"))
        option.None -> {
          let #(words, remaining) = split_flags(rest)
          case words {
            [] -> Error(InvalidArguments("--search needs at least one word"))
            _ ->
              do_parse_command(
                remaining,
                post,
                blog,
                force,
                option.Some(string.join(words, " ")),
                url,
              )
          }
        }
      }
    ["--url", ..rest] ->
      case url {
        option.Some(_) ->
          Error(InvalidArguments("--url can only be given once"))
        option.None ->
          case rest {
            [] -> Error(InvalidArguments("--url needs an image URL"))
            [link, ..remaining] ->
              do_parse_command(
                remaining,
                post,
                blog,
                force,
                search,
                option.Some(link),
              )
          }
      }
    [argument, ..rest] ->
      case string.starts_with(argument, "--") {
        True -> Error(InvalidArguments("unknown option: " <> argument))
        False ->
          case post {
            option.Some(_) ->
              Error(InvalidArguments("only one post can be selected"))
            option.None ->
              do_parse_command(
                rest,
                option.Some(argument),
                blog,
                force,
                search,
                url,
              )
          }
      }
  }
}

/// Split the arguments after `--search` into its words and whatever follows
/// the next `--` option, so a search can be combined with later options.
fn split_flags(arguments: List(String)) -> #(List(String), List(String)) {
  case arguments {
    [] -> #([], [])
    [first, ..rest] ->
      case string.starts_with(first, "--") {
        True -> #([], arguments)
        False -> {
          let #(words, remaining) = split_flags(rest)
          #([first, ..words], remaining)
        }
      }
  }
}

/// Resolve the post directory the image lands in. Without a selector the
/// most recently modified draft is used — the most recently modified
/// published post with `--blog`. An explicit selector may be a path, a
/// slug under `drafts/`, or, with `--blog`, a slug under `blog/`.
fn resolve_post(selector: Option(String), blog: Bool) -> Result(Post, Error) {
  case selector, blog {
    option.None, False ->
      latest_post("./drafts", "drafts/ (no drafts to default to)")
    option.None, True ->
      latest_post("./blog", "blog/ (no published posts to default to)")
    option.Some(raw), _ -> {
      let selector = string.trim(raw)
      let base = drop_trailing_slash(selector)
      let candidates = case blog {
        True -> [base, "./blog/" <> base]
        False -> [base, "./drafts/" <> base]
      }
      case
        list.find(candidates, fn(candidate) {
          simplifile.is_directory(candidate) |> result.unwrap(False)
        })
      {
        Ok(directory) ->
          Ok(Post(directory: directory, slug: slug_of(directory)))
        Error(Nil) -> Error(missing_post(selector, base, blog))
      }
    }
  }
}

/// The most recently modified post of a directory, as the default target.
fn latest_post(directory: String, empty: String) -> Result(Post, Error) {
  case drafts.most_recent_draft(directory) {
    Ok(slug) -> Ok(Post(directory: directory <> "/" <> slug, slug: slug))
    Error(drafts.NoDraftsFound) -> Error(PostDirectoryNotFound(empty))
    Error(drafts.CouldNotReadDrafts(_)) -> Error(PostDirectoryNotFound(empty))
    Error(other) -> Error(InvalidArguments(drafts.describe_error(other)))
  }
}

/// The error for a selector that names no directory, hinting at `--blog`
/// when the slug does exist among the published posts.
fn missing_post(selector: String, base: String, blog: Bool) -> Error {
  let exists_as_post =
    simplifile.is_directory("./blog/" <> base) |> result.unwrap(False)
  case !blog && exists_as_post {
    True ->
      InvalidArguments(
        "'" <> base <> "' is a published post; add --blog to select it",
      )
    False -> PostDirectoryNotFound(selector)
  }
}

/// The slug a post directory serves at: its last path segment.
fn slug_of(directory: String) -> String {
  case string.split(drop_trailing_slash(directory), "/") |> list.last {
    Ok(slug) -> slug
    Error(Nil) -> directory
  }
}

fn drop_trailing_slash(value: String) -> String {
  case string.ends_with(value, "/") {
    True -> string.drop_end(value, 1)
    False -> value
  }
}

/// Download the selected image, land it in the post directory as the
/// width-capped `featured-<W>x<H>` derivative, render the 1280x720 cover
/// and the 1200x630 OpenGraph card beside it, update every variant's
/// frontmatter, and write the body figure into the default variant.
/// Existing images are confirmed first — unless `--force` — and nothing on
/// disk is touched before the image is downloaded.
pub fn run(
  post_selector: Option(String),
  blog: Bool,
  force: Bool,
  selection: Selection,
) -> Result(Nil, Error) {
  use post <- result.try(resolve_post(post_selector, blog))
  use Nil <- result.try(confirm_overwrite(post, force))
  use selected <- result.try(select(selection))
  use ext <- result.try(case selected {
    Commons(info) ->
      supported_extension(info.title)
      |> result.map_error(fn(_) {
        ApiResponseInvalid(info.title <> " is not a supported image type")
      })
    Direct(_, ext) -> Ok(ext)
  })
  let meta = selected_meta(selected)
  use bytes <- result.try(case selected {
    Commons(info) -> download_image(info.file_url)
    Direct(url, _) -> download_image(url)
  })
  use Nil <- result.try(remove_previous_images(post.directory))
  let cover_name = cover_filename(ext)
  let cover = post.directory <> "/" <> cover_name
  use featured_name <- result.try(write_images(
    post: post,
    ext: ext,
    cover: cover,
    bytes: bytes,
  ))
  use updated <- result.try(update_variants(
    post,
    cover_name,
    featured_name,
    meta,
  ))
  case updated {
    [] -> Error(PostSourceMissing(post.directory <> "/index.djot"))
    variants -> {
      let featured = post.directory <> "/" <> featured_name
      let opengraph = post.directory <> "/" <> opengraph_filename(ext)
      print_report(post, selected, featured, cover, opengraph, meta, variants)
      Ok(Nil)
    }
  }
}

/// The ideal display width of the featured derivative: the cover's own
/// 1280-pixel standard, comfortable above the post body's 1000px column.
const featured_width = 1280

/// Land the downloaded bytes in the post directory. All three derivatives
/// are rendered from a temporary download by the repository's own image
/// pipeline, and the temporary file is deleted afterwards — the post keeps
/// only the files it serves, each named with the size it is.
fn write_images(
  post post: Post,
  ext ext: String,
  cover cover: String,
  bytes bytes: BitArray,
) -> Result(String, Error) {
  let temp = post.directory <> "/.featured-download." <> ext
  let written =
    simplifile.write_bits(temp, bytes)
    |> result.map_error(fn(reason) { CouldNotWrite(temp, reason) })
  let outcome =
    result.try(written, fn(_) {
      result.try(render_cover(temp, cover), fn(_) {
        result.try(
          render_opengraph(
            temp,
            post.directory <> "/" <> opengraph_filename(ext),
          ),
          fn(_) {
            render_resized(temp, post.directory <> "/featured", featured_width)
          },
        )
      })
    })
  let _ = simplifile.delete(temp)
  outcome
}

/// Choose the image for a selection: the Commons API when it can describe
/// the file, or a direct download for any other image URL.
fn select(selection: Selection) -> Result(Selected, Error) {
  case selection {
    RandomPotd -> fetch_random_potd() |> result.map(Commons)
    Search(query) -> fetch_search_result(query) |> result.map(Commons)
    FromUrl(url) ->
      case commons_file_title(url) {
        option.Some(title) -> fetch_image_info(title) |> result.map(Commons)
        option.None ->
          case supported_extension(take_up_to(url, ["?", "#"])) {
            Ok(ext) -> Ok(Direct(url, ext))
            Error(Nil) ->
              Error(InvalidArguments(
                "the URL must name a supported image (png, jpg, jpeg, webp, svg)",
              ))
          }
      }
  }
}

/// The attribution of the selected image, with unknowns spelled out so the
/// frontmatter field is always honest about what it records.
fn selected_meta(selected: Selected) -> Meta {
  case selected {
    Commons(info) ->
      Meta(
        title: plain_file_title(info.title),
        url: info.page_url,
        author: case info.attribution {
          "" -> "Desconocido"
          name -> name
        },
        license: case info.license {
          "" -> "Desconocida"
          name -> name
        },
        license_url: info.license_url,
      )
    Direct(url, _) ->
      Meta(
        title: url_title(url),
        url: url,
        author: "Desconocido",
        license: "Desconocida",
        license_url: option.None,
      )
  }
}

/// The `featured_image_meta` value: one JSON string with the image's
/// title, the Commons file page, the author, and the license, plus the
/// license's own URL when the API reports one.
pub fn meta_to_json(meta: Meta) -> String {
  json.to_string(
    json.object([
      #("title", json.string(meta.title)),
      #("url", json.string(meta.url)),
      #("author", json.string(meta.author)),
      #("license", json.string(meta.license)),
      ..case meta.license_url {
        option.Some(license_url) -> [#("license_url", json.string(license_url))]
        option.None -> []
      }
    ]),
  )
}

// --- Commons API ------------------------------------------------------------

/// The image URL's file title, when the URL is a Commons file page, a
/// Commons media-viewer link, or a Commons upload URL; `option.None` for
/// any other URL.
pub fn commons_file_title(url: String) -> Option(String) {
  case string.split_once(url, "commons.wikimedia.org/wiki/") {
    Ok(#(_, segment)) -> wiki_file_title(segment)
    Error(Nil) ->
      case string.split_once(url, "upload.wikimedia.org/wikipedia/commons/") {
        Ok(#(_, path)) ->
          case upload_file_name(path) {
            "" -> option.None
            name -> option.Some("File:" <> name)
          }
        Error(Nil) -> option.None
      }
  }
}

/// The file title a Commons `wiki/` URL segment carries. The path may be
/// the file page itself (`File:...`), or any gallery page whose
/// `#/media/File:...` fragment names the file in the media viewer — the
/// form Commons share links use.
fn wiki_file_title(segment: String) -> Option(String) {
  case string.split_once(segment, "#/media/") {
    Ok(#(_, after_media)) -> file_page_title(after_media)
    Error(Nil) -> file_page_title(segment)
  }
}

/// The title a file page path or media fragment carries, when it names a
/// file: text up to any query or fragment marker, decoded.
fn file_page_title(text: String) -> Option(String) {
  let title =
    text
    |> take_up_to(["?", "#"])
    |> percent_decode
    |> string.replace("_", " ")
  case string.starts_with(title, "File:") {
    True -> option.Some(title)
    False -> option.None
  }
}

/// The file name an upload URL points at: the original's for both plain and
/// thumb URLs, empty when the path has an unexpected shape.
pub fn upload_file_name(path: String) -> String {
  let clean =
    path
    |> take_up_to(["?", "#"])
    |> percent_decode
  case string.split(clean, "/") {
    // thumb/<a>/<ab>/<name>.jpg/<size>-<name>.jpg — the original's segment.
    ["thumb", _, _, name, ..] -> normalize_wiki_name(name)
    // <a>/<ab>/<name>.jpg — an original.
    [_, _, name] -> normalize_wiki_name(name)
    _ -> ""
  }
}

fn normalize_wiki_name(name: String) -> String {
  name |> string.replace("_", " ") |> string.trim
}

/// Fetch one Commons file's original URL, file page, and attribution.
fn fetch_image_info(title: String) -> Result(ImageInfo, Error) {
  use body <- result.try(
    api_get_json([
      #("action", "query"),
      #("titles", title),
      #("prop", "imageinfo"),
      #("iiprop", "url|mime|extmetadata"),
      #("format", "json"),
    ]),
  )
  let pages_decoder =
    decode.field(
      "pages",
      decode.dict(decode.string, page_decoder()),
      decode.success,
    )
  let decoder = {
    use pages <- decode.field("query", pages_decoder)
    case dict.values(pages) {
      [] -> decode.success(option.None)
      [first, ..] -> decode.success(first)
    }
  }
  case json.parse(body, decoder) {
    Error(_) ->
      Error(ApiResponseInvalid("could not read the file data for " <> title))
    Ok(option.None) ->
      Error(ApiResponseInvalid("Commons has no file called " <> title))
    Ok(option.Some(info)) -> Ok(info)
  }
}

/// One `query.pages` entry: its title plus the imageinfo of the file, or
/// nothing when the title names no file.
fn page_decoder() -> decode.Decoder(Option(ImageInfo)) {
  use title <- decode.field("title", decode.string)
  use infos <- decode.optional_field(
    "imageinfo",
    [],
    decode.list(imageinfo_decoder()),
  )
  case infos {
    [info, ..] -> decode.success(option.Some(ImageInfo(..info, title: title)))
    [] -> decode.success(option.None)
  }
}

/// One `imageinfo` entry: the original file URL, the Commons file page, the
/// MIME type, and the extmetadata attribution fields. Each metadata field
/// is read by its own path so a non-string field elsewhere in extmetadata
/// (Commons sometimes stores numbers there) can never break the decode.
fn imageinfo_decoder() -> decode.Decoder(ImageInfo) {
  use file_url <- decode.field("url", decode.string)
  use page_url <- decode.field("descriptionurl", decode.string)
  use mime <- decode.field("mime", decode.string)
  use attribution <- decode.then(extmetadata_string("Attribution"))
  use artist_markup <- decode.then(extmetadata_string("Artist"))
  use license <- decode.then(extmetadata_string("LicenseShortName"))
  use license_url <- decode.then(extmetadata_string("LicenseUrl"))
  decode.success(
    ImageInfo(
      title: "",
      file_url: file_url,
      page_url: page_url,
      mime: mime,
      attribution: case strip_html(attribution) {
        "" -> strip_html(artist_markup)
        name -> name
      },
      license: license,
      license_url: case license_url {
        "" -> option.None
        url -> option.Some(url)
      },
    ),
  )
}

/// One extmetadata entry's value as a string, or "" when the entry is absent.
fn extmetadata_string(key: String) -> decode.Decoder(String) {
  decode.optionally_at(["extmetadata", key, "value"], "", decode.string)
}

/// Search the Commons file namespace and pick one supported result at
/// random, so re-running the same words explores different images.
fn fetch_search_result(query: String) -> Result(ImageInfo, Error) {
  use body <- result.try(
    api_get_json([
      #("action", "query"),
      #("list", "search"),
      #("srsearch", query),
      #("srnamespace", "6"),
      #("srlimit", "50"),
      #("format", "json"),
    ]),
  )
  let decoder = decode.at(["query", "search"], decode.list(title_decoder()))
  case json.parse(body, decoder) {
    Error(_) ->
      Error(ApiResponseInvalid(
        "could not read the search results for '" <> query <> "'",
      ))
    Ok(titles) -> {
      let candidates =
        list.filter(titles, fn(title) {
          case supported_extension(title) {
            Ok(_) -> True
            Error(_) -> False
          }
        })
      case pick_random(candidates) {
        Ok(title) -> fetch_image_info(title)
        Error(Nil) -> Error(NoUsableResults(query))
      }
    }
  }
}

fn title_decoder() -> decode.Decoder(String) {
  use title <- decode.field("title", decode.string)
  decode.success(title)
}

fn pick_random(entries: List(String)) -> Result(String, Nil) {
  case entries {
    [] -> Error(Nil)
    _ ->
      case list.drop(entries, random_uniform(list.length(entries)) - 1) {
        [first, ..] -> Ok(first)
        [] -> Error(Nil)
      }
  }
}

/// Pick a random Commons picture of the day: a random day's template names
/// the file, and its imageinfo describes it. Days whose template is
/// missing or names an unsupported type are retried.
fn fetch_random_potd() -> Result(ImageInfo, Error) {
  fetch_random_potd_attempt(potd_attempts)
}

fn fetch_random_potd_attempt(attempts: Int) -> Result(ImageInfo, Error) {
  case attempts <= 0 {
    True -> Error(PotdExhausted)
    False -> {
      let date = random_potd_date()
      case fetch_potd_filename(date) {
        Error(_) -> fetch_random_potd_attempt(attempts - 1)
        Ok(filename) ->
          case fetch_image_info("File:" <> filename) {
            Error(_) -> fetch_random_potd_attempt(attempts - 1)
            Ok(info) ->
              case supported_extension(info.title) {
                Ok(_) -> Ok(info)
                Error(_) -> fetch_random_potd_attempt(attempts - 1)
              }
          }
      }
    }
  }
}

/// The file name a day's picture-of-the-day template carries.
fn fetch_potd_filename(date: String) -> Result(String, Error) {
  use body <- result.try(
    api_get_json([
      #("action", "parse"),
      #("page", "Template:Potd/" <> date),
      #("prop", "wikitext"),
      #("format", "json"),
    ]),
  )
  case json.parse(body, decode.at(["parse", "wikitext", "*"], decode.string)) {
    Error(_) ->
      Error(ApiResponseInvalid(
        "no picture of the day could be read for " <> date,
      ))
    Ok(wikitext) ->
      case extract_potd_filename(wikitext) {
        Ok(filename) -> Ok(filename)
        Error(Nil) ->
          Error(ApiResponseInvalid(
            "unexpected picture-of-the-day template for " <> date,
          ))
      }
  }
}

/// The file name out of a `{{Potd filename|1=<name>.jpg|…}}` template: the
/// text between `|1=` and the next parameter, comment, or template end.
pub fn extract_potd_filename(wikitext: String) -> Result(String, Nil) {
  case string.split_once(wikitext, "|1=") {
    Error(Nil) -> Error(Nil)
    Ok(#(_, rest)) -> {
      let filename =
        rest
        |> take_up_to(["|", "<", "}"])
        |> string.trim
      case filename != "" {
        True -> Ok(filename)
        False -> Error(Nil)
      }
    }
  }
}

/// A random `YYYY-MM-DD` between the POTD epoch and today.
fn random_potd_date() -> String {
  let start = timestamp.from_unix_seconds(potd_epoch_unix_seconds)
  let elapsed_seconds =
    timestamp.difference(start, timestamp.system_time())
    |> duration.to_seconds
    |> float.truncate
  let offset_days = random_uniform(int.max(elapsed_seconds / 86_400, 1)) - 1
  let #(date, _) =
    timestamp.from_unix_seconds(potd_epoch_unix_seconds + offset_days * 86_400)
    |> timestamp.to_calendar(calendar.utc_offset)
  int.to_string(date.year)
  <> "-"
  <> pad_two(calendar.month_to_int(date.month))
  <> "-"
  <> pad_two(date.day)
}

fn pad_two(value: Int) -> String {
  int.to_string(value) |> string.pad_start(to: 2, with: "0")
}

// --- HTTP -------------------------------------------------------------------

/// One Commons API call: a JSON GET with the site's user agent.
fn api_get_json(query: List(#(String, String))) -> Result(String, Error) {
  use base <- result.try(
    request.to(commons_api)
    |> result.map_error(fn(_) { ApiRequestFailed("invalid Commons API URL") }),
  )
  let api_request =
    base
    |> request.set_query(query)
    |> request.set_header("user-agent", user_agent)
    |> request.set_header("accept", "application/json")
  use answered <- result.try(
    httpc.dispatch(
      httpc.configure() |> httpc.timeout(api_timeout_ms),
      api_request,
    )
    |> result.map_error(fn(error) {
      ApiRequestFailed(describe_http_error(error))
    }),
  )
  case answered.status {
    200 -> Ok(answered.body)
    status ->
      Error(ApiRequestFailed(
        "HTTP " <> int.to_string(status) <> " from " <> commons_api,
      ))
  }
}

/// Download one image as bytes, rejecting responses that are not images.
fn download_image(url: String) -> Result(BitArray, Error) {
  use base <- result.try(
    request.to(url)
    |> result.map_error(fn(_) {
      DownloadFailed(url, "the URL could not be parsed")
    }),
  )
  let image_request =
    request.Request(..base, body: <<>>)
    |> request.set_header("user-agent", user_agent)
  use answered <- result.try(
    httpc.dispatch_bits(
      httpc.configure() |> httpc.timeout(download_timeout_ms),
      image_request,
    )
    |> result.map_error(fn(error) {
      DownloadFailed(url, describe_http_error(error))
    }),
  )
  case answered.status {
    200 ->
      case response.get_header(answered, "content-type") {
        Ok(content_type) ->
          case string.starts_with(string.lowercase(content_type), "image/") {
            True -> Ok(answered.body)
            False ->
              Error(DownloadFailed(
                url,
                "the response is '" <> content_type <> "', not an image",
              ))
          }
        Error(_) -> Ok(answered.body)
      }
    status -> Error(DownloadFailed(url, "HTTP " <> int.to_string(status)))
  }
}

fn describe_http_error(error: httpc.HttpError) -> String {
  case error {
    httpc.InvalidUtf8Response -> "the response was not UTF-8"
    httpc.FailedToConnect(_, _) -> "could not connect to the host"
    httpc.ResponseTimeout -> "the request timed out"
  }
}

// --- Post files and frontmatter ---------------------------------------------

/// Ask before replacing images an earlier run left behind; `--force` skips
/// the prompt. An empty answer or end-of-file declines, so unattended runs
/// never overwrite by accident.
fn confirm_overwrite(post: Post, force: Bool) -> Result(Nil, Error) {
  case force || previous_images(post.directory) == [] {
    True -> Ok(Nil)
    False -> {
      let answer =
        read_line(
          "featured: replace the existing images in "
          <> post.directory
          <> "? [y/N] ",
        )
      case confirmed(answer) {
        True -> Ok(Nil)
        False -> Error(OverwriteDeclined(post.directory))
      }
    }
  }
}

/// The images an earlier run of this tool left behind: the cover, the
/// OpenGraph derivative, the size-named featured derivative — any member
/// of the `featured-` family — and the original the first version wrote
/// unnamed.
fn previous_images(directory: String) -> List(String) {
  let entries = case simplifile.read_directory(directory) {
    Ok(names) -> names
    Error(_) -> []
  }
  entries
  |> list.filter(is_replaced_image)
  |> list.map(fn(name) { directory <> "/" <> name })
}

/// Whether a post-directory entry is an image this tool replaces: the
/// cover derivative, the OpenGraph derivative, any size-named featured
/// derivative, or the legacy unnamed original — always checked against
/// the supported extensions, so nothing else in the directory is ever
/// touched.
pub fn is_replaced_image(name: String) -> Bool {
  case
    string.starts_with(name, "featured-"),
    string.starts_with(name, "cover-1280x720."),
    string.starts_with(name, "opengraph-1200x630.")
  {
    True, _, _ -> is_supported_image_name(name)
    _, True, _ -> is_supported_image_name(name)
    _, _, True -> is_supported_image_name(name)
    _, _, _ ->
      string.starts_with(name, "featured.") && is_supported_image_name(name)
  }
}

fn is_supported_image_name(name: String) -> Bool {
  case supported_extension(name) {
    Ok(_) -> True
    Error(Nil) -> False
  }
}

/// Delete the images a previous run of this tool left behind, so a re-run
/// fully replaces them.
fn remove_previous_images(directory: String) -> Result(Nil, Error) {
  list.try_each(previous_images(directory), fn(path) {
    simplifile.delete(path)
    |> result.map_error(fn(reason) { CouldNotWrite(path, reason) })
  })
}

/// Render the 1280x720 cover derivative with the repository's own image
/// pipeline, and verify the file landed — os:cmd cannot report the exit
/// status, so the output file is the success signal. The nested Taskfile
/// runs with its own directory as the working directory, so the paths are
/// made absolute against the process working directory first.
fn render_cover(original: String, cover: String) -> Result(Nil, Error) {
  use cwd <- result.try(
    simplifile.current_directory()
    |> result.map_error(fn(reason) { CouldNotRead(".", reason) }),
  )
  let command =
    "task -d tools/optimize cover -- "
    <> absolute_path(original, cwd)
    <> " "
    <> absolute_path(cover, cwd)
  let output = shell_command(command)
  case simplifile.is_file(cover) {
    Ok(True) -> Ok(Nil)
    _ -> Error(CoverCommandFailed(command, output))
  }
}

/// Render the 1200x630 OpenGraph derivative the same way: the repository's
/// own image pipeline, the output file as the success signal, and
/// absolute paths for the nested Taskfile's working directory.
fn render_opengraph(
  original: String,
  derivative: String,
) -> Result(Nil, Error) {
  use cwd <- result.try(
    simplifile.current_directory()
    |> result.map_error(fn(reason) { CouldNotRead(".", reason) }),
  )
  let command =
    "task -d tools/optimize opengraph -- "
    <> absolute_path(original, cwd)
    <> " "
    <> absolute_path(derivative, cwd)
  let output = shell_command(command)
  case simplifile.is_file(derivative) {
    Ok(True) -> Ok(Nil)
    _ -> Error(OpengraphCommandFailed(command, output))
  }
}

/// Render the width-capped featured derivative with the repository's own
/// image pipeline, and return the file name it landed as — its name
/// carries the actual size, so the command reports the path it wrote and
/// that file is the success signal os:cmd cannot give.
fn render_resized(
  original: String,
  name_prefix: String,
  width: Int,
) -> Result(String, Error) {
  use cwd <- result.try(
    simplifile.current_directory()
    |> result.map_error(fn(reason) { CouldNotRead(".", reason) }),
  )
  let command =
    "task -d tools/optimize resize -- "
    <> absolute_path(original, cwd)
    <> " "
    <> int.to_string(width)
    <> " --name-prefix "
    <> absolute_path(name_prefix, cwd)
  let output = shell_command(command)
  use path <- result.try(resize_output_path(output, command))
  use is_file <- result.try(
    simplifile.is_file(path)
    |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
  )
  case is_file {
    True -> Ok(file_name_of(path))
    False -> Error(ResizeCommandFailed(command, output))
  }
}

/// The path the resize command reported writing, from its combined output.
fn resize_output_path(
  output: String,
  command: String,
) -> Result(String, Error) {
  case
    string.split(output, "\n")
    |> list.find(fn(line) { string.contains(line, "resize: ") })
  {
    Error(Nil) -> Error(ResizeCommandFailed(command, output))
    Ok(line) ->
      case string.split_once(line, "resize: ") {
        Ok(#(_, path)) -> Ok(string.trim(path))
        Error(Nil) -> Error(ResizeCommandFailed(command, output))
      }
  }
}

/// The file name of a path: its last slash segment.
fn file_name_of(path: String) -> String {
  case string.split(path, "/") |> list.last {
    Ok(name) -> name
    Error(Nil) -> path
  }
}

/// One repository path made absolute against the working directory.
fn absolute_path(path: String, cwd: String) -> String {
  case string.starts_with(path, "/") {
    True -> path
    False ->
      cwd
      <> "/"
      <> case string.starts_with(path, "./") {
        True -> string.drop_start(path, 2)
        False -> path
      }
  }
}

/// Update `featured_image` and `featured_image_meta` in every djot variant
/// of the post, and write the body figure into the default variant's body,
/// returning the file names that changed.
fn update_variants(
  post: Post,
  cover_name: String,
  featured_name: String,
  meta: Meta,
) -> Result(List(String), Error) {
  use entries <- result.try(
    simplifile.read_directory(post.directory)
    |> result.map_error(fn(reason) { CouldNotRead(post.directory, reason) }),
  )
  let variants =
    entries
    |> list.filter(fn(name) {
      string.starts_with(name, "index") && string.ends_with(name, ".djot")
    })
    |> list.sort(string.compare)
  let featured_image = "/blog/" <> post.slug <> "/" <> cover_name
  let figure_image = "/blog/" <> post.slug <> "/" <> featured_name
  let meta_json = "'" <> meta_to_json(meta) <> "'"
  list.try_map(variants, fn(name) {
    let path = post.directory <> "/" <> name
    use source <- result.try(
      simplifile.read(path)
      |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
    )
    use frontmatter <- result.try(
      update_frontmatter(source, featured_image, meta_json)
      |> result.replace_error(FrontmatterMissing(path)),
    )
    // The default variant opens with the figure; translated variants
    // carry it in their own words when the translation workflow runs.
    use content <- result.try(case name {
      "index.djot" ->
        insert_figure(frontmatter, post.slug, figure_image, meta)
        |> result.replace_error(FrontmatterMissing(path))
      _ -> Ok(frontmatter)
    })
    use Nil <- result.try(
      simplifile.write(path, content)
      |> result.map_error(fn(reason) { CouldNotWrite(path, reason) }),
    )
    Ok(name)
  })
}

/// Set `featured_image` and `featured_image_meta` in a djot source's
/// frontmatter, replacing existing lines and inserting missing ones before
/// the closing `---`. Everything outside the frontmatter block is preserved
/// byte-for-byte.
pub fn update_frontmatter(
  source: String,
  featured_image: String,
  meta: String,
) -> Result(String, Nil) {
  let lines = string.split(source, "\n")
  case lines {
    ["---", ..rest] ->
      case
        list.index_map(rest, fn(line, index) { #(index, line) })
        |> list.find(fn(entry) { entry.1 == "---" })
      {
        Error(Nil) -> Error(Nil)
        Ok(#(index, _)) -> {
          let fields = list.take(rest, index)
          let body = list.drop(rest, index)
          let fields =
            set_frontmatter_field(fields, "featured_image", featured_image)
          let fields =
            set_frontmatter_field(fields, "featured_image_meta", meta)
          Ok(string.join(["---", ..list.append(fields, body)], "\n"))
        }
      }
    _ -> Error(Nil)
  }
}

/// Replace a frontmatter field's line, or append it when the block does not
/// carry the field yet. Lines are matched on their trimmed form so the
/// canonical unindented form replaces whatever was there.
fn set_frontmatter_field(
  lines: List(String),
  key: String,
  value: String,
) -> List(String) {
  let prefix = key <> ":"
  let carries_field =
    list.any(lines, fn(line) { string.starts_with(string.trim(line), prefix) })
  case carries_field {
    True ->
      list.map(lines, fn(line) {
        case string.starts_with(string.trim(line), prefix) {
          True -> prefix <> " " <> value
          False -> line
        }
      })
    False -> list.append(lines, [prefix <> " " <> value])
  }
}

// --- The body figure ---------------------------------------------------------

/// The djot figure this tool writes at the top of the default variant's
/// body: the featured derivative as a block image that fills the post
/// column, its attribution quoted below it. The image carries the site's
/// `post-figure` class and the quote the `post-figure-caption` one, both
/// styled by `static/style.css`.
pub fn figure_block(image_url: String, meta: Meta) -> String {
  "!["
  <> alt_text(meta.title)
  <> "]("
  <> image_url
  <> "){.post-figure}\n\n"
  <> "{.post-figure-caption}\n"
  <> "> *\""
  <> meta.title
  <> "\" — "
  <> meta.author
  <> ", "
  <> license_text(meta)
  <> " — ["
  <> source_label(meta.url)
  <> "]("
  <> meta.url
  <> ")*"
}

/// The image's alt text: its title without the file extension, brackets
/// turned into parentheses so the djot inline never breaks.
pub fn alt_text(title: String) -> String {
  let without_extension = case string.split(title, ".") {
    [] -> title
    [only] -> only
    parts ->
      parts
      |> list.take(list.length(parts) - 1)
      |> string.join(".")
  }
  without_extension
  |> string.replace("[", "(")
  |> string.replace("]", ")")
}

/// The license as it reads in the caption: linked to its own page when the
/// API reports one, plain text otherwise.
fn license_text(meta: Meta) -> String {
  case meta.license_url {
    option.Some(url) -> "[" <> meta.license <> "](" <> url <> ")"
    option.None -> meta.license
  }
}

/// The label of the image's source link: the Commons name for Commons
/// pages, the bare host for any other URL — the same convention the
/// site's embed cards use.
pub fn source_label(url: String) -> String {
  case string.contains(url, "commons.wikimedia.org") {
    True -> "Wikimedia Commons"
    False -> host_of(url)
  }
}

fn host_of(url: String) -> String {
  let without_scheme = case string.split_once(url, "://") {
    Ok(#(_, rest)) -> rest
    Error(Nil) -> url
  }
  let host = case string.split_once(without_scheme, "/") {
    Ok(#(host, _)) -> host
    Error(Nil) -> without_scheme
  }
  case string.starts_with(host, "www.") {
    True -> string.drop_start(host, 4)
    False -> host
  }
}

/// Write the figure at the top of a djot source's body, replacing the
/// figure an earlier run left there. The frontmatter block and the body
/// after the figure keep their bytes.
pub fn insert_figure(
  source: String,
  slug: String,
  image_url: String,
  meta: Meta,
) -> Result(String, Nil) {
  let lines = string.split(source, "\n")
  case lines {
    ["---", ..rest] ->
      case
        list.index_map(rest, fn(line, index) { #(index, line) })
        |> list.find(fn(entry) { entry.1 == "---" })
      {
        Error(Nil) -> Error(Nil)
        Ok(#(index, _)) -> {
          let fields = list.take(rest, index)
          let body = list.drop(rest, index + 1)
          let figure = string.split(figure_block(image_url, meta), "\n")
          let clean = drop_old_figure(body, slug)
          Ok(string.join(
            list.append(["---", ..fields], [
              "---",
              "",
              ..list.append(figure, ["", ..clean])
            ]),
            "\n",
          ))
        }
      }
    _ -> Error(Nil)
  }
}

/// The body lines with a previous run's figure removed: its block image —
/// recognized by naming the post's own featured or cover asset — and the
/// quoted caption below it.
fn drop_old_figure(body: List(String), slug: String) -> List(String) {
  let rest = strip_leading_blanks(body)
  case rest {
    [] -> []
    [image, ..after] ->
      case is_figure_image(image, slug) {
        False -> rest
        True -> after |> strip_leading_blanks |> drop_caption
      }
  }
}

/// The lines after a removed figure image with the caption block — the
/// attribute line and the quote — removed when present.
fn drop_caption(lines: List(String)) -> List(String) {
  let without_attribute = case lines {
    [] -> []
    [first, ..rest] ->
      case first == "{.post-figure-caption}" {
        True -> strip_leading_blanks(rest)
        False -> lines
      }
  }
  case without_attribute {
    [] -> []
    [first, ..rest] ->
      case string.starts_with(first, "> *\"") {
        True -> strip_leading_blanks(rest)
        False -> strip_leading_blanks(without_attribute)
      }
  }
}

/// Whether a body line is this tool's block image: an image naming the
/// post's own featured or cover asset.
fn is_figure_image(line: String, slug: String) -> Bool {
  string.starts_with(line, "![")
  && {
    string.contains(line, "](/blog/" <> slug <> "/featured")
    || string.contains(line, "](/blog/" <> slug <> "/cover-1280x720")
  }
}

fn strip_leading_blanks(lines: List(String)) -> List(String) {
  case lines {
    ["", ..rest] -> strip_leading_blanks(rest)
    _ -> lines
  }
}

// --- Names, extensions, and markup -------------------------------------------

/// The canonical extension of a supported image name or URL, with `jpeg`
/// folded into `jpg`; anything else is unsupported.
pub fn supported_extension(name: String) -> Result(String, Nil) {
  case
    string.lowercase(name)
    |> string.split(".")
    |> list.last
  {
    Ok("jpg") | Ok("jpeg") -> Ok("jpg")
    Ok("png") -> Ok("png")
    Ok("webp") -> Ok("webp")
    Ok("svg") -> Ok("svg")
    _ -> Error(Nil)
  }
}

/// The cover derivative's file name, in the repository's derivative
/// convention; an SVG cover is rasterized, so it becomes a PNG.
pub fn cover_filename(ext: String) -> String {
  case ext {
    "svg" -> "cover-1280x720.png"
    _ -> "cover-1280x720." <> ext
  }
}

/// The OpenGraph derivative's file name: the fixed 1200x630 social-card
/// stem in the repository's derivative convention; an SVG source is
/// rasterized, so it becomes a PNG.
pub fn opengraph_filename(ext: String) -> String {
  case ext {
    "svg" -> "opengraph-1200x630.png"
    _ -> "opengraph-1200x630." <> ext
  }
}

/// A Commons file title without its `File:` namespace prefix, so the
/// recorded title reads as the image's own name.
pub fn plain_file_title(title: String) -> String {
  case string.starts_with(title, "File:") {
    True -> string.trim(string.drop_start(title, 5))
    False -> string.trim(title)
  }
}

/// The image name a direct URL carries: its last path segment, with the
/// query and fragment removed and escapes decoded.
pub fn url_title(url: String) -> String {
  case take_up_to(url, ["?", "#"]) |> string.split("/") |> list.last {
    Ok("") -> "Desconocido"
    Ok(name) -> percent_decode(name)
    Error(Nil) -> "Desconocido"
  }
}

/// The plain text behind Commons metadata markup: entities decoded, tags
/// removed, entities decoded again, trimmed. Decoding first also covers
/// files whose metadata arrives entity-escaped (`&lt;a&gt;…&lt;/a&gt;`).
pub fn strip_html(markup: String) -> String {
  markup
  |> decode_entities
  |> strip_tags
  |> decode_entities
  |> string.trim
}

fn decode_entities(text: String) -> String {
  text
  |> string.replace("&amp;", "&")
  |> string.replace("&quot;", "\"")
  |> string.replace("&#39;", "'")
  |> string.replace("&lt;", "<")
  |> string.replace("&gt;", ">")
  |> string.replace("&nbsp;", " ")
}

fn strip_tags(markup: String) -> String {
  case string.split_once(markup, "<") {
    Error(Nil) -> markup
    Ok(#(before, rest)) ->
      case string.split_once(rest, ">") {
        Error(Nil) -> before
        Ok(#(_, after)) -> before <> strip_tags(after)
      }
  }
}

/// Decode `%XX` escapes back into their UTF-8 bytes; a `%` that starts no
/// valid escape stays literal.
pub fn percent_decode(value: String) -> String {
  case string.split(value, "%") {
    [] -> value
    [first, ..rest] -> {
      let decoded =
        list.fold(rest, bit_array.from_string(first), fn(acc, chunk) {
          case hex_byte(chunk) {
            Ok(#(byte, tail)) ->
              bit_array.append(
                bit_array.append(acc, <<byte>>),
                bit_array.from_string(tail),
              )
            Error(Nil) ->
              bit_array.append(
                bit_array.append(acc, bit_array.from_string("%")),
                bit_array.from_string(chunk),
              )
          }
        })
      case bit_array.to_string(decoded) {
        Ok(text) -> text
        Error(Nil) -> value
      }
    }
  }
}

fn hex_byte(chunk: String) -> Result(#(Int, String), Nil) {
  case string.pop_grapheme(chunk) {
    Error(Nil) -> Error(Nil)
    Ok(#(first, rest)) ->
      case string.pop_grapheme(rest) {
        Error(Nil) -> Error(Nil)
        Ok(#(second, tail)) ->
          case int.base_parse(first <> second, 16) {
            Ok(byte) -> Ok(#(byte, tail))
            Error(Nil) -> Error(Nil)
          }
      }
  }
}

/// The text up to the first of the stop graphemes.
fn take_up_to(text: String, stops: List(String)) -> String {
  case string.pop_grapheme(text) {
    Error(Nil) -> text
    Ok(#(grapheme, rest)) ->
      case list.contains(stops, grapheme) {
        True -> ""
        False -> grapheme <> take_up_to(rest, stops)
      }
  }
}

// --- Reporting ---------------------------------------------------------------

fn print_report(
  post: Post,
  selected: Selected,
  featured: String,
  cover: String,
  opengraph: String,
  meta: Meta,
  variants: List(String),
) -> Nil {
  let source = case selected {
    Commons(info) -> info.page_url
    Direct(url, _) -> url
  }
  io.println("Featured image ready in " <> post.directory)
  io.println("  featured:  " <> featured)
  io.println("  cover:     " <> cover)
  io.println("  opengraph: " <> opengraph)
  io.println("  title:     " <> meta.title)
  io.println("  source:    " <> source)
  io.println("  author:    " <> meta.author)
  io.println("  license:   " <> meta.license)
  io.println("  updated:   " <> string.join(variants, ", "))
}

pub fn describe_error(error: Error) -> String {
  case error {
    InvalidArguments(reason) -> reason
    PostDirectoryNotFound(selector) ->
      "no post directory found for '" <> selector <> "'"
    PostSourceMissing(path) -> "no post source at " <> path
    FrontmatterMissing(path) -> path <> " has no frontmatter block"
    CouldNotRead(path, reason) ->
      "could not read " <> path <> ": " <> simplifile.describe_error(reason)
    CouldNotWrite(path, reason) ->
      "could not write " <> path <> ": " <> simplifile.describe_error(reason)
    OverwriteDeclined(directory) ->
      "keeping the existing images in " <> directory
    NoUsableResults(query) -> "no supported image found for '" <> query <> "'"
    PotdExhausted ->
      "could not find a Commons picture of the day after several attempts"
    ApiRequestFailed(reason) -> "Commons API request failed: " <> reason
    ApiResponseInvalid(reason) ->
      "Commons API response was not understood: " <> reason
    DownloadFailed(url, reason) ->
      "could not download " <> url <> ": " <> reason
    CoverCommandFailed(command, output) ->
      "the cover render failed; command: " <> command <> "; output: " <> output
    OpengraphCommandFailed(command, output) ->
      "the opengraph render failed; command: "
      <> command
      <> "; output: "
      <> output
    ResizeCommandFailed(command, output) ->
      "the featured resize failed; command: "
      <> command
      <> "; output: "
      <> output
  }
}

fn print_usage() -> Nil {
  io.println(
    "Usage: gleam run -m tools/featured -- [post] [--blog] [--force]\n"
    <> "  [--search WORDS | --url URL]\n"
    <> "\n"
    <> "  post      Slug or path of the target post (defaults to the latest draft)\n"
    <> "  --blog    Scope the default and a bare slug to the published posts\n"
    <> "  --force   Replace existing images without asking\n"
    <> "  --search  Find a Commons image by words; one supported result is used\n"
    <> "  --url     Use one exact image URL (a Commons file page or upload URL\n"
    <> "            records its author and license; other URLs mark them unknown)\n"
    <> "  --help    Show this message\n"
    <> "\n"
    <> "Without --search or --url a random Commons picture of the day is used.\n"
    <> "The image lands as featured-<width>x<height>.<ext> — at most 1280 pixels\n"
    <> "wide, proportions kept — and as the 1280x720 cover cover-1280x720.<ext>.\n"
    <> "featured_image and featured_image_meta are updated in every index*.djot\n"
    <> "variant, and the default variant's body opens with the image and its\n"
    <> "attribution. Replacing images from an earlier run asks first unless\n"
    <> "--force is given.",
  )
}
