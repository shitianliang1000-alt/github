# Units of measure: 5 km, 3万円, 1500 W * 3 h -> kWh, 25°C -> °F.
#
# A unit has a dimension, such as a length or an amount of yen, and a scale:
# how many of the dimension's base unit it is. Scales are exact, so nothing
# is lost when one unit is turned into another.
#
# Programs that use units have this file in them (see amounts.os), and
# ../language reads programs with it. So it imports nothing, and what it
# needs from the two it is given.

# What each dimension is made of: how many times each base unit is in it. A
# speed is a length divided by a time.
let DIMENSIONS = {
  length: {L: 1}, mass: {M: 1}, time: {T: 1}, "data size": {I: 1},
  temperature: {"Θ": 1}, "electric current": {A: 1}, angle: {"∠": 1},
  area: {L: 2}, volume: {L: 3}, speed: {L: 1, T: -1},
  acceleration: {L: 1, T: -2}, energy: {M: 1, L: 2, T: -2},
  power: {M: 1, L: 2, T: -3}, "data rate": {I: 1, T: -1},
  frequency: {T: -1}, pressure: {M: 1, L: -1, T: -2},
  "electric charge": {A: 1, T: 1}, voltage: {M: 1, L: 2, T: -3, A: -1}
}
let LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"]
let BASES = {L: "m", M: "kg", T: "s", I: "bit", "Θ": "K"}

