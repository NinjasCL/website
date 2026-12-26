//// Scaffolding shared by the publisher commands: Qiita, Akkoma, and Forem.
////
//// Each command keeps its own error type and request shapes; this module only
//// carries the parts that would otherwise be copied verbatim — frontmatter
//// parsing, dotenv lookup, date normalization, TOML rendering and rewriting,
//// the djot-to-Markdown conversion, and latest-post selection.

import gleam/dict.{type Dict}
import gleam/list
import gleam/option.{type Option}
import gleam/order
import gleam/result
import gleam/string
import gleam/time/calendar
import gleam/time/timestamp
import site
import tom

/// Why a source's frontmatter could not be read into fields. Each command maps
/// these onto its own error variants so its messages stay command-specific.
pub type MetadataError {
  NoFrontmatter
  InvalidFrontmatterLine(line: String)
  MissingField(field: String)
  InvalidDate(raw: String)
}

// ---------------------------------------------------------------------------
// Frontmatter
// ---------------------------------------------------------------------------

/// Split a djot source into its frontmatter block and body. The block must
/// open with `---` on the first line and close with a `---` line.
pub fn split_source(source: String) -> Result(#(String, String), Nil) {
  case string.starts_with(source, "---\n") {
    False -> Error(Nil)
    True ->
      case string.split_once(string.drop_start(source, 4), "\n---\n") {
        Ok(parts) -> Ok(parts)
        Error(Nil) -> Error(Nil)
      }
  }
}

