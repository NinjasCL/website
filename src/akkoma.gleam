//// Akkoma publisher export for the Ninjas.cl blog.
////
//// Generation and publication are separate modes. By default (also selected
//// with `--generate`) the command only writes `akkoma.toml` beside the
//// English source of the most recently updated post. Pass a post slug to
//// select one post, `--all` for the whole catalog, or `--publish` to send
//// the generated file to the Akkoma instance. Publication reads
//// `AKKOMA_TOKEN` from `.env` and creates a new public status unless the
//// TOML already has an `akkoma_status_id`, in which case it edits that
//// status. Only posts whose frontmatter `publisher` tag names `akkoma` are
//// eligible; an untagged post is site-only by default.
////
//// A status is an announcement — bold title, description, read-more link,
//// hashtags — composed from the English source's frontmatter, because the
//// instance caps statuses far below the length of a post body. Akkoma has
//// no client-to-server ActivityPub endpoint: the Mastodon-compatible API
//// wraps the request into a federated ActivityPub note.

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
import gleam/order
import gleam/result
import gleam/string
import gleam/time/calendar
import gleam/time/timestamp
import gleam/uri
import ninjas/publishers
import simplifile
import site
import tom

/// The default instance the announcement posts to, used whenever `.env`
/// carries no `AKKOMA_URL`. Every generated file records the instance in
/// force, so publication always targets the file's own.
pub const default_instance = "https://genserver.social"

/// The default per-status character limit: Akkoma's own upstream default from
/// the vendored reference (`examples/akkoma/config/config.exs`,
/// `limit: 5_000`). A tighter instance — genserver.social advertises 750 — is
/// encoded per invocation with `--limit`.
pub const default_character_limit = 5000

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
  AnnouncementTooLong(path: String, length: Int, limit: Int)
  AkkomaFileNotFound(path: String)
  InvalidAkkomaFile(path: String, reason: String)
  MissingToken
  InvalidRequestUrl(reason: String)
  RequestFailed(reason: String)
  AkkomaRejected(status: Int, body: String)
  InvalidAkkomaResponse(reason: String)
  MissingAuthInput(key: String)
}

/// How generation handles an announcement over the instance limit.
pub type OverLimit {
  Truncate
  Strict
}

/// The instance character limit in force for one invocation, and how an
/// announcement over it is handled.
pub type Limits {
  Limits(instance: Int, over_limit: OverLimit)
}

/// The scope the publisher's tokens carry, requested on password grants; a
/// refresh grant inherits the previous token's scopes.
pub const token_scope = "write:statuses"

/// What the command was asked to do. The two auth modes stand alone: they
/// carry no post selection.
pub type Command {
  Run(action: Action, selection: Selection, limits: Limits)
  Auth
  AuthRefresh
  Help
}

/// Generation only writes the local file; publication sends it to Akkoma.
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

/// An `akkoma.toml` file loaded for publication.
type PublisherFile {
  PublisherFile(directory: String, path: String, content: String)
}

/// The Akkoma status represented by a generated `akkoma.toml` file. Only the
/// request fields and the remote identity are read back; the tracking
/// fields (`last_updated_at`, `slug`, `source_url`) are write-only.
pub type PublisherStatus {
  PublisherStatus(
    status: String,
    language: String,
    visibility: String,
    content_type: String,
    instance: String,
    status_id: Option(String),
  )
}

/// What a token grant returns: the pair plus the response's lifetime fields,
/// from which the expiry date is computed.
pub type TokenGrant {
  TokenGrant(
    access_token: String,
    refresh_token: String,
    expires_in: Int,
    created_at: Int,
  )
}

/// An HTTP call made by the command — a status publication or a token grant.
/// Keeping it as data makes both testable without contacting the instance.
pub type PublishRequest {
  PublishRequest(method: http.Method, url: String, body: String)
}

