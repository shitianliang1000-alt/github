# Colors: "red", "赤", "azul claro" or "#e5342b".
#
# With a name, a program says which color it means, and need not think about who
# reads it. The page shows the color by day and by night, as a surface with
# something written on it, and as ink. For each of these the color is moved,
# darker or lighter, as little as it takes to be read. A code is that color and
# no other: only what Osumium itself puts on it or beside it is made to be read.
#
# Programs with colors have this file in them (see windows.os), and
# ../language offers the names while somebody writes. So it imports nothing.

# The colors, and their names in the order of words.LANGUAGES. The first name
# of each language is the one that is offered. Every name works in every
# program. In a name, _ is a space.
fn colors() {
  return [
    ["#e5352c", "red | 赤 赤色 紅 紅色 レッド | 红色 红 紅色 | 빨강 빨간색 빨강색 적색 | rojo roja | rouge | vermelho vermelha"],
    ["#f26a0d", "orange | オレンジ オレンジ色 橙 橙色 だいだい色 | 橙色 橘色 橙 | 주황 주황색 오렌지 오렌지색 | naranja anaranjado | orange | laranja"],
    ["#f8c400", "yellow | 黄色 黄 黃色 イエロー | 黄色 黃色 黄 | 노랑 노란색 노랑색 | amarillo amarilla | jaune | amarelo amarela"],
    ["#8fc31f", "lime yellowgreen yellow_green | 黄緑 黄緑色 ライム | 黄绿色 黃綠色 | 연두 연두색 라임 | lima verde_lima | vert_citron citron_vert | verde_limão verde_limao"],
    ["#1c9c4c", "green | 緑 緑色 みどり グリーン | 绿色 绿 綠色 綠 | 초록 초록색 녹색 | verde | vert verte | verde"],
    ["#0b8f94", "teal turquoise | 青緑 青緑色 | 蓝绿色 藍綠色 青绿色 | 청록 청록색 | turquesa verde_azulado | turquoise bleu_canard | turquesa azul_petróleo"],
    ["#56bdf0", "sky_blue cyan light_blue | 水色 空色 シアン | 天蓝色 天藍色 浅蓝色 | 하늘색 | celeste azul_claro cian | bleu_ciel bleu_clair cyan | azul_claro azul_celeste ciano"],
    ["#0a6cd6", "blue | 青 青色 あお ブルー | 蓝色 蓝 藍色 | 파랑 파란색 파랑색 청색 | azul | bleu bleue | azul"],
    ["#1f3b73", "navy navy_blue | 紺 紺色 藍 ネイビー | 深蓝色 深藍色 藏青色 | 남색 네이비 | azul_marino | bleu_marine marine | azul_marinho"],
    ["#8a46d2", "purple violet | 紫 紫色 むらさき パープル | 紫色 紫 | 보라 보라색 | morado morada púrpura violeta | violet violette pourpre | roxo roxa violeta púrpura"],
    ["#e4407f", "pink | ピンク ピンク色 桃色 | 粉色 粉红色 粉紅色 粉红 | 분홍 분홍색 핑크 | rosa rosado | rose | rosa cor_de_rosa"],
    ["#94643c", "brown | 茶色 茶 ブラウン | 棕色 褐色 咖啡色 | 갈색 | marrón marron café | marron brun brune | marrom castanho castanha"],
    ["#71757f", "gray grey | 灰色 グレー ねずみ色 | 灰色 灰 | 회색 | gris | gris grise | cinza cinzento cinzenta"],
    ["#17181c", "black | 黒 黒色 ブラック | 黑色 黑 | 검정 검은색 검정색 | negro negra | noir noire | preto preta"],
    ["#ffffff", "white | 白 白色 ホワイト | 白色 白 | 하양 하얀색 흰색 | blanco blanca | blanc blanche | branco branca"]
  ]
}

# What makes a color lighter or darker, before its name or after it.
fn shades() {
  return [
    [0.16, "light_ pale_ 薄い うすい 明るい 淡い 薄 浅 淡 亮 연한_ 밝은_ 연", "_claro _clara _clair _claire"],
    [-0.16, "dark_ deep_ 濃い こい 暗い 濃 深 暗 진한_ 어두운_ 진", "_oscuro _oscura _foncé _foncée _fonce _escuro _escura"]
  ]
}

