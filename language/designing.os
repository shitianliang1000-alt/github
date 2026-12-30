# How a program says that its windows should look: names after what a function
# shows, as in heading("Menu", size: 34). ../runtime/designs.os has the
# names, and here is what an editor tells about them.

import "languages"
import "names"
import "natural"
import "../runtime/designs"

# What each one changes, and what is offered as its value: code as it is
# written in English. "" are quotes in which one then chooses.
let ABOUT = {
  color: {
    offer: "\"\"", example: "\"#1a7f5c\"",
    ja: "押すもの・動かすもの、大きな数字、グラフの色です。\"青緑\" のような名前は、昼でも夜でも読めるように整えられます。\"#1a7f5c\" のような番号は、そのままの色になります",
    en: "the color of what can be pressed or moved, of large numbers and of charts. A name such as \"teal\" is made to be read by day and by night; a code such as \"#1a7f5c\" is that color and no other"
  },
  text_color: {
    offer: "\"\"", example: "\"#5b3a1e\"", ja: "文字の色です", en: "the color of the words"
  },
  background: {
    offer: "\"\"", example: "\"#f6efe3\"",
    ja: "後ろの色です。リストで並べると、なめらかに移り変わります。\"なし\" なら何も敷きません",
    en: "what is behind it: a color, or a list of colors that run into each other; \"none\" for nothing"
  },
  size: {
    offer: "20", example: "20", ja: "文字の大きさです。ふつうの文字は 16 です",
    en: "how large the letters are; 16 is the usual size"
  },
  font: {
    offer: "\"\"", example: "\"serif\"",
    ja: "文字の形です。\"ゴシック\"・\"明朝\"・\"丸ゴシック\"・\"等幅\"・\"手書き\" か、パソコンにある書体の名前を書きます",
    en: "the letters: \"sans\", \"serif\", \"rounded\", \"mono\", \"handwriting\", or the name of a font on the computer"
  },
  bold: {
    offer: "true", example: "true",
    ja: "太い文字にします。太さを 1 から 1000 の数で書くこともできます（ふつうの文字は 400、太字は 700）",
    en: "bold letters, or how heavy they are: from 1 to 1000, where 400 is usual and 700 is bold"
  },
  italic: {offer: "true", example: "true", ja: "斜めの文字にします", en: "slanted letters"},
  underline: {offer: "true", example: "true", ja: "文字に下線を引きます", en: "a line under the words"},
  align: {
    offer: "\"\"", example: "\"center\"", ja: "どちらに寄せるかです。\"左\"・\"中央\"・\"右\" から選びます",
    en: "where it stands in its line: \"left\", \"center\" or \"right\""
  },
  line_height: {
    offer: "1.8", example: "1.8",
    ja: "1 行の高さです。1.8 なら文字の大きさの 1.8 倍で、4 より大きい数は長さになります",
    en: "how high each line is: 1.8 is 1.8 times the size of the letters, and a number above 4 is a length"
  },
  letter_spacing: {
    offer: "1", example: "1", ja: "文字と文字のあいだに足すすき間です", en: "room to add between the letters"
  },
  corners: {
    offer: "8", example: "8", ja: "角の丸みです。0 なら四角になります", en: "how round the corners are; 0 for square ones"
  },
  border: {
    offer: "1", example: "[2, \"#5b3a1e\"]", ja: "まわりの線です。太さか色、またはその両方をリストで書きます",
    en: "a line around it: how wide, or which color, or both in a list"
  },
  shadow: {
    offer: "4", example: "4",
    ja: "影です。後ろからどれだけ浮いて見えるかを数で、または色や、その両方をリストで書きます。偽 なら影はありません",
    en: "how far it seems to be above what is behind it; or the color of its shadow, or both in a list; false for no shadow"
  },
  padding: {
    offer: "20", example: "[10, 20]",
    ja: "ふちと中身のあいだの余白です。リストなら、上下と左右の順に書きます",
    en: "the room between its edge and what is in it; in a list, above and below come first, and then the sides"
  },
  margin: {offer: "10", example: "10", ja: "まわりに空ける余白です", en: "the room around it"},
  gap: {offer: "12", example: "12", ja: "中のものどうしの間隔です", en: "the room between the things in it"},
  width: {
    offer: "320", example: "50%", ja: "幅です。数か、使える幅に対する割合で書きます",
    en: "how wide it is: a number, or a part of the room that there is"
  },
  height: {
    offer: "200", example: "200",
    ja: "高さです。中身がそれより高ければ、そのぶん高くなります。表は、この高さの中で上下に動かせるようになります",
    en: "how high it is, or higher when what is in it needs that; a table is never higher, and one can scroll in it"
  },
  columns: {
    offer: "2", example: "2", ja: "横に並べる数です。場所が足りないところでは減ります",
    en: "how many things stand side by side; there are fewer where there is no room"
  },
  theme: {
    offer: "\"\"", example: "\"dark\"",
    ja: "\"明るい\" か \"暗い\" 画面に決めます。書かなければ、見る人のパソコンやスマートフォンの設定に合わせます",
    en: "\"light\" or \"dark\", whatever people have chosen for their computer or phone; without it, a window follows that"
  },
  css: {
    offer: "\"\"", example: "\"opacity: 0.8\"",
    ja: "ここにないことを、ホームページと同じ書き方で決めます",
    en: "whatever else browsers can do, written as for web pages"
  }
}

