# The library of an editor: what there is to choose from and to put into a
# program, for somebody who does not know the words yet. It has parts for
# windows, a few lines each that work at once; what can be changed about how
# things look; and the words of Osumium in groups. placing.os puts what somebody
# chooses into the program.
#
# Each thing has an `id`:
#
#   part:button      one of the parts below
#   look:background  something that a design can have (see designing.os)
#   word:round       a function
#   block:if         something with a block of its own; "else" for if and else
#   sign:and         a keyword that stands in an expression, or alone
#   unit:km
#   color:green

import "designing"
import "kana"
import "languages"
import "matrices"
import "messages"
import "outlines"
import "translate"
import "windows"
import "words"
import "../runtime/designs"
import "../runtime/tones"
import "../runtime/units"

# Titles and names are in the order of words.LANGUAGES.
let TITLES = {
  frame: "Window | 画面 | 窗口 | 창 | Ventana | Fenêtre | Janela",
  fields: "Fields | 入力 | 输入 | 입력 | Campos | Champs | Campos",
  actions: "Actions | 動き | 动作 | 동작 | Acciones | Actions | Ações",
  results: "Results | 結果 | 结果 | 결과 | Resultados | Résultats | Resultados",
  look: "Look | 見た目 | 外观 | 모양 | Aspecto | Apparence | Aparência",
  calculations: "Calculation | 計算 | 计算 | 계산 | Cálculo | Calcul | Cálculo",
  blocks: "Building blocks | 組み立て | 结构 | 구조 | Estructura | Structure | Estrutura",
  signs: "Conditions and values | 条件と値 | 条件与值 | 조건과 값 | Condiciones y valores | Conditions et valeurs | Condições e valores",
  units: "Units | 単位 | 单位 | 단위 | Unidades | Unités | Unidades",
  colors: "Colors | 色 | 颜色 | 색 | Colores | Couleurs | Cores",
  "Output and input": "Output and input | 表示と入力 | 显示与输入 | 출력과 입력 | Mostrar y preguntar | Afficher et demander | Mostrar e perguntar",
  "Kinds and conversion": "Kinds and conversion | 種類と変換 | 类型与转换 | 종류와 변환 | Tipos y conversión | Types et conversion | Tipos e conversão",
  "Numbers": "Numbers | 数 | 数 | 숫자 | Números | Nombres | Números",
  "Lists": "Lists | リスト | 列表 | 목록 | Listas | Listes | Listas",
  "Maps": "Maps | 辞書 | 字典 | 사전 | Diccionarios | Dictionnaires | Dicionários",
  "Text": "Text | 文字列 | 文字 | 글자 | Texto | Texte | Texto",
  "Date and time": "Date and time | 日付と時刻 | 日期与时间 | 날짜와 시간 | Fecha y hora | Date et heure | Data e hora",
  "Data formats": "Data formats | データ形式 | 数据格式 | 데이터 형식 | Formatos de datos | Formats de données | Formatos de dados",
  "Files and environment": "Files | ファイル | 文件 | 파일 | Archivos | Fichiers | Arquivos",
  matrices: "Matrices | 行列 | 矩阵 | 행렬 | Matrices | Matrices | Matrizes"
}

