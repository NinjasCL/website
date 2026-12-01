//// Print the draft to promote: the explicit slug argument, or the most
//// recently modified draft. The Taskfile's draft.publish script captures
//// the slug from stdout; errors are reported on stderr.

import gleam/io
import ninjas/drafts

pub fn main() {
  case drafts.command_line_arguments() |> drafts.promote_from_arguments {
    Ok(slug) -> io.println(slug)
    Error(error) -> io.println_error(drafts.describe_error(error))
  }
}
