// An editor for programs. What somebody types goes into a textarea, with all
// the ways to type that the browser and the system have; its letters cannot be
// seen. Below it the same text is painted in colors, line for line.

import { ask } from "./engine.js";
import { make } from "./parts.js";
import { say } from "./words.js";

// How long nobody types before mistakes are shown.
const PAUSE_MS = 450;
// Longer texts have no colors, so that typing stays quick.
const LONGEST = 40_000;
const QUOTES = "\"'“”「『";
const escaped = (text) => text.replace(/[&<>]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;" })[c]);

// The lines of a text as HTML. `colors` and `marks` are [from, to, class], in
// order; colors do not overlap.
function painted(text, colors, marks) {
  const edges = new Set([0, text.length]);
  for (const [from, to] of [...colors, ...marks]) edges.add(from).add(to);
  for (let at = text.indexOf("\n"); at >= 0; at = text.indexOf("\n", at + 1)) edges.add(at).add(at + 1);
  const places = [...edges].filter((at) => at <= text.length).sort((a, b) => a - b);
  const lines = [""];
  let next = 0;
  for (let i = 0; i + 1 < places.length; i += 1) {
    const [from, to] = [places[i], places[i + 1]];
    const part = text.slice(from, to);
    if (part === "\n") {
      lines.push("");
      continue;
    }
    while (next < colors.length && colors[next][1] <= from) next += 1;
    const color = colors[next]?.[0] <= from ? colors[next] : null;
    const names = marks.filter(([a, b]) => a <= from && to <= b).map(([, , name]) => name);
    if (color) names.unshift(color[2]);
    lines[lines.length - 1] += names.length === 0 ? escaped(part)
      : `<span class="${names.join(" ")}" data-at="${from}">${escaped(part)}</span>`;
  }
  return lines;
}

//   label      what the editor is called, for a screen reader
//   hint       what it says while there is no text
//   isProgram  whether the text is a program, or only a text
//   onChange   is called when the text has changed
//   onProblems gets the mistakes that are found, or null while somebody types
//   onRun      is called when somebody presses Ctrl and Enter
export function newEditor({ label, hint = "", isProgram, onChange, onProblems = () => {}, onRun = () => {} }) {
  const area = make("textarea", {
    spellcheck: "false", autocapitalize: "off", autocomplete: "off", autocorrect: "off",
    "aria-label": label, placeholder: hint, "data-gramm": "false",
  });
  const paint = make("div.paint", { "aria-hidden": "true" });
  const paper = make("div.paper", {}, paint, area);
  const box = make("div.code", {}, paper);
  // The keyboard of a phone calls every word a composition.
  const onTouch = matchMedia("(pointer: coarse)").matches;
  let lines = [];
  let marks = [];
  let checking = null;

  // -------------------------------------------------------------- painting

  function show() {
    const text = area.value;
    const colors = isProgram && text.length <= LONGEST ? ask("colors", text) ?? [] : [];
    const now = painted(text, colors, marks);
    // Only the lines that are different.
    let start = 0;
    while (start < lines.length && start < now.length && lines[start] === now[start]) start += 1;
    let end = 0;
    while (end < lines.length - start && end < now.length - start
      && lines[lines.length - 1 - end] === now[now.length - 1 - end]) end += 1;
    const after = paint.children[lines.length - end] ?? null;
    for (let i = start; i < lines.length - end; i += 1) paint.children[start].remove();
    for (const line of now.slice(start, now.length - end)) {
      const part = make("div.line");
      part.innerHTML = line;
      paint.insertBefore(part, after);
    }
    lines = now;
    // Room for the numbers of the lines.
    paper.style.setProperty("--digits", Math.max(2, String(lines.length).length));
    showLine();
  }

  // The line where the cursor is.
  function showLine() {
    const { value, selectionStart } = area;
    const row = document.activeElement === area ? value.slice(0, selectionStart).split("\n").length - 1 : -1;
    paint.querySelector(".here")?.classList.remove("here");
    paint.children[row]?.classList.add("here");
  }

  // Where a character of the text is on the screen.
  function placeOf(at) {
    const before = area.value.slice(0, at);
    const line = paint.children[before.split("\n").length - 1];
    let left = at - (before.lastIndexOf("\n") + 1);
    const texts = document.createTreeWalker(line, NodeFilter.SHOW_TEXT);
    while (texts.nextNode()) {
      const node = texts.currentNode;
      if (left <= node.length) {
        const range = document.createRange();
        range.setStart(node, Math.max(left - 1, 0));
        range.setEnd(node, left);
        const rects = range.getClientRects();
        const rect = rects[rects.length - 1];
        if (rect) return { x: left > 0 ? rect.right : rect.left, top: rect.top, bottom: rect.bottom };
      }
      left -= node.length;
    }
    const { left: x, top, bottom } = line.getBoundingClientRect();
    return { x: x + parseFloat(getComputedStyle(line).paddingLeft), top, bottom };
  }

  // -------------------------------------------------------------- changing

  // Puts a text in the place of another. `select` is the part of it that is
  // selected then. The browser can undo it.
  function replace(from, to, text, [a, b] = [text.length, text.length]) {
    area.focus();
    area.setSelectionRange(from, to);
    const done = from === to && text === "" ? true
      : document.execCommand(text === "" ? "delete" : "insertText", false, text);
    if (!done) {
      area.setRangeText(text, from, to, "end");
      changed();
    }
    area.setSelectionRange(from + a, from + b);
  }

  // Makes the text another one, and changes only what is different.
  function become(text) {
    const old = area.value;
    const most = Math.min(old.length, text.length);
    let start = 0;
    while (start < most && old[start] === text[start]) start += 1;
    let end = 0;
    while (end < most - start && old.at(-1 - end) === text.at(-1 - end)) end += 1;
    const at = area.selectionStart;
    const top = box.scrollTop;
    replace(start, old.length - end, text.slice(start, text.length - end));
    area.setSelectionRange(Math.min(at, text.length), Math.min(at, text.length));
    box.scrollTop = top;
  }

  function changed() {
    marks = [];
    show();
    onProblems(null);
    clearTimeout(checking);
    checking = setTimeout(check, PAUSE_MS);
    onChange();
  }

  function check() {
    clearTimeout(checking);
    if (!isProgram) return [];
    const found = ask("problems", area.value) ?? [];
    marks = found.map(({ from, to, level }) => [from, to, level]);
    show();
    onProblems(found);
    return found;
  }

  // ----------------------------------------------------------- suggestions

  const words = make("div.words", { role: "listbox", hidden: true });
  const about = make("div.about", { hidden: true });
  const shape = make("div.shape", { hidden: true });
  box.append(words, about, shape);
  let offered = null;
  let chosen = -1;

  // Puts a small sheet where a character is, below it or above.
  function put(sheet, at, above = false) {
    sheet.hidden = false;
    const frame = box.getBoundingClientRect();
    const { x, top, bottom } = placeOf(at);
    const { offsetWidth: width, offsetHeight: height } = sheet;
    const fits = above ? top - frame.top > height + 8 : frame.bottom - bottom > height + 8;
    const under = above !== fits;
    const y = (under ? bottom + 6 : top - height - 6) - frame.top + box.scrollTop;
    sheet.style.left = `${Math.max(8, Math.min(x - frame.left - 12, box.clientWidth - width - 8))}px`;
    sheet.style.top = `${Math.max(y, 4)}px`;
  }

  function closeWords() {
    offered = null;
    words.hidden = true;
    about.hidden = true;
    area.removeAttribute("aria-activedescendant");
  }

  function choose(i) {
    chosen = i;
    words.querySelector("[aria-selected=true]")?.setAttribute("aria-selected", "false");
    const row = words.children[i];
    if (!row) return;
    row.setAttribute("aria-selected", "true");
    row.scrollIntoView({ block: "nearest" });
    area.setAttribute("aria-activedescendant", row.id);
  }

  function offer(asked = false) {
    const { value: text, selectionStart: at, selectionEnd } = area;
    const last = text[at - 1] ?? "";
    if (!isProgram || at !== selectionEnd || !(asked || /[\p{L}\p{N}_.]/u.test(last) || QUOTES.includes(last))) {
      closeWords();
      return;
    }
    const found = ask("complete", text, at);
    const typed = text.slice(found?.from ?? at, at);
    const items = (found?.items ?? []).filter(({ kind }) =>
      asked || typed !== "" || last === "." || kind === "color" || kind === "value");
    if (items.length === 0 || (items.length === 1 && items[0].insert === typed)) {
      closeWords();
      return;
    }
    offered = { ...found, items };
    words.replaceChildren(...items.map((item, i) => make("div.word", {
      role: "option", id: `word-${i}`, "aria-selected": "false",
      onclick: () => accept(i),
    }, make(`span.kind.${item.kind}`), make("span.label", {}, item.label),
    make("span.detail", {}, (["keyword", "outline"].includes(item.kind) ? item.detail : item.doc).split("\n")[0]))));
    put(words, found.from);
    words.scrollTop = 0;
    // A word that is finished already is not in the way of the Enter key.
    choose(items[0].insert === typed ? -1 : 0);
  }

  function accept(i) {
    const { from, to, items } = offered;
    const { insert, select } = items[i];
    closeWords();
    // The lines after the first are as far in as the one where it goes.
    const text = area.value;
    const indent = /^[ \t]*/.exec(text.slice(text.lastIndexOf("\n", from - 1) + 1, from))[0];
    const moved = (at) => at + indent.length * (insert.slice(0, at).split("\n").length - 1);
    replace(from, to, insert.replaceAll("\n", `\n${indent}`), select.map(moved));
    if (select[0] === select[1] && QUOTES.includes(insert[select[0] - 1])) offer();
    else if (/[(（]/.test(insert)) showShape();
  }

  // The ways to call the function whose arguments are being written.
  function showShape() {
    const at = area.selectionStart;
    const found = isProgram && !offered ? ask("signature", area.value, at) : null;
    if (!found) {
      shape.hidden = true;
      return;
    }
    const { label, params } = found.shapes[found.shape];
    const now = params[found.active];
    shape.replaceChildren(...(now
      ? [label.slice(0, now[0]), make("b", {}, label.slice(...now)), label.slice(now[1])] : [label]));
    put(shape, at, true);
  }

  // What the word below the mouse is.
  let hovering = null;
  function closeHelp() {
    clearTimeout(hovering);
    if (!offered) about.hidden = true;
  }
  area.addEventListener("mousemove", ({ clientX, clientY, buttons }) => {
    closeHelp();
    if (!isProgram || buttons > 0 || offered) return;
    hovering = setTimeout(() => {
      const word = document.elementsFromPoint(clientX, clientY).find((part) => part.dataset?.at && paint.contains(part));
      if (!word || offered) return;
      const at = Number(word.dataset.at);
      const problem = problems.find(({ from, to }) => from <= at && at < to);
      const found = problem ? null : ask("help", area.value, at + 1);
      if (!problem && !found) return;
      const [head, ...rest] = problem ? [problem.message, problem.hint ?? ""] : found.text.split("\n");
      about.replaceChildren(make("b", {}, head), make("div", {}, rest.map((line) => line.trim()).join("\n")));
      put(about, at, true);
    }, 350);
  });
  area.addEventListener("mouseleave", closeHelp);
  let problems = [];
  const heard = onProblems;
  onProblems = (found) => {
    problems = found ?? [];
    heard(found);
  };

  // -------------------------------------------------------------- the keys

  // The selected lines: where they begin and end.
  function selectedLines() {
    const { value, selectionStart: a, selectionEnd: b } = area;
    const from = value.lastIndexOf("\n", a - 1) + 1;
    const end = value.indexOf("\n", b > a && value[b - 1] === "\n" ? b - 1 : b);
    return [from, end < 0 ? value.length : end];
  }

  function changeLines(change) {
    const [from, to] = selectedLines();
    const text = area.value.slice(from, to).split("\n").map(change).join("\n");
    replace(from, to, text, [0, text.length]);
  }

  function newLine() {
    const { value, selectionStart: a, selectionEnd: b } = area;
    const line = value.slice(value.lastIndexOf("\n", a - 1) + 1, a);
    const indent = /^[ \t]*/.exec(line)[0];
    if (!isProgram || !/\{\s*(\S+\s*=>\s*)?$/.test(line)) {
      replace(a, b, `\n${indent}`);
      return;
    }
    // Inside a block, which also gets its end when it has none.
    const count = (sign) => value.split(sign).length;
    const inside = `\n${indent}  `;
    const rest = value[b] === "}" || count("{") > count("}") ? `\n${indent}` : "";
    const end = value[b] === "}" || rest === "" ? "" : "}";
    replace(a, b, inside + rest + end, [inside.length, inside.length]);
  }

  // After Escape the Tab key leaves the editor.
  let leaving = false;
  const KEYS = {
    ArrowDown: () => offered && choose((chosen + 1) % offered.items.length),
    ArrowUp: () => offered && choose((Math.max(chosen, 0) + offered.items.length - 1) % offered.items.length),
    Escape() {
      const open = offered || !shape.hidden || !about.hidden;
      closeWords();
      shape.hidden = true;
      leaving = !open;
      return open;
    },
    Enter() {
      if (offered && chosen >= 0) accept(chosen);
      else newLine();
      return true;
    },
    Tab({ shiftKey }) {
      if (leaving) return false;
      const { value, selectionStart: a, selectionEnd: b } = area;
      if (offered) accept(Math.max(chosen, 0));
      else if (shiftKey) changeLines((line) => line.replace(/^ {1,2}|^\t/, ""));
      else if (value.slice(a, b).includes("\n")) changeLines((line) => (line === "" ? line : `  ${line}`));
      else replace(a, b, "  ");
      return true;
    },
    "}"() {
      const { value, selectionStart: a, selectionEnd: b } = area;
      const from = value.lastIndexOf("\n", a - 1) + 1;
      const line = value.slice(from, a);
      if (!isProgram || !/^ {2,}$/.test(line)) return false;
      replace(from, b, `${line.slice(2)}}`);
      return true;
    },
  };
  area.addEventListener("keydown", (e) => {
    if (e.isComposing || e.keyCode === 229) return;
    const command = e.ctrlKey || e.metaKey;
    let done = false;
    if (command && e.key === "Enter") {
      onRun();
      done = true;
    } else if (command && e.key === "/") {
      const [from, to] = selectedLines();
      const all = area.value.slice(from, to).split("\n").every((line) => /^\s*(#|$)/.test(line));
      changeLines((line) => (all ? line.replace(/^(\s*)# ?/, "$1") : line.replace(/^(\s*)(?=\S)/, "$1# ")));
      done = true;
    } else if (e.ctrlKey && e.key === " ") {
      offer(true);
      done = true;
    } else if (!command && !e.altKey) {
      done = KEYS[e.key]?.(e);
    }
    if (e.key !== "Escape" && e.key !== "Tab" && e.key !== "Shift") leaving = false;
    if (done) e.preventDefault();
  });

  area.addEventListener("input", (e) => {
    changed();
    if (/^delete|^history|Paste|Drop/.test(e.inputType ?? "")) {
      if (offered) offer();
      shape.hidden = true;
      return;
    }
    if (e.isComposing && !onTouch) return;
    offer();
    if (/[(（,、]/.test(e.data ?? "") || !shape.hidden) showShape();
  });
  area.addEventListener("compositionend", () => offer());
  // The lists keep the cursor where it is.
  for (const sheet of [words, about, shape]) sheet.addEventListener("pointerdown", (e) => e.preventDefault());
  area.addEventListener("blur", () => {
    closeWords();
    shape.hidden = true;
    leaving = false;
    showLine();
  });
  document.addEventListener("selectionchange", () => {
    if (document.activeElement !== area) return;
    showLine();
    if (offered && area.selectionStart < offered.from) closeWords();
    if (!shape.hidden) showShape();
  });
  // A click below the text puts the cursor at its end.
  box.addEventListener("mousedown", (e) => {
    if (e.target !== box) return;
    e.preventDefault();
    area.focus();
    area.setSelectionRange(area.value.length, area.value.length);
  });

  return {
    element: box,
    get text() {
      return area.value;
    },
    get place() {
      return area.selectionStart;
    },
    set(text) {
      area.value = text;
      closeWords();
      shape.hidden = true;
      marks = [];
      show();
      box.scrollTop = 0;
      check();
    },
    replace,
    become,
    check,
    // Selects a part of the text, and shows from there to `end`. The lines
    // that are new light up for a moment.
    select(from, to, end = to, news = []) {
      area.setSelectionRange(from, to);
      const text = area.value;
      const row = (at) => text.slice(0, at).split("\n").length - 1;
      const rows = [row(from), row(end)].map((i) => paint.children[i].getBoundingClientRect());
      const { top, bottom } = box.getBoundingClientRect();
      if (rows[1].bottom > bottom - 12) box.scrollTop += rows[1].bottom - bottom + 24;
      const above = top + 12 - paint.children[row(from)].getBoundingClientRect().top;
      if (above > 0) box.scrollTop -= above;
      for (const [first, last] of news) {
        for (let i = row(first); i <= row(last); i += 1) paint.children[i].classList.add("put");
      }
    },
    // While something else is where a phone has its keyboard.
    withoutKeyboard(yes) {
      if (yes) area.setAttribute("inputmode", "none");
      else area.removeAttribute("inputmode");
    },
    repaint: show,
    focus: () => area.focus(),
    // Goes to a line and a column, counted from 1.
    jump(line, column = 1) {
      const text = area.value;
      const before = text.split("\n").slice(0, line - 1).join("\n").length + (line > 1 ? 1 : 0);
      const row = Array.from(text.slice(before).split("\n")[0]);
      const at = before + row.slice(0, column - 1).join("").length;
      area.focus();
      area.setSelectionRange(at, at + (row[column - 1] ?? "").length);
      paint.children[line - 1]?.scrollIntoView({ block: "center" });
    },
    rename(name, words = "") {
      area.setAttribute("aria-label", name);
      area.placeholder = words;
    },
  };
}