# The parts of windows. `code` is what goes into a window, with the names of
# WORDS below, and `ja` the same in the order of Japanese words where that is
# another one. `before` goes above the window: what has to stay while the
# window is drawn again and again. The `names` are variables that the part
# makes: when the program has one of them already, it gets a number. `select`
# is what somebody will want to change first. `word` is the function that the
# part shows how to use.
let PARTS = [
  {
    id: "window", group: "frame", word: "window",
    name: "Window | 画面 | 窗口 | 창 | Ventana | Fenêtre | Janela",
    code: "window \"My window\" \{\n  print \"Hello!\"\n\}", select: "My window"
  },
  {
    id: "heading", group: "frame", word: "heading",
    name: "Heading | 見出し | 标题 | 제목 | Encabezado | Titre | Título",
    code: "heading \"Heading\"", select: "Heading"
  },
  {
    id: "text", group: "frame", word: "print",
    name: "Text | 文章 | 文字 | 글 | Texto | Texte | Texto",
    code: "print \"Hello!\"", select: "Hello!"
  },
  {
    id: "photo", group: "frame", word: "image",
    name: "Photo | 写真 | 照片 | 사진 | Foto | Photo | Foto",
    code: "image(FILE, \"Photo\")", select: "Photo", permission: "files.read"
  },
  {
    id: "card", group: "frame", word: "card",
    name: "Card | カード | 卡片 | 카드 | Tarjeta | Carte | Cartão",
    code: "card \"Details\" \{\n  print \"Write here.\"\n\}", select: "Details"
  },
  {
    id: "row", group: "frame", word: "row",
    name: "Side by side | 横並び | 横排 | 가로줄 | En fila | En rangée | Lado a lado",
    code: "row \{\n  button \"Yes\" \{ print \"Yes\" \}\n  button \"No\" \{ print \"No\" \}\n\}", select: "Yes"
  },
  {
    id: "number", group: "fields", word: "input",
    name: "Number | 数 | 数字 | 숫자 | Número | Nombre | Número",
    en: "a field for a number. The window is worked out again whenever somebody changes it",
    ja: "数を打ち込む欄です。だれかが変えるたびに、画面が計算し直されます",
    code: "quantity = input(\"Quantity\", 3)", names: ["quantity"], labels: ["Quantity"], select: "Quantity"
  },
  {
    id: "amount", group: "fields", word: "input",
    name: "Money | 金額 | 金额 | 금액 | Dinero | Argent | Dinheiro",
    en: "a field for an amount of money. It keeps its unit, so that you can calculate with it",
    ja: "金額を打ち込む欄です。単位が付いたまま計算できます",
    code: "price = input(\"Price\", PRICE)", names: ["price"], labels: ["Price"], select: "Price"
  },
  {
    id: "words", group: "fields", word: "input",
    name: "Words | 文字 | 文字 | 글자 | Palabras | Mots | Palavras",
    en: "a field for words", ja: "文字を打ち込む欄です",
    code: "name = input(\"Name\")", names: ["name"], labels: ["Name"], select: "Name"
  },
  {
    id: "date", group: "fields", word: "input",
    name: "Date | 日付 | 日期 | 날짜 | Fecha | Date | Data",
    en: "a field for a date, which is today at first", ja: "日付を選ぶ欄です。はじめは今日です",
    code: "day = input(\"Date\", today())", names: ["day"], labels: ["Date"], select: "Date"
  },
  {
    id: "slider", group: "fields", word: "slider",
    name: "Slider | スライダー | 滑块 | 슬라이더 | Deslizador | Curseur | Controle deslizante",
    code: "people = slider(\"People\", 1..10, 4)", names: ["people"], labels: ["People"], select: "People"
  },
  {
    id: "choice", group: "fields", word: "select",
    name: "Choice | 選択 | 选项 | 선택 | Opciones | Choix | Opções",
    code: "size = select(\"Size\", [\"S\", \"M\", \"L\"], \"M\")", names: ["size"], labels: ["Size"], select: "Size"
  },
  {
    id: "checkbox", group: "fields", word: "checkbox",
    name: "Checkbox | チェック | 复选框 | 체크박스 | Casilla | Case à cocher | Caixa de seleção",
    code: "gift = checkbox(\"Gift wrapping\")", names: ["gift"], labels: ["Gift wrapping"], select: "Gift wrapping"
  },
  {
    id: "button", group: "actions", word: "button",
    name: "Button | ボタン | 按钮 | 버튼 | Botón | Bouton | Botão",
    code: "button \"Press\" \{\n  print \"Thank you!\"\n\}", select: "Press"
  },
  {
    id: "counter", group: "actions", word: "button",
    name: "Counter | 数えるボタン | 计数器 | 카운터 | Contador | Compteur | Contador",
    en: "counts how often a button is pressed. The number is made above the window, so that it stays",
    ja: "押した回数を数えます。数は画面の外で作るので、消えずに残ります",
    before: "times = 0",
    code: "button \"Count\" \{ times += 1 \}\nshow_big(\"Times\", times)", names: ["times"], select: "Count"
  },
  {
    id: "list", group: "actions", word: "push",
    name: "Growing list | 増えるリスト | 可添加的列表 | 추가하는 목록 | Lista que crece | Liste à remplir | Lista que cresce",
    en: "what somebody types is added to a list", ja: "打ち込んだものが、下に増えていきます",
    before: "tasks = []",
    code: "another = input(\"Next task\")\nbutton \"Add\" \{\n  push(tasks, another)\n  reset(\"Next task\")\n\}\nfor task in tasks \{ print(task) \}",
    japanese: "another = input(\"Next task\")\nbutton \"Add\" \{\n  push(tasks, another)\n  reset(\"Next task\")\n\}\nfor task を tasks in \{ print(task) \}",
    names: ["tasks", "another", "task"], labels: ["Next task"], select: "Next task"
  },
  {
    id: "clear", group: "actions", word: "reset",
    name: "Clear button | 消すボタン | 清空按钮 | 지우기 버튼 | Botón de borrar | Bouton d'effacement | Botão de limpar",
    en: "a button that puts every field back to its first value", ja: "すべての入力をはじめの値に戻すボタンです",
    code: "button \"Clear\" \{ reset() \}", select: "Clear"
  },
  {
    id: "timer", group: "actions", word: "timer",
    name: "Timer | タイマー | 计时器 | 타이머 | Temporizador | Minuteur | Temporizador",
    before: "elapsed = ZERO",
    code: "timer(SECOND) \{ elapsed += SECOND \}\nshow_big(\"Elapsed\", elapsed)", names: ["elapsed"], select: "Elapsed"
  },
  {
    id: "big", group: "results", word: "show_big",
    name: "Large number | 大きな数字 | 大号数字 | 큰 숫자 | Número grande | Grand nombre | Número grande",
    code: "show_big(\"Total\", PRICE)", select: "Total"
  },
  {
    id: "table", group: "results", word: "table",
    name: "Table | 表 | 表格 | 표 | Tabla | Tableau | Tabela",
    code: "table([\n  \{product: \"Tea\", cost: TEA\},\n  \{product: \"Coffee\", cost: COFFEE\}\n])", select: "Tea"
  },
  {
    id: "chart", group: "results", word: "chart",
    name: "Bar chart | 棒グラフ | 柱状图 | 막대그래프 | Gráfico de barras | Barres | Gráfico de barras",
    code: "chart(\{Mon: 12, Tue: 30, Wed: 21\})", select: "12"
  },
  {
    id: "line_chart", group: "results", word: "line_chart",
    name: "Line chart | 折れ線グラフ | 折线图 | 꺾은선그래프 | Gráfico de líneas | Courbe | Gráfico de linhas",
    code: "line_chart(\{Spring: 12, Summer: 30, Autumn: 24, Winter: 9\})", select: "12"
  },
  # These two have no picture: they are among the words, and what they do is
  # under "Look".
  {id: "color", word: "color", code: "color \"green\"", select: "green"},
  {id: "design", word: "design", code: "design(button, corners: 4)", select: "4"}
]

