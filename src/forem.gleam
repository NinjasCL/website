//// The Forem publisher: exports an English post as a dev.to article.
////
//// `gleam run -m forem` writes one `forem.toml` beside the post's English
//// source, converting the djot body to CommonMark. Generation is offline and
//// token-free. `--publish` reads `FOREM_API_KEY`, rehosts the post's images on
//// the target instance, creates or updates the article, and writes the remote
//// identity back into the file so later runs update the same article.
////
//// Forem is the software and dev.to is its default instance, the same
//// relationship Akkoma has with its instance. The instance comes from
//// `FOREM_URL` and is recorded in every file, so publication follows the file.

import gleam/bit_array
import gleam/dict.{type Dict}
import gleam/dynamic/decode
import gleam/http
import gleam/http/request
import gleam/httpc
import gleam/int
import gleam/io
import gleam/json
import gleam/list
import gleam/option.{type Option}
import gleam/result
import gleam/string
import ninjas/publisher_support as support
import ninjas/publishers
import simplifile
import site
import tom

/// The default instance when `.env` carries no `FOREM_URL`.
pub const default_instance = "https://dev.to"

/// The default cover every post carries when it declares no featured image.
pub const default_cover = "/img/Ninjas.png"

/// The accept header Forem's API requires.
pub const accept_header = "application/vnd.forem.api-v1+json"

/// The multipart boundary used for image uploads. It is long and unlikely to
/// appear inside an image's bytes.
pub const upload_boundary = "----NinjasForemBoundary7MA4YWxkTrZu0gW"

/// How many times one image upload is attempted before publication gives up.
/// A rate-limited instance gets three chances instead of failing the post.
pub const upload_attempts = 3

/// The pause after an accepted upload, so the instance can finish processing
/// the file before the next upload or the article request starts.
pub const upload_settle_milliseconds = 1500

/// The base pause before retrying a rate-limited upload. Each retry waits one
/// multiple longer than the previous one, giving the limiter time to reset.
pub const upload_retry_milliseconds = 5000

pub type Error {
  CouldNotListBlog(reason: simplifile.FileError)
  CouldNotRead(path: String, reason: simplifile.FileError)
  CouldNotWrite(path: String, reason: simplifile.FileError)
  MissingFrontmatter(path: String)
  MissingField(path: String, field: String)
  InvalidDate(path: String, raw: String)
  InvalidArguments(reason: String)
  PostNotFound(directory: String)
  NoEnglishPosts(directory: String)
  PublisherNotDeclared(path: String)
  ForemFileNotFound(path: String)
  InvalidForemFile(path: String, reason: String)
  MissingToken
  InvalidRequestUrl(reason: String)
  RequestFailed(reason: String)
  ArticleRejected(status: Int, body: String)
  ImageRejected(path: String, status: Int, body: String)
  InvalidForemResponse(reason: String)
}

/// What the command was asked to do. Generation only writes the local file;
/// publication sends it to Forem.
pub type Action {
  Generate
  Publish
}

/// A single post, the latest post, or the whole catalog.
pub type Selection {
  Latest
  Selected(post: String)
  All
}

pub type Command {
  Run(action: Action, selection: Selection)
  Help
}

/// An `forem.toml` file loaded for publication.
type PublisherFile {
  PublisherFile(directory: String, path: String, content: String)
}

/// The article represented by a generated `forem.toml` file. Only the request
/// fields and the remote identity are read back; the tracking fields
/// (`last_updated_at`, `slug`, `source_url`) are write-only.
pub type PublisherArticle {
  PublisherArticle(
    title: String,
    body: String,
    description: String,
    tags: List(String),
    canonical_url: String,
    main_image: Option(String),
    published: Bool,
    instance: String,
    article_id: Option(String),
  )
}

/// The frontmatter fields needed to export one English post variant.
pub type Metadata {
  Metadata(
    title: String,
    slug: String,
    description: String,
    last_updated_at: String,
    tags: List(String),
    featured_image: String,
  )
}

/// A post that has an English source, kept together so selecting and writing
/// never has to read the same file twice.
type Candidate {
  Candidate(
    directory: String,
    source_path: String,
    source: String,
    metadata: Metadata,
  )
}

/// A JSON call the command makes. Keeping it as data makes the request shapes
/// testable without contacting the instance.
pub type PublishRequest {
  PublishRequest(method: http.Method, url: String, body: String)
}

/// The two network calls publication makes, kept behind a value so tests can
/// drive a fake transport and never contact an instance.
pub type Transport {
  Transport(
    article: fn(PublishRequest, String) -> Result(String, Error),
    image: fn(String, String, String) -> Result(String, Error),
  )
}

/// Where one image reference points. `Upload` is a local file the publication
/// rehosts; `Hosted` is a URL that is sent as-is (an external image, or a
/// local SVG the uploader rejects).
pub type ImageDestination {
  Upload(path: String)
  Hosted(url: String)
}

/// Gleam strings are binaries, while Erlang's argument list and `os:getenv/1`
/// return charlists. The shared shim converts them at the boundary so this
/// module stays in Gleam.
@external(erlang, "publisher_ffi", "arguments")
fn command_line_arguments() -> List(String)

@external(erlang, "publisher_ffi", "environment")
fn environment(name: String) -> String

@external(erlang, "publisher_ffi", "sleep")
fn sleep(milliseconds: Int) -> Nil

