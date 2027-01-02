# Programs with windows

[日本語](windows.ja.md)

A few lines make a window with fields and buttons. You write only what there is
to see. Osumium takes care of where things go, and buttons and sliders look
[as they do on the device](#the-look-of-each-device) that the window is opened on.

```osumium
window "Split the bill" {
  bill = input("Bill", $86.50)
  tip = slider("Tip (%)", 0..30, 15)
  people = slider("People", 1..12, 3)

  total = round(bill * (100 + tip) / 100, 2)
  row {
    show_big("With the tip", total)
    show_big("Each person", ceil(total / people * 100 / $1) / 100 * $1)
  }
}
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/window-split-dark.png">
  <img src="images/window-split.png" width="420" alt="The window “Split the bill”: the bill is $86.50, the tip 15 percent, and there are 3 people. Below, in large numbers: with the tip $99.48, each person $33.16">
</picture>

This is the window on an iPhone. The results change while somebody is still typing.

## Running it

```sh
osumium examples/windows/split_bill.os
```

The window opens in your browser. If it does not, put the address from the
terminal into the browser. When you close the page, the program ends. The
environment variable `BROWSER` can name another browser for it, such as `firefox`.

The [extension for VS Code](../editors/vscode/README.md#english) opens the
window beside the program when you press ▷. Change the program, and the window
changes with it; what you typed into it stays.

![A program that splits a bill, and its window beside it](../editors/vscode/assets/window-en.png)

To give a program to somebody, make a file of it:

| Command | What it makes |
|---|---|
| `osumium build split_bill.os split.html` | one page. It works by opening it, on phones too, with nothing installed, and does not use the internet |
| `osumium build split_bill.os split` | an executable (Linux on x86-64) |

A page has only the files that it takes with it. [Pictures](#pictures) are in it
when the program writes their whole names, as in `image("photos/cat.jpg")`. Add
other files, or a folder, with `--with`:

```sh
osumium build album.os album.html --with photos
```

That is a photo album in one file. Whoever gets the page can also take the files
out of it, so the command says which ones it put in. A page cannot save files.

## Choose the parts from a library

You can build a window without knowing what there is. Press Parts in the
[playground](../web/README.md#english), or the book at the top right in VS Code.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/playground-dark.png">
  <img src="images/playground.png" alt="The playground: a program for a savings plan on the left with the library of parts below it, and its window on the right, saying 12 months at $50 a month">
</picture>

What you choose goes into the window or the card that the cursor is in, in the
right form. What to write first is selected, so you can just type. The next part
goes below it. If there is no window yet, you get one, and a photo also brings
the `needs` line that lets the program read the file.

What is under Look goes to the part at the cursor: on the line of a `button`,
Background adds `background: "…"` to it. After that it is a program like any
other, for you to change as you like.

## The block runs again whenever something changes

The block of a `window` runs from top to bottom once at the start, and again each
time somebody types or presses something. So there is no need to say “when the
bill changes, calculate again”: write the calculation once, and it is always
right.

That decides what goes where:

- **What the program must remember** goes before the window. With `count = 0` in
  the window, it would be 0 again every time.
- **What must happen once** goes into the block of a button.

```osumium
count = 0
window "Count" {
  show_big("Count", count)
  row {
    button "One more" { count += 1 }
    button "Start again" { count = 0 }
  }
}
```

## Asking for something

| You write | What it makes | What it gives |
|---|---|---|
| `input("Name")` | a field with one line | a text |
| `input("People", 4)` | a field for a number; `4` is what it has at first. A small whole number has − and + beside it | a number |
| `input("Bill", $86.50)` | a field for a number with a unit | an amount like `$86.50` |
| `input("Date", today())` | a field for a date | a date like `2026-12-26` |
| `input("Notes", "first line\nsecond line")` | a field with many lines, when the first value has more than one | a text |
| `checkbox("With tax")`, `checkbox("With tax", true)` | a box to tick | `true` or `false` |
| `slider("People", 1..20)`, `slider("People", 1..20, 4)` | a knob to move along a range or a list | the number it is at |
| `select("Size", ["S", "M", "L"])`, `select(…, "M")` | choices: a few short ones side by side, more of them in a list to open | the one that is chosen |

A field for a number takes `1200`, `1,200` and `$1200`. Other units work when they
are of the same kind: `800 m` in a field for `42 km` is `0.8 km`. People who write
`3,20` for 3.2 can do so if they read the window in Spanish, French or Portuguese,
or if their device has a comma on its keys for numbers.

If what somebody types is not a number, the field says so, and the window stays
as it was until it is corrected. The program never gets a wrong value.

```osumium
window "Trip" {
  distance = input("Distance", 42 km)
  time = input("Time", 3 hours)
  if time > 0 hours {
    print "On average: {round(distance / time -> km/h, 1)}"
  }
}
```

`reset("Notes")` gives the field of that name its first value again, and `reset()`
does that for all of them.

## Showing something

| You write | What it makes |
|---|---|
| `print "{count} left"` | a line of text |
| `show_big("Total", $99.48)`, `show_big($99.48)` | a large number, for what matters most |
| `heading("This month")` | a heading |
| `table(records)` | a table of a list of maps, such as `read_csv` gives, or of one map. In a list of lists, such as `[["Fruit", "How many"], ["Apples", 3]]`, a first one with nothing but texts has the titles. In a program without a window it prints the table |
| `chart({Food: $150, Travel: $36})` | a chart with bars |
| `line_chart({October: $1207, November: $1456})` | a chart with a line, for what changes over time |

A map of maps makes a chart with a color for each:

```osumium
window "Electricity" {
  chart({
    "2025": {spring: $98, summer: $142, autumn: $89, winter: $151},
    "2026": {spring: $91, summer: $158, autumn: $83, winter: $134}
  })
}
```

With the mouse on a chart, it shows the values there.

`show_big`, tables and charts put commas between the thousands: `$1,250`, and `12,500`
for a number without a unit. For people who read the window in Spanish, French or
Portuguese a space stands there, `1 250 €`, because many of them would read `1,250 €`
as 1.25 €. The text of `print` and `{…}` stays as it is everywhere: `1250 €`.

## Side by side

Things go below each other, in the order in which you write them.

| You write | What it makes |
|---|---|
| `row { … }` | what is in it, side by side; on a narrow screen it goes on below |
| `card "Settings" { … }`, `card { … }` | what is in it, with a frame around it |

All of this also works in loops and in `if`. This is a whole list of things to do:

```osumium
tasks = [{name: "Buy milk", done: false}, {name: "Return the book", done: true}]

window "To do" {
  new = input("What comes next?")
  button "Add" {
    if new != "" {
      push(tasks, {name: new, done: false})
      reset("What comes next?")
    }
  }

  for task in tasks {
    row {
      task.done = checkbox(task.name, task.done)
      button "Delete" { tasks = filter(tasks, t => t != task) }
    }
  }
  print "{len(filter(tasks, t => not t.done))} left"
}
```

## The look of each device

A window has the standard design of the device that it is opened on. The program
stays the same, and its buttons, sliders and switches have the shape that people
know from there.

```osumium
window "Print photos" {
  copies = input("Copies", 12)
  size = select("Size", ["4×6", "5×7", "A4"], "5×7")
  brightness = slider("Brightness", 0..10, 6)
  borderless = checkbox("Borderless", true)
  button "Print" { print "Printing {copies} photos" }
  button "Cancel" { print "Nothing is printed" }
}
```

<img src="images/window-devices.png" width="830" alt="The window “Print photos” on an iPhone, on Android, on an iPhone at night, on a Mac, on Windows and on Linux. The same field, choice, slider, switch and buttons have the shapes and colors of each device">

| Opened on | Design |
|---|---|
| iPhone, iPad, Mac | that of iOS 26 and macOS 26 |
| Windows | Windows 11 |
| Android, Chromebook | Material 3 |
| Linux and others | GNOME |

Windows are bright or dark, as the device is set. On all of them, words can be
read by day and by night. That is why the blue of iPhones, Macs and GNOME is a
little darker here than what they usually have.

What the program says about [colors](#colors) and [design](#design) is always done
as it says, and the rest stays as on the device.

The picture shows six designs on one computer. On the devices themselves, the
letters are theirs too. In the [playground](../web/README.md), “As on” below the
result shows your window as on another device at any time.

## Colors

Buttons and sliders have the usual color of the device, which mostly is blue. If
you would like another one, say so in the window. A block after `color` gives the
color only to what the block shows:

```osumium
window "This month" {
  color("green")
  budget = input("Budget", $600)
  spent = input("Spent", $432)
  if spent <= budget {
    show_big("Left", budget - spent)
  } else {
    color("red") { show_big("Too much", spent - budget) }
  }
}
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/window-color-dark.png">
  <img src="images/window-color.png" width="420" alt="The window “This month”: the budget is $600 and $432 are spent. Below, in large numbers on green: left $168">
</picture>

| You write | What has the color |
|---|---|
| `color("green")` | the window; in a `card` or a `row`, only that |
| `color("red") { … }` | what the block shows: numbers, buttons, words, cards |
| `color(["red", "blue"]) { line_chart(…) }` | the lines or bars of a chart, one after the other |

There are 15 names in each language, and `light` and `dark` go with all of them:
`"light green"`. Any other color is written as on web pages: `"#1a7f5c"`.

| English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|
| `red` | `赤` | `红色` | `빨강` | `rojo` | `rouge` | `vermelho` |
| `orange` | `オレンジ` | `橙色` | `주황` | `naranja` | `orange` | `laranja` |
| `yellow` | `黄色` | `黄色` | `노랑` | `amarillo` | `jaune` | `amarelo` |
| `lime` | `黄緑` | `黄绿色` | `연두` | `lima` | `vert citron` | `verde limão` |
| `green` | `緑` | `绿色` | `초록` | `verde` | `vert` | `verde` |
| `teal` | `青緑` | `蓝绿色` | `청록` | `turquesa` | `turquoise` | `turquesa` |
| `sky blue` | `水色` | `天蓝色` | `하늘색` | `celeste` | `bleu ciel` | `azul claro` |
| `blue` | `青` | `蓝色` | `파랑` | `azul` | `bleu` | `azul` |
| `navy` | `紺` | `深蓝色` | `남색` | `azul marino` | `bleu marine` | `azul marinho` |
| `purple` | `紫` | `紫色` | `보라` | `morado` | `violet` | `roxo` |
| `pink` | `ピンク` | `粉色` | `분홍` | `rosa` | `rose` | `rosa` |
| `brown` | `茶色` | `棕色` | `갈색` | `marrón` | `marron` | `marrom` |
| `gray` | `灰色` | `灰色` | `회색` | `gris` | `gris` | `cinza` |
| `black` | `黒` | `黑色` | `검정` | `negro` | `noir` | `preto` |
| `white` | `白` | `白色` | `하양` | `blanco` | `blanc` | `branco` |
| `light …` | `薄い…` | `浅…` | `연한 …` | `… claro` | `… clair` | `… claro` |
| `dark …` | `濃い…` | `深…` | `진한 …` | `… oscuro` | `… foncé` | `… escuro` |

Where a color with a name would make words hard to read, Osumium makes it a little
darker or lighter. So one name is enough for bright and for dark screens. On a
dark screen, `"black"` is white. A color written as a code is the same on both.

The [extension for VS Code](../editors/vscode/README.md#english) lists the names
as soon as you type the quote, and shows each color beside its name.

## Design

How things look is up to you: give what you would like to change its name and a
value, after what `window`, `button` and the others need anyway.

```osumium
window("Soda Bar", background: ["#e3f7ec", "#c9efdf"], font: "rounded", corners: 26, width: 460) {
  glasses = slider("Melon soda", 1..8, 2, color: "#1f9d6a")
  show_big("Total", glasses * $4.50, size: 52, background: "#d7263d")
  button("Order", width: 100%, height: 56, size: 18, background: "#17493a") {
    print "Thank you!"
  }
}
```

<img src="images/window-design.png" width="420" alt="The window “Soda Bar”: on light green, with round corners, a slider for the number of melon sodas, the total of $9 on red, and a dark green button “Order”">

A color written as a code, such as `"#1f9d6a"`, is always exactly that color. For
the words on it, Osumium takes a color that can be read there; with `text_color` you
choose it yourself.

### Many things at once

`design` saves you from writing the same thing again and again:

| You write | What changes |
|---|---|
| `design(font: "serif")` | the window or the card that it is in |
| `design(button, corners: 0)` | all buttons there; `design(button, heading, …)` takes several |
| `design(size: 20, bold: true) { … }` | each thing that the block shows |

What a single `button(…)` says itself comes before all of these.

[The calculator](../examples/windows/calculator.os) needs nothing more. Its
body and its display, the size and the corners of its keys, four in each line,
and their shadows take about ten lines of the program.

<img src="images/window-calculator.png" width="336" alt="A calculator: a dark green body with a light green display, white keys in lines of four, and a coral “=” below them">

### What can be changed

| Name | Value | What it changes |
|---|---|---|
| `color` | a color; for charts also a list such as `["red", "blue"]` | buttons, sliders, large numbers and charts |
| `text_color` | a color | the words |
| `background` | a color; `["#e3f7ec", "#c9efdf"]` runs from the first, above, into the second; `"none"` for nothing | what is behind it |
| `size` | a number | the letters; 16 is the usual size |
| `font` | `"sans"`, `"serif"`, `"rounded"`, `"mono"`, `"handwriting"`, or the name of a font on the computer of the person who looks at it | the shape of the letters |
| `bold` | `true`, `false`, or a number from 1 to 1000 | how heavy the letters are: 400 is usual, and 700 is bold |
| `italic`, `underline` | `true`, `false` | slanted letters, a line under them |
| `align` | `"left"`, `"center"`, `"right"` | where it stands in its line |
| `line_height` | a number | how high each line is: `1.8` is 1.8 times the size of the letters |
| `letter_spacing` | a number | room to add between the letters |
| `corners` | a number | how round the corners are; `0` for square ones |
| `border` | how wide, a color, or `[2, "red"]` | a line around it |
| `shadow` | a number, a color, or `[6, "blue"]`; `false` for none | how far it seems to be above what is behind it |
| `padding` | a number, `[above and below, sides]`, or `[above, right, below, left]` | the room between its edge and what is in it |
| `margin` | the same | the room around it |
| `gap` | a number | the room between the things in a `window`, a `card` or a `row` |
| `width` | a number, or a part such as `50%` | how wide it is; `100%` takes the whole line |
| `height` | a number, or a part | how high it is, or higher where what is in it needs that; in a table, one can scroll |
| `columns` | a number | how many things stand side by side in a `window` or a `card`; fewer on a narrow screen |
| `theme` | `"light"`, `"dark"`, `"auto"` | whether a `window` is bright or dark |
| `css` | a text | whatever else there is, written as for web pages: `css: "opacity: 0.6"` |

Lengths are numbers, where 16 is the usual size of letters on the device. `5 cm`,
with a unit, works as well.

What you do not say stays [as on the device](#the-look-of-each-device). A window
with a `background` or a `theme` has the same colors by day and by night. Any
other window is bright or dark, as people have set their computer or phone. So if
you write a code for `text_color`, say what is behind the words as well, and they
can be read on both.

The [extension for VS Code](../editors/vscode/README.md#english) lists all of
these, and what they do, as soon as you have written `button("Add", `.

These names, too, work in every language:

| English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|
| `color` | `色` | `颜色` | `색` | `color` | `couleur` | `cor` |
| `text_color` | `文字色` | `文字颜色` | `글자색` | `color_de_texto` | `couleur_du_texte` | `cor_do_texto` |
| `background` | `背景` | `背景` | `배경` | `fondo` | `fond` | `fundo` |
| `size` | `大きさ` | `大小` | `크기` | `tamaño` | `taille` | `tamanho` |
| `font` | `書体` | `字体` | `글꼴` | `fuente` | `police` | `fonte` |
| `bold` | `太字` | `粗体` | `굵게` | `negrita` | `gras` | `negrito` |
| `italic` | `斜体` | `斜体` | `기울임` | `cursiva` | `italique` | `itálico` |
| `underline` | `下線` | `下划线` | `밑줄` | `subrayado` | `souligné` | `sublinhado` |
| `align` | `そろえ` | `对齐` | `정렬` | `alineación` | `alignement` | `alinhamento` |
| `line_height` | `行間` | `行距` | `줄간격` | `interlineado` | `interligne` | `entrelinha` |
| `letter_spacing` | `字間` | `字距` | `자간` | `interletrado` | `interlettrage` | `espaçamento_de_letras` |
| `corners` | `角` | `圆角` | `모서리` | `esquinas` | `coins` | `cantos` |
| `border` | `枠線` | `边框` | `테두리` | `borde` | `bordure` | `borda` |
| `shadow` | `影` | `阴影` | `그림자` | `sombra` | `ombre` | `sombra` |
| `padding` | `余白` | `内边距` | `안쪽여백` | `relleno` | `marge_intérieure` | `preenchimento` |
| `margin` | `外側の余白` | `外边距` | `바깥여백` | `margen` | `marge` | `margem` |
| `gap` | `間隔` | `间距` | `간격` | `espacio` | `espacement` | `espaço` |
| `width` | `幅` | `宽度` | `너비` | `ancho` | `largeur` | `largura` |
| `height` | `高さ` | `高度` | `높이` | `alto` | `hauteur` | `altura` |
| `columns` | `列` | `列数` | `열` | `columnas` | `colonnes` | `colunas` |
| `theme` | `テーマ` | `主题` | `테마` | `tema` | `thème` | `tema` |
| `css` | `css` | `css` | `css` | `css` | `css` | `css` |

## Pictures

`image` shows a photo or a drawing from a file. Its name is looked
for from the folder in which the program is run:

```osumium
window "Holidays" {
  color("teal")
  card "Three days at the lake" {
    image("photos/lake.jpg", "A lake between mountains in the morning")
    print "Not a cloud, and nobody around."
  }
  row {
    image("photos/forest.jpg", "Fir trees in the fog")
    image("photos/sea.jpg", "The sea on the way home")
    image("photos/cat.jpg", "Our cat, who stayed at home")
  }
}
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/window-pictures-dark.jpg">
  <img src="images/window-pictures.jpg" width="420" alt="The window “Holidays”: a card with a large photo of a lake above its title and a sentence, and below it three photos side by side, all of the same height">
</picture>

The second text says what the picture shows. It is read aloud to people who
cannot see the picture, and stands below it when somebody presses it to see it
large.

- The file is a JPEG, PNG, GIF, WebP, AVIF or SVG. Save photos in the format of
  phones, HEIC, as JPEG first.
- A picture has its own size, and is never wider than the window.
- In a `row`, pictures are equally high. Four or more go on in the next line when
  there is no room for all.
- A photo that comes first in a `card` reaches the edges of the card.
- When the file has been changed, the new picture is there the next time that
  something happens in the window.

[examples/windows/album.os](../examples/windows/album.os) shows all photos in
a folder.

### Drawings

A text that begins with `<svg` is a drawing, and needs no file. It is written in
[SVG](https://developer.mozilla.org/docs/Web/SVG), and the program can put in what
it has calculated:

```osumium
window "Saving" {
  color("green")
  goal = input("Goal", $900)
  saved = input("Saved", $612)
  part = round(saved / goal * 100)
  image("<svg viewBox='0 0 120 120' width='200'>
    <g fill='none' stroke-width='13' transform='rotate(-90 60 60)'>
      <circle cx='60' cy='60' r='52' stroke='currentColor' opacity='0.12'/>
      <circle cx='60' cy='60' r='52' stroke='accentColor' stroke-linecap='round'
        pathLength='100' stroke-dasharray='{part} 100'/>
    </g>
    <text x='60' y='69' text-anchor='middle' font-size='26' font-weight='600' fill='currentColor'>{part}%</text>
  </svg>", "{part}% of the goal is saved")
  print "{goal - saved} to go."
}
```

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/window-drawing-dark.png">
  <img src="images/window-drawing.png" width="420" alt="The window “Saving”: the goal is $900 and $612 are saved. Below, a green ring that is closed to 68%, and the words “$288 to go”">
</picture>

`currentColor` is the color of words, and `accentColor` that of the window. Both
suit bright and dark screens. A drawing without a `width` is as wide as the
window.

## Buttons

The block of `button "Add" { … }` runs once each time somebody presses it.

- Enter in a field presses the next button.
- A button right after an empty field for a text shares its line, as in the list
  above.
- What the block prints appears below the button and stays there until something
  changes.
- `exit()` ends the program.

## As time passes

The block of `timer(1 s) { … }` runs each time that much time has passed.

```osumium
left = 180
running = false
window "Three minutes" {
  show_big("Left", "{floor(left / 60)} min {left mod 60} s")
  if left == 0 {
    print "The tea is ready!"
  } else if running {
    timer(1 s) { left -= 1 }
    button "Stop" { running = false }
  } else {
    button "Start" { running = true }
  }
}
```

## More than one window

Several windows get tabs at the top. All of them use the variables that are
written before them. [`examples/windows/budget.os`](../examples/windows/budget.os)
reads a file, shows it as charts, and has a second window to add to it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="images/window-budget-dark.png">
  <img src="images/window-budget.png" width="420" alt="The window of household accounts, with the tabs “Overview” and “Add”: what was spent in December 2026, a chart with bars for what it was for, and a chart with a line for the months">
</picture>

## When there is a mistake

If the program makes a mistake while it draws a window, the window shows what
there is up to there, then what went wrong and in which line. The program goes
on. Once what was typed is corrected, the window is back.

## Safety

- A program with windows can read and write files like any other program. Look at
  one from somebody else with `osumium explain` before you run it
  ([more](spec.en.md#files-and-environment-variables)).
- Only this computer can see the window. Its address has a long number that nobody
  can guess, and it answers no other page. But others who are logged in to the
  same computer at the time may see the address in the list of running programs.
- The page loads nothing from the internet, and sends nothing there.
- A window can stay open for as long as you like. What the program made for the
  window before is [not kept](spec.en.md#memory): after 6,000 clicks, a window
  with a table of 60 rows still needs 3 MB.

## What is still missing

- Choosing a file.

## Names in seven languages

Every program can use the names of every language.

| English | 日本語 | 中文 | 한국어 | Español | Français | Português |
|---|---|---|---|---|---|---|
| `window` | `画面` | `窗口` | `창` | `ventana` | `fenêtre` | `janela` |
| `button` | `ボタン` | `按钮` | `버튼` | `botón` | `bouton` | `botão` |
| `row` | `横並び` | `横排` | `가로줄` | `fila` | `rangée` | `fileira` |
| `card` | `カード` | `卡片` | `카드` | `tarjeta` | `carte` | `cartão` |
| `color` | `色` | `颜色` | `색` | `color` | `couleur` | `cor` |
| `design` | `デザイン` | `样式` | `디자인` | `diseño` | `style` | `estilo` |
| `image` | `画像` | `图片` | `이미지` | `imagen` | `image` | `imagem` |
| `heading` | `見出し` | `标题` | `제목` | `encabezado` | `titre` | `título` |
| `checkbox` | `チェック` | `复选框` | `체크박스` | `casilla` | `case_à_cocher` | `caixa_de_seleção` |
| `slider` | `スライダー` | `滑块` | `슬라이더` | `deslizador` | `curseur` | `controle_deslizante` |
| `select` | `選択` | `选项` | `선택` | `seleccionar` | `sélectionner` | `selecionar` |
| `table` | `表` | `表格` | `표` | `tabla` | `tableau` | `tabela` |
| `chart` | `グラフ` | `图表` | `그래프` | `gráfico` | `graphique` | `gráfico` |
| `line_chart` | `折れ線グラフ` | `折线图` | `꺾은선그래프` | `gráfico_de_líneas` | `courbe` | `gráfico_de_linhas` |
| `show_big` | `大きく表示` | `放大显示` | `크게출력` | `mostrar_grande` | `afficher_en_grand` | `mostrar_grande` |
| `reset` | `リセット` | `重置` | `초기화` | `restablecer` | `réinitialiser` | `redefinir` |
| `timer` | `タイマー` | `计时器` | `타이머` | `temporizador` | `minuteur` | `temporizador` |