# The units: [dimension, scale, names]. Every name works in every program. The
# names are the signs that all languages share, then those of each language,
# in the order of words.LANGUAGES: "h | hour hours | 時間 | …". What means one
# thing in one language and something else in another is left out: libra,
# livre, once, pie, mil, billón.
let MEASURES = [
  # Length (base: metre).
  ["length", 1, " m | meter meters metre metres | メートル | 米 | 미터 | " +
    "metro metros | mètre mètres | metro metros "],
  ["length", 1000, " km | kilometer kilometers kilometre kilometres | " +
    "キロメートル | 公里 | 킬로미터 | kilómetro kilómetros | kilomètre " +
    "kilomètres | quilômetro quilômetros quilómetro quilómetros "],
  ["length", 0.01, " cm | centimeter centimeters centimetre centimetres | " +
    "センチ センチメートル | 厘米 | 센티미터 | centímetro centímetros | " +
    "centimètre centimètres | centímetro centímetros "],
  ["length", 0.001, " mm | millimeter millimeters millimetre millimetres | " +
    "ミリ ミリメートル | 毫米 | 밀리미터 | milímetro milímetros | millimètre " +
    "millimètres | milímetro milímetros "],
  ["length", 1e-6, " μm µm um | micrometer | マイクロメートル "],
  ["length", 1e-9, " nm | nanometer | ナノメートル "],
  ["length", 0.0254, " | inch inches | インチ | 英寸 | 인치 | pulgada " +
    "pulgadas | pouce pouces | polegada polegadas "],
  ["length", 0.3048, " ft | foot feet | フィート | 英尺 | 피트 | | pied pieds " +
    "| pé pés "],
  ["length", 0.9144, " yd | yard yards | ヤード | 码 | 야드 | yarda yardas | " +
    "yard yards | jarda jardas "],
  ["length", 1609.344, " mi | mile miles | マイル | 英里 | 마일 | milla " +
    "millas | | milha milhas "],
  ["length", 1852, " nmi | | 海里 | 海里 "],
  ["length", 10 / 33, " | | 尺 "],
  ["length", 1 / 33, " | | 寸 "],
  # Area (base: m²).
  ["area", 1, " | | 平米 平方メートル | 平方米 平米 | 제곱미터 "],
  ["area", 10000, " ha | hectare hectares | ヘクタール | 公顷 | 헥타르 | " +
    "hectárea hectáreas | hectare hectares | hectare hectares "],
  ["area", 4046.8564224, " | acre acres | エーカー | 英亩 | 에이커 | acre " +
    "acres | acre acres | acre acres "],
  ["area", 400 / 121, " | | 坪 | | 평 "],
  ["area", 1.62, " | | 畳 "],
  # Volume (base: m³).
  ["volume", 0.001, " L l | liter liters litre litres | リットル | 公升 | " +
    "리터 | litro litros | litre litres | litro litros "],
  ["volume", 1e-6, " mL ml cc | milliliter milliliters millilitre millilitres " +
    "| ミリリットル | 毫升 | 밀리리터 | mililitro mililitros | millilitre " +
    "millilitres | mililitro mililitros "],
  ["volume", 1e-4, " dL dl | | デシリットル "],
  ["volume", 1, " kL kl "],
  ["volume", 0.003785411784, " gal | gallon gallons | ガロン | 加仑 | 갤런 | " +
    "galón galones | gallon gallons | galão galões "],
  ["volume", 0.0002365882365, " | cup cups "],
  ["volume", 0.00001478676478125, " | tbsp tablespoon tablespoons "],
  ["volume", 0.00000492892159375, " | tsp teaspoon teaspoons "],
  ["volume", 0.0000295735295625, " | floz fl_oz "],
  ["volume", 0.0002, " | | カップ | | 컵 "],
  ["volume", 0.000015, " | | 大さじ "],
  ["volume", 0.000005, " | | 小さじ "],
  # 1 升 = 2401/1331 L, 1 合 = 1/10 升.
  ["volume", 2401 / 1331000, " | | 升 "],
  ["volume", 2401 / 13310000, " | | 合 "],
  # Mass (base: kg).
  ["mass", 1, " kg | kilogram kilograms kilo kilos | キログラム | 公斤 | " +
    "킬로그램 | kilogramo kilogramos kilo kilos | kilogramme kilogrammes " +
    "kilo kilos | quilograma quilogramas quilo quilos "],
  ["mass", 0.001, " g | gram grams | グラム | 克 | 그램 | gramo gramos | " +
    "gramme grammes | grama gramas "],
  ["mass", 1e-6, " mg | milligram milligrams | ミリグラム | 毫克 | 밀리그램 | " +
    "miligramo miligramos | milligramme milligrammes | miligrama miligramas "],
  ["mass", 1e-9, " μg µg ug | microgram "],
  ["mass", 1000, " t | tonne tonnes | トン | 吨 | 톤 | tonelada toneladas | " +
    "tonne tonnes | tonelada toneladas "],
  ["mass", 0.45359237, " lb lbs | pound pounds "],
  ["mass", 0.028349523125, " oz | ounce ounces | オンス | 盎司 | 온스 | onza " +
    "onzas | | onça onças "],
  # Time (base: second).
  ["time", 1, " s sec secs | second seconds | 秒 | 秒 | 초 | segundo segundos " +
    "| seconde secondes | segundo segundos "],
  ["time", 0.001, " ms | millisecond milliseconds | ミリ秒 | 毫秒 | 밀리초 | " +
    "milisegundo milisegundos | milliseconde millisecondes | milissegundo " +
    "milissegundos "],
  ["time", 1e-6, " μs µs us | microsecond microseconds "],
  ["time", 1e-9, " ns | nanosecond nanoseconds "],
  ["time", 60, " min mins | minute minutes | 分 | 分钟 分 | 분 | minuto " +
    "minutos | minute minutes | minuto minutos "],
  ["time", 3600, " h hr hrs | hour hours | 時間 | 小时 | 시간 | hora horas | " +
    "heure heures | hora horas "],
  ["time", 86400, " | day days | 日 日間 | 天 日 | 일 | día días dia dias | " +
    "jour jours | dia dias "],
  ["time", 604800, " wk | week weeks | 週 週間 | 周 | 주 | semana semanas | " +
    "semaine semaines | semana semanas "],
  ["time", 2628000, " | month months | か月 ヶ月 カ月 ヵ月 月 | 个月 月 | " +
    "개월 달 | mes meses | mois | mês meses "],
  ["time", 31536000, " yr yrs | year years | 年 | 年 | 년 | año años | an ans " +
    "année années | ano anos "],
  # Data (base: bit).
  ["data size", 1, " | bit bits | ビット | 比特 | 비트 | bit bits | bit bits " +
    "| bit bits "],
  ["data size", 8, " B | byte bytes | バイト | 字节 | 바이트 | byte bytes | " +
    "octet octets | byte bytes "],
  ["data size", 8e3, " kB KB "],
  ["data size", 8e6, " MB "],
  ["data size", 8e9, " GB "],
  ["data size", 8e12, " TB "],
  ["data size", 8e15, " PB "],
  ["data size", 8192, " KiB "],
  ["data size", 8388608, " MiB "],
  ["data size", 8589934592, " GiB "],
  ["data size", 8796093022208, " TiB "],
  ["data size", 1e3, " kbit "],
  ["data size", 1e6, " Mbit "],
  ["data size", 1e9, " Gbit "],
  ["data rate", 1, " bps "],
  ["data rate", 1e3, " kbps "],
  ["data rate", 1e6, " Mbps "],
  ["data rate", 1e9, " Gbps "],
  # Energy (base: joule).
  ["energy", 1, " J | joule joules | ジュール | 焦耳 | 줄 | joule joules | " +
    "joule joules | joule joules "],
  ["energy", 1e3, " kJ "],
  ["energy", 1e6, " MJ "],
  ["energy", 4.184, " cal | calorie calories | カロリー | 卡 | 칼로리 "],
  ["energy", 4184, " kcal | | キロカロリー | 千卡 | 킬로칼로리 "],
  ["energy", 3600, " Wh "],
  ["energy", 3.6e6, " kWh | | キロワット時 | 度电 | 킬로와트시 "],
  ["energy", 3.6e9, " MWh "],
  ["energy", 3.6e12, " GWh "],
  # Power (base: watt).
  ["power", 1, " W | watt watts | ワット | 瓦 | 와트 | vatio vatios | watt " +
    "watts | watt watts "],
  ["power", 0.001, " mW "],
  ["power", 1e3, " kW | kilowatt kilowatts | キロワット | 千瓦 | 킬로와트 | " +
    "kilovatio kilovatios | kilowatt kilowatts | quilowatt quilowatts "],
  ["power", 1e6, " MW "],
  ["power", 1e9, " GW "],
  # Electricity.
  ["electric current", 1, " A amp amps | ampere amperes | アンペア | 安培 | " +
    "암페어 | amperio amperios | ampère ampères | ampere amperes "],
  ["electric current", 0.001, " mA "],
  ["electric charge", 3600, " Ah "],
  ["electric charge", 3.6, " mAh "],
  ["voltage", 1, " V | volt volts | ボルト | 伏特 | 볼트 | voltio voltios | " +
    "volt volts | volt volts "],
  ["voltage", 0.001, " mV "],
  ["voltage", 1000, " kV "],
  # Speed, frequency, pressure.
  ["speed", 1609344 / 3600000, " mph "],
  ["speed", 1852 / 3600, " kn | knot knots | ノット | 节 | 노트 "],
  ["frequency", 1, " Hz | hertz | ヘルツ | 赫兹 | 헤르츠 | hertz | hertz | " +
    "hertz "],
  ["frequency", 1e3, " kHz "],
  ["frequency", 1e6, " MHz "],
  ["frequency", 1e9, " GHz "],
  ["pressure", 1, " Pa | pascal | パスカル | 帕 | 파스칼 | pascal | pascal | " +
    "pascal "],
  ["pressure", 100, " hPa | | ヘクトパスカル | 百帕 | 헥토파스칼 "],
  ["pressure", 1000, " kPa "],
  ["pressure", 1e6, " MPa "],
  ["pressure", 101325, " atm | | 気圧 "],
  ["angle", 1, " ° deg "]
]