let FIELD = "Field | 入力欄 | 输入框 | 입력란 | Campo | Champ | Campo"

# The words in these parts.
let WORDS = [
  "My window | 新しい画面 | 新窗口 | 새 창 | Mi ventana | Ma fenêtre | Minha janela",
  "Heading | 見出し | 标题 | 제목 | Encabezado | Titre | Título",
  "Hello! | こんにちは | 你好！ | 안녕하세요! | ¡Hola! | Bonjour ! | Olá!",
  "Photo | 写真 | 照片 | 사진 | Foto | Photo | Foto",
  "FILE | 「photo.jpg」 | \"photo.jpg\" | \"photo.jpg\" | \"photo.jpg\" | \"photo.jpg\" | \"photo.jpg\"",
  "S | S | S | S | S | S | S",
  "M | M | M | M | M | M | M",
  "L | L | L | L | L | L | L",
  "Details | くわしく | 详情 | 자세히 | Detalles | Détails | Detalhes",
  "Write here. | ここに書きます | 写在这里。 | 여기에 쓰세요. | Escribe aquí. | Écrivez ici. | Escreva aqui.",
  "Yes | はい | 是 | 예 | Sí | Oui | Sim",
  "No | いいえ | 否 | 아니요 | No | Non | Não",
  "quantity | 個数 | 数量 | 개수 | cantidad | quantité | quantidade",
  "Quantity | 個数 | 数量 | 개수 | Cantidad | Quantité | Quantidade",
  "price | 値段 | 价格 | 가격 | precio | prix | preço",
  "Price | 値段 | 价格 | 가격 | Precio | Prix | Preço",
  "PRICE | 1200円 | 12元 | 12000원 | 12 € | 12 € | R$ 12",
  "name | 名前 | 名字 | 이름 | nombre | nom | nome",
  "Name | 名前 | 名字 | 이름 | Nombre | Nom | Nome",
  "day | 日付 | 日期 | 날짜 | fecha | date | data",
  "Date | 日付 | 日期 | 날짜 | Fecha | Date | Data",
  "people | 人数 | 人数 | 인원 | personas | personnes | pessoas",
  "People | 人数 | 人数 | 인원 | Personas | Personnes | Pessoas",
  "size | サイズ | 尺寸 | 크기 | talla | taille | tamanho",
  "Size | サイズ | 尺寸 | 크기 | Talla | Taille | Tamanho",
  "gift | 包装 | 包装 | 포장 | regalo | cadeau | presente",
  "Gift wrapping | プレゼント包装 | 礼品包装 | 선물 포장 | Envolver para regalo | Emballage cadeau | Embrulho para presente",
  "Press | 押す | 按一下 | 누르기 | Pulsar | Appuyer | Pressionar",
  "Thank you! | ありがとうございます | 谢谢！ | 감사합니다! | ¡Gracias! | Merci ! | Obrigado!",
  "times | 回数 | 次数 | 횟수 | veces | fois | vezes",
  "Times | 回数 | 次数 | 횟수 | Veces | Fois | Vezes",
  "Count | 数える | 计数 | 세기 | Contar | Compter | Contar",
  "tasks | やること | 待办 | 할일 | tareas | tâches | tarefas",
  "task | 項目 | 事项 | 항목 | tarea | tâche | tarefa",
  "another | 新しい | 新的 | 새것 | nueva | nouvelle | nova",
  "Next task | 次にすること | 下一件事 | 다음 할 일 | Siguiente tarea | Tâche suivante | Próxima tarefa",
  "Add | 追加 | 添加 | 추가 | Añadir | Ajouter | Adicionar",
  "Clear | 消す | 清空 | 지우기 | Borrar | Effacer | Limpar",
  "elapsed | 経過 | 已过 | 경과 | transcurrido | écoulé | decorrido",
  "Elapsed | 経過 | 已过 | 경과 | Transcurrido | Écoulé | Decorrido",
  "ZERO | 0秒 | 0秒 | 0초 | 0 s | 0 s | 0 s",
  "SECOND | 1秒 | 1秒 | 1초 | 1 s | 1 s | 1 s",
  "Total | 合計 | 合计 | 합계 | Total | Total | Total",
  "product | 品名 | 名称 | 이름 | nombre | nom | nome",
  "cost | 値段 | 价格 | 가격 | precio | prix | preço",
  "Tea | お茶 | 茶 | 차 | Té | Thé | Chá",
  "Coffee | コーヒー | 咖啡 | 커피 | Café | Café | Café",
  "TEA | 300円 | 3元 | 3000원 | 3 € | 3 € | R$ 3",
  "COFFEE | 400円 | 4元 | 4000원 | 4 € | 4 € | R$ 4",
  "Mon | 月 | 周一 | 월 | lun | lun | seg",
  "Tue | 火 | 周二 | 화 | mar | mar | ter",
  "Wed | 水 | 周三 | 수 | mié | mer | qua",
  "Spring | 春 | 春 | 봄 | primavera | printemps | primavera",
  "Summer | 夏 | 夏 | 여름 | verano | été | verão",
  "Autumn | 秋 | 秋 | 가을 | otoño | automne | outono",
  "Winter | 冬 | 冬 | 겨울 | invierno | hiver | inverno",
  "green | 緑 | 绿色 | 초록 | verde | vert | verde",
  "item | 項目 | 元素 | 항목 | elemento | élément | elemento",
  "left | 残り | 剩余 | 남은수 | faltan | restant | restam",
  "double | 二倍 | 翻倍 | 두배 | doble | double | dobro",
  "problem | 問題 | 问题 | 문제 | problema | problème | problema",
  "Counter | カウンター | 计数器 | 카운터 | Contador | Compteur | Contador",
  "a sum | 足し算 | 加法 | 덧셈 | una suma | une somme | uma soma",
  "done | 完了 | 完成 | 완료 | listo | fini | pronto",
  "answer | 答え | 答案 | 정답 | respuesta | réponse | resposta",
  "rate | 税率 | 税率 | 세율 | tasa | taux | taxa"
]
# What stands for something in English that no name can be.
let ENGLISH = {
  FILE: "\"photo.jpg\"", PRICE: "$12", ZERO: "0 s", SECOND: "1 s", TEA: "$3", COFFEE: "$4", product: "name", cost: "price"
}

