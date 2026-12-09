//// The `publisher` frontmatter tag: where a post is allowed to be published.
////
//// A post with no tag — or with only `ninjas.cl` — is site-only. Every other
//// destination has to be named in the tag, which is what authorizes the
//// publishing commands to generate its config file. Each destination also
//// fixes the language and body format of that config: Qiita is always
//// Japanese Markdown, Akkoma is always an English Markdown announcement,
//// while dev.to and Medium are English Markdown.

import gleam/list
import gleam/option.{type Option}
import gleam/string

/// The site itself. It needs no config file: blogatto already renders it.
pub const self = "ninjas.cl"

/// A publishing destination and the rules for its generated config file.
pub type Publisher {
  Publisher(
    name: String,
    aliases: List(String),
    language: String,
    format: String,
    config_file: String,
    source_file: String,
  )
}

pub const qiita = Publisher(
  name: "qiita",
  aliases: [],
  language: "ja",
  format: "markdown",
  config_file: "qiita.toml",
  source_file: "index-ja.djot",
)

/// The owner's ActivityPub account on an Akkoma instance. Its config is an
/// announcement status rather than the post body, because the instance caps
/// statuses far below a post's length.
pub const akkoma = Publisher(
  name: "akkoma",
  aliases: [],
  language: "en",
  format: "markdown",
  config_file: "akkoma.toml",
  source_file: "index-en.djot",
)

pub const dev_to = Publisher(
  name: "dev.to",
  aliases: ["forem"],
  language: "en",
  format: "markdown",
  config_file: "forem.toml",
  source_file: "index-en.djot",
)

pub const medium = Publisher(
  name: "medium",
  aliases: [],
  language: "en",
  format: "markdown",
  config_file: "medium.toml",
  source_file: "index-en.djot",
)

/// Destinations that need a separate config file.
pub const external = [qiita, akkoma, dev_to, medium]

/// Every value the tag accepts, including the site itself and every alias.
pub const known = [self, "qiita", "akkoma", "dev.to", "forem", "medium"]

/// Look up a destination by its tag value or an alias, ignoring case and
/// surrounding whitespace. `ninjas.cl` has no config file and so is not a
/// publisher here.
pub fn for_name(name: String) -> Option(Publisher) {
  let wanted = normalize(name)
  list.find(external, fn(publisher) {
    publisher.name == wanted || list.contains(publisher.aliases, wanted)
  })
  |> option.from_result
}

/// Read the tag from a djot source. An absent or empty tag means the post is
/// site-only, so callers never have to special-case older posts.
pub fn declared(source: String) -> List(String) {
  case frontmatter(source) {
    Error(Nil) -> [self]
    Ok(raw) ->
      case value(raw, "publisher") {
        option.None -> [self]
        option.Some(raw_names) ->
          case parse_names(raw_names) {
            [] -> [self]
            names -> names
          }
      }
  }
}

/// Whether a source authorizes one destination. A post may name either the
/// canonical name or an alias, so both sides are resolved before comparing.
pub fn is_declared(source: String, name: String) -> Bool {
  let wanted = canonical_name(name)
  list.any(declared(source), fn(entry) { canonical_name(entry) == wanted })
}

fn canonical_name(name: String) -> String {
  let wanted = normalize(name)
  case for_name(wanted) {
    option.Some(publisher) -> publisher.name
    option.None -> wanted
  }
}

fn normalize(name: String) -> String {
  string.lowercase(string.trim(name))
}

/// Tag values this site has no config file for. A non-empty result means a
/// post promises a destination the build cannot satisfy yet.
pub fn unknown(names: List(String)) -> List(String) {
  list.filter(names, fn(name) { !list.contains(known, name) })
}

fn frontmatter(source: String) -> Result(String, Nil) {
  case string.starts_with(source, "---\n") {
    False -> Error(Nil)
    True ->
      case string.split_once(string.drop_start(source, 4), "\n---\n") {
        Ok(#(raw, _)) -> Ok(raw)
        Error(Nil) -> Error(Nil)
      }
  }
}

fn value(raw: String, key: String) -> Option(String) {
  list.find_map(string.split(raw, "\n"), fn(line) {
    let line = string.trim(line)
    case line == "" || string.starts_with(line, "#") {
      True -> Error(Nil)
      False ->
        case string.split_once(line, ":") {
          Ok(#(name, content)) ->
            case string.trim(name) == key {
              True -> Ok(strip_quotes(string.trim(content)))
              False -> Error(Nil)
            }
          Error(Nil) -> Error(Nil)
        }
    }
  })
  |> option.from_result
}

fn parse_names(raw: String) -> List(String) {
  raw
  |> string.split(",")
  |> list.map(normalize)
  |> list.filter(fn(name) { name != "" })
  |> unique([])
}

fn unique(names: List(String), seen: List(String)) -> List(String) {
  case names {
    [] -> []
    [name, ..rest] ->
      case list.contains(seen, name) {
        True -> unique(rest, seen)
        False -> [name, ..unique(rest, [name, ..seen])]
      }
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
