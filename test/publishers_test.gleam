import gleam/list
import gleam/option
import ninjas/publishers

const with_tag = "---\ntitle: Prueba\ntags: gleam\npublisher: ninjas.cl, Qiita, DEV.TO, qiita\n---\n\npublisher: no es frontmatter\n"

const with_alias = "---\ntitle: Prueba\npublisher: ninjas.cl, ForeM\n---\n\nCuerpo\n"

const untagged = "---\ntitle: Prueba\ntags: gleam\n---\n\nCuerpo\n"

pub fn publisher_tag_defaults_to_the_site_test() {
  assert publishers.declared(untagged) == [publishers.self]
  assert publishers.declared("Sin frontmatter") == [publishers.self]
  assert publishers.declared("---\npublisher:   \n---\nCuerpo")
    == [
      publishers.self,
    ]
}

pub fn publisher_tag_splits_and_normalizes_values_test() {
  assert publishers.declared(with_tag)
    == [
      "ninjas.cl",
      "qiita",
      "dev.to",
    ]
}

pub fn publisher_tag_is_read_only_inside_frontmatter_test() {
  assert publishers.is_declared(with_tag, "qiita")
  assert publishers.is_declared(with_tag, "DEV.TO")
  assert publishers.is_declared(untagged, "qiita") == False
  assert publishers.is_declared("publisher: qiita", "qiita") == False
}

pub fn unknown_publishers_are_reported_test() {
  assert publishers.unknown(publishers.declared(with_tag)) == []
  assert publishers.unknown(["ninjas.cl", "qiita", "twitter"]) == ["twitter"]
  assert publishers.unknown(["ninjas.cl", "akkoma"]) == []
  assert publishers.unknown(["ninjas.cl", "forem"]) == []
}

pub fn forem_alias_authorizes_dev_to_test() {
  assert publishers.is_declared(with_alias, "dev.to")
  assert publishers.is_declared(with_alias, "FOREM")
  assert publishers.declared(with_alias) == ["ninjas.cl", "forem"]
}

pub fn dev_to_authorizes_the_forem_alias_test() {
  assert publishers.is_declared(with_tag, "forem")
}

pub fn forem_alias_resolves_to_the_dev_to_destination_test() {
  let assert option.Some(dev_to) = publishers.for_name("dev.to")
  let assert option.Some(alias) = publishers.for_name(" forem ")

  assert dev_to.aliases == ["forem"]
  assert alias.name == "dev.to"
  assert alias.config_file == "forem.toml"
  assert alias.source_file == "index-en.djot"
  assert alias.language == "en"
  assert alias.format == "markdown"
}

pub fn external_publishers_fix_language_and_format_test() {
  let assert option.Some(qiita) = publishers.for_name(" Qiita ")
  assert qiita.language == "ja"
  assert qiita.format == "markdown"
  assert qiita.config_file == "qiita.toml"
  assert qiita.source_file == "index-ja.djot"

  let assert option.Some(akkoma) = publishers.for_name(" Akkoma ")
  assert akkoma.language == "en"
  assert akkoma.format == "markdown"
  assert akkoma.config_file == "akkoma.toml"
  assert akkoma.source_file == "index-en.djot"

  list.each([publishers.dev_to, publishers.medium], fn(publisher) {
    assert publisher.language == "en"
    assert publisher.format == "markdown"
  })

  let assert option.Some(dev_to) = publishers.for_name(" DEV.TO ")
  assert dev_to.config_file == "forem.toml"
  assert dev_to.source_file == "index-en.djot"

  assert publishers.for_name(publishers.self) == option.None
  assert publishers.for_name("twitter") == option.None
}