# The blocks of Osumium, each as a few lines that work at once.
let BLOCKS = [
  {
    id: "if", keyword: "if",
    ja: "条件に合うときだけ動かします", en: "runs its block only when the condition is true",
    code: "if 10 > 5 \{\n  print \"Yes\"\n\}", japanese: "if 10 > 5 then \{\n  print \"Yes\"\n\}", select: "10 > 5"
  },
  {
    id: "else", keyword: "if",
    ja: "条件に合うときと合わないときで、別のことをします",
    en: "does one thing when the condition is true, and another when it is not",
    code: "if 10 > 5 \{\n  print \"Yes\"\n\} else \{\n  print \"No\"\n\}",
    japanese: "if 10 > 5 then \{\n  print \"Yes\"\n\} else \{\n  print \"No\"\n\}", select: "10 > 5"
  },
  {
    id: "for", keyword: "for",
    ja: "リストの要素を 1 つずつ取り出して、くり返します", en: "runs its block for each item of a list",
    code: "for item in [1, 2, 3] \{\n  print(item)\n\}", japanese: "for item を [1, 2, 3] in \{\n  print(item)\n\}",
    select: "[1, 2, 3]"
  },
  {
    id: "repeat", keyword: "repeat",
    ja: "決めた回数だけ、くり返します", en: "runs its block so many times",
    code: "repeat 3 \{\n  print \"Hello!\"\n\}", japanese: "3回 repeat \{\n  print \"Hello!\"\n\}", select: "3"
  },
  {
    id: "while", keyword: "while",
    ja: "条件に合うあいだ、くり返します", en: "runs its block again and again while the condition is true",
    code: "left = 3\nwhile left > 0 \{\n  print(left)\n  left -= 1\n\}",
    japanese: "left = 3\nleft > 0 の間 \{\n  print(left)\n  left -= 1\n\}", names: ["left"], select: "3"
  },
  {
    id: "fn", keyword: "fn",
    ja: "自分の関数を作ります。名前を付けて、何度でも使える手順です",
    en: "makes a function of your own: steps with a name, to use again and again",
    code: "fn double(x) \{\n  return x * 2\n\}\nprint(double(4))",
    japanese: "fn double(x) \{\n  x * 2 を return\n\}\nprint(double(4))", names: ["double"], select: "x * 2"
  },
  {
    id: "match", keyword: "match",
    ja: "値によって、することを選びます", en: "chooses what to do by a value",
    code: "match 2 \{\n  1 => print(\"Yes\")\n  else => print(\"No\")\n\}", select: "2"
  },
  {
    id: "try", keyword: "try",
    ja: "エラーが起きても止まらずに、代わりのことをします",
    en: "does something else instead of stopping when there is an error",
    code: "try \{\n  print(1 / 0)\n\} catch problem \{\n  print(problem)\n\}", select: "1 / 0"
  },
  {
    id: "class", keyword: "class",
    ja: "自分の種類のものを作ります。値と、できることを持ちます",
    en: "makes a kind of thing of your own, with values and with what it can do",
    code: "class Counter \{\n  n = 0\n\n  fn up() \{\n    self.n += 1\n  \}\n\}\nc = Counter()\nc.up()\nprint(c.n)",
    names: ["Counter", "c"], select: "Counter"
  },
  {
    id: "test", keyword: "test",
    ja: "思ったとおりに動くかを確かめます。osumium test で動きます",
    en: "checks that things work as they should; osumium test runs it",
    code: "test \"a sum\" \{\n  expect 1 + 2 == 3\n\}", select: "1 + 2 == 3"
  }
]