# The names of the colors in a language: "en", "ja" …
fn names_in(code) {
  language = index_of(["en", "ja", "zh", "ko", "es", "fr", "pt"], code)
  return map(colors(), one => replace(split(split(one[2], " | ")[language], " ")[1], "_", " "))
}

# All names of one color, or with nil those of all colors.
fn names_of(one) {
  if one == nil {
    found = []
    for one in colors() {
      found += names_of(one)
    }
    return found
  }
  return map(split(replace(one[2], " | ", " "), " "), name => replace(name, "_", " "))
}

# A color that is written as a code, with all its digits: "#1a7f5c", and with
# two more for one that can be seen through. nil for what is no code.
fn code_of(text) {
  digits = lower(trim(text))
  if not starts_with(digits, "#") {
    return nil
  }
  digits = split(digits[2..len(digits)], "")
  if any(digits, d => index_of("0123456789abcdef", d) == nil) {
    return nil
  }
  if len(digits) in [3, 4] {
    digits = map(digits, d => d + d)
  } else if not (len(digits) in [6, 8]) {
    return nil
  }
  return "#" + join(digits, "")
}

# The color with this name, as its lightness and two numbers for the hue
# (OKLab), or nil. "#abc" is short for "#aabbcc".
fn find(text) {
  name = replace(replace(lower(trim(text)), " ", "_"), "-", "_")
  if starts_with(name, "#") {
    code = code_of(name)
    if code == nil {
      return nil
    }
    return lab_of_digits(code[2..7])
  }
  found = named_color(name)
  if found != nil {
    return found
  }
  for shade in shades() {
    for way in [2, 3] {
      for word in split(shade[way], " ") {
        rest = nil
        if len(name) > len(word) {
          if way == 2 and starts_with(name, word) {
            rest = name[len(word) + 1..len(name)]
          } else if way == 3 and ends_with(name, word) {
            rest = name[1..len(name) - len(word)]
          }
        }
        if rest != nil {
          found = named_color(rest)
          if found != nil {
            return [between(found[1] + shade[1], 0.15, 0.97), found[2], found[3]]
          }
        }
      }
    }
  }
  return nil
}

fn named_color(name) {
  for one in colors() {
    if name in split(replace(one[2], " | ", " "), " ") {
      return lab_of_digits(one[1][2..7])
    }
  }
  return nil
}

fn between(x, least, most) {
  if x < least {
    return least
  }
  if x > most {
    return most
  }
  return x
}

# ---------------------------------------------------------------- red, green and blue

fn lab_of_digits(digits) {
  return lab_of(parts_of(digits))
}

# Red, green and blue, from 0 to 1.
fn parts_of(digits) {
  parts = []
  for i in 0..2 {
    high = index_of("0123456789abcdef", digits[2 * i + 1])
    low = index_of("0123456789abcdef", digits[2 * i + 2])
    push(parts, approx((16 * (high - 1) + low - 1) / 255))
  }
  return parts
}

# How much light a part of a color is.
fn light_of(x) {
  if x <= 0.04045 {
    return x / 12.92
  }
  return ((x + 0.055) / 1.055) ^ 2.4
}

fn part_of(light) {
  if light <= 0.0031308 {
    return light * 12.92
  }
  return 1.055 * light ^ approx(1 / 2.4) - 0.055
}

fn third_root(x) {
  if x <= 0 {
    return approx(0)
  }
  return x ^ approx(1 / 3)
}

fn lab_of(parts) {
  r = light_of(parts[1])
  g = light_of(parts[2])
  b = light_of(parts[3])
  l = third_root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  m = third_root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  s = third_root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  return [
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
  ]
}

# The red, green and blue light of a color. Some colors are stronger than a
# screen can show at that lightness: they get as strong as it can.
fn lights(lab) {
  a = lab[2]
  b = lab[3]
  for i in 1..40 {
    found = lights_at(lab[1], a, b)
    if all(found, x => x > -0.001 and x < 1.001) {
      return found
    }
    a = a * 0.94
    b = b * 0.94
  }
  return found
}