pub fn main() -> Nil {
  case command_line_arguments() |> parse_command {
    Ok(Help) -> print_usage()
    Ok(Run(action, selection)) ->
      case
        run(
          "./blog",
          action,
          selection,
          instance_from(read_dotenv("./.env"), environment("FOREM_URL")),
        )
      {
        Ok(count) -> io.println(describe_success(action, count))
        Error(error) -> report_error(error)
      }
    Error(error) -> {
      report_error(error)
      print_usage()
    }
  }
}

fn read_dotenv(path: String) -> String {
  case simplifile.read(path) {
    Ok(content) -> content
    Error(_) -> ""
  }
}

fn describe_success(action: Action, count: Int) -> String {
  case action {
    Generate -> "Wrote " <> int.to_string(count) <> " forem.toml file(s)."
    Publish -> "Published " <> int.to_string(count) <> " Forem article(s)."
  }
}

fn report_error(error: Error) -> Nil {
  io.println("Forem command failed: " <> describe_error(error))
}

fn print_usage() -> Nil {
  io.println(
    "Usage: gleam run -m forem [OPTIONS] [POST]\n"
    <> "\n"
    <> "  POST       Generate one post by slug or path (defaults to the latest)\n"
    <> "  --generate Generate only; never call Forem (the default)\n"
    <> "  --publish  Send the generated forem.toml to Forem\n"
    <> "  --all      Apply the selected mode to the whole catalog\n"
    <> "  --help     Show this message\n"
    <> "\n"
    <> "Publication reads FOREM_API_KEY from .env, or from the environment when\n"
    <> "the file has no key, and sends to the instance recorded in each file.\n"
    <> "Use `--` before any option so Gleam passes it to the command, e.g.\n"
    <> "`gleam run -m forem -- --publish --all`.",
  )
}

type ParsedCommand {
  ParsedCommand(action: Option(Action), selection: Option(String), all: Bool)
}

/// Parse the command line into an explicit action. Generation is the default;
/// publication is always opt-in. With no post argument the command uses the
/// most recent post, and the catalog is only used with `--all`.
pub fn parse_command(arguments: List(String)) -> Result(Command, Error) {
  do_parse_command(
    arguments,
    ParsedCommand(action: option.None, selection: option.None, all: False),
  )
}

fn do_parse_command(
  arguments: List(String),
  parsed: ParsedCommand,
) -> Result(Command, Error) {
  case arguments {
    [] -> finish_command(parsed)
    ["--help", ..] | ["-h", ..] -> Ok(Help)
    ["--generate", ..rest] -> choose_action_and_continue(rest, parsed, Generate)
    ["--publish", ..rest] -> choose_action_and_continue(rest, parsed, Publish)
    ["--all", ..rest] ->
      do_parse_command(rest, ParsedCommand(..parsed, all: True))
    [argument, ..rest] ->
      case string.starts_with(argument, "-") {
        True -> Error(InvalidArguments("Unknown option: " <> argument))
        False ->
          case string.trim(argument) == "" {
            True -> Error(InvalidArguments("Post cannot be empty"))
            False ->
              case choose_selection(parsed.selection, argument) {
                Ok(selection) ->
                  do_parse_command(
                    rest,
                    ParsedCommand(..parsed, selection: selection),
                  )
                Error(error) -> Error(error)
              }
          }
      }
  }
}

fn mode_usage() -> String {
  "Choose one mode: --generate or --publish"
}

fn choose_action_and_continue(
  rest: List(String),
  parsed: ParsedCommand,
  next: Action,
) -> Result(Command, Error) {
  case choose_action(parsed.action, next) {
    Ok(action) ->
      do_parse_command(rest, ParsedCommand(..parsed, action: action))
    Error(error) -> Error(error)
  }
}

fn finish_command(parsed: ParsedCommand) -> Result(Command, Error) {
  let action = case parsed.action {
    option.Some(action) -> action
    option.None -> Generate
  }
  case parsed.all, parsed.selection {
    True, option.None -> Ok(Run(action, All))
    False, option.Some(post) -> Ok(Run(action, Selected(post)))
    False, option.None -> Ok(Run(action, Latest))
    True, option.Some(_) ->
      Error(InvalidArguments("Choose a post or --all, not both"))
  }
}

fn choose_action(
  current: Option(Action),
  next: Action,
) -> Result(Option(Action), Error) {
  case current {
    option.None -> Ok(option.Some(next))
    option.Some(existing) if existing == next -> Ok(current)
    option.Some(_) -> Error(InvalidArguments(mode_usage()))
  }
}

fn choose_selection(
  current: Option(String),
  post: String,
) -> Result(Option(String), Error) {
  case current {
    option.None -> Ok(option.Some(post))
    option.Some(_) -> Error(InvalidArguments("Only one post can be selected"))
  }
}

pub fn describe_error(error: Error) -> String {
  case error {
    CouldNotListBlog(reason) ->
      "Could not list the blog directory: " <> simplifile.describe_error(reason)
    CouldNotRead(path, reason) ->
      "Could not read " <> path <> ": " <> simplifile.describe_error(reason)
    CouldNotWrite(path, reason) ->
      "Could not write " <> path <> ": " <> simplifile.describe_error(reason)
    MissingFrontmatter(path) -> path <> " has no frontmatter block"
    MissingField(path, field) -> path <> " is missing " <> field
    InvalidDate(path, raw) -> path <> " has an invalid date: " <> raw
    InvalidArguments(reason) -> reason
    PostNotFound(directory) -> "No English post found at " <> directory
    NoEnglishPosts(directory) ->
      "No post with an English source found in " <> directory
    PublisherNotDeclared(path) ->
      path <> " does not declare dev.to or forem in its publisher frontmatter"
    ForemFileNotFound(path) -> "No forem.toml found at " <> path
    InvalidForemFile(path, reason) -> path <> " is invalid: " <> reason
    MissingToken -> "FOREM_API_KEY is missing from .env and the environment"
    InvalidRequestUrl(reason) -> "Invalid Forem endpoint: " <> reason
    RequestFailed(reason) -> "Forem request failed: " <> reason
    ArticleRejected(status, body) ->
      "Forem rejected the article with HTTP "
      <> int.to_string(status)
      <> ": "
      <> body
    ImageRejected(path, status, body) ->
      "Forem rejected "
      <> path
      <> " with HTTP "
      <> int.to_string(status)
      <> ": "
      <> body
    InvalidForemResponse(reason) ->
      "Forem returned an unexpected response: " <> reason
  }
}

