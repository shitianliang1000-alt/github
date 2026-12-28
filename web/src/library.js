// The library: parts for windows, what a design can change, and the words of
// Lang. It opens below the program, as the emoji do on a phone, and what
// somebody presses goes into the program, where the cursor is. What there is
// comes from language/parts.lang, and where it goes from language/placing.lang.

import { ask } from "./engine.js";
import { find, make } from "./parts.js";
import { drawing } from "./pictures.js";
import { memory, readerNow, say } from "./words.js";

// A text as it is compared: ボタン is found by ぼたん, and botón by boton.
const plain = (text) => text.normalize("NFD").replace(/(\p{Script=Latin})\p{M}+/gu, "$1")
  .normalize("NFKC").toLowerCase()
  .replace(/[ァ-ヶ]/g, (letter) => String.fromCharCode(letter.charCodeAt(0) - 0x60));

//   editor     the one with the program
//   language   gives the language of the program
//   putIn      gets what `add` answers, and changes the program
//   askPhoto   lets somebody choose a picture, and gives the name of its file
export function newLibrary({ editor, language, putIn, askPhoto }) {
  const button = find("parts");
  const box = find("library");
  const [kinds, groups, shelf, about] = ["kinds", "groups", "shelf", "saying"].map(find);
  const search = find("search");
  // What the library has for a reader and a program's language.
  let all = null;
  let made = "";
  // Which half of it is open: parts or words.
  let kind = memory.get("kind") === "words" ? "words" : "parts";
  // Where the next part goes, counted from the end of the program: after the
  // last one, until somebody moves the cursor.
  let rest = null;

  const isOpen = () => !box.hidden;
  const onTouch = matchMedia("(pointer: coarse)").matches;

  function open(yes, byHand = true) {
    box.hidden = !yes;
    button.setAttribute("aria-expanded", String(yes));
    if (byHand) memory.set("library", yes ? "open" : "");
    // The keyboard of a phone would take its place.
    editor.withoutKeyboard(yes && onTouch);
    if (yes) refresh();
  }

  // ------------------------------------------------------ what there is

  function refresh() {
    if (!isOpen()) return;
    const now = `${readerNow()} ${language()}`;
    if (made !== now) {
      all = ask("parts", "", 0, language());
      if (!all) return;
      made = now;
      show();
    }
    showTarget();
  }

  // What a design would be for, now that the cursor is where it is.
  function showTarget() {
    const title = shelf.querySelector("#for");
    if (title) title.textContent = ask("look", editor.text, editor.place) ?? "";
  }

  function tile(item) {
    const one = make("button.tile", { type: "button", "data-id": item.id, tabindex: "-1" });
    one.innerHTML = drawing(item.id, readerNow(), item.code);
    one.append(make("span", {}, item.name));
    return one;
  }

  // A word as programs show it: those that build something have a color of
  // their own.
  const word = (item) => make("b", { "data-kind": item.id.split(":")[0] }, item.word);

  function row(item) {
    const code = item.id.startsWith("block:") || item.code.includes("\n") ? "" : item.code;
    return make("button.entry", { type: "button", "data-id": item.id, tabindex: "-1" },
      word(item), make("span", {}, item.about),
      ...(code ? [make("code", {}, code, ...(item.result ? [make("samp", {}, item.result)] : []))] : []));
  }

  function chip(item) {
    const one = make("button.chip", { type: "button", "data-id": item.id, tabindex: "-1" }, item.word);
    if (item.color) one.prepend(make("i", { style: `background: ${item.color}` }));
    return one;
  }

  const items = {};
  const section = (title, more, ...inside) => make("section", { "data-title": title },
    make("h3", {}, title, more), ...inside);

  function sections() {
    if (kind === "parts") {
      return [
        ...all.parts.map((group) => section(group.title, "", make("div.tiles", {}, ...group.items.map(tile)))),
        section(all.looks.title, make("span", { id: "for" }), make("div.tiles", {}, ...all.looks.items.map(tile))),
      ];
    }
    return [
      ...all.words.map((group) => section(group.title, "", ...group.items.map(row))),
      section(all.units.title, "", ...all.units.items.map((one) => make("div.chips", {},
        make("span", {}, one.word), ...one.items.map(chip)))),
      section(all.colors.title, "", make("div.chips", {}, ...all.colors.items.map(chip))),
    ];
  }

  function everything() {
    return [
      ...all.parts.flatMap((group) => group.items), ...all.looks.items,
      ...all.words.flatMap((group) => group.items).filter(({ id }) => !id.startsWith("part:")
        || id === "part:color" || id === "part:design"),
      ...all.units.items.flatMap((one) => one.items), ...all.colors.items,
    ];
  }

  // How well something fits the words that somebody looks for: 1 when they are
  // names of it, 2 when names begin with them, 3 when they are inside of names,
  // 4 when they are in its explanation, and 0 when one of them is nowhere.
  function fit(item, asked) {
    const names = plain([item.name ?? "", item.word, item.find ?? ""].join(" "));
    const first = names.split(/[ _]/);
    return asked.reduce((worst, word) => {
      const now = first.includes(word) ? 1 : first.some((name) => name.startsWith(word)) ? 2
        : names.includes(word) ? 3 : item.about && plain(item.about).includes(word) ? 4 : 0;
      return worst === 0 || now === 0 ? 0 : Math.max(worst, now);
    }, 1);
  }

  // What fits well comes before what only speaks of it.
  function results(asked) {
    const isTile = ({ id }) => /^(part|look):/.test(id) && !/^part:(color|design)$/.test(id);
    const words = plain(asked).trim().split(/\s+/);
    const all = everything().map((item) => [fit(item, words), item]).filter(([how]) => how > 0)
      .sort(([a], [b]) => a - b);
    const shown = [[1], [2, 3], [4]].flatMap((good) => {
      const found = all.filter(([how]) => good.includes(how)).map(([, item]) => item);
      const [tiles, chips] = [found.filter(isTile), found.filter((one) => !one.about)];
      return [
        ...(tiles.length > 0 ? [make("div.tiles", {}, ...tiles.map(tile))] : []),
        ...found.filter((one) => !isTile(one) && one.about).map(row),
        ...(chips.length > 0 ? [make("div.chips", {}, ...chips.map(chip))] : []),
      ];
    });
    return shown.length > 0 ? shown : [make("p.none", {}, say("nofound"))];
  }

  function show() {
    for (const item of everything()) items[item.id] = item;
    const asked = search.value.trim();
    for (const one of kinds.children) one.setAttribute("aria-pressed", String(asked === "" && one.value === kind));
    shelf.replaceChildren(...(asked ? results(asked) : sections()));
    shelf.scrollTop = 0;
    groups.hidden = asked !== "";
    groups.replaceChildren(...[...shelf.querySelectorAll("section")].map((part) => make("button", {
      type: "button", tabindex: "-1",
      onclick: () => shelf.scrollTo({ top: part.offsetTop }),
    }, part.dataset.title)));
    // One of them can be reached with the Tab key, and the others from there.
    shelf.querySelector("[data-id]")?.setAttribute("tabindex", "0");
    showGroup();
    showTarget();
    tell(null);
  }

  // The group that is at the top now.
  function showGroup() {
    const parts = [...shelf.querySelectorAll("section")];
    const isAtEnd = shelf.scrollTop + shelf.clientHeight >= shelf.scrollHeight - 2;
    const now = isAtEnd && shelf.scrollTop > 0 ? parts.length - 1
      : parts.findLastIndex((part) => part.offsetTop <= shelf.scrollTop + 24);
    [...groups.children].forEach((one, i) => {
      const isNow = i === Math.max(now, 0);
      if (isNow === (one.getAttribute("aria-current") === "true")) return;
      one.setAttribute("aria-current", String(isNow));
      if (isNow) groups.scrollTo({ left: one.offsetLeft - 48, behavior: "smooth" });
    });
  }

  // What something is, in the line below.
  function tell(item) {
    about.replaceChildren(...(item?.about
      ? [word(item), make("span", {}, item.about)]
      : [make("span", {}, say("puthint"))]));
  }

  // ------------------------------------------------- into the program

  // A place that somebody goes to by hand is where the next part goes.
  editor.element.addEventListener("pointerdown", () => { rest = null; });
  editor.element.addEventListener("keydown", ({ key }) => {
    if (/^(Arrow|Home|End|Page)/.test(key)) rest = null;
  });
  let moving = null;
  document.addEventListener("selectionchange", () => {
    if (!isOpen()) return;
    clearTimeout(moving);
    moving = setTimeout(showTarget, 120);
  });

  async function put(id) {
    const given = [];
    if (id === "part:photo") {
      const name = await askPhoto();
      if (name === null) return;
      given.push(name);
    }
    const text = editor.text;
    const at = rest === null || /^(look|color|unit|sign):/.test(id) ? editor.place : text.length - rest;
    const answer = ask("add", text, Math.max(at, 0), id, ...given);
    if (!answer) return;
    putIn(answer);
    rest = editor.text.length - answer.after;
    tell(items[id]);
  }

  shelf.addEventListener("click", ({ target }) => {
    const one = target.closest("[data-id]");
    if (one) put(one.dataset.id);
  });
  for (const event of ["pointerover", "focusin"]) {
    shelf.addEventListener(event, ({ target }) => {
      const one = target.closest?.("[data-id]");
      if (one) tell(items[one.dataset.id]);
    });
  }
  shelf.addEventListener("pointerleave", () => tell(null));
  shelf.addEventListener("scroll", showGroup, { passive: true });

  // The arrow keys go from one to the next, and up and down by what is seen.
  shelf.addEventListener("keydown", (e) => {
    const now = e.target.closest("[data-id]");
    const list = [...shelf.querySelectorAll("[data-id]")];
    const step = { ArrowRight: 1, ArrowLeft: -1 }[e.key];
    let next = step ? list[list.indexOf(now) + step] : null;
    if (e.key === "ArrowDown" || e.key === "ArrowUp") {
      const down = e.key === "ArrowDown";
      const from = now.getBoundingClientRect();
      const far = (one) => {
        const { left, right, top } = one.getBoundingClientRect();
        const way = down ? top - from.top : from.top - top;
        return way < 4 ? Infinity : way * 1000 + Math.abs((left + right - from.left - from.right) / 2);
      };
      next = list.map((one) => [far(one), one]).filter(([way]) => way < Infinity)
        .sort(([a], [b]) => a - b)[0]?.[1];
    }
    if (!next) return;
    e.preventDefault();
    now.setAttribute("tabindex", "-1");
    next.setAttribute("tabindex", "0");
    next.focus();
  });
  box.addEventListener("keydown", (e) => {
    if (e.key !== "Escape") return;
    e.preventDefault();
    if (search.value) {
      search.value = "";
      show();
      return;
    }
    open(false);
    editor.focus();
  });

  button.addEventListener("click", () => {
    open(!isOpen());
    if (!isOpen() && onTouch) editor.focus();
  });
  for (const one of kinds.children) {
    one.addEventListener("click", () => {
      kind = one.value;
      search.value = "";
      memory.set("kind", kind);
      show();
    });
  }
  search.addEventListener("input", () => all && show());

  return {
    open, refresh,
    // Another program has been opened.
    forget() {
      rest = null;
    },
    get wasOpen() {
      return memory.get("library") === "open";
    },
  };
}
