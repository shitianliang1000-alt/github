# The functions for windows, which compiled programs have (see
# docs/windows.en.md), as rows like those of FUNCTIONS in words.os. `needs`
# is how many arguments each may have, the block after the call included.

let FUNCTIONS = [
  {
    names: ["window", "画面", "窗口", "창", "ventana", "fenêtre", "janela"],
    sig: "window(title?) \{ … \}", permission: "",
    ja: "画面を作ります。ブロックに書いたものが上から順に並び、だれかが入力を変えるたびに描き直されます",
    en: "makes a window: what the block has appears from top to bottom, and is drawn again whenever somebody changes something",
    example: "window \"Hello\" \{ print \"Hello!\" \}", result: "",
    others: ["gui", "ウィンドウ", "ウインドウ", "视窗", "視窗", "画面を作る", "윈도우", "화면", "pantalla", "écran", "tela"]
  },
  {
    names: ["button", "ボタン", "按钮", "버튼", "botón", "bouton", "botão"],
    sig: "button(label) \{ … \}", permission: "",
    ja: "ボタンを置きます。押すたびにブロックが動きます",
    en: "a button: the block runs each time somebody presses it",
    example: "button \"Add\" \{ count += 1 \}", result: "",
    others: ["btn", "按鈕", "단추", "boton", "botao"]
  },
  {
    names: ["row", "横並び", "横排", "가로줄", "fila", "rangée", "fileira"],
    sig: "row \{ … \}", permission: "",
    ja: "ブロックの中のものを横に並べます",
    en: "puts what the block has side by side",
    example: "row \{ button \"Yes\" \{ … \} \}", result: "",
    others: ["side_by_side", "横に並べる", "横列", "가로", "가로배치", "en_fila", "côte_à_côte", "rangee", "lado_a_lado"]
  },
  {
    names: ["card", "カード", "卡片", "카드", "tarjeta", "carte", "cartão"],
    sig: "card(title?) \{ … \}", permission: "",
    ja: "ブロックの中のものを、ひとまとまりにして囲みます",
    en: "puts what the block has together, with a frame around it",
    example: "card \"Settings\" \{ … \}", result: "",
    others: ["囲み", "まとまり", "cartao"]
  },
  {
    names: ["color", "色", "颜色", "색", "color", "couleur", "cor"],
    sig: "color(name) / color(name) \{ … \}", permission: "",
    ja: "画面やカードの色を決めます。ブロックを続けると、その中のものだけに色が付きます。\"緑\"・\"薄い青\" などの名前か、\"#1a7f5c\" のように書きます",
    en: "the color of the window or the card; with a block, only what the block has gets the color. It is a name (\"green\", \"light blue\") or written like \"#1a7f5c\"",
    example: "color(\"green\")", result: "",
    others: ["colour", "色を付ける", "色をつける", "配色", "顏色", "색깔", "색상"]
  },
  {
    names: ["design", "デザイン", "样式", "디자인", "diseño", "style", "estilo"],
    sig: "design(name: value, …) / design(function, name: value, …)", permission: "",
    ja: "画面やカードの見た目を、項目の名前と値で決めます（背景・書体・大きさ・角・余白など）。ブロックを続けると、その中のものがそうなります。ボタンや見出しなどの名前を先に書くと、その種類のもの全部がそうなります",
    en: "how the window or the card looks: background, font, size, corners, padding and more, each with its name; with a block, what the block has looks so. After the name of a function such as button, all of its kind do",
    example: "design(background: \"#f6efe3\", font: \"serif\", corners: 4)", result: "",
    others: ["スタイル", "見た目", "デザインを変える", "見た目を変える", "装飾", "设计", "外观", "樣式", "設計", "스타일", "모양", "diseno", "apparence", "aparência"]
  },
  {
    names: ["heading", "見出し", "标题", "제목", "encabezado", "titre", "título"],
    sig: "heading(text)", permission: "",
    ja: "見出しを置きます",
    en: "a heading",
    example: "heading(\"This month\")", result: "",
    others: ["headline", "小見出し", "標題", "titulo"]
  },
  {
    names: ["image", "画像", "图片", "이미지", "imagen", "image", "imagem"],
    sig: "image(file, description?)", permission: "files.read",
    ja: "画像を置きます。JPEG・PNG・GIF・WebP・AVIF・SVG のファイルの名前か、<svg …> で始まる図の文字列を渡します。2 つ目は、画像が見えない人のための説明です",
    en: "a picture: a JPEG, PNG, GIF, WebP, AVIF or SVG file, or a drawing as a text that begins with <svg …>. The second says what it shows, for those who cannot see it",
    example: "image(\"photos/cat.jpg\", \"Our cat\")", result: "",
    others: ["picture", "photo", "img", "show_image", "写真", "絵", "イメージ", "画像を表示", "图像", "照片", "圖片", "圖像", "사진", "그림", "foto", "fotografía", "dibujo", "photographie", "dessin", "fotografia", "desenho"]
  },
  {
    names: ["checkbox", "チェック", "复选框", "체크박스", "casilla", "case_à_cocher", "caixa_de_seleção"],
    sig: "checkbox(label, on?)", permission: "",
    ja: "チェックボックスを置き、チェックが入っているかを返します",
    en: "a box to tick: gives whether it is ticked",
    example: "done = checkbox(\"Done\")", result: "",
    others: ["チェックボックス", "勾选", "核取方塊", "체크", "case_a_cocher", "caixa_de_selecao"]
  },
  {
    names: ["slider", "スライダー", "滑块", "슬라이더", "deslizador", "curseur", "controle_deslizante"],
    sig: "slider(label, range, value?)", permission: "",
    ja: "範囲（またはリスト）の中から、つまみを動かして選びます",
    en: "a knob to move along a range or a list: gives the number that it is at",
    example: "people = slider(\"People\", 1..10, 4)", result: "",
    others: ["つまみ", "滑桿"]
  },
  {
    names: ["select", "選択", "选项", "선택", "seleccionar", "sélectionner", "selecionar"],
    sig: "select(label, choices, value?)", permission: "",
    ja: "リストの中から一つを選びます。選ばれたものをそのまま返します",
    en: "one of a list to choose: gives the item that is chosen",
    example: "size = select(\"Size\", [\"S\", \"M\", \"L\"])", result: "",
    others: ["dropdown", "プルダウン", "選択肢", "下拉", "選項", "선택상자", "selectionner"]
  },
  {
    names: ["chart", "グラフ", "图表", "그래프", "gráfico", "graphique", "gráfico"],
    sig: "chart(data)", permission: "",
    ja: "名前ごとの数を棒グラフにします",
    en: "a chart with a bar for the number of each name",
    example: "chart(\{tea: 12, coffee: 30\})", result: "",
    others: ["bar_chart", "棒グラフ", "圖表", "柱状图", "차트", "막대그래프", "grafico", "gráfico_de_barras"]
  },
  {
    names: ["line_chart", "折れ線グラフ", "折线图", "꺾은선그래프", "gráfico_de_líneas", "courbe", "gráfico_de_linhas"],
    sig: "line_chart(data)", permission: "",
    ja: "順に並んだ数（月ごとの金額など）を折れ線グラフにします",
    en: "a chart with a line through numbers in order, such as those of each month",
    example: "line_chart(\{Jan: 12, Feb: 30\})", result: "",
    others: ["折線圖", "선그래프", "grafico_de_lineas", "grafico_de_linhas"]
  },
  {
    names: ["show_big", "大きく表示", "放大显示", "크게출력", "mostrar_grande", "afficher_en_grand", "mostrar_grande"],
    sig: "show_big(label, value)", permission: "",
    ja: "いちばん伝えたい数を、大きく表示します",
    en: "shows the number that matters most, large",
    example: "show_big(\"Each\", 3000円)", result: "",
    others: ["大きく見せる", "大きく出す", "大表示", "放大顯示", "크게표시"]
  },
  {
    names: ["reset", "リセット", "重置", "초기화", "restablecer", "réinitialiser", "redefinir"],
    sig: "reset(label?)", permission: "",
    ja: "入力をはじめの値に戻します。ボタンのブロックで使います",
    en: "puts a field back to its first value, or all of them; for the block of a button",
    example: "reset(\"Task\")", result: "",
    others: ["入力を消す", "はじめに戻す", "リセットする", "reinitialiser"]
  },
  {
    names: ["timer", "タイマー", "计时器", "타이머", "temporizador", "minuteur", "temporizador"],
    sig: "timer(time) \{ … \}", permission: "",
    ja: "決めた時間がたつたびに、ブロックを動かします",
    en: "runs the block again and again, with so much time between",
    example: "timer(1 second) \{ left -= 1 \}", result: "",
    others: ["計時器"]
  }
]