# These start at different places too: K = (value + offset) * scale.
# [scale, offset, names].
let TEMPERATURES = [
  [1, 0, " K | kelvin | ケルビン | | | kelvin | kelvin | kelvin "],
  [1, 273.15, " °C ℃ degC | celsius | 摂氏 | 摄氏度 | 섭씨 "],
  [5 / 9, 459.67, " °F ℉ degF | fahrenheit | 華氏 | 华氏度 | 화씨 "]
]

# Parts of a whole: [scale, names]. 3割引 is 30% off.
let PARTS = [
  [0.01, " % | percent | パーセント | 百分比 | 퍼센트 "],
  [0.1, " | | 割 "]
]

# Each kind of money is a dimension of its own: Osumium guesses no rates. 銭 is
# only for prices such as 29円80銭/kWh.
let MONEY = [
  ["JPY", " ¥ JPY | yen | 円 | 日元 | 엔 | yen yenes | yen yens | iene ienes "],
  ["USD", " $ US$ USD | dollar dollars | ドル | 美元 | 달러 | dólar dólares | " +
    "dollar dollars | dólar dólares "],
  ["EUR", " € EUR | euro euros | ユーロ | 欧元 | 유로 | euro euros | euro " +
    "euros | euro euros "],
  ["GBP", " £ GBP | | | 英镑 | 파운드 "],
  ["CNY", " CNY RMB | yuan | 元 人民元 | 元 人民币 | 위안 | yuan yuanes | " +
    "yuan yuans | yuan yuans "],
  ["KRW", " ₩ KRW | won | ウォン | 韩元 | 원 | won wones | won wons | won wons "],
  ["INR", " ₹ INR | rupee rupees | ルピー | 卢比 | 루피 "],
  ["BRL", " R$ BRL | | | | | real reales | | real reais "]
]
# The signs of money that go before the number: $5. Many people write them
# after it: 5 €. A sign that stands there has AFTER in its name, so that an
# amount is shown the way it was written.
let SIGNS = ["$", "¥", "€", "£", "₩", "₹", "R$", "US$"]
let AFTER = "~"
let OTHER_MONEY = " CHF CAD AUD NZD HKD SGD TWD THB VND PHP IDR MYR MXN SEK " +
  "NOK DKK ZAR TRY SAR AED PLN CZK HUF ILS EGP NGN KES ARS CLP COP PEN PKR " +
  "BDT LKR RUB UAH "
let SEN = "銭"