# The other keywords, with an example of each and its result: what stands in
# an expression, and what is a statement.
let CALCULATIONS = [
  ["=", "x = 5", "", "値に名前を付けます。+= や -= で、その値を増やしたり減らしたりします", "gives a value a name; += and -= add to it and take from it"],
  ["+", "3 + 4", "7", "足します", "adds"],
  ["-", "10 - 3", "7", "引きます", "subtracts"],
  ["*", "6 * 7", "42", "掛けます", "multiplies"],
  ["/", "7 / 2", "3.5", "割ります", "divides"],
  ["^", "2 ^ 10", "1024", "同じ数を何回か掛けます。2 ^ 10 は2の10乗です", "to the power of"],
  ["mod", "7 mod 3", "1", "割った余りです", "what is left over from a division"],
  ["%", "100 - 20%", "80", "割合です。足したり引いたりすると、その割合だけ増減します", "a share; adding or subtracting it changes a value by that share"],
  ["to", "1.5 km to m", "1500 m", "ほかの単位に換算します。-> とも書けます", "in another unit; it can also be written as ->"]
]
let SIGNS = [
  ["==", "1/2 == 0.5", "true", "等しいか", "whether two values are equal"],
  ["!=", "3 != 4", "true", "等しくないか", "whether two values are not equal"],
  ["<", "3 < 4", "true", "左が小さいか", "whether the first is smaller"],
  [">", "3 > 4", "false", "左が大きいか", "whether the first is bigger"],
  ["<=", "4 <= 4", "true", "左が小さいか等しいか（以下）", "whether the first is smaller or equal"],
  [">=", "3 >= 4", "false", "左が大きいか等しいか（以上）", "whether the first is bigger or equal"],
  ["and", "3 > 0 and 3 < 10", "true", "両方とも真のときに真です", "true when both are"],
  ["or", "3 < 0 or 3 > 10", "false", "どちらかが真のときに真です", "true when one of them is"],
  ["not", "not 3 > 10", "true", "真と偽を逆にします", "turns true into false, and false into true"],
  ["in", "\"S\" in [\"S\", \"M\", \"L\"]", "true", "リストや文字列の中にあるか", "whether something is in a list, or in a text"],
  ["true", "done = true; print(done)", "true", "そうであることを表します", "stands for yes"],
  ["false", "done = false; print(done)", "false", "そうでないことを表します", "stands for no"],
  ["nil", "answer = nil; print(answer)", "nil", "何もないことを表します", "stands for nothing at all"],
  ["return", "return 1", "", "関数の答えを返します", "gives the answer of a function", "1 を return"],
  ["break", "break", "", "くり返しを終えます", "ends a loop"],
  ["continue", "continue", "", "くり返しの次の回に進みます", "goes on with the next round of a loop"],
  ["let", "let rate = 10%", "", "あとで変えられない名前を作ります", "a name that nobody can change later"],
  ["import", "import \"shop.os\"", "", "ほかのファイルの関数を使えるようにします", "lets the program use the functions of another file"]
]

