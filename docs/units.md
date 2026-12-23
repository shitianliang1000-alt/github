# 単位 / Units

<!-- language/make_units.lang が language/units.lang から作ります。直接編集せず、`lang language/make_units.lang` で作り直してください。 -->
<!-- Written by language/make_units.lang from language/units.lang: do not edit by hand; run `lang language/make_units.lang`. -->

数のすぐ後に書ける単位の一覧です。どの名前も、どの言語のプログラムでも使えて、同じ意味になります。ここに無い言葉は、そのプログラムだけの単位になります（`3 りんご`）。規則は[仕様](spec.ja.md#単位)にあります。

The units that can follow a number. Every name works in every program, whatever its language, and means the same there. A word that is not here is a unit of the program's own: `3 apples`. The rules are in the [specification](spec.en.md#units).

`km²` と `km2`、`m³` と `m3` のようにも、`km/h` や `円/kWh` のように組み合わせても書けます。

`km²` or `km2` and `m³` or `m3` work too, and so do combinations such as `km/h` and `$/kWh`.

## 長さ / Length

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 m | `m` | `meter` `meters` `metre` `metres` | `メートル` | `米` | `미터` | `metro` `metros` | `mètre` `mètres` | `metro` `metros` |
| 1000 m | `km` | `kilometer` `kilometers` `kilometre` `kilometres` | `キロメートル` | `公里` | `킬로미터` | `kilómetro` `kilómetros` | `kilomètre` `kilomètres` | `quilômetro` `quilômetros` `quilómetro` `quilómetros` |
| 0.01 m | `cm` | `centimeter` `centimeters` `centimetre` `centimetres` | `センチ` `センチメートル` | `厘米` | `센티미터` | `centímetro` `centímetros` | `centimètre` `centimètres` | `centímetro` `centímetros` |
| 0.001 m | `mm` | `millimeter` `millimeters` `millimetre` `millimetres` | `ミリ` `ミリメートル` | `毫米` | `밀리미터` | `milímetro` `milímetros` | `millimètre` `millimètres` | `milímetro` `milímetros` |
| 0.000001 m | `μm` `µm` `um` | `micrometer` | `マイクロメートル` |  |  |  |  |  |
| 0.000000001 m | `nm` | `nanometer` | `ナノメートル` |  |  |  |  |  |
| 0.0254 m |  | `inch` `inches` | `インチ` | `英寸` | `인치` | `pulgada` `pulgadas` | `pouce` `pouces` | `polegada` `polegadas` |
| 0.3048 m | `ft` | `foot` `feet` | `フィート` | `英尺` | `피트` |  | `pied` `pieds` | `pé` `pés` |
| 0.9144 m | `yd` | `yard` `yards` | `ヤード` | `码` | `야드` | `yarda` `yardas` | `yard` `yards` | `jarda` `jardas` |
| 1609.344 m | `mi` | `mile` `miles` | `マイル` | `英里` | `마일` | `milla` `millas` |  | `milha` `milhas` |
| 1852 m | `nmi` |  | `海里` | `海里` |  |  |  |  |
| 10/33 m |  |  | `尺` |  |  |  |  |  |
| 1/33 m |  |  | `寸` |  |  |  |  |  |

## 面積 / Area

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 m² |  |  | `平米` `平方メートル` | `平方米` `平米` | `제곱미터` |  |  |  |
| 10000 m² | `ha` | `hectare` `hectares` | `ヘクタール` | `公顷` | `헥타르` | `hectárea` `hectáreas` | `hectare` `hectares` | `hectare` `hectares` |
| 4046.8564224 m² |  | `acre` `acres` | `エーカー` | `英亩` | `에이커` | `acre` `acres` | `acre` `acres` | `acre` `acres` |
| 400/121 m² |  |  | `坪` |  | `평` |  |  |  |
| 1.62 m² |  |  | `畳` |  |  |  |  |  |

## 体積 / Volume

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 0.001 m³ | `L` `l` | `liter` `liters` `litre` `litres` | `リットル` | `公升` | `리터` | `litro` `litros` | `litre` `litres` | `litro` `litros` |
| 0.000001 m³ | `mL` `ml` `cc` | `milliliter` `milliliters` `millilitre` `millilitres` | `ミリリットル` | `毫升` | `밀리리터` | `mililitro` `mililitros` | `millilitre` `millilitres` | `mililitro` `mililitros` |
| 0.0001 m³ | `dL` `dl` |  | `デシリットル` |  |  |  |  |  |
| 1 m³ | `kL` `kl` |  |  |  |  |  |  |  |
| 0.003785411784 m³ | `gal` | `gallon` `gallons` | `ガロン` | `加仑` | `갤런` | `galón` `galones` | `gallon` `gallons` | `galão` `galões` |
| 0.0002365882365 m³ |  | `cup` `cups` |  |  |  |  |  |  |
| 0.00001478676478125 m³ |  | `tbsp` `tablespoon` `tablespoons` |  |  |  |  |  |  |
| 0.00000492892159375 m³ |  | `tsp` `teaspoon` `teaspoons` |  |  |  |  |  |  |
| 0.0000295735295625 m³ |  | `floz` `fl_oz` |  |  |  |  |  |  |
| 0.0002 m³ |  |  | `カップ` |  | `컵` |  |  |  |
| 0.000015 m³ |  |  | `大さじ` |  |  |  |  |  |
| 0.000005 m³ |  |  | `小さじ` |  |  |  |  |  |
| 2401/1331000 m³ |  |  | `升` |  |  |  |  |  |
| 2401/13310000 m³ |  |  | `合` |  |  |  |  |  |

## 重さ / Mass

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 kg | `kg` | `kilogram` `kilograms` `kilo` `kilos` | `キログラム` | `公斤` | `킬로그램` | `kilogramo` `kilogramos` `kilo` `kilos` | `kilogramme` `kilogrammes` `kilo` `kilos` | `quilograma` `quilogramas` `quilo` `quilos` |
| 0.001 kg | `g` | `gram` `grams` | `グラム` | `克` | `그램` | `gramo` `gramos` | `gramme` `grammes` | `grama` `gramas` |
| 0.000001 kg | `mg` | `milligram` `milligrams` | `ミリグラム` | `毫克` | `밀리그램` | `miligramo` `miligramos` | `milligramme` `milligrammes` | `miligrama` `miligramas` |
| 0.000000001 kg | `μg` `µg` `ug` | `microgram` |  |  |  |  |  |  |
| 1000 kg | `t` | `tonne` `tonnes` | `トン` | `吨` | `톤` | `tonelada` `toneladas` | `tonne` `tonnes` | `tonelada` `toneladas` |
| 0.45359237 kg | `lb` `lbs` | `pound` `pounds` |  |  |  |  |  |  |
| 0.028349523125 kg | `oz` | `ounce` `ounces` | `オンス` | `盎司` | `온스` | `onza` `onzas` |  | `onça` `onças` |

## 時間 / Time

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 s | `s` `sec` `secs` | `second` `seconds` | `秒` | `秒` | `초` | `segundo` `segundos` | `seconde` `secondes` | `segundo` `segundos` |
| 0.001 s | `ms` | `millisecond` `milliseconds` | `ミリ秒` | `毫秒` | `밀리초` | `milisegundo` `milisegundos` | `milliseconde` `millisecondes` | `milissegundo` `milissegundos` |
| 0.000001 s | `μs` `µs` `us` | `microsecond` `microseconds` |  |  |  |  |  |  |
| 0.000000001 s | `ns` | `nanosecond` `nanoseconds` |  |  |  |  |  |  |
| 60 s | `min` `mins` | `minute` `minutes` | `分` | `分钟` `分` | `분` | `minuto` `minutos` | `minute` `minutes` | `minuto` `minutos` |
| 3600 s | `h` `hr` `hrs` | `hour` `hours` | `時間` | `小时` | `시간` | `hora` `horas` | `heure` `heures` | `hora` `horas` |
| 86400 s |  | `day` `days` | `日` `日間` | `天` `日` | `일` | `día` `días` `dia` `dias` | `jour` `jours` | `dia` `dias` |
| 604800 s | `wk` | `week` `weeks` | `週` `週間` | `周` | `주` | `semana` `semanas` | `semaine` `semaines` | `semana` `semanas` |
| 2628000 s |  | `month` `months` | `か月` `ヶ月` `カ月` `ヵ月` `月` | `个月` `月` | `개월` `달` | `mes` `meses` | `mois` | `mês` `meses` |
| 31536000 s | `yr` `yrs` | `year` `years` | `年` | `年` | `년` | `año` `años` | `an` `ans` `année` `années` | `ano` `anos` |

## 速さ / Speed

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 0.44704 m/s | `mph` |  |  |  |  |  |  |  |
| 463/900 m/s | `kn` | `knot` `knots` | `ノット` | `节` | `노트` |  |  |  |

## エネルギー / Energy

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 J | `J` | `joule` `joules` | `ジュール` | `焦耳` | `줄` | `joule` `joules` | `joule` `joules` | `joule` `joules` |
| 1000 J | `kJ` |  |  |  |  |  |  |  |
| 1000000 J | `MJ` |  |  |  |  |  |  |  |
| 4.184 J | `cal` | `calorie` `calories` | `カロリー` | `卡` | `칼로리` |  |  |  |
| 4184 J | `kcal` |  | `キロカロリー` | `千卡` | `킬로칼로리` |  |  |  |
| 3600 J | `Wh` |  |  |  |  |  |  |  |
| 3600000 J | `kWh` |  | `キロワット時` | `度电` | `킬로와트시` |  |  |  |
| 3600000000 J | `MWh` |  |  |  |  |  |  |  |
| 3600000000000 J | `GWh` |  |  |  |  |  |  |  |

## 仕事率（電力） / Power

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 W | `W` | `watt` `watts` | `ワット` | `瓦` | `와트` | `vatio` `vatios` | `watt` `watts` | `watt` `watts` |
| 0.001 W | `mW` |  |  |  |  |  |  |  |
| 1000 W | `kW` | `kilowatt` `kilowatts` | `キロワット` | `千瓦` | `킬로와트` | `kilovatio` `kilovatios` | `kilowatt` `kilowatts` | `quilowatt` `quilowatts` |
| 1000000 W | `MW` |  |  |  |  |  |  |  |
| 1000000000 W | `GW` |  |  |  |  |  |  |  |

## 電流 / Electric current

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 A | `A` `amp` `amps` | `ampere` `amperes` | `アンペア` | `安培` | `암페어` | `amperio` `amperios` | `ampère` `ampères` | `ampere` `amperes` |
| 0.001 A | `mA` |  |  |  |  |  |  |  |

## 電気量 / Electric charge

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 3600 A·s | `Ah` |  |  |  |  |  |  |  |
| 3.6 A·s | `mAh` |  |  |  |  |  |  |  |

## 電圧 / Voltage

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 V | `V` | `volt` `volts` | `ボルト` | `伏特` | `볼트` | `voltio` `voltios` | `volt` `volts` | `volt` `volts` |
| 0.001 V | `mV` |  |  |  |  |  |  |  |
| 1000 V | `kV` |  |  |  |  |  |  |  |

## 周波数 / Frequency

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 Hz | `Hz` | `hertz` | `ヘルツ` | `赫兹` | `헤르츠` | `hertz` | `hertz` | `hertz` |
| 1000 Hz | `kHz` |  |  |  |  |  |  |  |
| 1000000 Hz | `MHz` |  |  |  |  |  |  |  |
| 1000000000 Hz | `GHz` |  |  |  |  |  |  |  |

## 圧力 / Pressure

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 Pa | `Pa` | `pascal` | `パスカル` | `帕` | `파스칼` | `pascal` | `pascal` | `pascal` |
| 100 Pa | `hPa` |  | `ヘクトパスカル` | `百帕` | `헥토파스칼` |  |  |  |
| 1000 Pa | `kPa` |  |  |  |  |  |  |  |
| 1000000 Pa | `MPa` |  |  |  |  |  |  |  |
| 101325 Pa | `atm` |  | `気圧` |  |  |  |  |  |

## データ量 / Data size

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 bit |  | `bit` `bits` | `ビット` | `比特` | `비트` | `bit` `bits` | `bit` `bits` | `bit` `bits` |
| 8 bit | `B` | `byte` `bytes` | `バイト` | `字节` | `바이트` | `byte` `bytes` | `octet` `octets` | `byte` `bytes` |
| 8000 bit | `kB` `KB` |  |  |  |  |  |  |  |
| 8000000 bit | `MB` |  |  |  |  |  |  |  |
| 8000000000 bit | `GB` |  |  |  |  |  |  |  |
| 8000000000000 bit | `TB` |  |  |  |  |  |  |  |
| 8000000000000000 bit | `PB` |  |  |  |  |  |  |  |
| 8192 bit | `KiB` |  |  |  |  |  |  |  |
| 8388608 bit | `MiB` |  |  |  |  |  |  |  |
| 8589934592 bit | `GiB` |  |  |  |  |  |  |  |
| 8796093022208 bit | `TiB` |  |  |  |  |  |  |  |
| 1000 bit | `kbit` |  |  |  |  |  |  |  |
| 1000000 bit | `Mbit` |  |  |  |  |  |  |  |
| 1000000000 bit | `Gbit` |  |  |  |  |  |  |  |

## 通信速度 / Data rate

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 bit/s | `bps` |  |  |  |  |  |  |  |
| 1000 bit/s | `kbps` |  |  |  |  |  |  |  |
| 1000000 bit/s | `Mbps` |  |  |  |  |  |  |  |
| 1000000000 bit/s | `Gbps` |  |  |  |  |  |  |  |

## 角度 / Angle

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 ° | `°` `deg` |  |  |  |  |  |  |  |

## 温度 / Temperature

| 絶対温度では / In kelvins | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| (0 + x) × 1 K | `K` | `kelvin` | `ケルビン` |  |  | `kelvin` | `kelvin` | `kelvin` |
| (273.15 + x) × 1 K | `°C` `℃` `degC` | `celsius` | `摂氏` | `摄氏度` | `섭씨` |  |  |  |
| (459.67 + x) × 5/9 K | `°F` `℉` `degF` | `fahrenheit` | `華氏` | `华氏度` | `화씨` |  |  |  |

温度は目盛りの上の点です。`20°C + 5°C` は 25°C で、別の目盛りとは足せません。

A temperature is a point on its scale: `20 °C + 5 °C` is 25 °C, and one of another scale cannot be added.

## 割合 / Parts of a whole

| 大きさ / Worth | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 0.01 | `%` | `percent` | `パーセント` | `百分比` | `퍼센트` |  |  |  |
| 0.1 |  |  | `割` |  |  |  |  |  |

## お金 / Money

| 通貨 / Currency | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| JPY | `¥` `JPY` | `yen` | `円` | `日元` | `엔` | `yen` `yenes` | `yen` `yens` | `iene` `ienes` |
| 0.01 JPY |  |  | `銭` |  |  |  |  |  |
| USD | `$` `US$` `USD` | `dollar` `dollars` | `ドル` | `美元` | `달러` | `dólar` `dólares` | `dollar` `dollars` | `dólar` `dólares` |
| EUR | `€` `EUR` | `euro` `euros` | `ユーロ` | `欧元` | `유로` | `euro` `euros` | `euro` `euros` | `euro` `euros` |
| GBP | `£` `GBP` |  |  | `英镑` | `파운드` |  |  |  |
| CNY | `CNY` `RMB` | `yuan` | `元` `人民元` | `元` `人民币` | `위안` | `yuan` `yuanes` | `yuan` `yuans` | `yuan` `yuans` |
| KRW | `₩` `KRW` | `won` | `ウォン` | `韩元` | `원` | `won` `wones` | `won` `wons` | `won` `wons` |
| INR | `₹` `INR` | `rupee` `rupees` | `ルピー` | `卢比` | `루피` |  |  |  |
| BRL | `R$` `BRL` |  |  |  |  | `real` `reales` |  | `real` `reais` |

ほかに / Also: `CHF` `CAD` `AUD` `NZD` `HKD` `SGD` `TWD` `THB` `VND` `PHP` `IDR` `MYR` `MXN` `SEK` `NOK` `DKK` `ZAR` `TRY` `SAR` `AED` `PLN` `CZK` `HUF` `ILS` `EGP` `NGN` `KES` `ARS` `CLP` `COP` `PEN` `PKR` `BDT` `LKR` `RUB` `UAH`

通貨どうしは換算しません（為替レートは変わるからです）。レートを知っているプログラムは `$5 * 150円/$` のように書けます。

Lang converts no currencies, because rates change. A program that has a rate can write `$5 * 150円/$`.

## 数を表す言葉 / Words for numbers

| 値 / Value | 記号 / Signs | English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|---|---|
| 1 | `pcs` `pc` | `piece` `pieces` `times` | `個` `人` `回` `本` `枚` `匹` `冊` `台` `件` `杯` `箱` `袋` `着` `足` `軒` `頭` `羽` `粒` `錠` `名` `点` `つ` `歳` `才` `階` `番` `倍` `個目` `回目` | `个` `次` `位` `人` `件` `台` `本` `杯` `箱` `袋` `匹` `粒` `名` `倍` | `개` `명` `번` `살` | `pieza` `piezas` `unidad` `unidades` `vez` `veces` | `pièce` `pièces` `unité` `unités` `fois` | `peça` `peças` `unidade` `unidades` `vez` `vezes` |
| 12 |  | `dozen` | `ダース` | `打` |  | `docena` `docenas` | `douzaine` `douzaines` | `dúzia` `dúzias` |
| 10 |  |  | `十` | `十` |  |  |  |  |
| 100 |  | `hundred` | `百` | `百` | `백` |  |  |  |
| 1000 |  | `thousand` | `千` | `千` | `천` |  |  |  |
| 10000 |  |  | `万` `萬` | `万` `萬` | `만` |  |  |  |
| 1000000 |  | `million` |  |  |  | `millón` `millones` | `million` `millions` | `milhão` `milhões` |
| 100000000 |  |  | `億` | `亿` | `억` |  |  |  |
| 1000000000 |  | `billion` |  |  |  |  | `milliard` `milliards` | `bilhão` `bilhões` |
| 1000000000000 |  | `trillion` | `兆` |  |  |  |  | `trilhão` `trilhões` |
| 10000000000000000 |  |  | `京` |  |  |  |  |  |

1 の行は、何を数えたかを示すだけの言葉です。`3個` は 3 です。ほかの行の言葉は、単位の前にも書けます: `3万円`、`$2.5 million`。

The words in the row of 1 only say what is counted: `3 pieces` is 3. Those in the other rows can stand before a unit in Japanese, Chinese and Korean (`3万円`), and after an amount of money (`$2.5 million`).

## 載せていない言葉 / Words that are left out

言語によって意味の違う言葉は、間違いのもとになるので単位にしていません。`mil`（スペイン語とポルトガル語では 1000、英語では 100 万や 1000 分の 1 インチ）、`billón`（10¹² だが 10⁹ の意味でも使われる）、`libra`・`livre`（重さとお金）、`once`（フランス語のオンス、スペイン語の 11）、`pie`（スペイン語のフィート、英語のパイ）などです。

Words that mean something else in another language are no units, because they would lead to mistakes: `mil` (1000 in Spanish and Portuguese, a million or a thousandth of an inch in English), `billón` (10¹², but also used for 10⁹), `libra` and `livre` (weight and money), `once` (an ounce in French, eleven in Spanish), `pie` (a foot in Spanish) and others.