# Numbers written as words, and words that only say what is counted.
let NUMBERS = [
  [1, " pcs pc | piece pieces times | 個 人 回 本 枚 匹 冊 台 件 杯 箱 袋 着 " +
    "足 軒 頭 羽 粒 錠 名 点 つ 歳 才 階 番 倍 個目 回目 | 个 次 位 人 件 台 " +
    "本 杯 箱 袋 匹 粒 名 倍 | 개 명 번 살 | pieza piezas unidad unidades " +
    "vez veces | pièce pièces unité unités fois | peça peças unidade " +
    "unidades vez vezes "],
  [12, " | dozen | ダース | 打 | | docena docenas | douzaine douzaines | " +
    "dúzia dúzias "],
  [10, " | | 十 | 十 "],
  [100, " | hundred | 百 | 百 | 백 "],
  [1000, " | thousand | 千 | 千 | 천 "],
  [10000, " | | 万 萬 | 万 萬 | 만 "],
  [1000000, " | million | | | | millón millones | million millions | milhão " +
    "milhões "],
  [100000000, " | | 億 | 亿 | 억 "],
  [1000000000, " | billion | | | | | milliard milliards | bilhão bilhões "],
  [1000000000000, " | trillion | 兆 | | | | | trilhão trilhões "],
  [10000000000000000, " | | 京 "]
]
# Units that are two others in one word, each with its power: 60 mph are
# 60 mi/h, and 2 kWh are 2 kW for an hour.
let MADE_OF = [
  ["mph", "mi", 1, "h", -1], ["kn", "nmi", 1, "h", -1],
  ["bps", "bit", 1, "s", -1], ["kbps", "kbit", 1, "s", -1], ["Mbps", "Mbit", 1, "s", -1],
  ["Gbps", "Gbit", 1, "s", -1],
  ["Wh", "W", 1, "h", 1], ["kWh", "kW", 1, "h", 1], ["MWh", "MW", 1, "h", 1], ["GWh", "GW", 1, "h", 1],
  ["Ah", "A", 1, "h", 1], ["mAh", "mA", 1, "h", 1],
  ["J", "W", 1, "s", 1], ["kJ", "kW", 1, "s", 1], ["MJ", "MW", 1, "s", 1],
  ["W", "V", 1, "A", 1], ["kW", "V", 1, "A", 1], ["Wh", "V", 1, "Ah", 1], ["kWh", "V", 1, "Ah", 1]
]
# A word after a number is not its unit when one of these comes next.
let NOT_BEFORE = ["(", "=", "=>", ":", "+=", "-="]
# The number words that start others: 万円, 千万円, 만원.
let STARTS = "十百千万萬億亿兆京백천만억"
let POWERS = "¹²³⁴"
let RAISED = "⁰¹²³⁴⁵⁶⁷⁸⁹"

# The names that somebody asked for, and what they mean.
let FOUND = {}
# Every name, with the languages it belongs to (see every_name).
let EVERY_NAME = {}

fn only_of(base) {
  dimension = {}
  dimension[base] = 1
  return dimension
}

# What a name means that every program knows: {dimension, scale, offset, kind}
# for a unit and {number} for a number word; nil for any other name. Kinds:
# "measure", "temperature", "part", "money" and "own", for a unit that only
# this program knows.
fn known(name) {
  if not has(FOUND, name) {
    FOUND[name] = look_up(name)
  }
  return FOUND[name]
}

# The unit that stands after a number, where its first word is a sign of money.
fn after_number(terms) {
  if len(terms) == 0 or terms[1][2] != 1 or not (terms[1][1].name in SIGNS) {
    return terms
  }
  return [[unit_of(AFTER + terms[1][1].name, terms[1][1]), 1]] + terms[2..len(terms)]
}

# The name of a unit as people read it: € for a sign that stands after its
# number.
fn shown_name(name) {
  if starts_with(name, AFTER) and name[2..len(name)] in SIGNS {
    return name[2..len(name)]
  }
  return name
}

fn is_known(name) {
  return known(name) != nil
}

# Whether a word after a number only says what is counted: 3階, 5人.
fn only_counts(name) {
  meaning = known(name)
  return meaning != nil and get(meaning, "number") == 1
}

fn look_up(name) {
  # The names stand between spaces.
  if name == "|" or contains(name, " ") {
    return nil
  }
  if shown_name(name) != name {
    return known(shown_name(name))
  }
  wanted = " " + name + " "
  for row in MEASURES {
    if contains(row[3], wanted) {
      return a_unit(DIMENSIONS[row[1]], row[2], 0, "measure")
    }
  }
  for row in TEMPERATURES {
    if contains(row[3], wanted) {
      return a_unit(DIMENSIONS.temperature, row[1], row[2], "temperature")
    }
  }
  for row in PARTS {
    if contains(row[2], wanted) {
      return a_unit({}, row[1], 0, "part")
    }
  }
  for row in MONEY {
    if contains(row[2], wanted) {
      return a_unit(only_of("¤" + row[1]), 1, 0, "money")
    }
  }
  if contains(OTHER_MONEY, wanted) {
    return a_unit(only_of("¤" + name), 1, 0, "money")
  }
  if name == SEN {
    return a_unit(only_of("¤JPY"), 0.01, 0, "money")
  }
  for row in NUMBERS {
    if contains(row[2], wanted) {
      return {number: row[1]}
    }
  }
}

# The words for one and for several of a unit, when its name is one of such a
# pair: \{one: "day", more: "days", late\}, where `late` says that more than one
# starts at 2, as in French and Portuguese: 1.5 jour.
fn forms(name) {
  wanted = " " + name + " "
  for row in MEASURES + MONEY {
    if contains(row[-1], wanted) {
      return pair_in(split(row[-1], "|"), name)
    }
  }
  return nil
}