# Everyday words for what somebody wants to do, in all seven languages. The
# search finds things by them; in a program they mean nothing.
let ALSO = [
  ["part:window", "app gui page アプリ ウィンドウ 应用 界面 앱 화면 aplicación pantalla application écran aplicativo tela"],
  ["part:heading", "title 題 タイトル 標題 标题 제목 título titre"],
  ["part:text word:print", "words sentence show write output 文 文字 書く 見せる 出す 出力 输出 显示 글 문장 출력 보이기 frase escribir phrase écrire frase escrever"],
  ["part:photo", "picture image drawing svg 絵 画像 イラスト 图 图片 插图 그림 사진 imagen dibujo image dessin imagem desenho"],
  ["part:card", "box frame group 箱 枠 囲み まとまり 框 상자 caja cuadro cadre boîte caixa quadro"],
  ["part:row look:columns", "side by side layout 横 並べる 左右 段組み 并排 布局 나란히 가로 배치 al lado columnas côte à côte lado a lado colunas"],
  ["part:number part:amount part:words part:date word:input", "field form enter type 入力欄 記入 フォーム 聞く たずねる 询问 输入框 表单 입력란 양식 묻기 campo formulario preguntar champ formulaire demander campo formulário perguntar"],
  ["part:amount", "money price cost お金 値段 代金 费用 价格 돈 가격 dinero precio argent prix dinheiro preço"],
  ["part:date word:today word:now", "day calendar clock weekday 日 曜日 カレンダー 時計 何時 日历 星期 几点 달력 요일 시계 día calendario reloj jour calendrier horloge dia calendário relógio"],
  ["part:slider", "range drag つまみ 動かす 調整 拖动 끌기 조절 arrastrar glisser curseur arrastar"],
  ["part:choice", "select option menu radio 選択肢 えらぶ メニュー 选项 菜单 선택지 메뉴 opción menú option opção"],
  ["part:checkbox", "switch toggle on off スイッチ 切り替え オン オフ 开关 스위치 켜기 끄기 interruptor casilla interrupteur case caixa"],
  ["part:button part:counter", "press click tap 押す クリック タップ 点击 按下 누르기 클릭 pulsar clic cliquer appuyer clicar apertar"],
  ["part:counter word:count", "count times 数える 回数 カウンター 次数 计数 횟수 세기 contar contador compter compteur contador"],
  ["part:list word:push", "add todo memo tasks 追加 加える 増やす やること 買い物 メモ 添加 待办 清单 추가 할 일 메모 añadir agregar tareas ajouter tâches adicionar tarefas"],
  ["part:clear word:remove word:pop", "delete erase remove 消す 削除 取り除く 删除 清空 삭제 지우기 borrar eliminar supprimer effacer apagar remover"],
  ["part:timer word:sleep", "clock stopwatch countdown wait ストップウォッチ 秒 待つ 秒表 倒计时 等待 초시계 기다리기 cronómetro esperar chronomètre attendre cronômetro esperar"],
  ["part:big", "result total answer 結果 合計 答え 大きい 结果 答案 결과 답 resultado respuesta résultat réponse resultado resposta"],
  ["part:table word:read_csv", "rows sheet list 一覧表 行 列 表格 列表 목록 filas lista lignes liste tableau linhas lista"],
  ["part:chart part:line_chart", "graph diagram plot 図 棒 图表 柱状图 막대 도표 diagrama barras diagramme barres diagrama barras"],
  ["part:line_chart", "trend change 推移 変化 折れ線 趋势 추이 tendencia tendance tendência"],
  ["look:color look:text_color look:background", "paint 塗る 色 デザイン 颜色 上色 색깔 칠하기 pintar couleur peindre cor pintar"],
  ["look:size", "big small larger 大きく 小さく 拡大 字号 크게 작게 grande pequeño grand petit grande pequeno"],
  ["look:font look:bold look:italic", "letters typeface 文字 フォント 字体 글꼴 letra tipografía police lettre letra tipografia"],
  ["look:align", "center centre middle left right 中央 真ん中 左 右 寄せ 居中 가운데 centrar centro centrer milieu centralizar meio"],
  ["look:corners", "round 角丸 丸い 丸み 圆角 둥근 모서리 redondear esquinas arrondir coins arredondar cantos"],
  ["look:padding look:margin look:gap look:line_height", "space distance すき間 あき 空白 间距 空隙 간격 여백 espacio espace espaço"],
  ["look:theme", "dark light night ダーク 暗い 明るい 夜 深色 浅色 어두운 밝은 oscuro claro noche sombre clair nuit escuro claro noite"],
  ["block:for block:repeat block:while", "loop again each times ループ 何度も 何回も 反復 循环 重复 반복문 루프 bucle repetir boucle répéter laço repetir"],
  ["block:if block:else block:match", "condition case when 条件 分岐 場合 判断 条件 分支 조건 경우 condición caso condition cas condição caso"],
  ["block:fn", "function def procedure 手順 まとめる 函数 함수 función fonction função"],
  ["block:try word:error", "exception mistake fail 失敗 例外 間違い 异常 错误 예외 오류 excepción fallo exception échec exceção falha"],
  ["block:class", "object type オブジェクト 物 对象 객체 objeto objet objeto"],
  ["block:test", "check expect 確かめる 検査 检查 확인 comprobar vérifier verificar"],
  ["sign:=", "variable name assign set 変数 名前 代入 覚える 变量 赋值 변수 대입 변수 variable asignar variable affecter variável atribuir"],
  ["sign:+ word:sum", "add plus total addition 足す 足し算 合わせる 加 加法 더하기 덧셈 sumar suma más additionner addition plus somar soma mais"],
  ["sign:-", "minus subtract subtraction 引く 引き算 減らす 减 减法 빼기 뺄셈 restar resta menos soustraire soustraction moins subtrair menos"],
  ["sign:*", "times multiply multiplication かける 掛け算 かけ算 倍 乘 乘法 곱하기 곱셈 multiplicar por multiplier fois multiplicar vezes ×"],
  ["sign:/", "divide division per わる 割り算 わり算 除 除法 나누기 나눗셈 dividir división diviser division dividir divisão ÷"],
  ["sign:^", "power square 乗 二乗 累乗 乘方 平方 次方 제곱 거듭제곱 potencia cuadrado puissance carré potência quadrado"],
  ["sign:mod", "remainder rest modulo あまり 余数 나머지 resto sobra reste resto"],
  ["sign:%", "percent share tax discount パーセント 割合 税 消費税 割引 百分比 折扣 税 퍼센트 비율 세금 할인 porcentaje impuesto descuento pourcentage taxe remise porcentagem imposto desconto"],
  ["sign:to", "convert exchange 変換 直す 单位换算 转换 변환 환산 convertir cambiar conversion convertir converter"],
  ["sign:== sign:!= sign:< sign:> sign:<= sign:>=", "equal compare 同じ 比べる 比較 大小 相等 比较 같다 비교 igual comparar égal comparer igual comparar"],
  ["word:round word:floor word:ceil", "decimals 丸める 端数 小数 取整 小数 소수 redondear decimales arrondir décimales arredondar decimais"],
  ["word:random word:random_int word:choice word:shuffle", "dice lottery chance くじ 抽選 さいころ ダイス 運 骰子 抽奖 主사위 주사위 추첨 dado sorteo azar dé tirage hasard dado sorteio acaso"],
  ["word:max word:min", "biggest largest smallest highest lowest 一番 最高 最低 最高 最低 가장 제일 mayor menor grand petit maior menor"],
  ["word:avg", "mean average 平均 均值 평균값 promedio moyenne média"],
  ["word:sort word:sorted", "order rank ranking 順番 並び替え 順位 ランキング 顺序 排名 순서 순위 orden clasificación ordre classement ordem classificação"],
  ["word:len", "how many size length いくつ 個数 文字数 多少 个数 몇 개수 cuántos tamaño combien taille quantos tamanho"],
  ["word:join", "connect glue つなぐ くっつける 连接 拼接 잇기 unir juntar relier assembler unir juntar"],
  ["word:split word:split_lines", "separate cut 分ける 区切る 拆分 分开 나누기 자르기 separar cortar séparer couper separar cortar"],
  ["word:replace", "change swap 書き換え 変える 替换 바꾸기 cambiar changer remplacer trocar"],
  ["word:contains sign:in word:index_of word:filter", "find search 探す 検索 查找 搜索 찾기 검색 buscar encontrar chercher trouver procurar achar"],
  ["word:write_text word:write_csv word:append_text", "save store 保存 記録 存储 저장 기록 guardar enregistrer sauvegarder salvar gravar"],
  ["word:read_text word:read_lines word:read_csv", "load open 開く 読む 打开 读取 열기 불러오기 abrir cargar leer ouvrir charger lire abrir carregar ler"],
  ["sign:import", "module library ライブラリ モジュール 模块 库 모듈 라이브러리 módulo biblioteca module bibliothèque módulo biblioteca"]
]

