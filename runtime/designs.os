# What a program can change about how its windows look, and the words for it:
# design(background: "#f6efe3", font: "serif"), heading("Menu", size: 34).
#
# Programs with windows have this file in them (see looks.os), and
# ../language offers the words while somebody writes. So it imports nothing.

# Each thing that can be changed: what kind of value it has, and its names in
# the order of words.LANGUAGES. The first name of each language is the one that
# is offered, and the first of all the one that the other files use. Every name
# works in every program.
let PROPERTIES = [
  ["colors", "color colour accent | 色 アクセント色 | 颜色 顏色 主色 | 색 색깔 색상 | color | couleur | cor"],
  ["color", "text_color text_colour | 文字色 文字の色 | 文字颜色 文字顏色 | 글자색 | color_de_texto color_del_texto | couleur_du_texte couleur_de_texte | cor_do_texto"],
  ["ground", "background background_color | 背景 背景色 背景の色 | 背景 背景色 背景颜色 | 배경 배경색 | fondo color_de_fondo | fond couleur_de_fond arrière_plan | fundo cor_de_fundo"],
  ["number", "size font_size text_size | 大きさ 文字の大きさ サイズ | 大小 字号 字體大小 字体大小 | 크기 글자크기 | tamaño tamano | taille | tamanho"],
  ["font", "font typeface font_family | 書体 フォント | 字体 字體 | 글꼴 폰트 서체 | fuente tipo_de_letra | police | fonte"],
  ["weight", "bold weight font_weight | 太字 太さ | 粗体 粗體 加粗 | 굵게 굵기 | negrita | gras | negrito"],
  ["switch", "italic | 斜体 イタリック | 斜体 斜體 | 기울임 | cursiva itálica | italique | itálico italico"],
  ["switch", "underline | 下線 | 下划线 下劃線 | 밑줄 | subrayado | souligné souligne | sublinhado"],
  ["align", "align alignment text_align | そろえ 揃え 位置 | 对齐 對齊 | 정렬 | alineación alineacion alinear | alignement aligner | alinhamento alinhar"],
  ["number", "line_height line_spacing | 行間 | 行距 行间距 | 줄간격 | interlineado | interligne | entrelinha"],
  ["any number", "letter_spacing | 字間 文字間 | 字距 字间距 | 자간 | interletrado | interlettrage | espaçamento_de_letras"],
  ["number", "corners corner radius border_radius | 角 角丸 角の丸み | 圆角 圓角 | 모서리 둥글기 | esquinas | coins arrondi | cantos"],
  ["border", "border outline | 枠線 枠 | 边框 邊框 | 테두리 | borde | bordure contour | borda contorno"],
  ["shadow", "shadow | 影 | 阴影 陰影 | 그림자 | sombra | ombre | sombra"],
  ["sides", "padding | 余白 内側の余白 パディング | 内边距 內邊距 | 안쪽여백 여백 | relleno | marge_intérieure marge_interieure | preenchimento"],
  ["sides", "margin | 外側の余白 外余白 マージン | 外边距 外邊距 | 바깥여백 | margen | marge | margem"],
  ["number", "gap spacing | 間隔 すき間 隙間 | 间距 間距 | 간격 | espacio separación separacion | espacement écart | espaço espaçamento espaco"],
  ["room", "width | 幅 横幅 | 宽度 寬度 | 너비 폭 | ancho anchura | largeur | largura"],
  ["room", "height | 高さ | 高度 | 높이 | alto altura | hauteur | altura"],
  ["count", "columns | 列 列の数 | 列数 列數 | 열 | columnas | colonnes | colunas"],
  ["theme", "theme mode | テーマ 明るさ | 主题 主題 | 테마 | tema | thème theme | tema"],
  ["text", "css | css | css | css | css | css | css"]
]

