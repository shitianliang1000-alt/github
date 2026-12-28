// Small drawings of what the library has: parts of windows the way they look
// there, and what each change of a design does. Their colors are in style.css.
// All are 96 by 56.

// The letter that shows what a design does to words.
const LETTERS = { ja: "あ", zh: "字", ko: "가" };

const box = (name, x, y, width, height, round = 0) =>
  `<rect class="${name}" x="${x}" y="${y}" width="${width}" height="${height}" rx="${round}"/>`;
// Words that are too small to be read.
const line = (x, y, width, name = "line", height = 4) => box(name, x, y, width, height, height / 2);
const words = (text, x, y, size, name = "", more = "") =>
  `<text class="${name}" x="${x}" y="${y}" font-size="${size}" ${more}>${text}</text>`;
const path = (d, name = "stroke") => `<path class="${name}" d="${d}"/>`;

const sheet = (x = 8, y = 9, width = 80, height = 38) => box("sheet", x, y, width, height, 7);
// A row of a form: what it is called, and a field.
const field = (inside, x = 44) => sheet(8, 16, 80, 24) + line(15, 26, 20) + box("field", x, 21, 83 - x, 14, 4) + inside;
const pill = (x, y, width, height, inside) => box("tint", x, y, width, height, height / 2) + inside;
// ↔ between two places, or ↕.
const across = (x, y, to) => path(`M${x} ${y}H${to}M${x + 4} ${y - 4}L${x} ${y}l4 4M${to - 4} ${y - 4}l4 4-4 4`);
const upright = (x, y, to) => path(`M${x} ${y}V${to}M${x - 4} ${y + 4}L${x} ${y}l4 4M${x - 4} ${to - 4}l4 4 4-4`);