# How to begin with a color, a font, …, so that one sees a difference.
let FIRST = {
  color: "\"#d2477c\"", text_color: "\"#de578b\"", background: "\"#d8f0e3\"", size: "28", corners: "4",
  border: "[2, \"#1b5e9e\"]", shadow: "12", padding: "32", margin: "24", gap: "24", line_height: "2",
  letter_spacing: "3", width: "50%", height: "120"
}

# The kinds of units, and signs that runtime/units.os puts together itself.
let KINDS = [
  ["money", ""], ["length", ""], ["mass", ""], ["time", ""], ["volume", "m³ cm³"], ["area", "km² m² cm²"],
  ["speed", "km/h m/s"], ["temperature", ""], ["energy", ""], ["power", ""], ["data size", ""], ["angle", ""]
]

fn in_language(names, language) {
  return split(names, " | ")[languages.place(language)]
}

fn title(group) {
  return in_language(TITLES[group], languages.NOW.reader)
}

# The part with an id, without "part:"; nil if there is none.
fn part_with(id) {
  found = filter(PARTS, part => part.id == id)
  if len(found) == 0 {
    return nil
  }
  return found[1]
}

# What a thing in a window is called in the library: "Text" for print.
fn name_of(thing) {
  if thing == "input" {
    return in_language(FIELD, languages.NOW.reader)
  }
  found = filter(PARTS, part => part.word == thing and has(part, "name"))
  if len(found) == 0 {
    return title("look")
  }
  return in_language(found[1].name, languages.NOW.reader)
}

# The words of the parts, in the language of a program.
fn words_in(language) {
  own = {}
  for row in WORDS {
    english = split(row, " | ")[1]
    own[english] = in_language(row, language)
  }
  if language == "en" {
    own += ENGLISH
  }
  return own
}

# The code of a part in a language. `own` is what words_in gives, perhaps with
# other names.
fn code_in(part, field, language, own) {
  code = part[field]
  if language == "ja" and field == "code" {
    code = get(part, "japanese", code)
  }
  return translate.translated(code, language, own)
}

# How a property is written with a value that makes a difference.
fn look_value(property, language) {
  if has(FIRST, property) {
    value = FIRST[property]
    if language == "ja" {
      value = replace(value, "\"#", "「#")
      value = replace(value, "\"", "」")
    }
    return value
  }
  return designing.example_of(property, language)
}

# What an editor shows: {parts: [{title, items}, …], looks, words, units,
# colors}, for a program in a language.
fn library(language) {
  own = words_in(language)
  groups = []
  for group in ["frame", "fields", "actions", "results"] {
    items = map(filter(PARTS, part => get(part, "group") == group), part => shown_part(part, language, own))
    push(groups, {title: title(group), items: items})
  }
  looks = map(filter(designs.PROPERTIES, one => designs.first_of(one[2]) != "css"), one => shown_look(one, language))
  return {
    parts: groups, looks: {title: title("look"), items: looks}, words: word_groups(language, own),
    units: {title: title("units"), items: map(KINDS, kind => shown_units(kind, language))},
    colors: {title: title("colors"), items: shown_colors(language)}
  }
}

fn told(about) {
  if languages.NOW.reader == "ja" {
    return about.ja
  }
  return about.en
}

fn shown_part(part, language, own) {
  about = languages.ABOUT[part.word]
  known = about.names + about.others + split(part.name, " | ")
  if has(part, "ja") {
    about = part
  }
  return {
    id: "part:" + part.id, name: in_language(part.name, languages.NOW.reader),
    word: languages.name_in(part.word, language), about: told(about), code: code_in(part, "code", language, own),
    find: found_by("part:" + part.id, known)
  }
}

fn found_by(id, words) {
  for row in ALSO {
    if id in split(row[1]) {
      words = words + split(row[2])
    }
  }
  read = []
  for word in words {
    read += kana.readings(word)
  }
  return lower(join(unique(words + read), " "))
}

fn shown_look(one, language) {
  english = designs.first_of(one[2])
  name = replace(designs.name_in(one[2], languages.NOW.reader), "_", " ")
  return {
    id: "look:" + english, name: upper(name[1]) + name[2..len(name)], word: designs.name_in(one[2], language),
    about: designing.told(english), code: designs.name_in(one[2], language) + ": " + look_value(english, language),
    find: found_by("look:" + english, designs.names_of(one[2]))
  }
}