/// The frontmatter fields needed to announce one English post variant.
pub type Metadata {
  Metadata(
    title: String,
    slug: String,
    description: String,
    last_updated_at: String,
    tags: List(String),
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

/// Gleam strings are binaries, while Erlang's argument list and `os:getenv/1`
/// return charlists. The shim converts them at the boundary so this module
/// stays in Gleam.
@external(erlang, "akkoma_ffi", "arguments")
fn command_line_arguments() -> List(String)

@external(erlang, "akkoma_ffi", "environment")
fn environment(name: String) -> String

pub fn main() -> Nil {
  case command_line_arguments() |> parse_command {
    Ok(Help) -> print_usage()
    Ok(Auth) ->
      case auth("./.env", unix_now()) {
        Ok(message) -> io.println(message)
        Error(error) -> report_error(error)
      }
    Ok(AuthRefresh) ->
      case auth_refresh("./.env", unix_now()) {
        Ok(message) -> io.println(message)
        Error(error) -> report_error(error)
      }
    Ok(Run(action, selection, limits)) ->
      case
        run(
          "./blog",
          action,
          selection,
          limits,
          instance_from(read_dotenv("./.env")),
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

/// The current unix seconds, the clock the auth modes report against.
fn unix_now() -> Int {
  let #(seconds, _) =
    timestamp.to_unix_seconds_and_nanoseconds(timestamp.system_time())
  seconds
}

fn describe_success(action: Action, count: Int) -> String {
  case action {
    Generate -> "Wrote " <> int.to_string(count) <> " akkoma.toml file(s)."
    Publish -> "Published " <> int.to_string(count) <> " Akkoma status(es)."
  }
}

fn report_error(error: Error) -> Nil {
  io.println("Akkoma command failed: " <> describe_error(error))
}

fn print_usage() -> Nil {
  io.println(
    "Usage: gleam run -m akkoma [OPTIONS] [POST]\n"
    <> "\n"
    <> "  POST       Generate one post by slug or path (defaults to the latest)\n"
    <> "  --generate Generate only; never call Akkoma (the default)\n"
    <> "  --publish  Send the generated akkoma.toml to Akkoma\n"
    <> "  --all      Apply the selected mode to the whole catalog\n"
    <> "  --limit N  Set the instance character limit (default 5000, Akkoma's)\n"
    <> "  --strict   Refuse an announcement over the limit instead of truncating\n"
    <> "  --auth     Report the access token's remaining time, or issue a new\n"
    <> "             one when none is usable\n"
    <> "  --auth-refresh  Renew the access token with the stored refresh token,\n"
    <> "             or issue a new one when no refresh token is stored\n"
    <> "  --help     Show this message\n"
    <> "\n"
    <> "The limit only shapes generation: an over-limit announcement is cut\n"
    <> "to exactly the limit, an ellipsis marking the cut, unless --strict\n"
    <> "refuses it. Publication reads AKKOMA_TOKEN from .env, or from the\n"
    <> "environment when the file has no token. Use `--` before any option so\n"
    <> "Gleam passes it to the command, e.g. `... -- --publish --all`.",
  )
}

type ParsedCommand {
  ParsedCommand(
    action: Option(Action),
    selection: Option(String),
    all: Bool,
    limit: Option(Int),
    strict: Bool,
    auth: Bool,
    auth_refresh: Bool,
  )
}

/// Parse the command line into an explicit action. Generation is the default;
/// publication is always opt-in. With no post argument the command uses the
/// most recent post, and the catalog is only used with `--all`. The instance
/// character limit defaults to Akkoma's own 5000 and is set per invocation
/// with `--limit`; `--strict` turns over-limit truncation into refusal. The
/// two auth modes manage `AKKOMA_TOKEN` and take no post selection.
pub fn parse_command(arguments: List(String)) -> Result(Command, Error) {
  do_parse_command(
    arguments,
    ParsedCommand(
      action: option.None,
      selection: option.None,
      all: False,
      limit: option.None,
      strict: False,
      auth: False,
      auth_refresh: False,
    ),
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
    ["--auth", ..rest] ->
      case choose_auth_mode(parsed) {
        Ok(Nil) -> do_parse_command(rest, ParsedCommand(..parsed, auth: True))
        Error(error) -> Error(error)
      }
    ["--auth-refresh", ..rest] ->
      case choose_auth_mode(parsed) {
        Ok(Nil) ->
          do_parse_command(rest, ParsedCommand(..parsed, auth_refresh: True))
        Error(error) -> Error(error)
      }
    ["--all", ..rest] ->
      do_parse_command(rest, ParsedCommand(..parsed, all: True))
    ["--limit"] -> Error(InvalidArguments(limit_usage()))
    ["--limit", value, ..rest] ->
      case choose_limit(parsed.limit, value) {
        Ok(limit) ->
          do_parse_command(rest, ParsedCommand(..parsed, limit: limit))
        Error(error) -> Error(error)
      }
    ["--strict", ..rest] ->
      do_parse_command(rest, ParsedCommand(..parsed, strict: True))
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
  "Choose one mode: --generate, --publish, --auth, or --auth-refresh"
}

/// An auth mode cannot be combined with any other mode.
fn choose_auth_mode(parsed: ParsedCommand) -> Result(Nil, Error) {
  case parsed.action, parsed.auth, parsed.auth_refresh {
    option.Some(_), _, _ | _, True, _ | _, _, True ->
      Error(InvalidArguments(mode_usage()))
    option.None, False, False -> Ok(Nil)
  }
}

fn limit_usage() -> String {
  "--limit needs a positive number, e.g. --limit 750"
}

/// An instance limit is one positive number; a second `--limit` never
/// silently overrides the first.
fn choose_limit(
  current: Option(Int),
  value: String,
) -> Result(Option(Int), Error) {
  case current {
    option.Some(_) ->
      Error(InvalidArguments("Only one instance limit can be given"))
    option.None ->
      case int.parse(value) {
        Ok(number) if number >= 1 -> Ok(option.Some(number))
        Ok(_) | Error(Nil) -> Error(InvalidArguments(limit_usage()))
      }
  }
}

fn choose_action_and_continue(
  rest: List(String),
  parsed: ParsedCommand,
  next: Action,
) -> Result(Command, Error) {
  case parsed.auth || parsed.auth_refresh {
    True -> Error(InvalidArguments(mode_usage()))
    False ->
      case choose_action(parsed.action, next) {
        Ok(action) ->
          do_parse_command(rest, ParsedCommand(..parsed, action: action))
        Error(error) -> Error(error)
      }
  }
}

fn finish_command(parsed: ParsedCommand) -> Result(Command, Error) {
  case parsed.auth, parsed.auth_refresh {
    True, _ -> finish_auth_mode(parsed, Auth)
    _, True -> finish_auth_mode(parsed, AuthRefresh)
    False, False -> finish_run_mode(parsed)
  }
}

/// The auth modes take no post, catalog, limit, or strictness.
fn finish_auth_mode(
  parsed: ParsedCommand,
  command: Command,
) -> Result(Command, Error) {
  case
    parsed.action,
    parsed.selection,
    parsed.all,
    parsed.limit,
    parsed.strict
  {
    option.Some(_), _, _, _, _ -> Error(InvalidArguments(mode_usage()))
    _, option.Some(_), _, _, _
    | _, _, True, _, _
    | _, _, _, option.Some(_), _
    | _, _, _, _, True
    ->
      Error(InvalidArguments(
        "The auth modes take no post, --all, --limit, or --strict",
      ))
    option.None, option.None, False, option.None, False -> Ok(command)
  }
}

fn finish_run_mode(parsed: ParsedCommand) -> Result(Command, Error) {
  let action = case parsed.action {
    option.Some(action) -> action
    option.None -> Generate
  }
  let instance = option.unwrap(parsed.limit, default_character_limit)
  let over_limit = case parsed.strict {
    True -> Strict
    False -> Truncate
  }
  case parsed.all, parsed.selection {
    True, option.None -> Ok(Run(action, All, Limits(instance, over_limit)))
    False, option.Some(post) ->
      Ok(Run(action, Selected(post), Limits(instance, over_limit)))
    False, option.None -> Ok(Run(action, Latest, Limits(instance, over_limit)))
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
      path <> " does not declare akkoma in its publisher frontmatter"
    AnnouncementTooLong(path, length, limit) ->
      "The announcement for "
      <> path
      <> " is "
      <> int.to_string(length)
      <> " characters, but the instance limit allows at most "
      <> int.to_string(limit)
    AkkomaFileNotFound(path) -> "No akkoma.toml found at " <> path
    InvalidAkkomaFile(path, reason) -> path <> " is invalid: " <> reason
    MissingToken -> "AKKOMA_TOKEN is missing from .env and the environment"
    InvalidRequestUrl(reason) -> "Invalid Akkoma endpoint: " <> reason
    RequestFailed(reason) -> "Akkoma request failed: " <> reason
    AkkomaRejected(status, body) ->
      "Akkoma rejected the status with HTTP "
      <> int.to_string(status)
      <> ": "
      <> body
    InvalidAkkomaResponse(reason) ->
      "Akkoma returned an unexpected response: " <> reason
    MissingAuthInput(key) ->
      key <> " is missing from .env and is needed to issue or refresh the token"
  }
}

/// Dispatch to the selected mode. Generation never touches the network. The
/// limits only shape generation: publication sends the stored file
/// as-is. The instance is recorded by generation into every export; the
/// auth modes read it from `.env` themselves.
pub fn run(
  blog_directory: String,
  action: Action,
  selection: Selection,
  limits: Limits,
  instance: String,
) -> Result(Int, Error) {
  case action {
    Generate -> generate(blog_directory, selection, limits, instance)
    Publish -> publish(blog_directory, selection)
  }
}

/// Generate the selected `akkoma.toml` files without sending anything.
pub fn generate(
  blog_directory: String,
  selection: Selection,
  limits: Limits,
  instance: String,
) -> Result(Int, Error) {
  case selection {
    Selected(post) ->
      resolve_post_directory(blog_directory, post)
      |> generate_directory(limits, instance)
    All -> {
      use candidates <- result.try(load_candidates(blog_directory))
      generate_candidates(candidates, limits, instance)
    }
    Latest -> {
      use candidates <- result.try(load_candidates(blog_directory))
      case most_recent(candidates) {
        Ok(candidate) -> generate_candidate(candidate, 0, limits, instance)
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
  limits: Limits,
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
      use content <- result.try(source_to_toml(
        source_path,
        source,
        limits,
        instance,
      ))
      use Nil <- result.try(write_akkoma_file(directory, content))
      Ok(1)
    }
  }
}

/// A config file is only authorized when the post's frontmatter names
/// Akkoma. An explicit selection reports that; catalog scans simply skip
/// the post.
fn ensure_declared(path: String, source: String) -> Result(Nil, Error) {
  case publishers.is_declared(source, publishers.akkoma.name) {
    True -> Ok(Nil)
    False -> Error(PublisherNotDeclared(path))
  }
}

/// Collect every post that ships an English source and declares Akkoma as a
/// publisher. Posts that fail either check are skipped, so a partially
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
      case publishers.is_declared(source, publishers.akkoma.name) {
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

fn generate_candidates(
  candidates: List(Candidate),
  limits: Limits,
  instance: String,
) -> Result(Int, Error) {
  list.try_fold(candidates, 0, fn(count, candidate) {
    use content <- result.try(toml_for(candidate, limits, instance))
    use Nil <- result.try(write_akkoma_file(candidate.directory, content))
    Ok(count + 1)
  })
}

fn generate_candidate(
  candidate: Candidate,
  count: Int,
  limits: Limits,
  instance: String,
) -> Result(Int, Error) {
  use content <- result.try(toml_for(candidate, limits, instance))
  use Nil <- result.try(write_akkoma_file(candidate.directory, content))
  Ok(count + 1)
}

/// Publish the generated files without regenerating them. A status is
/// created the first time it is published and edited from then on, using the
/// status id stored back in the TOML file.
pub fn publish(
  blog_directory: String,
  selection: Selection,
) -> Result(Int, Error) {
  let dotenv = case simplifile.read("./.env") {
    Ok(content) -> content
    Error(_) -> ""
  }
  use token <- result.try(token_from_sources(
    dotenv,
    environment("AKKOMA_TOKEN"),
  ))
  use directories <- result.try(selected_directories(blog_directory, selection))
  list.try_fold(directories, 0, fn(count, directory) {
    use Nil <- result.try(publisher_declared_in(directory))
    use file <- result.try(load_publisher_file(directory))
    use status <- result.try(parse_publisher_file(file))
    use status_id <- result.try(send_status(status, token))
    use Nil <- result.try(remember_status_id(file, status.status_id, status_id))
    Ok(count + 1)
  })
}

/// Read a token from `.env` first, falling back to the process environment.
/// A blank `.env` value is ignored so an exported token can still be used.
pub fn token_from_sources(
  dotenv: String,
  environment_token: String,
) -> Result(String, Error) {
  let file_token = case dotenv_value(dotenv, "AKKOMA_TOKEN") {
    option.Some(value) -> {
      let token = string.trim(value)
      case token == "" {
        True -> option.None
        False -> option.Some(token)
      }
    }
    option.None -> option.None
  }
  case file_token {
    option.Some(token) -> Ok(token)
    option.None ->
      case string.trim(environment_token) == "" {
        True -> Error(MissingToken)
        False -> Ok(string.trim(environment_token))
      }
  }
}

/// Parse one `KEY=value` entry from dotenv content. Comments, `export`
/// prefixes, and matching single or double quotes are supported.
pub fn dotenv_value(content: String, key: String) -> Option(String) {
  case
    list.find_map(string.split(content, "\n"), fn(line) {
      let trimmed = string.trim(line)
      case trimmed == "" || string.starts_with(trimmed, "#") {
        True -> Error(Nil)
        False -> {
          let entry = case string.starts_with(trimmed, "export ") {
            True -> string.drop_start(trimmed, 7)
            False -> trimmed
          }
          case string.split_once(entry, "=") {
            Ok(#(name, value)) -> {
              case string.trim(name) == key {
                True -> Ok(strip_quotes(string.trim(value)))
                False -> Error(Nil)
              }
            }
            Error(Nil) -> Error(Nil)
          }
        }
      }
    })
  {
    Ok(value) -> option.Some(value)
    Error(Nil) -> option.None
  }
}

/// The target instance for one invocation: `.env`'s `AKKOMA_URL`, trimmed
/// and without a trailing slash, defaulting to the configured default.
/// Generation records it into every `akkoma.toml`, and the auth modes
/// address their grants to it.
pub fn instance_from(dotenv: String) -> String {
  let raw = option.unwrap(dotenv_value(dotenv, "AKKOMA_URL"), "")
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
        most_recent(candidates)
        |> result.map_error(fn(_) { NoEnglishPosts(blog_directory) }),
      )
      Ok([candidate.directory])
    }
  }
}

/// Publication obeys the same tag as generation: a post that no longer lists
/// Akkoma is not sent, even if an older generated file is still on disk.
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
  let path = directory <> "/akkoma.toml"
  use exists <- result.try(
    simplifile.is_file(path)
    |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
  )
  case exists {
    False -> Error(AkkomaFileNotFound(path))
    True -> {
      use content <- result.try(
        simplifile.read(path)
        |> result.map_error(fn(reason) { CouldNotRead(path, reason) }),
      )
      Ok(PublisherFile(directory: directory, path: path, content: content))
    }
  }
}

fn parse_publisher_file(file: PublisherFile) -> Result(PublisherStatus, Error) {
  parse_publisher_toml(file.content)
  |> result.map_error(fn(reason) { InvalidAkkomaFile(file.path, reason) })
}

/// Read a generated file into the request fields publication sends. Missing
/// optional fields get the same defaults as generation.
pub fn parse_publisher_toml(
  content: String,
) -> Result(PublisherStatus, String) {
  use document <- result.try(
    tom.parse(content)
    |> result.map_error(describe_toml_parse_error),
  )
  use status <- result.try(required_toml_string(document, "status"))
  use language <- result.try(required_toml_string(document, "language"))
  use visibility <- result.try(required_toml_string(document, "visibility"))
  use content_type <- result.try(required_toml_string(document, "content_type"))
  use instance <- result.try(required_toml_string(document, "instance"))
  use status_id <- result.try(optional_toml_string(document, "akkoma_status_id"))

  Ok(PublisherStatus(
    status: status,
    language: language,
    visibility: visibility,
    content_type: content_type,
    instance: instance,
    status_id: status_id,
  ))
}

fn required_toml_string(
  document: Dict(String, tom.Toml),
  key: String,
) -> Result(String, String) {
  case tom.get_string(document, [key]) {
    Ok(value) -> Ok(value)
    Error(error) -> Error(key <> ": " <> describe_toml_get_error(error))
  }
}

fn optional_toml_string(
  document: Dict(String, tom.Toml),
  key: String,
) -> Result(Option(String), String) {
  case tom.get_string(document, [key]) {
    Ok(value) ->
      Ok(case value == "" {
        True -> option.None
        False -> option.Some(value)
      })
    Error(tom.NotFound(_)) -> Ok(option.None)
    Error(error) -> Error(key <> ": " <> describe_toml_get_error(error))
  }
}

fn describe_toml_parse_error(error: tom.ParseError) -> String {
  case error {
    tom.Unexpected(got, expected) ->
      "unexpected " <> got <> "; expected " <> expected
    tom.KeyAlreadyInUse(key) -> "duplicate key " <> string.join(key, ".")
  }
}

fn describe_toml_get_error(error: tom.GetError) -> String {
  case error {
    tom.NotFound(key) -> "missing " <> string.join(key, ".")
    tom.WrongType(key, expected, got) ->
      string.join(key, ".") <> " should be " <> expected <> " but was " <> got
  }
}

/// Build the status request from a parsed file. An existing status id
/// switches the request from creation to editing; Akkoma's update schema
/// takes no language or visibility, so both are fixed at creation.
pub fn publish_request(
  status: PublisherStatus,
  token: String,
) -> Result(PublishRequest, Error) {
  case string.trim(token) == "" {
    True -> Error(MissingToken)
    False -> {
      let id = option.unwrap(status.status_id, "")
      let update = id != ""
      let method = case update {
        True -> http.Put
        False -> http.Post
      }
      let path = case update {
        True -> "/api/v1/statuses/" <> id
        False -> "/api/v1/statuses"
      }
      let fields = case update {
        True -> [
          #("status", json.string(status.status)),
          #("content_type", json.string(status.content_type)),
        ]
        False -> [
          #("status", json.string(status.status)),
          #("language", json.string(status.language)),
          #("visibility", json.string(status.visibility)),
          #("content_type", json.string(status.content_type)),
        ]
      }
      Ok(PublishRequest(
        method: method,
        url: status.instance <> path,
        body: json.object(fields) |> json.to_string,
      ))
    }
  }
}

fn send_status(
  status: PublisherStatus,
  token: String,
) -> Result(String, Error) {
  use request_data <- result.try(publish_request(status, token))
  use base <- result.try(
    request.to(request_data.url)
    |> result.map_error(fn(_) { InvalidRequestUrl(request_data.url) }),
  )
  let http_request =
    base
    |> request.set_method(request_data.method)
    |> request.set_body(request_data.body)
    |> request.set_header("authorization", "Bearer " <> token)
    |> request.set_header("content-type", "application/json")
    |> request.set_header("accept", "application/json")
  use response <- result.try(
    httpc.dispatch(httpc.configure() |> httpc.timeout(30_000), http_request)
    |> result.map_error(fn(error) { RequestFailed(describe_http_error(error)) }),
  )
  case response.status {
    200 | 201 -> status_id_from_response(response.body)
    status -> Error(AkkomaRejected(status, response.body))
  }
}

/// Read the remote status id from an Akkoma response. It is stored back in
/// the TOML file so later publications edit the same status.
pub fn status_id_from_response(body: String) -> Result(String, Error) {
  use id <- result.try(
    json.parse(body, decode.field("id", decode.string, decode.success))
    |> result.map_error(fn(_) {
      InvalidAkkomaResponse("could not read the status id")
    }),
  )
  case id == "" {
    True -> Error(InvalidAkkomaResponse("the status id was empty"))
    False -> Ok(id)
  }
}

fn describe_http_error(error: httpc.HttpError) -> String {
  case error {
    httpc.InvalidUtf8Response -> "the response was not UTF-8"
    httpc.FailedToConnect(ip4: _, ip6: _) -> "could not connect to the instance"
    httpc.ResponseTimeout -> "the request timed out"
  }
}

/// Decide how a returned status id changes a TOML document. An existing id
/// is preserved so a later publication never overwrites the remote mapping.
pub fn apply_status_id(
  content: String,
  existing: Option(String),
  status_id: String,
) -> String {
  case existing {
    option.Some(_) -> content
    option.None -> set_toml_string_field(content, "akkoma_status_id", status_id)
  }
}

fn remember_status_id(
  file: PublisherFile,
  existing: Option(String),
  status_id: String,
) -> Result(Nil, Error) {
  let updated = apply_status_id(file.content, existing, status_id)
  case updated == file.content {
    True -> Ok(Nil)
    False -> write_akkoma_file(file.directory, updated)
  }
}

fn set_toml_string_field(
  content: String,
  key: String,
  value: String,
) -> String {
  let prefix = key <> " = "
  let lines = string.split(content, "\n")
  let found = list.any(lines, fn(line) { string.starts_with(line, prefix) })
  let updated =
    list.map(lines, fn(line) {
      case string.starts_with(line, prefix) {
        True -> prefix <> toml_string(value)
        False -> line
      }
    })
  case found {
    True -> string.join(updated, "\n")
    False -> content <> key <> " = " <> toml_string(value) <> "\n"
  }
}

// ---------------------------------------------------------------------------
// Authentication: reporting and reissuing AKKOMA_TOKEN.
// ---------------------------------------------------------------------------

/// Read the dotenv content the auth modes work on. An unreadable or missing
/// file behaves like an empty one, so the report always has an answer.
fn read_dotenv(env_path: String) -> String {
  case simplifile.read(env_path) {
    Ok(content) -> content
    Error(_) -> ""
  }
}

/// Why the auth mode reports or reissues: the stored token's status.
pub type TokenStatus {
  Report(message: String)
  Reissue(reason: String)
}

/// Classify the stored access token against the clock. Pure: the caller
/// passes the current unix seconds so every message is an offline test.
pub fn token_status(dotenv: String, now: Int) -> TokenStatus {
  case dotenv_value(dotenv, "AKKOMA_TOKEN") {
    option.None -> Reissue("No AKKOMA_TOKEN was stored.")
    option.Some("") -> Reissue("No AKKOMA_TOKEN was stored.")
    option.Some(_) ->
      case dotenv_value(dotenv, "AKKOMA_EXPIRES_AT") {
        option.None | option.Some("") ->
          Report(
            "AKKOMA_EXPIRES_AT is not recorded in .env; "
            <> "run `task akkoma.auth.refresh` to renew the token and record its expiry.",
          )
        option.Some(raw) ->
          case timestamp.parse_rfc3339(raw) {
            Error(Nil) ->
              Report(
                "AKKOMA_EXPIRES_AT is not a valid date; "
                <> "run `task akkoma.auth.refresh` to renew the token and record its expiry.",
              )
            Ok(expires) -> {
              let #(expires_at, _) =
                timestamp.to_unix_seconds_and_nanoseconds(expires)
              case expires_at > now {
                True -> {
                  let days = { expires_at - now } / 86_400
                  Report(
                    "AKKOMA_TOKEN is valid for another "
                    <> int.to_string(days)
                    <> " days, until "
                    <> raw
                    <> ".",
                  )
                }
                False ->
                  Reissue("The stored AKKOMA_TOKEN expired on " <> raw <> ".")
              }
            }
          }
      }
  }
}

/// The auth mode: report the stored token's remaining time, or issue a new
/// one through the password grant when none is usable.
pub fn auth(env_path: String, now: Int) -> Result(String, Error) {
  let dotenv = read_dotenv(env_path)
  case token_status(dotenv, now) {
    Report(message) -> Ok(message)
    Reissue(reason) -> {
      use grant <- result.try(issue_with_password(dotenv))
      use Nil <- result.try(store_grant(env_path, dotenv, grant))
      Ok(
        reason <> " Issued a new AKKOMA_TOKEN, " <> validity(grant, now) <> ".",
      )
    }
  }
}

/// The auth-refresh mode: renew with the stored refresh token, or issue a
/// new one through the password grant when no refresh token is stored.
pub fn auth_refresh(env_path: String, now: Int) -> Result(String, Error) {
  let dotenv = read_dotenv(env_path)
  case dotenv_value(dotenv, "AKKOMA_REFRESH_TOKEN") {
    option.Some(token) if token != "" -> {
      use client_id <- result.try(auth_input(dotenv, "AKKOMA_CLIENT_ID"))
      use client_secret <- result.try(auth_input(dotenv, "AKKOMA_CLIENT_SECRET"))
      use grant <- result.try(
        send_grant(refresh_grant_request(
          instance_from(dotenv),
          client_id,
          client_secret,
          token,
        )),
      )
      use Nil <- result.try(store_grant(env_path, dotenv, grant))
      Ok("Refreshed AKKOMA_TOKEN, " <> validity(grant, now) <> ".")
    }
    _ -> {
      use grant <- result.try(issue_with_password(dotenv))
      use Nil <- result.try(store_grant(env_path, dotenv, grant))
      Ok(
        "No AKKOMA_REFRESH_TOKEN was stored; issued a new AKKOMA_TOKEN, "
        <> validity(grant, now)
        <> ".",
      )
    }
  }
}

/// The shared tail of every grant success message.
fn validity(grant: TokenGrant, now: Int) -> String {
  let expires_at = grant.created_at + grant.expires_in
  let days = int.max({ expires_at - now } / 86_400, 0)
  "valid for another "
  <> int.to_string(days)
  <> " days, until "
  <> expires_at_date(expires_at)
}

/// Issue a fresh token through the password grant with the stored account
/// credentials and the registered app.
fn issue_with_password(dotenv: String) -> Result(TokenGrant, Error) {
  use client_id <- result.try(auth_input(dotenv, "AKKOMA_CLIENT_ID"))
  use client_secret <- result.try(auth_input(dotenv, "AKKOMA_CLIENT_SECRET"))
  use user <- result.try(auth_input(dotenv, "AKKOMA_USER"))
  use password <- result.try(auth_input(dotenv, "AKKOMA_PASSWORD"))
  send_grant(password_grant_request(
    instance_from(dotenv),
    client_id,
    client_secret,
    user,
    password,
  ))
}

/// One value the auth modes need from `.env`. An empty or missing key is
/// reported by name so the file can be fixed directly.
fn auth_input(dotenv: String, key: String) -> Result(String, Error) {
  case dotenv_value(dotenv, key) {
    option.Some(value) ->
      case string.trim(value) == "" {
        True -> Error(MissingAuthInput(key))
        False -> Ok(string.trim(value))
      }
    option.None -> Error(MissingAuthInput(key))
  }
}

/// Fold a grant into `.env`, writing the file only after the grant has
/// succeeded — a rejected grant never leaves a half-updated file.
fn store_grant(
  env_path: String,
  dotenv: String,
  grant: TokenGrant,
) -> Result(Nil, Error) {
  simplifile.write(env_path, apply_grant(dotenv, grant))
  |> result.map_error(fn(reason) { CouldNotWrite(env_path, reason) })
}

/// The password grant request: a fresh token from the account credentials.
/// The OAuth endpoint parses form bodies, so the fields are percent-encoded.
pub fn password_grant_request(
  instance: String,
  client_id: String,
  client_secret: String,
  user: String,
  password: String,
) -> PublishRequest {
  PublishRequest(
    method: http.Post,
    url: instance <> "/oauth/token",
    body: "grant_type=password"
      <> "&client_id="
      <> uri.percent_encode(client_id)
      <> "&client_secret="
      <> uri.percent_encode(client_secret)
      <> "&username="
      <> uri.percent_encode(user)
      <> "&password="
      <> uri.percent_encode(password)
      <> "&scope="
      <> uri.percent_encode(token_scope),
  )
}

/// The refresh grant request: a new token from the stored refresh token,
/// inheriting the previous token's scopes.
pub fn refresh_grant_request(
  instance: String,
  client_id: String,
  client_secret: String,
  refresh_token: String,
) -> PublishRequest {
  PublishRequest(
    method: http.Post,
    url: instance <> "/oauth/token",
    body: "grant_type=refresh_token"
      <> "&client_id="
      <> uri.percent_encode(client_id)
      <> "&client_secret="
      <> uri.percent_encode(client_secret)
      <> "&refresh_token="
      <> uri.percent_encode(refresh_token),
  )
}

/// Post a grant request. The OAuth endpoint authenticates the app by the
/// form fields, so no bearer header is sent.
fn send_grant(request_data: PublishRequest) -> Result(TokenGrant, Error) {
  use base <- result.try(
    request.to(request_data.url)
    |> result.map_error(fn(_) { InvalidRequestUrl(request_data.url) }),
  )
  let http_request =
    base
    |> request.set_method(request_data.method)
    |> request.set_body(request_data.body)
    |> request.set_header("content-type", "application/x-www-form-urlencoded")
    |> request.set_header("accept", "application/json")
  use response <- result.try(
    httpc.dispatch(httpc.configure() |> httpc.timeout(30_000), http_request)
    |> result.map_error(fn(error) { RequestFailed(describe_http_error(error)) }),
  )
  case response.status {
    200 -> grant_from_response(response.body)
    status -> Error(AkkomaRejected(status, response.body))
  }
}

/// Read a grant out of the token endpoint's response: the pair plus the
/// lifetime fields the expiry date is computed from.
pub fn grant_from_response(body: String) -> Result(TokenGrant, Error) {
  let decoder = {
    use access_token <- decode.field("access_token", decode.string)
    use refresh_token <- decode.field("refresh_token", decode.string)
    use expires_in <- decode.field("expires_in", decode.int)
    use created_at <- decode.field("created_at", decode.int)
    decode.success(TokenGrant(
      access_token,
      refresh_token,
      expires_in,
      created_at,
    ))
  }
  json.parse(body, decoder)
  |> result.map_error(fn(_) {
    InvalidAkkomaResponse("could not read the token grant")
  })
}

/// Fold a grant into the dotenv content: the pair and the computed expiry
/// replace their lines in place.
pub fn apply_grant(dotenv: String, grant: TokenGrant) -> String {
  dotenv
  |> set_dotenv_field("AKKOMA_TOKEN", grant.access_token)
  |> set_dotenv_field("AKKOMA_REFRESH_TOKEN", grant.refresh_token)
  |> set_dotenv_field(
    "AKKOMA_EXPIRES_AT",
    expires_at_date(grant.created_at + grant.expires_in),
  )
}

/// Render a unix date as UTC RFC 3339, the form `AKKOMA_EXPIRES_AT` keeps.
pub fn expires_at_date(seconds: Int) -> String {
  seconds
  |> timestamp.from_unix_seconds
  |> timestamp.to_rfc3339(calendar.utc_offset)
}

/// Replace one KEY=value line in dotenv content, or append the key when it
/// is absent — the dotenv sibling of the TOML line rewriter.
pub fn set_dotenv_field(content: String, key: String, value: String) -> String {
  let prefix = key <> "="
  let lines = string.split(content, "\n")
  let found = list.any(lines, fn(line) { string.starts_with(line, prefix) })
  let updated =
    list.map(lines, fn(line) {
      case string.starts_with(line, prefix) {
        True -> prefix <> value
        False -> line
      }
    })
  case found {
    True -> string.join(updated, "\n")
    False ->
      case content == "" || string.ends_with(content, "\n") {
        True -> content <> prefix <> value <> "\n"
        False -> content <> "\n" <> prefix <> value <> "\n"
      }
  }
}

/// Dates are normalized to the same UTC RFC 3339 shape, so lexical order is
/// chronological order.
fn most_recent(candidates: List(Candidate)) -> Result(Candidate, Nil) {
  case candidates {
    [] -> Error(Nil)
    [first, ..rest] ->
      Ok(
        list.fold(rest, first, fn(current, candidate) {
          case
            string.compare(
              candidate.metadata.last_updated_at,
              current.metadata.last_updated_at,
            )
          {
            order.Gt -> candidate
            order.Eq | order.Lt -> current
          }
        }),
      )
  }
}

fn write_akkoma_file(directory: String, content: String) -> Result(Nil, Error) {
  let output_path = directory <> "/akkoma.toml"
  simplifile.write(output_path, content)
  |> result.map_error(fn(reason) { CouldNotWrite(output_path, reason) })
}

/// Convert one English djot source into the contents of an `akkoma.toml`
/// file. The announcement is composed from the frontmatter, so no body
/// conversion happens — a status could never carry a post's full text.
/// The instance in force is recorded so publication always targets the
/// file's own destination.
pub fn source_to_toml(
  path: String,
  source: String,
  limits: Limits,
  instance: String,
) -> Result(String, Error) {
  use metadata <- result.try(parse_metadata(path, source))
  use announcement <- result.try(announcement_for(path, metadata, limits))
  Ok(render_toml(metadata, announcement, instance))
}

fn toml_for(
  candidate: Candidate,
  limits: Limits,
  instance: String,
) -> Result(String, Error) {
  use announcement <- result.try(announcement_for(
    candidate.source_path,
    candidate.metadata,
    limits,
  ))
  Ok(render_toml(candidate.metadata, announcement, instance))
}

/// Compose the announcement status from a post's metadata: the title in
/// strong text, the description, the read-more link to the English page,
/// and one hashtag per line.
pub fn compose_announcement(metadata: Metadata) -> String {
  let link = site.production_url <> "blog/en/" <> metadata.slug <> "/"
  let hashtags =
    metadata.tags
    |> list.map(fn(tag) { "#" <> sanitize_hashtag(tag) })
    |> list.filter(fn(tag) { string.length(tag) > 1 })
    |> list.unique
  let hashtag_block = case hashtags {
    [] -> ""
    _ -> "\n\n" <> string.join(hashtags, "\n")
  }
  "**"
  <> metadata.title
  <> "**\n\n"
  <> metadata.description
  <> "\n\nRead more: "
  <> link
  <> hashtag_block
}

/// A hashtag may carry only lowercase ASCII letters, digits, and
/// underscores; every other character is dropped, so `objective-c`
/// becomes `objectivec` and a tag that sanitizes to nothing disappears.
pub fn sanitize_hashtag(tag: String) -> String {
  string.lowercase(tag)
  |> string.to_graphemes
  |> list.filter(is_hashtag_char)
  |> string.concat
}

fn is_hashtag_char(char: String) -> Bool {
  case string.to_utf_codepoints(char) {
    [codepoint] -> is_hashtag_codepoint(string.utf_codepoint_to_int(codepoint))
    _ -> False
  }
}

fn is_hashtag_codepoint(codepoint: Int) -> Bool {
  { codepoint >= 48 && codepoint <= 57 }
  || { codepoint >= 97 && codepoint <= 122 }
  || codepoint == 95
}

/// Cut an over-limit status to exactly the limit, marking the cut with an
/// ellipsis counted inside the limit — the same idiom as Akkoma's own
/// truncate. `--strict` runs never reach this.
pub fn truncate_status(status: String, limit: Int) -> String {
  string.slice(status, 0, limit - 1) <> "…"
}

/// The composed announcement is capped at the instance limit in force: over
/// the limit it is truncated by default, and a strict run refuses it,
/// naming the post, the composed length, and the limit. Both Akkoma's and
/// this command's count are graphemes.
fn announcement_for(
  path: String,
  metadata: Metadata,
  limits: Limits,
) -> Result(String, Error) {
  let announcement = compose_announcement(metadata)
  case string.length(announcement) > limits.instance {
    True ->
      case limits.over_limit {
        Strict ->
          Error(AnnouncementTooLong(
            path,
            string.length(announcement),
            limits.instance,
          ))
        Truncate -> Ok(truncate_status(announcement, limits.instance))
      }
    False -> Ok(announcement)
  }
}

/// Render the export document. The request fields are flat so publication
/// can lift them straight into a request; the tracking fields describe
/// where the announcement came from and which remote status it maps to.
/// The instance in force rides along so the export owns its destination.
pub fn render_toml(
  metadata: Metadata,
  announcement: String,
  instance: String,
) -> String {
  let source_url = site.production_url <> "blog/en/" <> metadata.slug <> "/"

  "# Generated by `gleam run -m akkoma`; edit the djot source instead.\n"
  <> "status = \"\"\"\n"
  <> toml_multiline_string(announcement)
  <> "\"\"\"\n"
  <> "language = \"en\"\n"
  <> "visibility = \"public\"\n"
  <> "content_type = \"text/markdown\"\n"
  <> "instance = \""
  <> instance
  <> "\"\n"
  <> "last_updated_at = "
  <> toml_string(metadata.last_updated_at)
  <> "\n"
  <> "slug = "
  <> toml_string(metadata.slug)
  <> "\n"
  <> "source_url = "
  <> toml_string(source_url)
  <> "\n"
  <> "akkoma_status_id = \"\"\n"
}

/// Parse just the fields the export needs. The frontmatter syntax is the
/// same flat `key: value` form blogatto reads, so no YAML dependency is
/// needed here.
pub fn parse_metadata(path: String, source: String) -> Result(Metadata, Error) {
  use parts <- result.try(
    split_source(source)
    |> result.replace_error(MissingFrontmatter(path)),
  )
  let #(raw_frontmatter, _) = parts
  use fields <- result.try(parse_frontmatter(path, raw_frontmatter))
  use title <- result.try(required_field(fields, "title", path))
  use slug <- result.try(required_field(fields, "slug", path))
  use description <- result.try(required_field(fields, "description", path))
  use raw_date <- result.try(required_field(fields, "date", path))
  use last_updated_at <- result.try(
    normalize_date(raw_date)
    |> result.replace_error(InvalidDate(path, raw_date)),
  )
  let tags = case dict.get(fields, "tags") {
    Ok(raw) -> non_empty_tags(raw)
    Error(Nil) -> ["ninjas.cl"]
  }

  Ok(Metadata(
    title: title,
    slug: slug,
    description: description,
    last_updated_at: last_updated_at,
    tags: tags,
  ))
}

fn parse_frontmatter(
  path: String,
  raw: String,
) -> Result(Dict(String, String), Error) {
  let lines =
    raw
    |> string.split("\n")
    |> list.map(string.trim)
    |> list.filter(fn(line) { line != "" && !string.starts_with(line, "#") })
  list.try_fold(lines, dict.new(), fn(fields, line) {
    case parse_line(line) {
      Ok(#(key, value)) -> Ok(dict.insert(fields, key, value))
      Error(Nil) -> Error(MissingField(path, line))
    }
  })
}

fn parse_line(line: String) -> Result(#(String, String), Nil) {
  case string.split_once(line, ":") {
    Ok(#(key, value)) ->
      Ok(#(string.trim(key), strip_quotes(string.trim(value))))
    Error(Nil) -> Error(Nil)
  }
}

fn strip_quotes(value: String) -> String {
  case string.first(value), string.last(value) {
    Ok("\""), Ok("\"") ->
      value
      |> string.drop_start(1)
      |> string.drop_end(1)
      |> string.replace("\\\"", "\"")
    Ok("'"), Ok("'") -> value |> string.drop_start(1) |> string.drop_end(1)
    _, _ -> value
  }
}

fn split_source(source: String) -> Result(#(String, String), Nil) {
  case string.starts_with(source, "---\n") {
    False -> Error(Nil)
    True ->
      case string.split_once(string.drop_start(source, 4), "\n---\n") {
        Ok(parts) -> Ok(parts)
        Error(Nil) -> Error(Nil)
      }
  }
}

fn required_field(
  fields: Dict(String, String),
  name: String,
  path: String,
) -> Result(String, Error) {
  case dict.get(fields, name) {
    Ok(value) ->
      case value == "" {
        True -> Error(MissingField(path, name))
        False -> Ok(value)
      }
    Error(Nil) -> Error(MissingField(path, name))
  }
}

/// Blogatto stores dates in `YYYY-MM-DD HH:MM:SS +HH:MM` form and treats the
/// frontmatter `date` as the last update. The export records UTC RFC 3339,
/// so the offset is folded in before it is written out.
fn normalize_date(raw: String) -> Result(String, Nil) {
  use input <- result.try(rfc3339_input(raw))
  use parsed <- result.try(timestamp.parse_rfc3339(input))
  Ok(timestamp.to_rfc3339(parsed, calendar.utc_offset))
}

fn rfc3339_input(raw: String) -> Result(String, Nil) {
  case string.split_once(raw, " ") {
    Error(Nil) -> Error(Nil)
    Ok(#(date, time_and_zone)) ->
      case string.split_once(time_and_zone, " ") {
        Ok(#(time, offset)) -> Ok(date <> "T" <> time <> offset)
        Error(Nil) -> Ok(date <> "T" <> time_and_zone <> "+00:00")
      }
  }
}

fn non_empty_tags(raw: String) -> List(String) {
  let tags =
    raw
    |> string.split(",")
    |> list.map(string.trim)
    |> list.filter(fn(tag) { tag != "" })
  case list.is_empty(tags) {
    True -> ["ninjas.cl"]
    False -> tags
  }
}

fn toml_string(value: String) -> String {
  "\"" <> escape_basic(value) <> "\""
}

fn escape_basic(value: String) -> String {
  value
  |> string.to_graphemes
  |> list.map(fn(char) {
    case char {
      "\"" -> "\\\""
      "\\" -> "\\\\"
      "\n" -> "\\n"
      "\r" -> "\\r"
      "\t" -> "\\t"
      other -> other
    }
  })
  |> string.concat
}

/// Newlines stay literal inside a TOML multiline basic string. Quotes and
/// backslashes are escaped so a status can never close the string early or
/// turn a line ending into a continuation.
fn toml_multiline_string(value: String) -> String {
  value
  |> string.to_graphemes
  |> list.map(fn(char) {
    case char {
      "\"" -> "\\\""
      "\\" -> "\\\\"
      "\r" -> "\\r"
      other -> other
    }
  })
  |> string.concat
}
