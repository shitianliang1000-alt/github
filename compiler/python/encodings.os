# The encodings that need a table, such as Shift_JIS and Windows-1252. Their
# tables stand in runtime/encodings; a script gets those whose names it
# writes, and all of them when the name comes from outside (from the command
# line, a file or the keyboard).

import "../gen"
import "data"

# The files in runtime/encodings with the encodings in them: first the name
# that Python gives an encoding, then its other names, with nothing but small
# letters and digits. Words and numbers alone that are names as well
# ("korean", "437") are not here.
let FILES = ({
  japanese: [
    "shift_jis shiftjis sjis",
    "cp932 ms932 mskanji windows31j",
    "euc_jp eucjp ujis"
  ],
  chinese: [
    "gb2312 csiso58gb231280 eucgb2312cn gb23121980 gb231280 isoir58",
    "gbk cp936 ms936",
    "gb18030 gb180302000"
  ],
  traditional: [
    "big5 big5tw csbig5",
    "cp950 ms950"
  ],
  korean: [
    "euc_kr euckr ksc5601 ksc56011987 ksx1001",
    "cp949 ms949 uhc"
  ],
  one_byte: [
    "cp1250 windows1250",
    "cp1251 windows1251",
    "cp1252 windows1252",
    "cp1253 windows1253",
    "cp1254 windows1254",
    "cp1255 windows1255",
    "cp1256 windows1256",
    "cp1257 windows1257",
    "cp1258 windows1258",
    "iso8859_2 csisolatin2 iso88592 iso885921987 isoir101 latin2",
    "iso8859_3 csisolatin3 iso88593 iso885931988 isoir109 latin3",
    "iso8859_4 csisolatin4 iso88594 iso885941988 isoir110 latin4",
    "iso8859_5 iso88595 iso885951988 isoir144",
    "iso8859_6 asmo708 ecma114 iso88596 iso885961987 isoir127",
    "iso8859_7 ecma118 elot928 greek8 iso88597 iso885971987 isoir126",
    "iso8859_8 iso88598 iso885981988 isoir138",
    "iso8859_9 csisolatin5 iso88599 iso885991989 isoir148 latin5",
    "iso8859_10 csisolatin6 iso885910 iso8859101992 isoir157 latin6",
    "iso8859_11 iso885911 iso8859112001",
    "iso8859_13 iso885913 latin7",
    "iso8859_14 iso885914 iso8859141998 isoir199 latin8",
    "iso8859_15 iso885915 latin9",
    "iso8859_16 iso885916 iso8859162001 isoir226 l10 latin10",
    "cp437 cspc8codepage437 ibm437",
    "cp720",
    "cp737",
    "cp775 cspc775baltic ibm775",
    "cp850 cspc850multilingual ibm850",
    "cp852 cspcp852 ibm852",
    "cp855 csibm855 ibm855",
    "cp856",
    "cp857 csibm857 ibm857",
    "cp858 cp00858 csibm00858 csibm858 ibm00858 ibm858 pcmultilingual850euro",
    "cp860 csibm860 ibm860",
    "cp861 csibm861 ibm861",
    "cp862 cspc862latinhebrew ibm862",
    "cp863 csibm863 ibm863",
    "cp864 csibm864 ibm864",
    "cp865 csibm865 ibm865",
    "cp866 csibm866 ibm866",
    "cp869 csibm869 ibm869",
    "cp874",
    "cp1006",
    "cp1125 cp866u ibm1125",
    "koi8_r cskoi8r koi8r",
    "koi8_t koi8t",
    "koi8_u koi8u",
    "kz1048 rk1048 strk10482002",
    "mac_cyrillic maccyrillic",
    "mac_greek macgreek",
    "mac_iceland maciceland",
    "mac_latin2 maclatin2",
    "mac_roman macroman",
    "mac_turkish macturkish",
    "ptcp154 cp154 csptcp154 pt154",
    "tis_620 isoir166 tis620 tis6200 tis62025290 tis62025291",
    "hp_roman8 cp1051 hproman8 ibm1051 roman8",
    "palmos"
  ]
})
# What runtime/python/charsets.os does with them: the others are 1.
let KINDS = {
  shift_jis: 9, cp932: 2, gb2312: 3, gbk: 3, big5: 4, cp950: 4, cp949: 5,
  euc_jp: 6, gb18030: 7, euc_kr: 8
}
let ESCAPES = ["unicodeescape", "rawunicodeescape"]

# All names, each with its file and the name of Python.
fn all_names() {
  found = {}
  for file, rows in FILES {
    for row in rows {
      words = split(row, " ")
      for word in words {
        found[replace(word, "_", "")] = {file: file, name: words[1]}
      }
    }
  }
  for name in ESCAPES {
    found[name] = {file: nil, name: name}
  }
  return found
}