/// Dispatch to the selected mode. Generation never touches the network.
pub fn run(
  blog_directory: String,
  action: Action,
  selection: Selection,
  instance: String,
) -> Result(Int, Error) {
  case action {
    Generate -> generate(blog_directory, selection, instance)
    Publish -> publish(blog_directory, selection)
  }
}

/// Generate the selected `forem.toml` files without sending anything.
pub fn generate(
  blog_directory: String,
  selection: Selection,
  instance: String,
) -> Result(Int, Error) {
  case selection {
    Selected(post) ->
      resolve_post_directory(blog_directory, post)
      |> generate_directory(instance)
    All -> {
      use candidates <- result.try(load_candidates(blog_directory))
      list.try_fold(candidates, 0, fn(count, candidate) {
        use content <- result.try(toml_for(candidate, instance))
        use Nil <- result.try(write_forem_file(candidate.directory, content))
        Ok(count + 1)
      })
    }
    Latest -> {
      use candidates <- result.try(load_candidates(blog_directory))
      case
        support.most_recent(candidates, fn(candidate) {
          candidate.metadata.last_updated_at
        })
      {
        Ok(candidate) -> {
          use content <- result.try(toml_for(candidate, instance))
          use Nil <- result.try(write_forem_file(candidate.directory, content))
          Ok(1)
        }
        Error(Nil) -> Error(NoEnglishPosts(blog_directory))
      }
    }
  }
}