fn pair_in(groups, name) {
  for i, group in groups {
    if i > 1 and contains(group, " " + name + " ") {
      words = split(trim(group), " ")
      k = index_of(words, name)
      if len(words) mod 2 != 0 or not (LANGUAGES[i - 1] in ["en", "es", "fr", "pt"]) {
        return nil
      }
      first = k - (k + 1) mod 2
      return {one: words[first], more: words[first + 1], late: i > 6}
    }
  }
  return nil
}

fn a_unit(dimension, scale, offset, kind) {
  return {dimension: dimension, scale: scale, offset: offset, kind: kind}
}

# Every name that has a meaning in all programs, and for each the languages
# that it belongs to; nil is all of them.
fn every_name() {
  if len(EVERY_NAME) == 0 {
    for rows in [MEASURES, TEMPERATURES, PARTS, MONEY, NUMBERS] {
      for row in rows {
        note_names(row[-1])
      }
    }
    note_names(OTHER_MONEY)
    note_names(" | | " + SEN)
  }
  return EVERY_NAME
}

fn note_names(names) {
  for i, column in split(names, "|") {
    for name in split(column) {
      if i == 1 {
        EVERY_NAME[name] = nil
      } else if not has(EVERY_NAME, name) {
        EVERY_NAME[name] = [LANGUAGES[i - 1]]
      } else if EVERY_NAME[name] != nil {
        push(EVERY_NAME[name], LANGUAGES[i - 1])
      }
    }
  }
}

# Whether a word after a number is a unit that only the program knows.
fn is_own(name) {
  unit = resolve(name).unit
  return unit != nil and unit.kind == "own"
}

# The known unit that a name differs from only by its capital letters: KM is
# meant as km. nil if there is none.
fn in_other_case(name) {
  small = lower(name)
  return first_of(k => k != name and len(k) == len(name) and lower(k) == small)
}

# The first known unit by the alphabet for which this is true, or nil.
fn first_of(fits) {
  found = nil
  for name in keys(every_name()) {
    if fits(name) and (found == nil or name < found) {
      found = name
    }
  }
  return found
}

# The known unit that a name may be a slip for: KM → km, metrs → metre, 時 →
# 時間; or nil. People rarely get the first letter wrong, and files are not
# miles. `closest(name, names)` gives the name most like this one, and
# `distance(a, b)` how many letters of two names differ.
fn near(name, closest, distance) {
  found = nil
  if not is_ascii(name) {
    found = first_of(k => len(k) == len(name) + 1 and starts_with(k, name))
  }
  if found == nil {
    found = in_other_case(name)
  }
  if found != nil {
    return found
  }
  most = 2
  if len(name) <= 3 {
    return nil
  } else if len(name) <= 6 {
    most = 1
  }
  found = closest(name, filter(keys(every_name()), k => k[1] == name[1]))
  if found != nil and distance(name, found) <= most {
    return found
  }
}

fn is_ascii(text) {
  return all(chars(text), c => code_point(c) < 128)
}

# --------------------------------------------------------------- one name

# What a name after a number means: {number, unit, power}. `number` is what
# the value is multiplied by, and `unit` has a name and all that `known` says;
# it is nil for a number word. A name nobody knows is a unit of the
# program's own: 3 apples and 2 apples are 5 apples, but 2 oranges are
# something else.
fn resolve(name) {
  meaning = known(name)
  if meaning != nil {
    if has(meaning, "number") {
      return {number: meaning.number, unit: nil, power: 1}
    }
    return {number: 1, unit: unit_of(name, meaning), power: 1}
  }
  # m², km³
  power = index_of(POWERS, name[-1])
  if power != nil and len(name) > 1 {
    r = resolve(name[1..len(name) - 1])
    if r.unit != nil {
      return {number: r.number ^ power, unit: r.unit, power: r.power * power}
    }
  }
  # m2, cm3, s2: powers as people type them
  if (name[-1] == "2" or name[-1] == "3") and len(name) > 1 {
    short = name[1..len(name) - 1]
    meaning = known(short)
    if meaning != nil and has(meaning, "scale") and
        (meaning.dimension == DIMENSIONS.length or short == "s") {
      return {number: 1, unit: unit_of(short, meaning), power: num(name[-1])}
    }
  }
  # L/100km
  counted = count_in(name)
  if counted != nil {
    r = resolve(counted[2])
    if r.unit != nil and r.number == 1 and r.power == 1 and not (r.unit.kind in ["temperature", "part"]) {
      return {number: 1, unit: scaled(name, counted[1], r.unit), power: 1}
    }
  }
  # 万円, 千万円, 3億
  if name[1] in STARTS and len(name) > 1 {
    r = resolve(name[2..len(name)])
    r.number = r.number * known(name[1]).number
    return r
  }
  own = {dimension: only_of("#" + name), scale: 1, offset: 0, kind: "own"}
  return {number: 1, unit: unit_of(name, own), power: 1}
}