fn lights_at(light, a, b) {
  l = (light + 0.3963377774 * a + 0.2158037573 * b) ^ 3
  m = (light - 0.1055613458 * a - 0.0638541728 * b) ^ 3
  s = (light - 0.0894841775 * a - 1.291485548 * b) ^ 3
  return [
    4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
    2.6097574011 * m - 1.2684380046 * l - 0.3413193965 * s,
    1.707614701 * s - 0.0041960863 * l - 0.7034186147 * m
  ]
}

fn digits_of(lab) {
  text = "#"
  for light in lights(lab) {
    n = round(num(between(part_of(light), 0, 1) * 255))
    text += "0123456789abcdef"[floor(n / 16) + 1] + "0123456789abcdef"[n mod 16 + 1]
  }
  return text
}

# ---------------------------------------------------------------- to be read

# How bright a color is to the eye, from 0 to 1.
fn brightness(lab) {
  found = lights(lab)
  return between(0.2126 * found[1] + 0.7152 * found[2] + 0.0722 * found[3], 0, 1)
}

# How well one is read on the other: from 1 to 21. Texts need 4.5.
fn contrast(one, other) {
  a = brightness(one)
  b = brightness(other)
  if a < b {
    return (b + 0.05) / (a + 0.05)
  }
  return (a + 0.05) / (b + 0.05)
}

# The color, moved in steps until it is read on the other one.
fn moved(lab, other, least, step) {
  for i in 1..100 {
    if contrast(lab, other) >= least or lab[1] + step < 0 or lab[1] + step > 1 {
      return lab
    }
    lab = [lab[1] + step, lab[2], lab[3]]
  }
  return lab
}

let WHITE = lab_of_digits("ffffff")
let BLACK = lab_of_digits("17181c")
let NIGHT = lab_of_digits("1d1f23")
# What windows are made of differs from device to device (page/devices.css).
# Words are read on what makes it hardest: by day the sheets of Android and the
# gray buttons of iPhones, by night the sheets of Linux.
let SHEET_BY_DAY = lab_of_digits("f3edf7")
let GRAY_BY_DAY = lab_of_digits("e1e1e6")
let SHEET_BY_NIGHT = lab_of_digits("343437")

# The colors that the page needs for the one that `text` names. By day a
# surface, what is written on it, ink for the words that Osumium puts in this
# color, and ink for those that the program does; and the same by night. Then
# which of the colors that charts have after the first one is much like this
# one, or 0, and whether the program has written a code. `ground` is what is
# behind it all, when the program says that itself: then day and night are the
# same.
fn tones(text, ground) {
  lab = find(text)
  code = code_of(text)
  if ground != nil {
    if on(ground) == WHITE {
      half = by_night(lab, code, ground, ground)
    } else {
      half = by_day(lab, code, ground, ground, ground)
    }
    return half + half + [like(lab), code != nil]
  }
  return by_day(lab, code, WHITE, SHEET_BY_DAY, GRAY_BY_DAY) +
    by_night(lab, code, NIGHT, SHEET_BY_NIGHT) + [like(lab), code != nil]
}

# The surface stands out from `behind`, and words from `sheet`. A card with a
# color has a breath of it, and buttons that stand back have more, or are `gray`.
fn by_day(lab, code, behind, sheet, gray) {
  surface = surface_of(lab, behind)
  words = moved(surface, breathed(surface, sheet, 0.1), 4.6, -0.01)
  ink = moved(moved(words, breathed(surface, sheet, 0.18), 4.6, -0.01), gray, 4.6, -0.01)
  return four(surface, ink, words, code)
}

fn by_night(lab, code, behind, sheet) {
  surface = surface_of(lab, WHITE)
  if is_gray(lab) and lab[1] < 0.4 {
    # Black by day is white by night.
    lab = [0.96, lab[2], lab[3]]
    surface = lab
  } else if contrast(surface, behind) < 1.8 {
    surface = moved(surface, behind, 1.8, 0.01)
  }
  ink = moved(lab, breathed(surface, sheet, 0.17), 5, 0.01)
  return four(surface, ink, ink, code)
}