// By the names in language/parts.lang. `text` is what the program would say,
// and `letter` one of the reader's.
const PICTURES = {
  "part:window": () => box("sheet", 16, 7, 64, 42, 7) + line(24, 15, 28, "strong", 5) + line(24, 25, 46) + pill(24, 34, 22, 9, ""),
  "part:heading": () => line(14, 15, 46, "strong", 8) + line(14, 30, 66) + line(14, 39, 52),
  "part:text": () => line(14, 15, 66) + line(14, 25, 58) + line(14, 35, 38),
  "part:photo": () => box("sky", 18, 8, 60, 40, 6) + '<circle class="sun" cx="62" cy="19" r="5"/>'
    + path("M18 38c8-9 15-11 23-4 6-8 14-10 20-4 6-4 12-3 17 1v11a6 6 0 0 1-6 6H24a6 6 0 0 1-6-6z", "hills")
    + path("M18 43c12-6 24-6 34-1 10-4 18-3 26 0a6 6 0 0 1-6 6H24a6 6 0 0 1-6-5z", "meadow"),
  "part:card": () => sheet(12, 8, 72, 40) + line(20, 16, 24, "strong", 5) + line(20, 27, 54) + line(20, 36, 40),
  "part:row": () => pill(11, 19, 35, 18, line(19, 26, 19, "blue")) + pill(50, 19, 35, 18, line(58, 26, 19, "blue")),

  "part:number": () => field(words("3", 63.5, 31.5, 9.5, "", 'text-anchor="middle"')
    + path("M48.5 28h5M74 28h5M76.5 25.5v5", "thin blue")),
  "part:amount": (text) => field(words(text.match(/, (.+)\)/)?.[1] ?? "12", 79, 31.5, 8.5, "", 'text-anchor="end"'), 40),
  "part:words": () => field(line(45, 26, 22, "ink") + path("M71 24v8", "thin blue"), 40),
  "part:date": () => sheet(28, 7, 40, 42) + path("M28 14a7 7 0 0 1 7-7h26a7 7 0 0 1 7 7v4H28z", "blue")
    + [0, 1, 2, 3].flatMap((x) => [0, 1, 2].map((y) => (x === 2 && y === 1 ? "" : box("line", 34 + x * 8, 24 + y * 7.5, 4, 4, 1.2)))).join("")
    + box("blue", 48.5, 30, 7, 7, 2.5),
  "part:slider": () => sheet(8, 12, 80, 32) + line(15, 19, 20) + line(15, 32, 66, "field") + line(15, 32, 40, "blue")
    + box("knob", 49, 28, 15, 12, 6),
  "part:choice": () => sheet(8, 14, 80, 28) + box("field", 14, 19, 68, 18, 9) + box("raised", 38, 21, 20, 14, 7)
    + words("S", 26, 31.5, 9.5, "", 'text-anchor="middle"') + words("M", 48, 31.5, 9.5, "bold", 'text-anchor="middle"')
    + words("L", 70, 31.5, 9.5, "", 'text-anchor="middle"'),
  "part:checkbox": () => sheet(8, 16, 80, 24) + line(15, 26, 28) + box("blue", 60, 21.5, 22, 13, 6.5) + box("knob", 67, 23, 13.5, 10, 5),

  "part:button": () => pill(22, 15, 52, 22, line(35, 24, 26, "blue"))
    + path("m61 29 13 5-5.5 2.5L66 42z", "arrow"),
  "part:counter": () => pill(12, 18, 32, 20, words("+1", 28, 32, 11, "bold tinted", 'text-anchor="middle"'))
    + words("3", 66, 38, 29, "bold tinted", 'text-anchor="middle"'),
  "part:list": () => box("sheet", 12, 6, 54, 13, 4.5) + line(18, 10.5, 22) + '<circle class="tint" cx="76" cy="12.5" r="6.5"/>'
    + path("M73 12.5h6M76 9.5v6", "thin blue") + [27, 36, 45].map((y, i) => line(12, y, [50, 38, 46][i], "ink", 3.5)).join(""),
  "part:clear": () => sheet(8, 16, 80, 24) + line(15, 26, 26, "field") + pill(56, 20, 26, 16, path("M73.5 26.2a4.8 4.8 0 1 0 .6 3.6M74 22.8v3.7h-3.7", "thin blue")),
  "part:timer": () => '<circle class="sheet" cx="48" cy="30" r="18"/>' + path("M48 18v2.5M60 30h-2.5M48 42v-2.5M36 30h2.5", "thin quiet")
    + path("M48 30v-8.5M48 30l6 4") + path("M44.5 7h7M48 7v4.5", "stroke"),

  "part:big": () => box("blue", 10, 9, 76, 38, 8) + line(18, 16, 20, "over") + words("42", 17.5, 40.5, 19, "bold white"),
  "part:table": () => sheet(10, 7, 76, 42) + line(17, 14, 14, "line", 3) + line(65, 14, 14, "line", 3)
    + path("M17 21.5h62M17 35h62", "hair") + [26.5, 40].map((y, i) => line(17, y, [22, 28][i], "ink", 3.5) + line(63, y, 16, "ink", 3.5)).join(""),
  "part:chart": () => sheet(10, 7, 76, 42) + path("M19 12v32", "hair")
    + [[13.5, 28], [24.5, 56], [35.5, 40]].map(([y, width]) => path(`M19 ${y}h${width - 2}a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H19z`, "blue")).join(""),
  "part:line_chart": () => sheet(10, 7, 76, 42) + path("M17 42V34l19-18 19 8 19 11v7z", "area")
    + path("M17 34l19-18 19 8 19 11") + '<circle class="dot" cx="74" cy="35" r="3"/>',

  "look:color": () => '<circle class="c1" cx="30" cy="28" r="11"/><circle class="c2" cx="48" cy="28" r="11"/><circle class="c3" cx="66" cy="28" r="11"/>',
  "look:text_color": (_, letter) => words(letter, 48, 35, 27, "bold colored", 'text-anchor="middle"') + box("colored", 32, 42, 32, 5, 2.5),
  "look:background": () => box("mint", 16, 7, 64, 42, 7) + line(24, 16, 26, "strong", 5) + line(24, 27, 46) + line(24, 36, 34),
  "look:size": (_, letter) => words(letter, 27, 40, 15) + words(letter, 60, 42, 35, "", 'text-anchor="middle"'),
  "look:font": (_, letter) => words(letter === "A" ? "Ag" : letter, 48, 39, 32, "serif", 'text-anchor="middle"'),
  "look:bold": (_, letter) => words(letter, 32, 38, 28, "", 'text-anchor="middle"') + words(letter, 64, 38, 28, "heavy", 'text-anchor="middle"'),
  "look:italic": (_, letter) => `<g transform="skewX(-14)">${words(letter, 57, 39, 31, "", 'text-anchor="middle"')}</g>`,
  "look:underline": (_, letter) => words(letter, 48, 36, 27, "", 'text-anchor="middle"') + box("blue", 32, 42, 32, 3, 1.5),
  "look:align": () => path("M48 7v42", "guide") + line(22, 15, 52, "ink") + line(32, 26, 32, "ink") + line(27, 37, 42, "ink"),
  "look:line_height": () => line(34, 12, 48, "ink") + line(34, 26, 42, "ink") + line(34, 40, 46, "ink") + upright(20, 13, 43),
  "look:letter_spacing": (_, letter) => words(letter, 20, 34, 22, "", 'text-anchor="middle"') + words(letter, 48, 34, 22, "", 'text-anchor="middle"')
    + words(letter, 76, 34, 22, "", 'text-anchor="middle"') + across(29, 45, 67),
  "look:corners": () => box("sheet", 20, 10, 56, 36, 14) + path("M20 24a14 14 0 0 1 14-14M62 10a14 14 0 0 1 14 14M76 32a14 14 0 0 1-14 14M34 46a14 14 0 0 1-14-14", "thick"),
  "look:border": () => box("sheet bordered", 20, 11, 56, 34, 6),
  "look:shadow": () => box("shade", 24, 17, 56, 34, 7) + box("shade", 22, 14, 56, 34, 7) + box("sheet", 18, 8, 56, 34, 7),
  "look:padding": () => box("sheet", 17, 7, 62, 42, 6) + path("M23 7h50a6 6 0 0 1 6 6v30a6 6 0 0 1-6 6H23a6 6 0 0 1-6-6V13a6 6 0 0 1 6-6zM27 17v22h42V17z", "band")
    + line(33, 21, 30, "ink") + line(33, 30, 22, "ink"),
  "look:margin": () => path("M14 5h68v46H14zM26 15v26h44V15z", "band") + box("sheet", 26, 15, 44, 26, 5) + line(33, 23, 28, "ink") + line(33, 31, 18, "ink"),
  "look:gap": () => box("sheet", 8, 12, 28, 32, 5) + box("sheet", 60, 12, 28, 32, 5) + box("band", 38, 12, 20, 32) + across(40, 28, 56),
  "look:width": () => box("sheet", 14, 10, 68, 22, 5) + across(14, 42, 82),
  "look:height": () => box("sheet", 18, 8, 44, 40, 5) + upright(76, 8, 48),
  "look:columns": () => [8, 36.5, 65].map((x) => box("sheet", x, 10, 23, 36, 4.5) + line(x + 5, 16, 13, "ink", 3.5) + line(x + 5, 23, 10, "line", 3.5)).join(""),
  "look:theme": () => path("M48 7h25a7 7 0 0 1 7 7v28a7 7 0 0 1-7 7H48z", "dark") + path("M48 7H23a7 7 0 0 0-7 7v28a7 7 0 0 0 7 7h25z", "light")
    + '<circle class="sun" cx="32" cy="28" r="6.5"/>' + path("M69 31.5A8 8 0 0 1 60.5 21a8 8 0 1 0 8.5 10.5z", "moon"),
};

// The drawing for something of the library, as SVG. `text` is the code that
// belongs to it.
export function drawing(id, language, text) {
  const inside = PICTURES[id]?.(text, LETTERS[language] ?? "A") ?? "";
  return `<svg class="draw" viewBox="0 0 96 56" aria-hidden="true">${inside}</svg>`;
}