/// A selector may be a plain slug, a post path, or a path to the English
/// source itself. All three resolve to the post directory.
fn resolve_post_directory(blog_directory: String, selector: String) -> String {
  let selector = string.trim(selector)
  let source_suffix = "/index-en.djot"
  let without_source = case string.ends_with(selector, source_suffix) {
    True -> string.drop_end(selector, string.length(source_suffix))
    False -> selector
  }
  let directory = case string.ends_with(without_source, "/") {
    True -> string.drop_end(without_source, 1)
    False -> without_source
  }

  case string.split_once(directory, "/") {
    Ok(#("blog", rest)) -> blog_directory <> "/" <> rest
    Ok(_) -> directory
    Error(Nil) -> blog_directory <> "/" <> directory
  }
}

fn generate_directory(
  directory: String,
  instance: String,
) -> Result(Int, Error) {
  let source_path = directory <> "/index-en.djot"
  use exists <- result.try(
    simplifile.is_file(source_path)
    |> result.map_error(fn(reason) { CouldNotRead(source_path, reason) }),
  )
  case exists {
    False -> Error(PostNotFound(directory))
    True -> {
      use source <- result.try(
        simplifile.read(source_path)
        |> result.map_error(fn(reason) { CouldNotRead(source_path, reason) }),
      )
      use Nil <- result.try(ensure_declared(source_path, source))
      use content <- result.try(source_to_toml(source_path, source, instance))
      use Nil <- result.try(write_forem_file(directory, content))
      Ok(1)
    }
  }
}

/// A config file is only authorized when the post's frontmatter names dev.to
/// or its alias `forem`.
/// An explicit selection reports that; catalog scans simply skip the post.
fn ensure_declared(path: String, source: String) -> Result(Nil, Error) {
  case publishers.is_declared(source, publishers.dev_to.name) {
    True -> Ok(Nil)
    False -> Error(PublisherNotDeclared(path))
  }
}

/// Collect every post that ships an English source and declares dev.to (or
/// `forem`) as a publisher. Posts that fail either check are skipped, so a partially
/// migrated catalog can still export the rest.
fn load_candidates(blog_directory: String) -> Result(List(Candidate), Error) {
  use entries <- result.try(
    simplifile.read_directory(blog_directory)
    |> result.map_error(CouldNotListBlog),
  )
  use candidates <- result.try(
    list.try_fold(entries, [], fn(acc, entry) {
      let directory = blog_directory <> "/" <> entry
      use is_directory <- result.try(
        simplifile.is_directory(directory)
        |> result.map_error(fn(reason) { CouldNotRead(directory, reason) }),
      )
      case is_directory {
        False -> Ok(acc)
        True -> load_candidate(directory, acc)
      }
    }),
  )
  Ok(list.reverse(candidates))
}

fn load_candidate(
  directory: String,
  candidates: List(Candidate),
) -> Result(List(Candidate), Error) {
  let source_path = directory <> "/index-en.djot"
  use exists <- result.try(
    simplifile.is_file(source_path)
    |> result.map_error(fn(reason) { CouldNotRead(source_path, reason) }),
  )
  case exists {
    False -> Ok(candidates)
    True -> {
      use source <- result.try(
        simplifile.read(source_path)
        |> result.map_error(fn(reason) { CouldNotRead(source_path, reason) }),
      )
      case publishers.is_declared(source, publishers.dev_to.name) {
        False -> Ok(candidates)
        True -> {
          use metadata <- result.try(parse_metadata(source_path, source))
          Ok([
            Candidate(
              directory: directory,
              source_path: source_path,
              source: source,
              metadata: metadata,
            ),
            ..candidates
          ])
        }
      }
    }
  }
}

/// Publish the generated files without regenerating them. An article is
/// created the first time it is published and updated from then on, using the
/// article id stored back in the TOML file.
pub fn publish(
  blog_directory: String,
  selection: Selection,
) -> Result(Int, Error) {
  let dotenv = read_dotenv("./.env")
  use token <- result.try(token_from_sources(
    dotenv,
    environment("FOREM_API_KEY"),
  ))
  publish_with(blog_directory, selection, token, real_transport())
}

/// The publication half of `--publish`, with the token and transport supplied
/// so tests can run the whole flow against fakes.
pub fn publish_with(
  blog_directory: String,
  selection: Selection,
  token: String,
  transport: Transport,
) -> Result(Int, Error) {
  use directories <- result.try(selected_directories(blog_directory, selection))
  list.try_fold(directories, 0, fn(count, directory) {
    use Nil <- result.try(publisher_declared_in(directory))
    use file <- result.try(load_publisher_file(directory))
    use article <- result.try(parse_publisher_file(file))
    use Nil <- result.try(publish_article(file, article, token, transport))
    Ok(count + 1)
  })
}

/// The live transport: JSON requests over `gleam/httpc` and paced multipart
/// image uploads, both against the instance recorded in the file.
fn real_transport() -> Transport {
  Transport(article: send_article_http, image: upload_image_paced)
}

/// Read a token from `.env` first, falling back to the process environment.
/// A blank `.env` value is ignored so an exported key can still be used.
pub fn token_from_sources(
  dotenv: String,
  environment_token: String,
) -> Result(String, Error) {
  case support.token_from_sources(dotenv, environment_token, "FOREM_API_KEY") {
    option.Some(token) -> Ok(token)
    option.None -> Error(MissingToken)
  }
}

/// The target instance for one invocation: `.env`'s `FOREM_URL` first, then
/// the process environment, trimmed and without a trailing slash, defaulting
/// to dev.to. Generation records it into every `forem.toml`, and publication
/// follows the file it sends.
pub fn instance_from(dotenv: String, environment_url: String) -> String {
  let raw = case support.dotenv_value(dotenv, "FOREM_URL") {
    option.Some(value) ->
      case string.trim(value) == "" {
        True -> environment_url
        False -> value
      }
    option.None -> environment_url
  }
  let url = string.trim(raw) |> without_trailing_slash
  case url {
    "" -> default_instance
    _ -> url
  }
}

fn without_trailing_slash(url: String) -> String {
  case string.ends_with(url, "/") {
    True -> string.drop_end(url, 1)
    False -> url
  }
}

fn selected_directories(
  blog_directory: String,
  selection: Selection,
) -> Result(List(String), Error) {
  case selection {
    Selected(post) -> Ok([resolve_post_directory(blog_directory, post)])
    All -> {
      use candidates <- result.try(load_candidates(blog_directory))
      Ok(list.map(candidates, fn(candidate) { candidate.directory }))
    }
    Latest -> {
      use candidates <- result.try(load_candidates(blog_directory))
      use candidate <- result.try(
        support.most_recent(candidates, fn(candidate) {
          candidate.metadata.last_updated_at
        })
        |> result.map_error(fn(_) { NoEnglishPosts(blog_directory) }),
      )
      Ok([candidate.directory])
    }
  }
}

/// Publication obeys the same tag as generation: a post that no longer lists
/// dev.to or `forem` is not sent, even if an older generated file is still on
/// disk.
fn publisher_declared_in(directory: String) -> Result(Nil, Error) {
  let path = directory <> "/index-en.djot"
  use exists <- result.try(
    simplifile.is_file(path)
    |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
  )
  case exists {
    False -> Ok(Nil)
    True -> {
      use source <- result.try(
        simplifile.read(path)
        |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
      )
      ensure_declared(path, source)
    }
  }
}

fn load_publisher_file(directory: String) -> Result(PublisherFile, Error) {
  let path = directory <> "/forem.toml"
  use exists <- result.try(
    simplifile.is_file(path)
    |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
  )
  case exists {
    False -> Error(ForemFileNotFound(path))
    True -> {
      use content <- result.try(
        simplifile.read(path)
        |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
      )
      Ok(PublisherFile(directory: directory, path: path, content: content))
    }
  }
}

fn parse_publisher_file(
  file: PublisherFile,
) -> Result(PublisherArticle, Error) {
  parse_publisher_toml(file.content)
  |> result.map_error(fn(reason) { InvalidForemFile(file.path, reason) })
}

/// Read a generated file into the request fields publication sends.
pub fn parse_publisher_toml(
  content: String,
) -> Result(PublisherArticle, String) {
  use document <- result.try(
    tom.parse(content)
    |> result.map_error(support.describe_toml_parse_error),
  )
  use title <- result.try(support.required_toml_string(
    document,
    "title",
    "title",
  ))
  use body <- result.try(support.required_toml_string(document, "body", "body"))
  use description <- result.try(support.required_toml_string(
    document,
    "description",
    "description",
  ))
  use tags <- result.try(tom_string_array(document, "tags"))
  use canonical_url <- result.try(support.required_toml_string(
    document,
    "canonical_url",
    "canonical_url",
  ))
  use main_image <- result.try(support.optional_toml_string(
    document,
    "main_image",
  ))
  use published <- result.try(support.optional_toml_bool(
    document,
    "published",
    True,
  ))
  use instance <- result.try(support.required_toml_string(
    document,
    "instance",
    "instance",
  ))
  use article_id <- result.try(support.optional_toml_string(
    document,
    "forem_article_id",
  ))

  Ok(PublisherArticle(
    title: title,
    body: body,
    description: description,
    tags: tags,
    canonical_url: canonical_url,
    main_image: main_image,
    published: published,
    instance: instance,
    article_id: article_id,
  ))
}

fn tom_string_array(
  document: Dict(String, tom.Toml),
  key: String,
) -> Result(List(String), String) {
  case tom.get_array(document, [key]) {
    Ok(values) ->
      list.try_map(values, fn(value) {
        case value {
          tom.String(item) -> Ok(item)
          other ->
            Error(
              key
              <> " must contain strings, got "
              <> support.describe_toml_value(other),
            )
        }
      })
    Error(tom.NotFound(_)) -> Ok([])
    Error(error) -> Error(key <> ": " <> support.describe_toml_get_error(error))
  }
}

// ---------------------------------------------------------------------------
// Generation
// ---------------------------------------------------------------------------

/// Generate one export and return its TOML content.
pub fn source_to_toml(
  path: String,
  source: String,
  instance: String,
) -> Result(String, Error) {
  use metadata <- result.try(parse_metadata(path, source))
  let markdown =
    support.body(source)
    |> support.djot_to_forem_markdown
    |> support.absolutize_local_paths
  Ok(render_toml(metadata, markdown, instance))
}

fn toml_for(candidate: Candidate, instance: String) -> Result(String, Error) {
  source_to_toml(candidate.source_path, candidate.source, instance)
}

/// Render the export document. The request fields are flat so publication can
/// lift them straight into a request; the tracking fields describe where the
/// article came from and which remote article it maps to. The instance in
/// force rides along so the export owns its destination.
pub fn render_toml(
  metadata: Metadata,
  markdown: String,
  instance: String,
) -> String {
  let source_url = site.production_url <> "blog/en/" <> metadata.slug <> "/"

  "# Generated by `gleam run -m forem`; edit the djot source instead.\n"
  <> "title = "
  <> support.toml_string(metadata.title)
  <> "\n"
  <> "body = \"\"\"\n"
  <> support.toml_multiline_string(markdown)
  <> "\"\"\"\n"
  <> "description = "
  <> support.toml_string(metadata.description)
  <> "\n"
  <> "tags = "
  <> render_tags(metadata.tags)
  <> "\n"
  <> "canonical_url = "
  <> support.toml_string(source_url)
  <> "\n"
  <> "main_image = "
  <> support.toml_string(metadata.featured_image)
  <> "\n"
  <> "published = true\n"
  <> "instance = "
  <> support.toml_string(instance)
  <> "\n"
  <> "last_updated_at = "
  <> support.toml_string(metadata.last_updated_at)
  <> "\n"
  <> "slug = "
  <> support.toml_string(metadata.slug)
  <> "\n"
  <> "source_url = "
  <> support.toml_string(source_url)
  <> "\n"
  <> "forem_article_id = \"\"\n"
}

fn render_tags(tags: List(String)) -> String {
  "[" <> string.join(list.map(tags, support.toml_string), ", ") <> "]"
}

/// Parse just the fields the export needs. The frontmatter syntax is the same
/// flat `key: value` form blogatto reads, so no YAML dependency is needed here.
pub fn parse_metadata(path: String, source: String) -> Result(Metadata, Error) {
  use fields <- result.try(
    support.frontmatter_fields(source)
    |> result.map_error(metadata_error(path)),
  )
  use title <- result.try(
    fields
    |> support.require_field("title")
    |> result.map_error(metadata_error(path)),
  )
  use slug <- result.try(
    fields
    |> support.require_field("slug")
    |> result.map_error(metadata_error(path)),
  )
  use description <- result.try(
    fields
    |> support.require_field("description")
    |> result.map_error(metadata_error(path)),
  )
  use raw_date <- result.try(
    fields
    |> support.require_field("date")
    |> result.map_error(metadata_error(path)),
  )
  use last_updated_at <- result.try(
    support.normalize_date(raw_date)
    |> result.replace_error(InvalidDate(path, raw_date)),
  )
  let tags = case dict.get(fields, "tags") {
    Ok(raw) -> support.non_empty_tags(raw)
    Error(Nil) -> ["ninjas.cl"]
  }
  let featured_image = case dict.get(fields, "featured_image") {
    Ok(raw) if raw != "" -> raw
    _ -> default_cover
  }

  Ok(Metadata(
    title: title,
    slug: slug,
    description: description,
    last_updated_at: last_updated_at,
    tags: sanitize_tags(tags),
    featured_image: featured_image,
  ))
}

fn metadata_error(path: String) -> fn(support.MetadataError) -> Error {
  fn(error) {
    case error {
      support.NoFrontmatter -> MissingFrontmatter(path)
      support.InvalidFrontmatterLine(line) -> MissingField(path, line)
      support.MissingField(field) -> MissingField(path, field)
      support.InvalidDate(raw) -> InvalidDate(path, raw)
    }
  }
}

/// Lowercase every tag, keep only ASCII letters, digits, and hyphens, drop
/// values that sanitize to nothing, deduplicate, and keep the first four.
/// Forem validates tags against `[[:alnum:]\\-]` and dev.to accepts at most
/// four, so this guarantees acceptance at the cost of dropping accents.
pub fn sanitize_tags(tags: List(String)) -> List(String) {
  tags
  |> list.map(sanitize_tag)
  |> list.filter(fn(tag) { tag != "" })
  |> unique([])
  |> list.take(4)
}

fn sanitize_tag(tag: String) -> String {
  tag
  |> string.lowercase
  |> string.to_graphemes
  |> list.filter(is_tag_char)
  |> string.concat
}

fn is_tag_char(char: String) -> Bool {
  case string.to_utf_codepoints(char) {
    [codepoint] -> is_tag_codepoint(string.utf_codepoint_to_int(codepoint))
    _ -> False
  }
}

fn is_tag_codepoint(codepoint: Int) -> Bool {
  { codepoint >= 48 && codepoint <= 57 }
  || { codepoint >= 97 && codepoint <= 122 }
  || codepoint == 45
}

fn unique(values: List(String), seen: List(String)) -> List(String) {
  case values {
    [] -> []
    [value, ..rest] ->
      case list.contains(seen, value) {
        True -> unique(rest, seen)
        False -> [value, ..unique(rest, [value, ..seen])]
      }
  }
}

fn write_forem_file(directory: String, content: String) -> Result(Nil, Error) {
  let output_path = directory <> "/forem.toml"
  simplifile.write(output_path, content)
  |> result.map_error(fn(reason) { CouldNotWrite(output_path, reason) })
}

// ---------------------------------------------------------------------------
// Publication
// ---------------------------------------------------------------------------

fn publish_article(
  file: PublisherFile,
  article: PublisherArticle,
  token: String,
  transport: Transport,
) -> Result(Nil, Error) {
  use #(body, main_image) <- result.try(rehost_images(
    file.directory,
    article.body,
    article.main_image,
    token,
    article.instance,
    transport,
  ))
  let outgoing = PublisherArticle(..article, body: body, main_image: main_image)
  use request_data <- result.try(article_request(outgoing, token))
  use response_id <- result.try(transport.article(request_data, token))
  let article_id = case article.article_id {
    option.Some(id) -> id
    option.None -> response_id
  }
  let with_body = support.set_toml_multiline_field(file.content, "body", body)
  let with_image =
    set_optional_string_field(with_body, "main_image", main_image)
  let content = remember_article_id(with_image, article.article_id, article_id)
  write_preserving(file, content)
}