# The number and the name in 100km, as in L/100km; nil for other names.
fn count_in(name) {
  digits = join(take_while(chars(name), c => c >= "0" and c <= "9"))
  if digits == "" or len(digits) == len(name) or num(digits) == 0 {
    return nil
  }
  return [num(digits), name[len(digits) + 1..len(name)]]
}

# A number to a whole power; 1 when that is too large to hold, which nobody
# means.
fn to_power(number, power) {
  if number == 1 or abs(power) > 50000 {
    return 1
  }
  return number ^ power
}

fn unit_of(name, meaning) {
  return {
    name: name, dimension: meaning.dimension, scale: meaning.scale,
    offset: meaning.offset, kind: meaning.kind
  }
}

# 万円 as a unit to show: 25万円 * 12 is 300万円.
fn scaled(name, number, unit) {
  return {
    name: name, dimension: unit.dimension, scale: unit.scale * number,
    offset: unit.offset, kind: unit.kind
  }
}

# What a name after a number does to it: {number, terms}, where `terms` is the
# unit (see below) and `number` what the value is multiplied by. For m^3 the
# power is 3.
fn meant(name, power) {
  found = resolve(name)
  if found.unit == nil {
    return {number: to_power(found.number, power), terms: []}
  }
  power = found.power * power
  if found.number != 1 and power == 1 and found.unit.kind != "temperature" {
    # 万円 stays a unit of its own.
    return {number: 1, terms: [[scaled(name, found.number, found.unit), 1]]}
  }
  return {number: to_power(found.number, power / found.power), terms: [[found.unit, power]]}
}

# ------------------------------------------------- amounts in several parts

# What follows the first number of an amount that is written in parts, as in
# 1時間30分 or 3万5000円: [number, word] for every word, where the number is
# the text of the one before it, "" for the first word. nil if it is no such
# row of known words. Only the last one may be the program's own: 3万5000票.
fn parts_of(text) {
  parts = []
  number = ""
  rest = trim(text)
  while true {
    word = part_before(rest, " \t0123456789")
    if word == "" and (len(parts) == 0 or rest != "") {
      return nil
    }
    # 2024年1月5日 is a day, and no 2024 years.
    if word == "月" and len(parts) > 0 {
      return nil
    }
    if word != "" and is_own(word) {
      if len(word) < len(rest) or len(parts) == 0 or resolve(parts[-1][2]).unit != nil {
        return nil
      }
    }
    push(parts, [number, word])
    rest = without(rest, word)
    if rest == "" {
      break
    }
    number = join(take_while(chars(rest), c => c >= "0" and c <= "9" or c == "."))
    if number == "" {
      return nil
    }
    rest = without(rest, number)
  }
  if len(parts) == 1 {
    return nil
  }
  # m2 is one word, and so is A4.
  last = parts[2]
  if len(parts) == 2 and last[2] == "" {
    word = parts[1][2]
    if last[1] in ["2", "3"] and not is_own(word + last[1]) or
        len(word) == 1 and word >= "A" and word <= "Z" {
      return nil
    }
  }
  return parts
}

# The start of a text, up to the first character that is among those given.
fn part_before(text, ends) {
  return join(take_while(chars(text), c => not (c in ends)))
}

fn take_while(items, fits) {
  found = []
  for item in items {
    if not fits(item) {
      break
    }
    push(found, item)
  }
  return found
}

# What follows the start of a text, without spaces before it.
fn without(text, start) {
  if len(start) == len(text) {
    return ""
  }
  return trim(text[len(start) + 1..len(text)])
}

# Whether a word after a number has numbers inside, but is no amount: 時30分 in
# 12時30分. As a unit it would make 1時30分 of 12時30分 - 11時30分. Words such as
# x86 are units like any others. The word that is no unit that programs know, as
# 時, or "" if they are all known; nil if there is no such mistake.
fn no_amount(text) {
  found = []
  rest = text
  while rest != "" {
    word = part_before(rest, " \t.0123456789")
    if word == "" {
      rest = rest[2..len(rest)]
    } else {
      push(found, word)
      rest = without(rest, word)
    }
  }
  if len(found) == 0 or found[1] == trim(text) or not is_own(text) or
      is_ascii(found[1]) and is_own(found[1]) {
    return nil
  }
  for word in found {
    if is_own(word) {
      return word
    }
  }
  return ""
}

# m next to other units of time is a minute: 1h30m, 5m20s.
fn as_minute(word, other) {
  if word == "m" and other != "" {
    found = resolve(other)
    if found.unit != nil and found.power == 1 and found.unit.dimension == DIMENSIONS.time {
      return "min"
    }
  }
  return word
}