# A text of the program can be the name of an encoding.
fn note(p, text) {
  if len(text) < 3 or len(text) > 20 {
    return nil
  }
  short = ""
  for ch in chars(lower(text)) {
    n = code_point(ch)
    if n >= 97 and n <= 122 or n >= 48 and n <= 57 {
      short += ch
    } else if not (ch in "-_ ") {
      return nil
    }
  }
  if p.known_encodings == nil {
    p.known_encodings = all_names()
  }
  if has(p.known_encodings, short) {
    one = p.known_encodings[short]
    p.encodings[one.name] = one.file
  }
}

# Is the encoding in this call not written there?
fn is_open(x) {
  for one in x.kws {
    if one.name == "encoding" and one.e.k != "str" and one.e.k != "None" {
      return true
    }
  }
  if x.f.k == "attr" and x.f.name in ["encode", "decode"] and len(x.args) > 0 {
    return x.args[1].k != "str"
  }
  return false
}

fn take_all(p) {
  for file, rows in FILES {
    for row in rows {
      p.encodings[split(row, " ")[1]] = file
    }
  }
}

# Puts the tables into the program.
fn write(g, p, runtime_dir) {
  c = g.c
  if p.open_encoding {
    left = []
    for file, rows in FILES {
      for row in rows {
        if not has(p.encodings, split(row, " ")[1]) {
          push(left, replace(row, "_", ""))
        }
      }
    }
    if len(left) > 0 {
      data.set_global(g, "py.codecs.LEFT_OUT", data.text(g, " " + join(left, " ") + " "))
    }
  }
  if len(p.encodings) == 0 {
    return nil
  }
  for m in c.order {
    if m.id == "py.codecs" {
      m.consts.MORE = 1
    }
  }
  read = {}
  records = []
  for name, file in p.encodings {
    if file != nil {
      if not has(read, file) {
        read[file] = sections_of(read_text(gen.join_path(runtime_dir, "encodings/" + file + ".txt")))
      }
      push(records, {name: name, sections: read[file]})
    }
  }
  if len(records) == 0 {
    return nil
  }
  list = gen.data_alloc(c, 64 * len(records))
  for i, x in records {
    numbers = []
    add_steps(numbers, x.sections, x.name, x.name == "euc_jp")
    push(numbers, 0)
    at = gen.data_alloc(c, 2 * len(numbers))
    for j, n in numbers {
      gen.data_put(c, at + 2 * j - 2, n, 2)
    }
    r = list + 64 * (i - 1)
    kind = get(KINDS, x.name, 1)
    shown = x.name
    real = x.name
    if kind == 1 {
      shown = "charmap"
      real = replace(x.name, "_", "-")
    }
    gen.data_put(c, r, data.text(g, " " + x.sections[x.name].names + " "), 8)
    gen.data_put(c, r + 8, data.text(g, shown), 8)
    gen.data_put(c, r + 16, kind, 4)
    gen.data_put(c, r + 24, at, 8)
    gen.data_put(c, r + 56, data.text(g, real), 8)
  }
  data.set_global(g, "py.charsets.LIST", list)
  data.set_global(g, "py.charsets.MANY", len(records))
}

# The parts of such a file by their names.
fn sections_of(text) {
  found = {}
  now = nil
  for line in split(text, "\n") {
    if starts_with(line, "[") {
      names = line[2..len(line) - 1]
      now = {names: names, lines: []}
      found[split(names, " ")[1]] = now
    } else if now != nil and line != "" {
      push(now.lines, line)
    }
  }
  return found
}

# The lines of a part as numbers for charsets.build.
fn add_steps(numbers, sections, name, third) {
  for line in sections[name].lines {
    words = split(line, " ")
    first = words[1]
    if first == "from" {
      add_steps(numbers, sections, words[2], false)
    } else if first == "fill" {
      push(numbers, 2)
      for word in words[2..-1] {
        push(numbers, hexadecimal(word))
      }
    } else if first == "write" {
      push(numbers, 3)
      push(numbers, floor(len(words) / 2))
      for i in 2..len(words) {
        if i mod 2 == 0 {
          push(numbers, hexadecimal(words[i]))
        } else {
          push(numbers, letters(words[i])[1])
        }
      }
    } else if first == "forget" {
      all = letters(words[2])
      push(numbers, 4)
      push(numbers, len(all))
      for n in all {
        push(numbers, n)
      }
    } else if first != "order" {
      all = letters(words[2])
      if third {
        push(numbers, 5)
      } else {
        push(numbers, 1)
      }
      push(numbers, hexadecimal(first))
      push(numbers, len(all))
      for n in all {
        push(numbers, n)
      }
    }
  }
}

# The numbers of the characters; \\u3000 is one that cannot be seen.
fn letters(text) {
  found = []
  if not contains(text, "\\") {
    for ch in text {
      push(found, code_point(ch))
    }
    return found
  }
  for i, part in split(text, "\\u") {
    if i > 1 {
      push(found, hexadecimal(part[1..4]))
      part = part[5..-1]
    }
    for ch in part {
      push(found, code_point(ch))
    }
  }
  return found
}

fn hexadecimal(text) {
  n = 0
  for ch in text {
    n = 16 * n + index_of("0123456789abcdef", ch) - 1
  }
  return n
}