# What the function with this name makes, by its English name, if designs can
# follow; nil when they cannot, or when the name is the program's own.
fn thing_of(name, own) {
  if starts_with(name, "の") {
    # 「割り勘」の画面
    name = name[2..len(name)]
  }
  if has(own, name) {
    return nil
  }
  english = languages.canonical(name)
  if english == nil {
    reading = natural.resolve(name, {})
    if reading != nil {
      english = reading.name
    }
  }
  if english in designs.THINGS or english in ["window", "design"] {
    return english
  }
  return nil
}

# Whether a thing can have this property. design(…) is for others.
fn fits(property, thing) {
  return thing == "design" or not has(designs.ONLY, property) or thing in designs.ONLY[property]
}

# The call that comes before a place, after token i, and in whose arguments
# the place is: {thing, given, first}, where `given` are the names that it has
# before that, and `first` tells that it has nothing yet. nil when there is
# none, or it is of something that has no design.
fn call_before(toks, i, own) {
  given = []
  depth = 0
  last = i
  while i > 0 {
    kind = toks.kinds[i]
    sign = names.sign_at(toks, i)
    if kind == "nl" {
      if depth == 0 and not (names.sign_at(toks, i - 1) in [",", "(", "\{", "["]) {
        return nil
      }
    } else if sign in [")", "]", "\}"] {
      depth += 1
    } else if sign in ["(", "[", "\{"] and depth > 0 {
      depth -= 1
    } else if sign == "(" {
      if i == 1 or toks.kinds[i - 1] != "name" {
        return nil
      }
      return found_call(toks.vals[i - 1], own, given, last == i)
    } else if sign in ["[", "\{", ";"] {
      return nil
    } else if depth == 0 and kind == "name" {
      if names.sign_at(toks, i + 1) == ":" {
        push(given, toks.vals[i])
      } else if i < last and is_command(toks, i) {
        # heading "Menu", size: 34
        return found_call(toks.vals[i], own, given, false)
      }
    }
    i -= 1
  }
  return nil
}

fn found_call(name, own, given, first) {
  thing = thing_of(name, own)
  if thing == nil {
    return nil
  }
  return {thing: thing, given: given, first: first}
}

# Whether the arguments of this name follow without parentheses.
fn is_command(toks, i) {
  next = toks.kinds[i + 1]
  return (names.is_first(toks, i) or names.sign_at(toks, i - 1) == "=") and
    (next in ["text", "num", "money", "name"])
}