/// Write the updated export. Nothing is written until every request has
/// succeeded, so a failure never leaves a half-rewritten file.
fn write_preserving(
  file: PublisherFile,
  content: String,
) -> Result(Nil, Error) {
  case content == file.content {
    True -> Ok(Nil)
    False -> {
      simplifile.write(file.path, content)
      |> result.map_error(fn(reason) { CouldNotWrite(file.path, reason) })
    }
  }
}

fn set_optional_string_field(
  content: String,
  key: String,
  value: Option(String),
) -> String {
  case value {
    option.Some(text) -> support.set_toml_string_field(content, key, text)
    option.None -> content
  }
}

/// Store the id returned on creation. An existing id is preserved so a later
/// publication updates the same article.
pub fn apply_article_id(
  content: String,
  existing: Option(String),
  article_id: String,
) -> String {
  case existing {
    option.Some(_) -> content
    option.None ->
      support.set_toml_string_field(content, "forem_article_id", article_id)
  }
}

fn remember_article_id(
  content: String,
  existing: Option(String),
  article_id: String,
) -> String {
  apply_article_id(content, existing, article_id)
}

/// Upload every local body image and the cover, returning the rewritten body
/// and cover. External URLs and local SVGs are left as hosted references.
fn rehost_images(
  directory: String,
  body: String,
  main_image: Option(String),
  token: String,
  instance: String,
  transport: Transport,
) -> Result(#(String, Option(String)), Error) {
  use uploaded <- result.try(
    list.try_fold(image_destinations(body), [], fn(uploaded, destination) {
      case resolve_image(directory, destination) {
        Hosted(_) -> Ok(uploaded)
        Upload(path) -> {
          use #(_, next) <- result.try(ensure_uploaded(
            path,
            uploaded,
            token,
            instance,
            transport,
          ))
          Ok(next)
        }
      }
    }),
  )
  use #(cover, uploaded) <- result.try(cover_image(
    main_image,
    directory,
    uploaded,
    token,
    instance,
    transport,
  ))
  let rewritten =
    map_image_destinations(body, fn(destination) {
      case resolve_image(directory, destination) {
        Hosted(url) -> url
        Upload(path) ->
          case list.find(uploaded, fn(pair) { pair.0 == path }) {
            Ok(pair) -> pair.1
            Error(Nil) -> destination
          }
      }
    })
  Ok(#(rewritten, cover))
}