# Whether a number with `next` after it (or with no word) goes on with the
# amount that ended with `word`: the parts get smaller.
fn goes_on(word, next) {
  a = resolve(as_minute(word, next))
  if next == "" {
    return a.unit == nil and a.number != 1
  }
  b = resolve(as_minute(next, word))
  if a.unit == nil {
    return b.number < a.number and
      (b.unit == nil or not (b.unit.kind in ["part", "temperature"]))
  }
  if b.unit == nil or a.power != 1 or b.power != 1 or a.number != 1 or b.number != 1 {
    return false
  }
  return a.unit.kind in ["measure", "money"] and next != "月" and
    a.unit.dimension == b.unit.dimension and b.unit.scale < a.unit.scale
}

# The amount that numbers with a word after each, [number, word], add up to:
# 1時間30分 is 1時間 + 30分, and 3万5000円 is 3万円 + 5000円. {number, terms,
# count}, where `count` is how many of the parts belong to it; the others do
# not fit.
fn amount(parts) {
  count = 1
  while count < len(parts) and goes_on(parts[count][2], parts[count + 1][2]) {
    count += 1
  }
  total = 0
  term = nil
  for i in 1..count {
    number = parts[i][1]
    word = parts[i][2]
    if word == "" {
      total += number
      continue
    }
    if i > 1 {
      word = as_minute(word, parts[i - 1][2])
    } else if len(parts) > 1 {
      word = as_minute(word, parts[2][2])
    }
    found = resolve(word)
    number = number * found.number
    if found.unit != nil {
      if term == nil {
        term = [found.unit, found.power]
      }
      number = number * found.unit.scale / term[1].scale
    }
    total += number
  }
  if term == nil {
    return {number: total, terms: [], count: count}
  }
  # 3万5000円 is an amount in 万円, as 3万円 is.
  first = parts[1][2]
  if term[2] == 1 and all(chars(first), c => c in STARTS) {
    number = resolve(first).number
    unit = scaled(first + term[1].name, number, term[1])
    return {number: total / number, terms: [[unit, 1]], count: count}
  }
  return {number: total, terms: [term], count: count}
}

# -------------------------------------------------- several units together

# A unit such as km/h is a list of [unit, power].

fn dimension_of(terms) {
  all = {}
  for term in terms {
    all = times(all, raised(term[1].dimension, term[2]))
  }
  return all
}

fn scale_of(terms) {
  scale = 1
  for term in terms {
    scale = scale * to_power(term[1].scale, term[2])
  }
  return scale
}

fn times(a, b) {
  all = a + {}
  for base, power in b {
    all[base] = get(all, base, 0) + power
    if all[base] == 0 {
      remove(all, base)
    }
  }
  return all
}

fn raised(dimension, power) {
  all = {}
  if power != 0 {
    for base, n in dimension {
      all[base] = n * power
    }
  }
  return all
}

# The unit `terms` times the unit `others`, or divided by it when `sign` is
# -1: {number, terms}, where `number` is what the value is multiplied by,
# because units of one dimension become one: km * m is km² times 0.001.
fn combine(terms, others, sign) {
  terms = map(terms, term => [term[1], term[2]])
  others = map(others, term => [term[1], term[2] * sign])
  number = 1
  if len(terms) > 0 and len(others) > 0 {
    left = taken_apart(terms, others)
    right = taken_apart(others, terms)
    number = left.number * right.number
    terms = left.terms
    others = right.terms
  }
  for other in others {
    unit = other[1]
    power = other[2]
    at = place_for(terms, unit)
    if at == nil {
      push(terms, [unit, power])
    } else {
      if terms[at][1].name != unit.name {
        number = number * to_power(unit.scale / terms[at][1].scale, power)
      }
      terms[at][2] += power
    }
  }
  terms = filter(terms, term => term[2] != 0)
  for term in terms {
    counted = nil
    if term[2] > 0 {
      # Only L/100km: 50 L / 7.2 L/100km are 694 km.
      counted = count_in(term[1].name)
    }
    if counted != nil {
      number = number * to_power(counted[1], term[2])
      term[1] = resolve(counted[2]).unit
    }
  }
  if len(terms) > 1 {
    whole = in_one_word(terms)
    number = number * whole.number
    terms = whole.terms
  }
  if len(terms) == 1 and terms[1][2] == 1 and terms[1][1].kind == "part" {
    # 3割 stays a part of something, not 0.3.
    return {number: number, terms: terms}
  }
  dimension = dimension_of(terms)
  if len(dimension) == 0 {
    return {number: number * scale_of(terms), terms: []}
  }
  if len(terms) > 1 {
    for term in terms {
      if term[2] == 1 and term[1].dimension == dimension {
        return {number: number * scale_of(terms) / term[1].scale, terms: [term]}
      }
    }
  }
  return {number: number, terms: terms}
}

# The terms where a unit is taken apart (see MADE_OF) when one of its two parts
# cancels out with one of `others`: 60 mph * 2 h are 120 mi, 1500 W / 100 V are
# 15 A. {number, terms}
fn taken_apart(terms, others) {
  number = 1
  out = []
  for term in terms {
    found = nil
    if abs(term[2]) == 1 and term[1].kind == "measure" {
      found = parts_with(term, others)
    }
    if found == nil {
      push(out, term)
    } else {
      number = number * found.number
      out = out + found.terms
    }
  }
  return {number: number, terms: out}
}

