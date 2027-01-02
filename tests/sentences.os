# The Japanese sentences of language/phrasebook.os, each with what it is in
# English: what it means, without a doubt. tests/sentences.txt has them:
#
#   --- a title
#   a program that has the sentence in it
#   --
#   another one that means the same
#   =>
#   the program in English
#
# after the names that all of them use. The sentences that `osumium help` shows
# are tried too. Run by tests/language.mjs; prints the file as it would be now
# when it is given "write".

needs files.read "."

import "../language/check" as check
import "../language/languages" as languages
import "../language/phrasebook" as phrasebook
import "../language/rewrite" as rewrite

fn no_file(name) {
  return nil
}

# A program in English, without the lines of the names before it.
fn in_english(start, program) {
  result = rewrite.translate(start + program, "en", no_file, "")
  if result.mistake != nil {
    return "MISTAKE: " + result.mistake.message
  }
  lines = split_lines(result.text)
  return join(lines[len(split_lines(start)) + 1..len(lines)], "\n")
}

parts = split(read_text("tests/sentences.txt"), "--- ")
start = parts[1]
shown = [start]
tried = 0
for part in parts[2..len(parts)] {
  at = index_of(part, "\n")
  halves = split(part[at + 1..len(part)], "\n=>\n")
  programs = split(halves[1], "\n--\n")
  want = trim(halves[2])
  got = in_english(start, programs[1])
  push(shown, part[1..at] + halves[1] + "\n=>\n" + got + "\n\n")
  if "write" in args() {
    continue
  }
  for program in programs {
    tried += 1
    got = in_english(start, program)
    if got != want {
      print("FAIL " + part[1..at] + program + "\nis\n" + got + "\nand not\n" + want)
    }
  }
}
if "write" in args() {
  print(trim(join(shown, "--- ")))
  exit(0)
}

# What these are in the sentences for the help.
let NAMES = "点数 = [72, 45]
明細 = [\{費目: 「食費」, 金額: 300円\}]
一覧 = [「みかん」, 「りんご」, 「なし」]
文章 = 「今日は雨、明日も雨」
番号 = 「A/29」
長さ = 3.14159
代金 = 1234円
金額 = 100円
値段 = \{りんご: 120円\}
設定 = \{色: 「緑」\}
支出 = 明細を費目ごとに分け、金額を合計する
年齢 = 20
会員 = はい
残り = 3
合計 = 267
"
# Sentences that are only right in a place of their own.
let AROUND = {
  break: ["次を3回繰り返す \{\n", "\n\}"], continue: ["次を3回繰り返す \{\n", "\n\}"],
  return: ["関数 f() \{\n", "\n\}"]
}
# 明細の件数 is 明細.件数, which is a column when the list has one. Nobody can
# tell before the program runs, so `len` is not looked for.
# One number in place of a list, for these.
let ONE = ["str", "if", "match", "mod"]
for name, sentences in phrasebook.SHOWN {
  for sentence in sentences {
    tried += 1
    around = get(AROUND, name, ["", ""])
    inside = "1"
    if name == "match" {
      inside = "\n80以上なら「優」\nそれ以外なら「不可」\n"
    }
    names = NAMES
    if name in ONE {
      names = names + "点数 = 72\n"
    }
    program = around[1] + replace(sentence, "…", inside) + around[2]
    got = in_english(names, program)
    found = check.look_at(names + program, "en", "en")
    if found.mistake != nil {
      print("FAIL the help for " + name + ": " + sentence + "\n" + found.mistake.message)
    } else if has(languages.ABOUT, name) and not contains(got, name + "(") and not contains(got, name + " ") and
        name != "len" {
      print("FAIL the help for " + name + ": " + sentence + "\nis\n" + got)
    }
  }
}
print("{tried} sentences checked")