fn cover_image(
  main_image: Option(String),
  directory: String,
  uploaded: List(#(String, String)),
  token: String,
  instance: String,
  transport: Transport,
) -> Result(#(Option(String), List(#(String, String))), Error) {
  case main_image {
    option.None -> Ok(#(option.None, uploaded))
    option.Some(reference) ->
      case resolve_image(directory, reference) {
        Hosted(url) -> Ok(#(option.Some(url), uploaded))
        Upload(path) -> {
          use #(url, next) <- result.try(ensure_uploaded(
            path,
            uploaded,
            token,
            instance,
            transport,
          ))
          Ok(#(option.Some(url), next))
        }
      }
  }
}

/// Upload one local path unless an earlier reference already uploaded it.
fn ensure_uploaded(
  path: String,
  uploaded: List(#(String, String)),
  token: String,
  instance: String,
  transport: Transport,
) -> Result(#(String, List(#(String, String))), Error) {
  case list.find(uploaded, fn(pair) { pair.0 == path }) {
    Ok(pair) -> Ok(#(pair.1, uploaded))
    Error(Nil) -> {
      use url <- result.try(transport.image(path, token, instance))
      Ok(#(url, [#(path, url), ..uploaded]))
    }
  }
}

/// Every `![alt](destination)` destination in the converted body, in order.
pub fn image_destinations(body: String) -> List(String) {
  body
  |> string.split("![")
  |> list.drop(1)
  |> list.filter_map(fn(chunk) {
    case string.split_once(chunk, "](") {
      Ok(#(_, rest)) ->
        case string.split_once(rest, ")") {
          Ok(#(destination, _)) -> Ok(destination)
          Error(Nil) -> Error(Nil)
        }
      Error(Nil) -> Error(Nil)
    }
  })
}

/// Rewrite every image destination through the given function.
pub fn map_image_destinations(
  body: String,
  rewrite: fn(String) -> String,
) -> String {
  case string.split(body, "![") {
    [] -> body
    [first, ..rest] ->
      first
      <> string.concat(
        list.map(rest, fn(chunk) {
          case string.split_once(chunk, "](") {
            Ok(#(alt, after)) ->
              case string.split_once(after, ")") {
                Ok(#(destination, remaining)) ->
                  "!["
                  <> alt
                  <> "]("
                  <> rewrite(destination)
                  <> ")"
                  <> remaining
                Error(Nil) -> "![" <> chunk
              }
            Error(Nil) -> "![" <> chunk
          }
        }),
      )
  }
}

/// Where one image reference points, resolved for the given post directory.
pub fn resolve_image(
  directory: String,
  destination: String,
) -> ImageDestination {
  let destination = string.trim(destination)
  case string.contains(destination, "://") {
    True ->
      case string.starts_with(destination, site.production_url) {
        True ->
          local_destination(local_path(
            directory,
            "/"
              <> string.drop_start(
              destination,
              string.length(site.production_url),
            ),
          ))
        False -> Hosted(destination)
      }
    False -> local_destination(local_path(directory, destination))
  }
}

/// A local reference becomes `Upload` unless it is an SVG, which Forem's
/// uploader rejects; that one is made absolute and sent as-is. The path has
/// already been resolved by `local_path`.
fn local_destination(path: String) -> ImageDestination {
  case string.ends_with(string.lowercase(path), ".svg") {
    True -> Hosted(site_url(path))
    False -> Upload(path)
  }
}

/// Map a site-root path or a post-relative path onto a file on disk. `/blog`
/// lives under the repository's `blog/`, every other site-root path under
/// `static/`, and a relative path beside the post.
fn local_path(directory: String, path: String) -> String {
  case string.starts_with(path, "/blog/") {
    True -> string.drop_start(path, 1)
    False ->
      case string.starts_with(path, "/") {
        True -> "static" <> path
        False -> directory <> "/" <> strip_dot_prefix(path)
      }
  }
}

fn strip_dot_prefix(path: String) -> String {
  case string.starts_with(path, "./") {
    True -> string.drop_start(path, 2)
    False -> path
  }
}

fn site_url(path: String) -> String {
  case string.starts_with(path, "static/") {
    True ->
      site.production_url <> string.drop_start(path, string.length("static/"))
    False -> site.production_url <> path
  }
}

/// Upload one image with pacing. A success pauses before the next upload (or
/// the article request), and a rate-limited upload is retried a few times
/// before the post fails.
fn upload_image_paced(
  path: String,
  token: String,
  instance: String,
) -> Result(String, Error) {
  upload_with_retry(
    1,
    fn(_attempt) { upload_image(path, token, instance) },
    sleep,
  )
}

/// Attempt one image upload, treating `HTTP 429` as transient. An accepted
/// upload pauses so the instance can finish processing it, while any other
/// failure is final. The attempt number and wait function are supplied so
/// tests can drive the retry policy without sleeping.
pub fn upload_with_retry(
  attempt: Int,
  upload: fn(Int) -> Result(String, Error),
  wait: fn(Int) -> Nil,
) -> Result(String, Error) {
  case upload(attempt) {
    Ok(url) -> {
      wait(upload_settle_milliseconds)
      Ok(url)
    }
    Error(ImageRejected(_, 429, _) as rate_limited) ->
      case retry_pause(attempt) {
        option.Some(milliseconds) -> {
          wait(milliseconds)
          upload_with_retry(attempt + 1, upload, wait)
        }
        option.None -> Error(rate_limited)
      }
    Error(error) -> Error(error)
  }
}

/// How long to pause before the next attempt at a rate-limited upload, or
/// `None` when the attempts are used up.
pub fn retry_pause(attempt: Int) -> Option(Int) {
  case attempt < upload_attempts {
    True -> option.Some(upload_retry_milliseconds * attempt)
    False -> option.None
  }
}

fn upload_image(
  path: String,
  token: String,
  instance: String,
) -> Result(String, Error) {
  use bytes <- result.try(
    simplifile.read_bits(path)
    |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
  )
  let body =
    multipart_body(
      upload_boundary,
      file_name(path),
      content_type_for(path),
      bytes,
    )
  use base <- result.try(
    request.to(instance <> "/api/images")
    |> result.map_error(fn(_) { InvalidRequestUrl(instance <> "/api/images") }),
  )
  let http_request =
    base
    |> request.set_method(http.Post)
    |> request.set_body(body)
    |> request.set_header("api-key", token)
    |> request.set_header(
      "content-type",
      "multipart/form-data; boundary=" <> upload_boundary,
    )
    |> request.set_header("accept", accept_header)
  use response <- result.try(
    httpc.dispatch_bits(
      httpc.configure() |> httpc.timeout(60_000),
      http_request,
    )
    |> result.map_error(fn(error) { RequestFailed(describe_http_error(error)) }),
  )
  let text = case bit_array.to_string(response.body) {
    Ok(text) -> text
    Error(Nil) -> ""
  }
  case response.status {
    200 | 201 -> image_url_from_response(text)
    status -> Error(ImageRejected(path, status, text))
  }
}

/// Frame one file as a `multipart/form-data` part. Only binary concatenation
/// touches the image bytes, so arbitrary (even non-UTF-8) image data survives.
pub fn multipart_body(
  boundary: String,
  filename: String,
  content_type: String,
  bytes: BitArray,
) -> BitArray {
  let header =
    "--"
    <> boundary
    <> "\r\n"
    <> "Content-Disposition: form-data; name=\"image\"; filename=\""
    <> filename
    <> "\"\r\n"
    <> "Content-Type: "
    <> content_type
    <> "\r\n"
    <> "\r\n"
  let footer = "\r\n--" <> boundary <> "--\r\n"
  bit_array.concat([
    bit_array.from_string(header),
    bytes,
    bit_array.from_string(footer),
  ])
}

fn file_name(path: String) -> String {
  case string.split(path, "/") |> list.reverse {
    [name, ..] -> name
    [] -> path
  }
}

fn content_type_for(path: String) -> String {
  let lower = string.lowercase(path)
  case string.ends_with(lower, ".png") {
    True -> "image/png"
    False ->
      case string.ends_with(lower, ".gif") {
        True -> "image/gif"
        False ->
          case string.ends_with(lower, ".webp") {
            True -> "image/webp"
            False -> "image/jpeg"
          }
      }
  }
}

/// Read the hosted URL from an image upload response.
pub fn image_url_from_response(body: String) -> Result(String, Error) {
  use url <- result.try(
    json.parse(body, decode.field("url", decode.string, decode.success))
    |> result.map_error(fn(_) {
      InvalidForemResponse("could not read the uploaded image URL")
    }),
  )
  case url == "" {
    True -> Error(InvalidForemResponse("the uploaded image URL was empty"))
    False -> Ok(url)
  }
}

/// Build the article request. An existing article id switches the request
/// from creation to update. Tags are sent as a JSON array because Forem's
/// strong params require one and silently drop a comma-separated string.
pub fn article_request(
  article: PublisherArticle,
  token: String,
) -> Result(PublishRequest, Error) {
  case string.trim(token) == "" {
    True -> Error(MissingToken)
    False -> {
      let id = option.unwrap(article.article_id, "")
      let update = id != ""
      let method = case update {
        True -> http.Put
        False -> http.Post
      }
      let path = case update {
        True -> "/api/articles/" <> id
        False -> "/api/articles"
      }
      let fields = [
        #("title", json.string(article.title)),
        #("body_markdown", json.string(article.body)),
        #("description", json.string(article.description)),
        #("tags", json.array(article.tags, json.string)),
        #("canonical_url", json.string(article.canonical_url)),
        #("published", json.bool(article.published)),
        ..main_image_field(article.main_image)
      ]
      Ok(PublishRequest(
        method: method,
        url: article.instance <> path,
        body: json.object([#("article", json.object(fields))]) |> json.to_string,
      ))
    }
  }
}

fn main_image_field(main_image: Option(String)) -> List(#(String, json.Json)) {
  case main_image {
    option.Some(url) if url != "" -> [#("main_image", json.string(url))]
    _ -> []
  }
}

fn send_article_http(
  request_data: PublishRequest,
  token: String,
) -> Result(String, Error) {
  use base <- result.try(
    request.to(request_data.url)
    |> result.map_error(fn(_) { InvalidRequestUrl(request_data.url) }),
  )
  let http_request =
    base
    |> request.set_method(request_data.method)
    |> request.set_body(request_data.body)
    |> request.set_header("api-key", token)
    |> request.set_header("content-type", "application/json")
    |> request.set_header("accept", accept_header)
  use response <- result.try(
    httpc.dispatch(httpc.configure() |> httpc.timeout(30_000), http_request)
    |> result.map_error(fn(error) { RequestFailed(describe_http_error(error)) }),
  )
  case response.status {
    200 | 201 -> article_id_from_response(response.body)
    status -> Error(ArticleRejected(status, response.body))
  }
}

/// Read the article id from a creation response. Forem returns an integer,
/// which is stored as a string in the TOML file.
pub fn article_id_from_response(body: String) -> Result(String, Error) {
  use id <- result.try(
    json.parse(body, decode.field("id", decode.int, decode.success))
    |> result.map_error(fn(_) {
      InvalidForemResponse("could not read the article id")
    }),
  )
  case id <= 0 {
    True -> Error(InvalidForemResponse("the article id was not positive"))
    False -> Ok(int.to_string(id))
  }
}

fn describe_http_error(error: httpc.HttpError) -> String {
  case error {
    httpc.InvalidUtf8Response -> "the response was not UTF-8"
    httpc.FailedToConnect(ip4: _, ip6: _) -> "could not connect to the instance"
    httpc.ResponseTimeout -> "the request timed out"
  }
}