fn four(surface, ink, words, code) {
  if code == nil {
    return [digits_of(surface), digits_of(on(surface)), digits_of(ink), digits_of(words)]
  }
  return [code, digits_of(on(lab_of_digits(code[2..7]))), digits_of(ink), code]
}

# What a program puts behind words, as `codes`: one color, or some that run
# into each other. Gives the color that is there on the whole, and what
# looks.os says about the rest.
fn ground_of(codes) {
  sum = [0, 0, 0]
  for code in codes {
    for i, part in parts_of(code[2..7]) {
      sum[i] += light_of(part) / len(codes)
    }
  }
  lab = lab_of(map(sum, part_of))
  night = on(lab) == WHITE
  # Sheets by day are nearly white. By night they are a little lighter than
  # what is behind them, or darker when that is not very dark.
  sheet = ["#ffffffd9", over(lab, WHITE, 0.85)]
  ink = on(lab)
  if night {
    sheet = ["#ffffff14", over(lab, WHITE, 0.08)]
    if lab[1] >= 0.36 {
      sheet = ["#0000002e", over(lab, BLACK, 0.18)]
    }
  }
  # Words have to be read on the ground and on the sheets.
  hard = lab
  if contrast(ink, sheet[2]) < contrast(ink, lab) {
    hard = sheet[2]
  }
  quiet = over(hard, ink, 0.6)
  for much in [0.7, 0.8, 0.9, 1] {
    if contrast(quiet, hard) < 4.6 {
      quiet = over(hard, ink, much)
    }
  }
  solid = digits_of(sheet[2])
  if len(codes) == 1 {
    # There is nothing to see through it.
    sheet[1] = solid
  }
  found = {
    lab: hard, night: night, on: digits_of(ink), quiet: digits_of(quiet), sheet: sheet[1], solid: solid
  }
  if night and lab[1] >= 0.36 {
    # Buttons are not brighter than this either: words are just read on it.
    found.under = sheet[1]
  }
  return found
}

# One color over another, of which one sees the rest.
fn over(lab, other, much) {
  below = map(lights(lab), part_of)
  above = map(lights(other), part_of)
  return lab_of(map(below, (part, i) => part * (1 - much) + above[i] * much))
}

# The color for buttons on a ground when the program says none: that of the
# ground, but stronger. On a gray one it is the usual blue: nil.
fn accent_on(lab) {
  strength = sqrt(lab[2] ^ 2 + lab[3] ^ 2)
  if strength < 0.012 {
    return nil
  }
  much = between(strength * 2.5, 0.09, 0.15) / strength
  light = 0.5
  if on(lab) == WHITE {
    light = 0.82
  }
  return digits_of([light, lab[2] * much, lab[3] * much])
}

# A sheet with some of this color in it: see .press in page/window.css.
fn breathed(lab, sheet, much) {
  parts = map(lights(lab), part_of)
  return lab_of(map(lights(sheet), (light, i) => part_of(light) * (1 - much) + parts[i] * much))
}

# Bright colors have dark letters on them, and the others white ones. On a
# white sheet, white has to be a little gray.
fn surface_of(lab, sheet) {
  if lab[1] >= 0.68 {
    return moved(lab, sheet, 1.22, -0.01)
  }
  return moved(lab, WHITE, 4.5, -0.01)
}

# What can be read on a color. Between dark and bright, only the blackest black
# can.
fn on(surface) {
  if contrast(surface, WHITE) >= 4.5 {
    return WHITE
  }
  if contrast(surface, BLACK) >= 4.5 {
    return BLACK
  }
  return [0, 0, 0]
}

fn is_gray(lab) {
  return lab[2] ^ 2 + lab[3] ^ 2 < 0.0009
}

# The colors of charts in page/window.css: --s1 to --s6.
fn like(lab) {
  if is_gray(lab) {
    return 0
  }
  best = 0.9
  found = 0
  for i, digits in ["1f7fdc", "e0702d", "00a58a", "b98500", "d65f98", "5b55c9"] {
    other = lab_of_digits(digits)
    size = sqrt((lab[2] ^ 2 + lab[3] ^ 2) * (other[2] ^ 2 + other[3] ^ 2))
    near = (lab[2] * other[2] + lab[3] * other[3]) / size
    if near > best {
      best = near
      found = i
    }
  }
  return found
}
