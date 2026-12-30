# Puts the text that teaches an AI Osumium (see teaching.os) into docs/ai.ja.md
# and docs/ai.en.md, between the lines with four backticks. In the folder of
# the project:
#   osumium --allow language/make_ai.os

import "teaching"

needs files.read "./docs"
needs files.write "./docs"

let START = "````text\n"
let END = "\n````\n"

for language in ["ja", "en"] {
  path = "docs/ai." + language + ".md"
  page = read_text(path)
  first = index_of(page, START) + len(START)
  write_text(path, page[1..first - 1] + trim(teaching.text(language)) + END)
  print("wrote", path)
}