/// The body of a djot source, with the frontmatter removed when present.
pub fn body(source: String) -> String {
  case split_source(source) {
    Ok(#(_, content)) -> string.trim(content)
    Error(Nil) -> string.trim(source)
  }
}

/// Read the frontmatter of a source into flat `key: value` fields. The
/// syntax is the same form blogatto reads, so no YAML dependency is needed.
pub fn frontmatter_fields(
  source: String,
) -> Result(Dict(String, String), MetadataError) {
  use parts <- result.try(
    split_source(source) |> result.replace_error(NoFrontmatter),
  )
  let #(raw, _) = parts
  let lines =
    raw
    |> string.split("\n")
    |> list.map(string.trim)
    |> list.filter(fn(line) { line != "" && !string.starts_with(line, "#") })
  list.try_fold(lines, dict.new(), fn(fields, line) {
    case parse_line(line) {
      Ok(#(key, value)) -> Ok(dict.insert(fields, key, value))
      Error(Nil) -> Error(InvalidFrontmatterLine(line))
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

/// A required frontmatter field; an empty value is missing too.
pub fn require_field(
  fields: Dict(String, String),
  name: String,
) -> Result(String, MetadataError) {
  case dict.get(fields, name) {
    Ok(value) ->
      case value == "" {
        True -> Error(MissingField(name))
        False -> Ok(value)
      }
    Error(Nil) -> Error(MissingField(name))
  }
}

/// Strip one pair of matching single or double quotes, unescaping the inner
/// double quotes when the value used the double-quoted form.
pub fn strip_quotes(value: String) -> String {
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

/// Split a comma-separated tag list, dropping blanks and defaulting to the
/// site's own tag when nothing remains.
pub fn non_empty_tags(raw: String) -> List(String) {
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

/// Blogatto stores dates in `YYYY-MM-DD HH:MM:SS +HH:MM` form and treats the
/// frontmatter `date` as the last update. The exports record UTC RFC 3339, so
/// the offset is folded in before it is written out.
pub fn normalize_date(raw: String) -> Result(String, Nil) {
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

// ---------------------------------------------------------------------------
// Dotenv
// ---------------------------------------------------------------------------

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

/// Resolve a credential from `.env` first, falling back to the process
/// environment. A blank `.env` value is ignored so an exported value can
/// still be used.
pub fn token_from_sources(
  dotenv: String,
  environment_token: String,
  key: String,
) -> Option(String) {
  let file_token = case dotenv_value(dotenv, key) {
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
    option.Some(token) -> option.Some(token)
    option.None ->
      case string.trim(environment_token) == "" {
        True -> option.None
        False -> option.Some(string.trim(environment_token))
      }
  }
}

// ---------------------------------------------------------------------------
// TOML
// ---------------------------------------------------------------------------

pub fn toml_string(value: String) -> String {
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
/// backslashes are escaped so a body can never close the string early or
/// turn a line ending into a continuation.
pub fn toml_multiline_string(value: String) -> String {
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

pub fn describe_toml_parse_error(error: tom.ParseError) -> String {
  case error {
    tom.Unexpected(got, expected) ->
      "unexpected " <> got <> "; expected " <> expected
    tom.KeyAlreadyInUse(key) -> "duplicate key " <> string.join(key, ".")
  }
}

pub fn describe_toml_get_error(error: tom.GetError) -> String {
  case error {
    tom.NotFound(key) -> "missing " <> string.join(key, ".")
    tom.WrongType(key, expected, got) ->
      string.join(key, ".") <> " should be " <> expected <> " but was " <> got
  }
}

pub fn describe_toml_value(value: tom.Toml) -> String {
  case value {
    tom.Int(_) -> "an integer"
    tom.Float(_) -> "a float"
    tom.Infinity(_) -> "an infinity"
    tom.Nan(_) -> "a NaN"
    tom.Bool(_) -> "a boolean"
    tom.String(_) -> "a string"
    tom.Date(_) -> "a date"
    tom.Time(_) -> "a time"
    tom.DateTime(..) -> "a date-time"
    tom.Array(_) -> "an array"
    tom.ArrayOfTables(_) -> "an array of tables"
    tom.Table(_) -> "a table"
    tom.InlineTable(_) -> "an inline table"
  }
}

pub fn required_toml_string(
  document: Dict(String, tom.Toml),
  key: String,
  label: String,
) -> Result(String, String) {
  case tom.get_string(document, [key]) {
    Ok(value) -> Ok(value)
    Error(error) -> Error(label <> ": " <> describe_toml_get_error(error))
  }
}

pub fn optional_toml_string(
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

pub fn optional_toml_bool(
  document: Dict(String, tom.Toml),
  key: String,
  default: Bool,
) -> Result(Bool, String) {
  case tom.get_bool(document, [key]) {
    Ok(value) -> Ok(value)
    Error(tom.NotFound(_)) -> Ok(default)
    Error(error) -> Error(key <> ": " <> describe_toml_get_error(error))
  }
}

/// Replace one `key = "value"` line in TOML content, or append the key when it
/// is absent.
pub fn set_toml_string_field(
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

/// Replace a multiline basic string field (`key = """ ... """`) in place, or
/// fall back to the single-line rewriter when the field is absent or
/// single-line. `toml_multiline_string` escapes every `"` in the value, so the
/// first unescaped `"""` after the opener is always the terminator.
pub fn set_toml_multiline_field(
  content: String,
  key: String,
  value: String,
) -> String {
  let opener = key <> " = \"\"\""
  let terminator = "\"\"\""
  case string.split_once(content, opener) {
    Error(Nil) -> set_toml_string_field(content, key, value)
    Ok(#(before, rest)) ->
      case string.split_once(rest, terminator) {
        Ok(#(_, after)) ->
          before
          <> opener
          <> "\n"
          <> toml_multiline_string(value)
          <> "\n"
          <> terminator
          <> after
        Error(Nil) -> set_toml_string_field(content, key, value)
      }
  }
}

// ---------------------------------------------------------------------------
// Selection
// ---------------------------------------------------------------------------

/// The candidate with the newest normalized date. Dates share one UTC RFC
/// 3339 shape, so lexical order is chronological order.
pub fn most_recent(
  candidates: List(a),
  date: fn(a) -> String,
) -> Result(a, Nil) {
  case candidates {
    [] -> Error(Nil)
    [first, ..rest] ->
      Ok(
        list.fold(rest, first, fn(current, candidate) {
          case string.compare(date(candidate), date(current)) {
            order.Gt -> candidate
            order.Eq | order.Lt -> current
          }
        }),
      )
  }
}

// ---------------------------------------------------------------------------
// Djot to Markdown
// ---------------------------------------------------------------------------

/// Internal record for a matched emphasis or strong delimiter pair.
type DelimiterMatch {
  DelimiterMatch(
    position: Int,
    delimiter: String,
    before: String,
    inner: String,
    after: String,
  )
}

/// Convert djot's inline and fence syntax to the Markdown the publishers
/// accept. Fenced code is kept byte-for-byte apart from the info string, where
/// djot attributes such as `{summary="..."}` are dropped because the targets
/// have no equivalent toggle.
pub fn djot_to_markdown(body: String) -> String {
  body
  |> string.split("\n")
  |> convert_lines(False, [])
  |> list.reverse
  |> string.join("\n")
}

fn convert_lines(
  lines: List(String),
  in_code_block: Bool,
  acc: List(String),
) -> List(String) {
  case lines {
    [] -> acc
    [line, ..rest] ->
      case is_fence(line) {
        True ->
          case in_code_block {
            True -> convert_lines(rest, False, [line, ..acc])
            False -> convert_lines(rest, True, [normalize_fence(line), ..acc])
          }
        False ->
          case in_code_block {
            True -> convert_lines(rest, True, [line, ..acc])
            False ->
              convert_lines(rest, False, [djot_to_markdown_line(line), ..acc])
          }
      }
  }
}

fn is_fence(line: String) -> Bool {
  string.starts_with(line, "```") || string.starts_with(line, "~~~")
}

/// The fence marker a line opens with.
fn fence_marker(line: String) -> String {
  case string.starts_with(line, "```") {
    True -> "```"
    False -> "~~~"
  }
}

/// A fence's info string, without its marker.
fn fence_info(line: String) -> String {
  line
  |> string.drop_start(string.length(fence_marker(line)))
  |> string.trim
}

/// A fence's info string split into words, without blanks.
fn fence_words(line: String) -> List(String) {
  fence_info(line)
  |> string.split(" ")
  |> list.filter(fn(word) { word != "" })
}

fn normalize_fence(line: String) -> String {
  let marker = fence_marker(line)
  case fence_words(line) {
    [language, ..] -> marker <> language
    [] -> marker
  }
}

fn djot_to_markdown_line(line: String) -> String {
  convert_delimiters(line)
}

// ---------------------------------------------------------------------------
// Forem conversion
// ---------------------------------------------------------------------------

/// Convert djot's inline and fence syntax to the Markdown Forem accepts:
/// the shared inline rules, plus Forem-only handling of the site's embed
/// fences and djot attribute blocks.
///
/// dev.to documents `{% embed URL %}` as its universal embed: GitHub and
/// YouTube render natively, and any other reachable URL renders an
/// OpenGraph card from the target page's metadata, so all four of the
/// site's embed fences map onto it. djot attribute blocks such as
/// `{.post-figure}` and the `{.post-figure-caption}` marker are dropped
/// because Forem prints braces verbatim; the image and the caption text
/// stay.
pub fn djot_to_forem_markdown(body: String) -> String {
  body
  |> string.split("\n")
  |> convert_forem_lines(Outside, [])
  |> list.reverse
  |> string.join("\n")
}

/// Where the Forem walker stands: outside any fence, inside a fenced code
/// block that passes through verbatim, or inside an embed fence collecting
/// the content that becomes a liquid tag.
type ForemBlock {
  Outside
  InCode
  InEmbed(tag: String, content: List(String))
}

fn convert_forem_lines(
  lines: List(String),
  block: ForemBlock,
  acc: List(String),
) -> List(String) {
  case lines {
    [] -> acc
    [line, ..rest] ->
      case block {
        Outside ->
          case is_fence(line) {
            True ->
              case forem_embed_tag(line) {
                Ok(tag) -> convert_forem_lines(rest, InEmbed(tag, []), acc)
                Error(Nil) ->
                  convert_forem_lines(rest, InCode, [
                    normalize_fence(line),
                    ..acc
                  ])
              }
            False ->
              case is_attribute_block(line) {
                True -> convert_forem_lines(rest, Outside, acc)
                False ->
                  convert_forem_lines(rest, Outside, [
                    djot_to_markdown_line(strip_trailing_attributes(line)),
                    ..acc
                  ])
              }
          }
        InCode ->
          case is_fence(line) {
            True -> convert_forem_lines(rest, Outside, [line, ..acc])
            False -> convert_forem_lines(rest, InCode, [line, ..acc])
          }
        InEmbed(tag, content) ->
          case is_fence(line) {
            True ->
              case liquid_tag(tag, content) {
                Ok(rendered) ->
                  convert_forem_lines(rest, Outside, [rendered, ..acc])
                Error(Nil) -> convert_forem_lines(rest, Outside, acc)
              }
            False ->
              convert_forem_lines(rest, InEmbed(tag, [line, ..content]), acc)
          }
      }
  }
}

/// The fence tags the site renders as embed cards rather than code: their
/// block carries a card target, so the Forem conversion renders it as a
/// liquid tag instead of a fenced block.
fn forem_embed_tag(line: String) -> Result(String, Nil) {
  case fence_words(line) {
    [tag, ..] ->
      case tag {
        "github" | "youtube" | "ninjas" | "embed" -> Ok(tag)
        _ -> Error(Nil)
      }
    [] -> Error(Nil)
  }
}

/// One collected embed fence rendered as its liquid tag. The first content
/// line carries the pipe-separated card fields; only the first field — the
/// target — survives, because the embed renders the rest from the linked
/// page itself. A fence without a target renders nothing at all.
fn liquid_tag(tag: String, content: List(String)) -> Result(String, Nil) {
  case first_target(list.reverse(content)) {
    Ok(target) ->
      case tag {
        "github" -> github_tag(target)
        "youtube" -> youtube_tag(target)
        "embed" -> url_tag(target)
        "ninjas" -> ninjas_tag(target)
        _ -> Error(Nil)
      }
    Error(Nil) -> Error(Nil)
  }
}

/// The first field of the first non-empty content line: the target the
/// liquid tag embeds.
fn first_target(content: List(String)) -> Result(String, Nil) {
  case
    content
    |> list.map(string.trim)
    |> list.filter(fn(line) { line != "" })
  {
    [] -> Error(Nil)
    [line, ..] ->
      case string.split(line, "|") {
        [] -> Error(Nil)
        [field, ..] ->
          case string.trim(field) {
            "" -> Error(Nil)
            target -> Ok(target)
          }
      }
  }
}

/// GitHub's embed takes the repository, so a deeper path such as
/// `owner/repo/tree/branch` is trimmed back to `owner/repo`.
fn github_tag(target: String) -> Result(String, Nil) {
  case string.split(target, "/") {
    [owner, repo, ..] if owner != "" && repo != "" ->
      Ok("{% embed https://github.com/" <> owner <> "/" <> repo <> " %}")
    _ -> Error(Nil)
  }
}

/// A YouTube fence carries a bare video id or a full URL; dev.to's embed
/// wants the complete URL, and its documented form is the watch link.
fn youtube_tag(target: String) -> Result(String, Nil) {
  case string.starts_with(target, "http") {
    True -> Ok("{% embed " <> target <> " %}")
    False -> Ok("{% embed https://www.youtube.com/watch?v=" <> target <> " %}")
  }
}

/// An embed fence for an external website: the URL passes through and
/// dev.to renders the card from the target's own metadata.
fn url_tag(target: String) -> Result(String, Nil) {
  Ok("{% embed " <> target <> " %}")
}

/// The site's own embed card links a ninjas.cl post; on Forem the same URL
/// renders an OpenGraph card from the post page's metadata, so the English
/// page is the embed target.
fn ninjas_tag(target: String) -> Result(String, Nil) {
  Ok("{% embed " <> site.production_url <> "blog/en/" <> target <> "/ %}")
}

/// A standalone djot attribute block, such as the caption marker
/// `{.post-figure-caption}`: the site attaches the class to the block it
/// decorates, while Forem prints braces verbatim, so the whole line is
/// dropped and the block stays.
fn is_attribute_block(line: String) -> Bool {
  is_attribute_text(string.trim(line))
}

/// djot attribute syntax: `{.class}` or `{#id}`. Recognizing only
/// attribute-shaped braces keeps prose and the braces inside fenced code
/// untouched.
fn is_attribute_text(text: String) -> Bool {
  case string.starts_with(text, "{.") || string.starts_with(text, "{#") {
    True -> string.ends_with(text, "}")
    False -> False
  }
}

/// A trailing djot attribute block — the `{.post-figure}` that follows an
/// image's closing parenthesis — is dropped, keeping the image itself.
/// Only an attribute-shaped block that ends the line directly after a `)`
/// qualifies.
fn strip_trailing_attributes(line: String) -> String {
  case split_last_brace(string.split(string.trim_end(line), "{")) {
    Ok(#(before, tail)) ->
      case is_attribute_text("{" <> tail) && string.ends_with(before, ")") {
        True -> before
        False -> line
      }
    Error(Nil) -> line
  }
}

/// The text before the final `{` and the part after it, so a trailing
/// attribute block can be examined whole.
fn split_last_brace(parts: List(String)) -> Result(#(String, String), Nil) {
  case parts {
    [before, tail] -> Ok(#(before, tail))
    [head, ..rest] ->
      case split_last_brace(rest) {
        Ok(#(before, tail)) -> Ok(#(head <> "{" <> before, tail))
        Error(Nil) -> Error(Nil)
      }
    [] -> Error(Nil)
  }
}

/// Djot writes strong as `*text*` and emphasis as `_text_`; Markdown swaps
/// those spellings. Only pairs outside code spans are converted, and an
/// opener never starts in the middle of an ASCII identifier, which leaves
/// snake_case names and arithmetic alone.
fn convert_delimiters(text: String) -> String {
  let star = find_delimiter(text, "*")
  let underscore = find_delimiter(text, "_")
  let chosen = case star, underscore {
    Ok(star_match), Ok(underscore_match) ->
      case star_match.position <= underscore_match.position {
        True -> Ok(star_match)
        False -> Ok(underscore_match)
      }
    Ok(match), Error(Nil) -> Ok(match)
    Error(Nil), Ok(match) -> Ok(match)
    Error(Nil), Error(Nil) -> Error(Nil)
  }

  case chosen {
    Ok(match) -> {
      let marker = case match.delimiter {
        "*" -> "**"
        "_" -> "*"
        other -> other
      }
      match.before
      <> marker
      <> convert_delimiters(match.inner)
      <> marker
      <> convert_delimiters(match.after)
    }
    Error(Nil) -> text
  }
}

fn find_delimiter(
  text: String,
  delimiter: String,
) -> Result(DelimiterMatch, Nil) {
  find_opener(string.to_graphemes(text), [], delimiter)
}

fn find_opener(
  chars: List(String),
  before: List(String),
  delimiter: String,
) -> Result(DelimiterMatch, Nil) {
  case chars {
    [] -> Error(Nil)
    ["`", ..] -> {
      let #(span, rest) = skip_code_span(chars)
      find_opener(rest, [span, ..before], delimiter)
    }
    [char, ..rest] if char == delimiter -> {
      let #(run, remaining) = take_run(char, chars)
      case string.length(run) {
        1 ->
          case is_opener(before, rest, delimiter) {
            True ->
              case find_closer(rest, [], delimiter) {
                Ok(#(inner, after)) ->
                  Ok(DelimiterMatch(
                    position: string.length(string.concat(list.reverse(before))),
                    delimiter: delimiter,
                    before: string.concat(list.reverse(before)),
                    inner: string.concat(inner),
                    after: string.concat(after),
                  ))
                Error(Nil) -> find_opener(rest, [char, ..before], delimiter)
              }
            False -> find_opener(rest, [char, ..before], delimiter)
          }
        _ -> find_opener(remaining, [run, ..before], delimiter)
      }
    }
    [char, ..rest] -> find_opener(rest, [char, ..before], delimiter)
  }
}

fn find_closer(
  chars: List(String),
  inner: List(String),
  delimiter: String,
) -> Result(#(List(String), List(String)), Nil) {
  case chars {
    [] -> Error(Nil)
    ["`", ..] -> {
      let #(span, rest) = skip_code_span(chars)
      find_closer(rest, [span, ..inner], delimiter)
    }
    [char, ..rest] if char == delimiter -> {
      let #(run, remaining) = take_run(char, chars)
      case string.length(run) {
        1 ->
          case is_closer(inner, rest, delimiter) {
            True -> Ok(#(list.reverse(inner), rest))
            False -> find_closer(rest, [char, ..inner], delimiter)
          }
        _ -> find_closer(remaining, [run, ..inner], delimiter)
      }
    }
    [char, ..rest] -> find_closer(rest, [char, ..inner], delimiter)
  }
}

/// Runs of more than one delimiter are left alone: a line that already uses
/// Markdown's `**strong**` must not be converted a second time.
fn take_run(char: String, chars: List(String)) -> #(String, List(String)) {
  case chars {
    [next, ..rest] if next == char -> {
      let #(run, remaining) = take_run(char, rest)
      #(next <> run, remaining)
    }
    [] -> #("", chars)
    [_, ..] -> #("", chars)
  }
}

fn is_opener(
  before: List(String),
  rest: List(String),
  delimiter: String,
) -> Bool {
  // ASCII identifiers and URLs may hold `_` without marking emphasis, but
  // Japanese prose often puts a delimiter right after a letter. Only ASCII
  // word characters block an opener; CJK letters and punctuation do not.
  let previous_ok = case last_char(before) {
    Ok(char) -> !is_ascii_word_char(char)
    Error(Nil) -> True
  }
  let next_ok = case rest {
    [char, ..] -> !is_whitespace(char) && char != delimiter
    [] -> False
  }
  previous_ok && next_ok
}

fn is_closer(
  inner: List(String),
  rest: List(String),
  delimiter: String,
) -> Bool {
  let previous_ok = case last_char(inner) {
    Ok(char) -> !is_whitespace(char) && char != delimiter
    Error(Nil) -> False
  }
  let next_ok = case rest {
    [char, ..] -> char != delimiter
    [] -> True
  }
  previous_ok && next_ok
}

/// Chunks are accumulated in reverse, so the most recent text is the head.
fn last_char(chunks: List(String)) -> Result(String, Nil) {
  case chunks {
    [] -> Error(Nil)
    [chunk, ..] -> string.last(chunk)
  }
}

fn is_whitespace(char: String) -> Bool {
  string.trim(char) == ""
}

fn is_ascii_word_char(char: String) -> Bool {
  case string.to_utf_codepoints(char) {
    [codepoint] ->
      is_ascii_word_codepoint(string.utf_codepoint_to_int(codepoint))
    _ -> False
  }
}

fn is_ascii_word_codepoint(codepoint: Int) -> Bool {
  { codepoint >= 48 && codepoint <= 57 }
  || { codepoint >= 65 && codepoint <= 90 }
  || { codepoint >= 97 && codepoint <= 122 }
}

fn skip_code_span(chars: List(String)) -> #(String, List(String)) {
  let #(ticks, after_opening) = take_ticks(chars)
  do_skip_code_span(after_opening, ticks, ticks)
}

fn take_ticks(chars: List(String)) -> #(String, List(String)) {
  case chars {
    ["`", ..rest] -> {
      let #(ticks, remaining) = take_ticks(rest)
      #("`" <> ticks, remaining)
    }
    _ -> #("", chars)
  }
}

fn do_skip_code_span(
  chars: List(String),
  ticks: String,
  acc: String,
) -> #(String, List(String)) {
  case chars {
    [] -> #(acc <> ticks, [])
    ["`", ..] -> {
      let #(candidate, remaining) = take_ticks(chars)
      case candidate == ticks {
        True -> #(acc <> candidate, remaining)
        False -> do_skip_code_span(remaining, ticks, acc <> candidate)
      }
    }
    [char, ..rest] -> do_skip_code_span(rest, ticks, acc <> char)
  }
}

/// Publishers cannot resolve site-root asset paths, so make them absolute
/// using the production URL. Markdown destinations are the only place the site
/// emits such paths.
pub fn absolutize_local_paths(markdown: String) -> String {
  string.replace(markdown, "](/", "](" <> site.production_url)
}