# Groups of words: {title, items: [{id, word, about, code, result, find}]}
fn word_groups(language, own) {
  groups = [
    {title: title("blocks"), items: map(BLOCKS, block => shown_block(block, language, own))},
    {title: title("frame"), items: map(windows.FUNCTIONS, about => shown_window(about, language, own))}
  ]
  for group in words.GROUPS {
    push(groups, {
      title: title(group[1]), items: map(group[2], name => shown_function(languages.ABOUT[name], language))
    })
  }
  insert(groups, 2, {title: title("calculations"), items: map(CALCULATIONS, sign => shown_sign(sign, language, own))})
  push(groups, {title: title("matrices"), items: map(matrices.FUNCTIONS, about => shown_function(about, language))})
  push(groups, {title: title("signs"), items: map(SIGNS, sign => shown_sign(sign, language, own))})
  return groups
}

fn shown_block(block, language, own) {
  shapes = filter(outlines.outlines_in(language), o => o.keyword == block.keyword)
  shape = shapes[1].shape
  if block.id == "else" {
    shape = shapes[2].shape
  }
  return {
    id: "block:" + block.id, word: shape, about: told(block), code: code_in(block, "code", language, own),
    result: "", find: found_by("block:" + block.id, every_spelling(block.keyword))
  }
}

fn block_with(id) {
  return filter(BLOCKS, block => block.id == id)[1]
}

fn every_spelling(keyword) {
  if not is_keyword(keyword) {
    return [keyword]
  }
  found = []
  for code in words.LANGUAGES {
    found += languages.spellings(keyword, code)
  }
  return found
}

# The functions for windows, which work only as parts.
fn shown_window(about, language, own) {
  english = about.names[1]
  part = filter(PARTS, part => part.word == english)[1]
  return {
    id: "part:" + part.id, word: languages.name_in(english, language), about: told(about),
    code: code_in(part, "code", language, own), result: "",
    find: found_by("part:" + part.id, about.names + about.others)
  }
}

fn shown_function(about, language) {
  english = english_of(about)
  return {
    id: "word:" + english, word: languages.name_in(english, language), about: told(about),
    code: translate.translated(about.example, language, {}), result: about.result,
    find: found_by("word:" + english, all_names(about))
  }
}

# Those of matrices.os have one name.
fn english_of(about) {
  if has(about, "names") {
    return about.names[1]
  }
  return about.name
}

fn all_names(about) {
  if has(about, "names") {
    return about.names + about.others
  }
  return [about.name]
}

# An example of a keyword, in the order of Japanese words where that is
# another one.
fn sign_in(sign, language, own) {
  code = sign[2]
  if language == "ja" and len(sign) > 5 {
    code = sign[6]
  }
  code = translate.translated(code, language, own)
  if sign[1] == "in" {
    return replace(code, languages.spelled_in("in", language), word_of(sign[1], language))
  }
  return code
}

# How a keyword is written in an expression. から is only for loops.
fn word_of(sign, language) {
  if sign == "in" and language == "ja" {
    return "in"
  }
  if not is_keyword(sign) {
    return sign
  }
  return languages.spelled_in(sign, language)
}

# "and", and not "+".
fn is_keyword(sign) {
  return "a" <= sign and sign <= "z"
}

fn shown_sign(sign, language, own) {
  return {
    id: "sign:" + sign[1], word: word_of(sign[1], language), about: told({ja: sign[4], en: sign[5]}),
    code: sign_in(sign, language, own), result: sign[3],
    find: found_by("sign:" + sign[1], every_spelling(sign[1]))
  }
}

# The units of one kind: {word: "length", items: [{id, word}, …]}. The signs
# come first, and then the names in the language of the program.
fn shown_units(kind, language) {
  signs = map(split(kind[2]), name => [name, name])
  own = []
  for names in rows_of(kind[1]) {
    columns = map(split(names, "|"), split)
    every = found_by("", reduce(columns, (all, column) => all + column, []))
    if len(columns[1]) > 0 {
      push(signs, [columns[1][1], every])
    }
    k = languages.place(language) + 1
    if k <= len(columns) and len(columns[k]) > 0 {
      push(own, [columns[k][1], every])
    }
  }
  items = []
  shown = []
  for one in signs + own {
    if not (one[1] in shown) {
      push(shown, one[1])
      push(items, {id: "unit:" + one[1], word: one[1], find: lower(messages.say(kind[1]) + " " + one[2])})
    }
  }
  return {word: messages.say(kind[1]), items: items}
}

# The names of the units of a kind, as runtime/units.os writes them.
fn rows_of(kind) {
  if kind == "money" {
    return map(units.MONEY, row => row[2])
  }
  if kind == "temperature" {
    return map(units.TEMPERATURES, row => row[3])
  }
  return map(filter(units.MEASURES, row => row[1] == kind), row => row[3])
}

fn shown_colors(language) {
  names = tones.names_in(language)
  return map(tones.colors(), (one, i) => {
    id: "color:" + replace(tones.names_of(one)[1], " ", "_"), word: names[i], color: one[1],
    find: found_by("", tones.names_of(one))
  })
}
