// What programs print, as a terminal shows it: errors have colors, a place in
// a program can be pressed, and somebody can type an answer where a program
// asks for it.

import { make } from "./parts.js";
import { say } from "./words.js";

// The page stays quick when only the end of a long output is in it.
const MOST_SHOWN = 200_000;
const COLORS = { 31: "wrong", 32: "good", 33: "warn", 34: "quiet", 35: "note", 36: "note", 90: "quiet" };

// `onPlace` is called when somebody presses a place in a file: its name, line
// and column.
export function newOutput(onPlace) {
  const text = make("pre.text");
  const element = make("div.output", { tabindex: "0" }, text);
  let style = { bold: false, color: "" };
  let size = 0;
  let last = null;
  let ended = false;

  // Text that looks the same all over. Places in it can be pressed.
  function add(some) {
    const name = `${style.color}${style.bold ? " bold" : ""}`.trim();
    if (last && last.name === name) {
      last.node.appendData(some);
      size += some.length;
      return;
    }
    const parts = some.split(/([^\s:()'"「」]+\.lang:\d+(?::\d+)?)/);
    for (const [i, part] of parts.entries()) {
      if (part === "") continue;
      if (i % 2 === 1) {
        const [file, line, column = "1"] = part.split(/:(?=\d)/);
        text.append(make("button.place", {
          type: "button", onclick: () => onPlace(file, Number(line), Number(column)),
        }, part));
        last = null;
      } else {
        const node = document.createTextNode(part);
        text.append(name === "" ? node : make(`span.${name.replaceAll(" ", ".")}`, {}, node));
        last = { node, name };
      }
      size += part.length;
    }
  }

  function trim() {
    while (size > MOST_SHOWN && text.childNodes.length > 1) {
      size -= text.firstChild.textContent.length;
      text.firstChild.remove();
    }
    if (size > 2 * MOST_SHOWN && last) {
      const extra = last.node.length - MOST_SHOWN;
      last.node.deleteData(0, extra);
      size -= extra;
    }
  }

  const out = {
    element,
    get isEmpty() {
      return size === 0;
    },
    clear() {
      text.replaceChildren();
      style = { bold: false, color: "" };
      [size, last, ended] = [0, null, false];
    },
    print(some) {
      const isAtEnd = element.scrollTop + element.clientHeight > element.scrollHeight - 8;
      if (ended) out.clear();
      for (const [i, part] of some.split(/\x1b\[([\d;]*)m/).entries()) {
        if (i % 2 === 0) {
          if (part !== "") add(part);
          continue;
        }
        for (const code of part.split(";").map(Number)) {
          if (code === 0) style = { bold: false, color: "" };
          else if (code === 1) style.bold = true;
          else if (COLORS[code]) style.color = COLORS[code];
        }
        last = null;
      }
      trim();
      if (isAtEnd) element.scrollTop = element.scrollHeight;
    },
    // Something that the page says, and not the program.
    note(words, ...parts) {
      last = null;
      text.append(make("p.note", { role: "status" }, words, ...parts));
      size += 1;
      element.scrollTop = element.scrollHeight;
    },
    // Lets somebody type a line, and gives it once they are done.
    ask() {
      return new Promise((done) => {
        const input = make("input", {
          type: "text", autocomplete: "off", autocapitalize: "off", spellcheck: "false",
          placeholder: say("answer"), "aria-label": say("answer"), enterkeyhint: "send",
        });
        const form = make("form.asked", {
          onsubmit(e) {
            e.preventDefault();
            const line = input.value;
            form.remove();
            last = null;
            element.focus({ preventScroll: true, focusVisible: false });
            // The program shows it, as a terminal does.
            done(line);
          },
        }, input);
        text.append(form);
        last = null;
        size += 1;
        element.scrollTop = element.scrollHeight;
        // Not while somebody writes the program.
        if (document.activeElement?.tagName !== "TEXTAREA") input.focus({ preventScroll: true });
      });
    },
  };
  return out;
}

// The report on a program (see ../../language/explain.lang) as parts of a page.
export function reportParts(text) {
  const parts = [];
  for (const line of text.split("\n")) {
    const item = /^ {2}• (.*)$/.exec(line);
    if (line.startsWith("■ ")) {
      parts.push(make("h3", {}, line.slice(2)));
    } else if (item) {
      if (parts.at(-1)?.tagName !== "UL") parts.push(make("ul"));
      parts.at(-1).append(make("li", {}, item[1]));
    } else if (/^ {4,}\S/.test(line) && parts.at(-1)?.tagName === "UL") {
      parts.at(-1).lastChild.append(`\n${line.trim()}`);
    } else if (line.trim() !== "") {
      parts.push(make("p", {}, line.trim()));
    }
  }
  return parts;
}