# The property that token i names, where it is written before its value:
# {name, thing}, `name` nil when it is none. nil when it is something else.
fn property_at(toks, i, own) {
  if i < 1 or toks.kinds[i] != "name" or names.sign_at(toks, i + 1) != ":" {
    return nil
  }
  call = call_before(toks, i - 1, own)
  if call == nil {
    return nil
  }
  return {name: designs.property(toks.vals[i]), thing: call.thing}
}

# The property whose value a text after token i is, or is in: background:
# "red", border: [2, "red"]. nil when there is none.
fn valued_by(toks, i, own) {
  while i > 0 {
    sign = names.sign_at(toks, i)
    if sign == ":" {
      found = property_at(toks, i - 1, own)
      if found == nil {
        return nil
      }
      return found.name
    }
    if not (sign in ["[", ","] or toks.kinds[i] in ["text", "num", "money", "nl"]) {
      return nil
    }
    i -= 1
  }
  return nil
}

# Which words there are for the value of a property: "color" for colors,
# "font", "align", "theme", or nil.
fn words_for(property) {
  if property == nil {
    return nil
  }
  kind = designs.takes(property)
  if kind in ["colors", "color", "ground", "border", "shadow"] {
    return "color"
  }
  if kind in ["font", "align", "theme"] {
    return kind
  }
  return nil
}

# What a property does, in the words of the reader.
fn told(property) {
  if languages.NOW.reader == "ja" {
    return ABOUT[property].ja
  }
  return ABOUT[property].en
}

# size: 20, as it is written in a language.
fn shape_of(property, language) {
  return designs.name_for(property, language) + ": " + example_of(property, language)
}

# heading("Menu", size: 20), or another call that can have it.
fn whole_example(property, language) {
  if property in ["columns", "theme"] {
    return languages.name_in("window", language) + "(" + shape_of(property, language) + ") \{ … \}"
  }
  if property == "gap" {
    return languages.name_in("row", language) + "(" + shape_of(property, language) + ") \{ … \}"
  }
  thing = "button"
  words = ["Add", "追加", "添加", "추가", "Añadir", "Ajouter", "Adicionar"]
  rest = " \{ … \}"
  if property in ["size", "font", "align", "line_height", "letter_spacing", "underline", "italic"] {
    thing = "heading"
    words = ["Menu", "お品書き", "菜单", "메뉴", "Menú", "Menu", "Menu"]
    rest = ""
  }
  word = words[languages.place(language)]
  quoted = "\"" + word + "\""
  if language == "ja" {
    quoted = "「" + word + "」"
  }
  return languages.name_in(thing, language) + "(" + quoted + ", " + shape_of(property, language) + ")" + rest
}

# What can have it, by the names of the functions in a language; "design" for
# whatever else there is.
fn places_of(property, language) {
  things = ["window"] + designs.THINGS + ["design"]
  if has(designs.ONLY, property) {
    things = designs.ONLY[property] + ["design"]
  }
  return map(things, thing => languages.name_in(thing, language))
}

# Its names, those of each language in a list.
fn names_of(property) {
  one = filter(designs.PROPERTIES, one => designs.first_of(one[2]) == property)[1]
  return map(split(one[2], " | "), names => split(names, " "))
}

# The value that shows how a property is written, in a language.
fn example_of(property, language) {
  value = ABOUT[property].example
  kind = designs.takes(property)
  if value[1] != "\"" {
    if value == "true" {
      return languages.spelled_in("true", language)
    }
    return value
  }
  word = value[2..len(value) - 1]
  if has(designs.VALUES, kind) and kind != "ground" {
    word = replace(designs.name_in(filter(designs.VALUES[kind], names => designs.first_of(names) == word)[1], language), "_", " ")
  }
  if language == "ja" {
    return "「" + word + "」"
  }
  return "\"" + word + "\""
}