fn parts_with(term, others) {
  sign = sign_of(term[1].name)
  if sign == nil {
    return nil
  }
  for made in MADE_OF {
    if made[1] == sign.sign {
      first = [by_sign(made[2], sign.group), made[3] * term[2]]
      second = [by_sign(made[4], sign.group), made[5] * term[2]]
      if any(others, other => cancels(first, other) or cancels(second, other)) {
        return {number: to_power(term[1].scale / scale_of([[first[1], made[3]], [second[1], made[5]]]), term[2]),
          terms: [first, second]}
      }
    }
  }
  return nil
}

fn cancels(part, other) {
  if other[1].dimension != part[1].dimension or other[2] * part[2] > 0 {
    return false
  }
  # 300 kWh/day is what a house needs, but 6 kWh in 5 h are 1.2 kW.
  return part[1].name != "h" or part[2] < 0 or other[1].scale <= 3600
}

# The terms with two units as one word where there is one: W·h is Wh.
fn in_one_word(terms) {
  for i, first in terms {
    sign = nil
    if abs(first[2]) == 1 and first[1].kind == "measure" {
      sign = sign_of(first[1].name)
    }
    if sign != nil {
      for j, second in terms {
        if second[2] == first[2] and second[1].kind == "measure" and j != i {
          for made in MADE_OF {
            if made[2] == sign.sign and made[5] == 1 {
              part = by_sign(made[4], 1)
              # W·s is J, and what is longer than seconds becomes hours.
              if second[1].dimension == part.dimension and (part.dimension != DIMENSIONS.time or
                  (second[1].scale >= 60) == (part.scale == 3600)) {
                whole = by_sign(made[1], sign.group)
                number = to_power(first[1].scale * second[1].scale / whole.scale, first[2])
                rest = []
                for k, term in terms {
                  if k == i {
                    push(rest, [whole, first[2]])
                  } else if k != j {
                    push(rest, term)
                  }
                }
                return {number: number, terms: rest}
              }
            }
          }
        }
      }
    }
  }
  return {number: 1, terms: terms}
}

# The sign of a measure that all languages share, and which group of its names
# (see MEASURES) this one is in: \{sign: "kW", group: 3\} for キロワット.
fn sign_of(name) {
  wanted = " " + name + " "
  for row in MEASURES {
    if contains(row[3], wanted) {
      groups = split(row[3], "|")
      for i, group in groups {
        if contains(group, wanted) {
          return {sign: split(trim(groups[1]), " ")[1], group: i}
        }
      }
    }
  }
  return nil
}

# The measure with this sign, by its name in a group if it has one there.
fn by_sign(sign, group) {
  for row in MEASURES {
    if starts_with(row[3], " " + sign + " ") {
      groups = split(row[3], "|")
      if group > 1 and len(groups) >= group and trim(groups[group]) != "" {
        sign = split(trim(groups[group]), " ")[1]
      }
      return resolve(sign).unit
    }
  }
}

# Which one of the terms a unit is added to: the one of its name, or one that
# measures the same. nil if there is none.
fn place_for(terms, unit) {
  for i, term in terms {
    if term[1].name == unit.name {
      return i
    }
  }
  if unit.kind == "temperature" {
    return nil
  }
  for i, term in terms {
    if term[2] != 0 and term[1].kind != "temperature" and term[1].dimension == unit.dimension {
      return i
    }
  }
}

# --------------------------------------------------------- what a unit is

# A dimension in words: "length", or "money (USD)". `say(text, values)` is what
# puts such words in the language of the reader.
fn described(dimension, say) {
  if len(dimension) == 0 {
    return say("plain number", [])
  }
  for name, parts in DIMENSIONS {
    if parts == dimension {
      return say(name, [])
    }
  }
  bases = sorted(keys(dimension))
  if len(bases) == 1 and dimension[bases[1]] == 1 {
    base = bases[1]
    if starts_with(base, "¤") {
      return say("money (\{\})", [base[2..len(base)]])
    }
    if starts_with(base, "#") {
      return base[2..len(base)]
    }
  }
  # Anything else in base units: kg·m/s.
  above = []
  below = []
  for base in bases {
    power = dimension[base]
    if power > 0 {
      push(above, base_name(base) + superscript(power))
    } else {
      push(below, base_name(base) + superscript(-power))
    }
  }
  shown = join(above, "·")
  if len(above) == 0 {
    shown = "1"
  }
  if len(below) > 0 {
    shown = shown + "/" + join(below, "·")
  }
  return shown
}

fn base_name(base) {
  if has(BASES, base) {
    return BASES[base]
  }
  if starts_with(base, "¤") or starts_with(base, "#") {
    return base[2..len(base)]
  }
  return base
}

fn superscript(power) {
  if power == 1 {
    return ""
  }
  return join(map(chars(str(power)), d => RAISED[num(d) + 1]))
}