# The functions that make something to look at, by their English names. These,
# `window` and `design` take designs.
let THINGS = [
  "button", "row", "card", "heading", "image", "checkbox", "slider", "select", "table", "chart",
  "line_chart", "show_big", "input", "print"
]
# What only some of them have.
let ONLY = {gap: ["window", "card", "row"], columns: ["window", "card"], theme: ["window"]}

# The words that some of them have as their values. A font can have any other
# name too: that of one on the computer.
let VALUES = {
  align: [
    "left start | 左 左寄せ 左揃え | 左 左对齐 左對齊 | 왼쪽 | izquierda | gauche à_gauche | esquerda",
    "center centre middle | 中央 真ん中 まんなか 中央揃え | 居中 中间 中間 | 가운데 중앙 | centro centrado | centre centré | centro centralizado",
    "right end | 右 右寄せ 右揃え | 右 右对齐 右對齊 | 오른쪽 | derecha | droite à_droite | direita"
  ],
  theme: [
    "light bright day | 明るい 昼 ライト | 明亮 浅色 | 밝은 밝게 라이트 | claro | clair | claro",
    "dark night | 暗い 夜 ダーク | 黑暗 深色 | 어두운 어둡게 다크 | oscuro | sombre | escuro",
    "auto automatic | 自動 | 自动 自動 | 자동 | automático automatico | automatique | automático automatico"
  ],
  font: [
    "sans sans_serif gothic | ゴシック ゴシック体 | 黑体 黑體 | 고딕 고딕체 | sin_serifa | sans_empattement | sem_serifa",
    "serif | 明朝 明朝体 | 宋体 宋體 | 명조 명조체 바탕 | con_serifa serifa | avec_empattement | com_serifa serifa",
    "rounded round | 丸ゴシック 丸ゴ 丸文字 | 圆体 圓體 | 둥근고딕 | redondeada | arrondie | arredondada",
    "mono monospace typewriter | 等幅 | 等宽 等寬 | 고정폭 | monoespaciada | chasse_fixe | monoespaçada monoespacada",
    "handwriting handwritten | 手書き 手書き風 | 手写 手寫 手写体 | 손글씨 | manuscrita | manuscrite | manuscrita"
  ],
  ground: ["none transparent | なし 透明 | 无 無 透明 | 없음 투명 | ninguno transparente | aucun transparent | nenhum transparente"]
}

# Every name as programs may write it, and what it stands for.
let KNOWN = {}
let KINDS = {}
let MEANT = {}

for one in PROPERTIES {
  for name in names_of(one[2]) {
    if not has(KNOWN, name) {
      KNOWN[name] = first_of(one[2])
    }
  }
  KINDS[first_of(one[2])] = one[1]
}
for kind in keys(VALUES) {
  for names in VALUES[kind] {
    for name in names_of(names) {
      MEANT[kind + " " + name] = first_of(names)
    }
  }
}

fn names_of(names) {
  return split(replace(names, " | ", " "), " ")
}

fn first_of(names) {
  return split(names, " ")[1]
}

# What a name stands for: "size" for 大きさ, or nil.
fn property(name) {
  return get(KNOWN, lower(name))
}

# What kind of value it has, given what its name stands for.
fn takes(name) {
  return KINDS[name]
}

# What a word stands for as a value of this kind: "center" for "中央", or nil.
fn meant(kind, word) {
  return get(MEANT, kind + " " + replace(replace(lower(trim(word)), " ", "_"), "-", "_"))
}

# The names that are offered in a language: "en", "ja" …
fn names_in(code) {
  return map(PROPERTIES, one => name_in(one[2], code))
}

# The words that a kind of value has in a language.
fn words_in(kind, code) {
  return map(VALUES[kind], names => replace(name_in(names, code), "_", " "))
}

# The name of a property in a language, given what it stands for.
fn name_for(name, code) {
  for one in PROPERTIES {
    if first_of(one[2]) == name {
      return name_in(one[2], code)
    }
  }
  return name
}

fn name_in(names, code) {
  language = index_of(["en", "ja", "zh", "ko", "es", "fr", "pt"], code)
  return first_of(split(names, " | ")[language])
}
