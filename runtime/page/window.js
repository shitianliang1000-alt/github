// The page that shows the windows of a Lang program. It knows nothing about
// the program: it sends what somebody did, gets the windows as they are then
// (see answer in ../windows.lang), and changes what is different on the page.
//
//   answer  takes a list of events and gives the windows, or a promise of
//           them; null when the program can no longer be asked
//   title   what the page is called when the first window has no title

export function start({ answer, title = "" }) {
  const app = document.getElementById("app");
  let words = {};
  let queue = [];
  let busy = false;
  let over = false;
  let chosen = 0;
  let colors = [];
  // The pictures that the program has sent, by their numbers: {url, title,
  // fills}.
  const pictures = new Map();
  const timers = new Map();
  matchMedia("(prefers-color-scheme: dark)").addEventListener("change", dressAnew);

  // Sends what somebody did. While the program is busy, it waits, and a newer
  // text in the same field takes the place of the older one.
  async function send(event) {
    if (over) return;
    const last = queue.at(-1);
    if (last && last.w === event.w && last.id === event.id && "v" in last && "v" in event) queue.pop();
    queue.push(event);
    if (busy) return;
    busy = true;
    while (queue.length > 0 && !over) {
      const events = queue;
      queue = [];
      show(await answer(events));
    }
    busy = false;
  }

  function el(tag, name, ...inside) {
    const made = document.createElement(tag);
    if (name) made.className = name;
    made.append(...inside);
    return made;
  }

  const setText = (node, text) => {
    if (node.textContent !== text) node.textContent = text;
  };

  // Takes the pictures that came with the windows. Each comes only once; a
  // program that has just started sends all that it shows.
  function take({ words: isNew, photos = {}, drawings = {} }) {
    if (isNew) pictures.clear();
    for (const [n, url] of Object.entries(photos)) pictures.set(n, { url });
    for (const [n, text] of Object.entries(drawings)) pictures.set(n, drawn(text));
  }

  // A drawing is an SVG file in the text. Browsers want some words in it that
  // are easily forgotten.
  function drawn(text) {
    const tag = /<svg\b[^>]*>/.exec(text)?.[0] ?? "";
    const said = (name) => new RegExp(`\\s${name}\\s*=\\s*(["'])(.*?)\\1`, "s").exec(tag)?.[2];
    const [, , width, height] = (said("viewBox") ?? "").trim().split(/[\s,]+/);
    // One that has no size of its own takes the room that there is.
    const size = said("width") ?? said("height") ?? "100%";
    const fills = Boolean(height) && size.includes("%");
    const more = {
      ...(said("xmlns") === undefined && { xmlns: NS }),
      ...(text.includes("xlink:") && said("xmlns:xlink") === undefined && { "xmlns:xlink": "http://www.w3.org/1999/xlink" }),
      ...(fills && { width, height }),
    };
    const open = (fills ? tag.replace(/\s(width|height)\s*=\s*(["']).*?\2/gs, "") : tag)
      .replace("<svg", ["<svg", ...Object.entries(more).map(([name, value]) => `${name}="${value}"`)].join(" "));
    return {
      fills,
      // It gets these from the page, if it does not say them itself.
      lacks: ["color", "font-family"].filter((name) => said(name) === undefined),
      title: /<title\b[^>]*>([^<]*)</.exec(text)?.[1].trim(),
      whole: text.replace(/^\s*<\?xml.*?\?>/s, "").trim().replace(tag, () => open)
        // Lang writes a third as 0.333333333333…
        .replace(/<[^>]+>/g, (one) => one.replace(/(\d)…/g, "$1")),
    };
  }

  // What the picture is for the browser. In a drawing, currentColor is the
  // color of the words around it, and accentColor that of the window. Its
  // words look like those of the page.
  function urlOf(picture, made) {
    if (picture.url) return picture.url;
    const look = getComputedStyle(made);
    const more = picture.lacks.map((name) => ` ${name}="${look.getPropertyValue(name).replaceAll('"', "'")}"`);
    const text = picture.whole.replace("<svg", () => `<svg${more.join("")}`)
      .replace(/\baccentcolor\b/gi, look.getPropertyValue("--accent").trim());
    return `data:image/svg+xml;charset=utf-8,${encodeURIComponent(text)}`;
  }

  // Whether something black would be lost on a dark screen, because the
  // picture has no ground of its own: it gets a sheet of paper there. One with
  // the colors of the page needs none.
  function wantsPaper(img) {
    const size = 48;
    const canvas = el("canvas");
    [canvas.width, canvas.height] = [size, size];
    const pen = canvas.getContext("2d", { willReadFrequently: true });
    let data;
    try {
      pen.drawImage(img, 0, 0, size, size);
      ({ data } = pen.getImageData(0, 0, size, size));
    } catch {
      // Some browsers do not let anyone look at drawings.
      return false;
    }
    let [clear, dark, all] = [0, 0, 0];
    for (let i = 0; i < data.length; i += 4) {
      const opaque = data[i + 3] / 255;
      if (opaque < 0.1) clear += 1;
      all += opaque;
      if (0.3 * data[i] + 0.6 * data[i + 1] + 0.1 * data[i + 2] < 72) dark += opaque;
    }
    return clear > 0.03 * size * size && dark > 0.08 * all;
  }

  // Gives a part of the page a color of its own. The program's colors come as
  // six of each: a surface, what is written on it, and ink, by day and by
  // night (../tones.lang).
  function paint(part, colors) {
    if (!part.colors && !colors) return;
    part.classList.toggle("tinted", Boolean(colors));
    if (JSON.stringify(part.colors) === JSON.stringify(colors)) return;
    part.colors = colors;
    colors?.[0].slice(0, 6).forEach((color, i) => part.style.setProperty(`--c${i + 1}`, color));
  }

  // Makes the children of `parent` those that the nodes describe. What was
  // there for a node stays, so that nobody loses the place where they type.
  function fill(parent, nodes, w) {
    const had = new Map([...parent.children].map((child) => [child.key, child]));
    const times = {};
    const keys = nodes.map((node) => {
      const name = node.id ?? node.k;
      times[name] = (times[name] ?? 0) + 1;
      return `${node.k} ${name} ${times[name]}`;
    });
    for (const [key, child] of had) {
      if (!keys.includes(key)) child.remove();
    }
    let next = parent.firstElementChild;
    nodes.forEach((node, i) => {
      let child = had.get(keys[i]);
      if (!child) {
        child = KINDS[node.k].make(node, w);
        child.key = keys[i];
      }
      if (child === next) next = child.nextElementSibling;
      else parent.insertBefore(child, next);
      child.node = node;
      paint(child, node.c);
      KINDS[node.k].update?.(child, node, w);
      paint(child, node.c);
    });
  }

  // Nodes that belong together: fields are the rows of one sheet, texts one
  // paragraph, and a text to write stands with the button for it.
  const GROUPS = {
    field: "fields", slider: "fields", select: "fields", check: "fields",
    text: "texts", big: "bigs", button: "buttons", row: "rows",
  };

  function grouped(nodes, only = Object.keys(GROUPS)) {
    const made = [];
    for (const node of nodes) {
      const group = only.includes(node.k) && GROUPS[node.k];
      // Large numbers of different colors are different sheets.
      const c = group === "bigs" ? node.c : undefined;
      if (!group) made.push(node);
      else if (made.at(-1)?.k === group && String(made.at(-1).c) === String(c)) made.at(-1).nodes.push(node);
      else made.push({ k: group, nodes: [node], ...(c && { c }) });
    }
    for (let i = 0; i + 1 < made.length; i += 1) {
      const [a, b] = [made[i], made[i + 1]];
      if (a.k === "fields" && b.k === "buttons" && a.nodes.length === 1 && b.nodes.length === 1
        && a.nodes[0].blank) {
        made.splice(i, 2, { k: "entry", nodes: [a.nodes[0], b.nodes[0]] });
      }
    }
    return made;
  }

  const wrapper = (name) => ({
    make: () => el("div", name),
    update: (box, node, w) => fill(box, node.nodes, w),
  });

  // The button that Enter in a field presses: the next one, but not one of
  // those for each thing in a list.
  function pressNext(input) {
    const after = [...input.closest(".window").querySelectorAll(".press")].find((one) =>
      !one.closest(".list") && input.compareDocumentPosition(one) & Node.DOCUMENT_POSITION_FOLLOWING);
    after?.click();
  }

  function press(node, w) {
    const wrong = app.querySelector(`#window-${w} .wrong input`);
    if (wrong) wrong.focus();
    else send({ w, id: node.id });
  }

  function toldBy(buttons) {
    return buttons.flatMap((node) => grouped(node.nodes));
  }

  const label = (node) => el("span", "label", node.label);

  const KINDS = {
    fields: wrapper("fields"),

    field: {
      make(node, w) {
        const input = el(node.kind === "long" ? "textarea" : "input");
        const isCount = node.kind === "number" || node.kind === "amount";
        if (isCount) input.inputMode = "decimal";
        if (node.kind === "date") input.type = "date";
        if (node.kind === "text") input.enterKeyHint = "done";
        input.autocomplete = "off";
        const box = el("span", isCount ? "box count" : "box", input);
        const problem = el("span", "problem");
        problem.id = `problem-${w}-${node.id}`;
        const about = [problem.id];
        const unit = (kind, text) => {
          const made = el("span", kind, text);
          made.id = `${kind.replace(" ", "-")}-${w}-${node.id}`;
          about.unshift(made.id);
          return made;
        };
        if (node.before) box.prepend(unit("unit before", node.before));
        if (node.after) box.append(unit("unit", node.after));
        input.ariaLabel = node.label;
        input.setAttribute("aria-describedby", about.join(" "));
        const width = { long: "field long", text: "field wide" }[node.kind] ?? "field";
        const made = el("label", width, label(node), box, problem);
        const changed = () => send({ w, id: node.id, v: input.value });
        const step = (by) => {
          const n = Number(input.value.replaceAll(",", ""));
          if (Number.isNaN(n) || (node.steps && n + by < 0)) return;
          input.value = String(Number((n + by).toPrecision(12)));
          changed();
        };
        if (node.steps) {
          box.classList.add("steps");
          const button = (name, by) => {
            // The arrow keys do the same.
            const one = el("button", name);
            one.type = "button";
            one.tabIndex = -1;
            one.ariaHidden = "true";
            one.addEventListener("click", () => step(by));
            return one;
          };
          box.prepend(button("step", -1));
          box.append(button("step plus", 1));
        }
        input.addEventListener("input", (e) => {
          // Not in the middle of a word that an input method is making.
          if (!e.isComposing) changed();
        });
        input.addEventListener("compositionend", changed);
        input.addEventListener("focus", () => {
          if (isCount) input.select();
        });
        input.addEventListener("blur", () => tidy(made));
        input.addEventListener("keydown", (e) => {
          if (e.key === "Enter" && !e.isComposing && node.kind !== "long") {
            e.preventDefault();
            pressNext(input);
          } else if (node.kind === "number" && ["ArrowUp", "ArrowDown"].includes(e.key)) {
            e.preventDefault();
            step(e.key === "ArrowUp" ? 1 : -1);
          }
        });
        return made;
      },
      update(made, node) {
        const input = made.querySelector("input, textarea");
        if (made.times !== node.times) {
          input.value = node.text;
          made.times = node.times;
        }
        made.classList.toggle("wrong", Boolean(node.problem));
        const problem = made.querySelector(".problem");
        setText(problem, node.problem ?? "");
        input.setAttribute("aria-invalid", String(Boolean(node.problem)));
        if (document.activeElement !== input) tidy(made);
      },
    },

    check: {
      make(node, w) {
        const input = el("input");
        input.type = "checkbox";
        input.addEventListener("change", () => send({ w, id: node.id, v: input.checked }));
        return el("label", "check", input, el("span", "", node.label));
      },
      update(made, node) {
        made.querySelector("input").checked = node.on;
      },
    },

    slider: {
      make(node, w) {
        const input = el("input");
        input.type = "range";
        input.min = 0;
        input.ariaLabel = node.label;
        input.addEventListener("input", () => {
          fillTrack(input);
          send({ w, id: node.id, v: Number(input.value) });
        });
        return el("label", "slider", el("span", "label", node.label, el("span", "at")),
          el("span", "end"), input, el("span", "end"));
      },
      update(made, node) {
        const input = made.querySelector("input");
        input.max = node.most;
        if (document.activeElement !== input || made.times !== node.times) input.value = node.at;
        made.times = node.times;
        input.setAttribute("aria-valuetext", node.shown);
        fillTrack(input);
        setText(made.querySelector(".at"), node.shown);
        const [first, last] = made.querySelectorAll(".end");
        setText(first, node.first);
        setText(last, node.last);
      },
    },

    // A few short choices are all in view; more are in a list to open.
    select: {
      make(node, w) {
        return isShort(node.items) ? segments(node, w) : choices(node, w);
      },
      update(made, node, w) {
        if (made.classList.contains("segmented") !== isShort(node.items)
          || JSON.stringify(made.items) !== JSON.stringify(node.items)) {
          const other = KINDS.select.make(node, w);
          made.replaceChildren(...other.childNodes);
          made.className = other.className;
          made.items = node.items;
        }
        const list = made.querySelector("select");
        if (list) {
          list.selectedIndex = node.at;
        } else {
          made.querySelectorAll("input")[node.at].checked = true;
          made.lastChild.style.setProperty("--at", node.at);
        }
      },
    },

    // -------------------------------------------------------------- buttons

    button: {
      make(node, w) {
        const made = el("button", "press", node.label);
        made.type = "button";
        made.addEventListener("click", () => press(node, w));
        return made;
      },
    },

    buttons: {
      make: () => el("div", "buttons", el("div", "line"), el("div", "told")),
      update(made, node, w) {
        fill(made.firstChild, node.nodes, w);
        fill(made.lastChild, toldBy(node.nodes), w);
      },
    },

    entry: {
      make(node, w) {
        const [field, button] = node.nodes;
        const line = el("div", "entry", KINDS.field.make(field, w), KINDS.button.make(button, w));
        line.querySelector("input").placeholder = field.label;
        return el("div", "buttons", line, el("div", "told"));
      },
      update(made, node, w) {
        const [field, button] = node.nodes;
        KINDS.field.update(made.querySelector(".field"), field);
        paint(made.firstChild, field.c);
        paint(made.querySelector(".press"), button.c);
        fill(made.lastChild, toldBy([button]), w);
      },
    },

    timer: {
      make: () => el("div", "told"),
      update(made, node, w) {
        const key = `${w} ${node.id}`;
        if (!timers.has(key)) {
          const tick = () => {
            if (!queue.some((e) => e.w === w && e.id === node.id)) send({ w, id: node.id });
          };
          timers.set(key, { every: setInterval(tick, node.ms) });
        }
        timers.get(key).there = true;
        made.hidden = node.nodes.length === 0;
        fill(made, grouped(node.nodes), w);
      },
    },

    // -------------------------------------------------------------- parts of the window

    head: {
      make: () => el("h2"),
      update: (made, node) => setText(made, node.text),
    },

    card: {
      make: () => el("section", "card", el("div", "cover"), el("h3"), el("div", "nodes")),
      update(made, node, w) {
        // A photo that comes first is above the title.
        const [first] = node.nodes;
        const isCover = first?.k === "image" && !pictures.get(String(first.n))?.whole;
        const [cover, title, nodes] = made.children;
        fill(cover, isCover ? [first] : [], w);
        setText(title, node.title);
        title.hidden = node.title === "";
        fill(nodes, grouped(isCover ? node.nodes.slice(1) : node.nodes), w);
      },
    },

    row: {
      make: () => el("div", "row"),
      update(made, node, w) {
        // The parts of a row stand side by side, each for itself.
        const parts = node.nodes.flatMap((one) => {
          if (one.k === "text") return [{ k: "texts", nodes: [one] }];
          return one.k === "button" ? [one, ...toldBy([one])] : [one];
        });
        made.classList.toggle("pictures", parts.length > 1 && parts.every((one) => one.k === "image"));
        fill(made, grouped(parts, ["big"]), w);
      },
    },

    rows: {
      make: () => el("div", "rows"),
      update(made, node, w) {
        const isList = node.nodes.length > 1 && node.nodes.every((row) =>
          row.nodes.every((one) => ["text", "check", "button", "image"].includes(one.k))
          && row.nodes.some((one) => one.k !== "image"));
        made.classList.toggle("list", isList);
        fill(made, node.nodes, w);
      },
    },

    // -------------------------------------------------------------- pictures

    image: {
      make() {
        const img = el("img");
        const made = el("button", "picture", img);
        made.type = "button";
        const note = el("span", "note");
        made.append(note);
        img.addEventListener("load", () => {
          made.classList.remove("broken");
          note.replaceChildren();
          const { whole = "" } = pictures.get(String(made.n)) ?? {};
          made.classList.toggle("paper", !img.src.startsWith("data:image/jpeg")
            && !/currentcolor|accentcolor/i.test(whole) && wantsPaper(img));
          settle(made);
        });
        img.addEventListener("error", () => {
          made.classList.add("broken");
          letPress(made, false);
          note.replaceChildren(words.broken, el("small", "", mistakeIn(pictures.get(String(made.n))?.whole)));
        });
        made.addEventListener("click", () => enlarge(made));
        new ResizeObserver(() => settle(made)).observe(made);
        return made;
      },
      update(made, node) {
        const picture = pictures.get(String(node.n));
        if (!picture) {
          // Another page has got it. This one asks for it.
          send({ picture: node.n });
          return;
        }
        const img = made.firstChild;
        made.about = node.about || picture.title || "";
        img.alt = made.about || node.title || words.drawing;
        if (made.n === node.n) return;
        made.n = node.n;
        made.classList.toggle("fills", Boolean(picture.fills));
        made.redraw = () => {
          img.src = urlOf(picture, made);
        };
        made.redraw();
      },
    },

    // -------------------------------------------------------------- what the program shows

    texts: {
      make: () => el("div", "texts"),
      update(made, node) {
        while (made.children.length > node.nodes.length) made.lastChild.remove();
        node.nodes.forEach((one, i) => {
          if (!made.children[i]) made.append(el("p"));
          setText(made.children[i], one.text);
          paint(made.children[i], one.c);
        });
      },
    },

    bigs: { make: () => el("dl", "bigs"), update: (made, node, w) => fill(made, node.nodes, w) },

    big: {
      make: () => el("div", "big", el("dt"), el("dd")),
      update(made, node) {
        setText(made.firstChild, node.label);
        made.lastChild.replaceChildren(
          ...(node.before ? [el("small", "", node.before)] : []), node.text,
          ...(node.after ? [el("small", "", node.after)] : []));
      },
    },

    table: {
      make: () => el("div", "table"),
      update(made, node) {
        const cell = (tag, text, i) => el(tag, node.counts[i] ? "count" : "", text);
        const table = el("table");
        if (node.titles) {
          const titles = node.titles.map((t, i) => cell("th", t, i));
          for (const t of titles) t.scope = "col";
          table.append(el("thead", "", el("tr", "", ...titles)));
        }
        table.append(el("tbody", "", ...node.rows.map((row) =>
          el("tr", "", ...row.map((text, i) => cell("td", text, i))))));
        made.replaceChildren(table, ...more(node));
        made.tabIndex = made.scrollWidth > made.clientWidth ? 0 : -1;
      },
    },

    chart: {
      make: () => el("div", "chart"),
      update(made, node) {
        // Which of the other colors is much like the one that is in use here.
        const like = made.closest(".tinted, .window").colors?.[0][6] ?? 1;
        const same = JSON.stringify([node, like]);
        if (made.same === same) return;
        made.same = same;
        const dye = dyer(node, like);
        made.replaceChildren(...keysOf(node, dye), (node.kind === "line" ? line : bars)(node, dye), ...more(node));
      },
    },

    error: {
      make: () => {
        const made = el("div", "error");
        made.setAttribute("role", "alert");
        return made;
      },
      update(made, node) {
        const file = node.file.split(/[\\/]/).at(-1);
        made.replaceChildren(el("p", "what", node.text));
        if (node.place !== null) {
          made.append(el("pre", "", node.before.trimStart(), el("mark", "", node.place), node.after));
        }
        if (node.hint) made.append(el("p", "", node.hint));
        made.append(el("p", "where", `${file}:${node.line}`));
      },
    },
  };

  // One that is shown smaller than it can be, or not all of it, can be
  // pressed.
  function settle(made) {
    const img = made.firstChild;
    const { naturalWidth, naturalHeight, clientWidth, clientHeight } = img;
    if (!naturalWidth || !clientWidth || made.classList.contains("broken")) return;
    const ratio = naturalWidth / naturalHeight;
    made.style.setProperty("--ratio", ratio.toFixed(4));
    made.classList.toggle("small", clientWidth < 160);
    made.classList.toggle("wide", clientWidth * 2 > made.parentElement.clientWidth);
    const fills = made.classList.contains("fills");
    if (!fills) made.style.setProperty("--width", `${naturalWidth}px`);
    const most = fills ? Math.min(innerWidth - 32, (innerHeight - 112) * ratio) : naturalWidth;
    letPress(made, most > clientWidth * 1.25 || Math.abs(clientWidth / clientHeight / ratio - 1) > 0.02);
  }

  // What cannot be pressed is only a picture, also for screen readers.
  function letPress(made, can) {
    made.disabled = !can;
    made.role = can ? null : "none";
  }

  function enlarge(made) {
    const img = el("img", made.classList.contains("fills") ? "fills" : "");
    img.src = made.firstChild.src;
    img.alt = made.firstChild.alt;
    img.style.setProperty("--ratio", made.style.getPropertyValue("--ratio"));
    const close = el("button", "close");
    close.type = "button";
    close.ariaLabel = words.close;
    const viewer = el("dialog", "viewer", img, ...(made.about ? [el("p", "", made.about)] : []), close);
    viewer.ariaLabel = img.alt;
    viewer.addEventListener("click", () => viewer.close());
    viewer.addEventListener("close", () => viewer.remove());
    document.body.append(viewer);
    viewer.showModal();
  }

  // What is wrong with a drawing, as the browser says it.
  function mistakeIn(text) {
    if (!text) return "";
    const found = new DOMParser().parseFromString(text, "image/svg+xml").querySelector("parsererror");
    return ((found?.querySelector("div") ?? found)?.textContent ?? "").replaceAll(`{${NS}}`, "").trim();
  }

  // Whether all of them have room on a phone. Each is as wide as the longest.
  const roomFor = (items) => items.length * (Math.max(...items.map(lengthOf)) + 1.5);
  const isShort = (items) => items.length <= 7 && roomFor(items) <= 35;

  function segments(node, w) {
    // On a phone, they are below the label when both are long.
    const isWide = roomFor(node.items) + lengthOf(node.label) > 24;
    const made = el("fieldset", isWide ? "segmented wide" : "segmented", el("legend", "label", node.label));
    const box = el("div", "segments");
    box.style.setProperty("--n", node.items.length);
    node.items.forEach((text, i) => {
      const input = el("input");
      input.type = "radio";
      input.name = `${w} ${node.id}`;
      input.addEventListener("change", () => send({ w, id: node.id, v: i }));
      box.append(el("label", "", input, text));
    });
    made.append(box);
    made.items = node.items;
    return made;
  }

  function choices(node, w) {
    const list = el("select", "", ...node.items.map((text) => el("option", "", text)));
    list.addEventListener("change", () => send({ w, id: node.id, v: list.selectedIndex }));
    const made = el("label", "field", label(node), el("span", "box", list));
    made.items = node.items;
    return made;
  }

  function fillTrack(input) {
    // The middle of the knob does not reach the ends.
    const part = input.max > 0 ? input.value / input.max : 0;
    input.style.setProperty("--at", `calc(1rem + (100% - 2rem) * ${part})`);
  }

  // A number as people write it, once nobody is typing it.
  function tidy(made) {
    const input = made.querySelector("input, textarea");
    const node = made.node ?? made.closest(".buttons")?.node?.nodes[0];
    if (node && !node.problem && input.value === node.text) {
      input.value = node.tidy;
    }
  }

  const more = (node) => (node.more ? [el("p", "more", words.more.replace("{}", node.more.toLocaleString("en")))] : []);

  // -------------------------------------------------------------- charts

  // The colors that follow that of the window: which of --s1 to --s6, and in
  // which order, by the one that is much like the first and is left out (0:
  // none is). All eyes can tell neighbors apart, also those that see no
  // difference between red and green.
  const OTHERS = ["123456", "23456", "13456", "62145", "12365", "12346", "23451"];

  // Says which color each line or kind of bar has: the ones that the program
  // gives, or else that of the window and then the others.
  function dyer(node, like) {
    return (part, i) => {
      const own = node.c?.length > 1 && node.c[i];
      if (own) paint(part, [own]);
      const other = i <= OTHERS[like].length ? `var(--s${OTHERS[like][i - 1]})` : "var(--quiet)";
      part.style.setProperty("--color", own || i === 0 ? "var(--accent)" : other);
      return part;
    };
  }

  const NS = "http://www.w3.org/2000/svg";

  function svg(tag, about, text) {
    const made = document.createElementNS(NS, tag);
    for (const [name, value] of Object.entries(about)) made.setAttribute(name, value);
    if (text !== undefined) made.textContent = text;
    return made;
  }

  function keysOf(node, dye) {
    if (node.series.length < 2) return [];
    return [el("ul", node.kind === "line" ? "keys lines" : "keys",
      ...node.series.map((one, i) => dye(el("li", "", one.title), i)))];
  }

  const numbers = (one) => one.values.map((v) => (v === null ? null : Number.parseFloat(v)));

  function bars(node, dye) {
    const all = node.series.flatMap((one) => numbers(one)).filter((v) => v !== null);
    const least = Math.min(0, ...all);
    const span = Math.max(0, ...all) - least || 1;
    const made = el("dl", node.series.length > 1 ? "bars many" : "bars");
    const widest = Math.max(...node.series.flatMap((one) => one.texts.map((text) => widthOf(text ?? "", 15))));
    made.style.setProperty("--room", `${widest / 16 + 0.75}rem`);
    made.style.setProperty("--zero", -least / span);
    node.labels.forEach((name, k) => {
      const parts = node.series.map((one, i) => {
        const v = numbers(one)[k];
        const part = dye(el("div", v < 0 ? "bar less" : "bar", el("i"), el("span", "", one.texts[k])), i);
        part.style.setProperty("--from", (Math.min(0, v ?? 0) - least) / span);
        part.style.setProperty("--long", Math.abs(v ?? 0) / span);
        part.title = [name, one.title, one.texts[k]].filter(Boolean).join(" ");
        return part;
      });
      made.append(el("dt", "", name), el("dd", "", ...parts));
    });
    return made;
  }

  // How long a text is in narrow letters: those of East Asia are wide.
  function lengthOf(text) {
    return [...text].reduce((n, c) => n + (c >= "ᄀ" ? 2 : 1), 0);
  }

  const ruler = document.createElement("canvas").getContext("2d");

  // How wide a text is on the page, in pixels.
  function widthOf(text, size) {
    ruler.font = `600 ${size}px ${getComputedStyle(document.body).fontFamily}`;
    return ruler.measureText(text).width;
  }

  // Round numbers for the scale, from below the least to above the most.
  function ticks(least, most) {
    const rough = (most - least || Math.abs(most) || 1) / 4;
    const power = 10 ** Math.floor(Math.log10(rough));
    const step = [1, 2, 2.5, 5, 10].map((n) => n * power).find((n) => n >= rough * 0.999);
    const found = [];
    for (let n = Math.floor(least / step + 1e-9); n * step < most + step * 0.999; n += 1) found.push(n * step);
    return found;
  }

  function line(node, dye) {
    const made = el("div", "plot");
    const all = node.series.map(numbers);
    const flat = all.flat().filter((v) => v !== null);
    if (flat.length === 0) return made;
    const least = Math.min(...flat);
    const most = Math.max(...flat);
    // A scale from 0 unless the numbers are far from it.
    const scale = ticks(least > 0 && least < most * 0.7 ? 0 : least, Math.max(most, 0));
    const [low, high] = [scale[0], scale.at(-1)];
    const digits = new Intl.NumberFormat(words.language, high >= 10000 || low <= -10000
      ? { notation: "compact", maximumFractionDigits: 1 } : { maximumFractionDigits: 3 });
    const space = node.series.some((one) => one.texts.some((text) => text?.endsWith(` ${node.after}`)));
    const onScale = (v) => `${node.before}${digits.format(v)}${space ? " " : ""}${node.after}`;
    const height = 260;
    const count = node.labels.length;
    const tip = el("div", "tip");
    tip.hidden = true;

    const draw = () => {
      const width = made.clientWidth;
      if (width === 0) return;
      // The unit once, at the top.
      const names = scale.map((v, i) => (i === scale.length - 1 ? onScale(v) : digits.format(v)));
      const left = Math.max(...names.map((name) => widthOf(name, 12))) + 12;
      const ends = node.series.map((one) => one.texts.findLast((text) => text) ?? "");
      const right = node.series.length === 1 ? widthOf(ends[0], 12) + 14 : 16;
      const [top, bottom] = [12, height - 28];
      const x = (i) => left + (count > 1 ? (i / (count - 1)) * (width - left - right) : (width - left - right) / 2);
      const y = (v) => bottom - ((v - low) / (high - low || 1)) * (bottom - top);
      const plot = svg("svg", { height, viewBox: `0 0 ${width} ${height}`, "aria-hidden": "true" });
      scale.forEach((v, i) => {
        plot.append(svg("line", { class: v === 0 ? "zero" : "grid", x1: left, x2: width - right, y1: y(v), y2: y(v) }));
        plot.append(svg("text", { x: left - 10, y: y(v) + 4, "text-anchor": "end" }, names[i]));
      });
      // As many names as have room.
      const each = Math.max(...node.labels.map((name) => widthOf(name, 12))) + 16;
      const step = Math.max(1, Math.ceil((count * each) / (width - left - right + each)));
      for (let i = 0; i < count; i += step) {
        const anchor = i === 0 && each / 2 > left ? "start" : "middle";
        plot.append(svg("text", { x: x(i), y: height - 6, "text-anchor": anchor }, node.labels[i]));
      }
      const cross = svg("line", { class: "zero", y1: top, y2: bottom, visibility: "hidden" });
      plot.append(cross);
      all.forEach((values, k) => {
        let path = "";
        let pen = "M";
        values.forEach((v, i) => {
          path += v === null ? "" : `${pen}${x(i).toFixed(1)} ${y(v).toFixed(1)}`;
          pen = v === null ? "M" : "L";
        });
        const last = values.findLastIndex((v) => v !== null);
        // What is below one line says how much it is, when the scale starts at 0.
        if (all.length === 1 && low === 0 && !values.includes(null)) {
          plot.append(dye(svg("path", { class: "under", d: `${path}L${x(last)} ${bottom}L${x(0)} ${bottom}Z` }), k));
        }
        plot.append(dye(svg("path", { d: path }), k), dye(svg("circle", { cx: x(last), cy: y(values[last]), r: 5.5 }), k));
        if (node.series.length === 1) {
          plot.append(svg("text", { class: "end", x: x(last) + 11, y: y(values[last]) + 4 }, node.series[k].texts[last]));
        }
      });
      const point = (i) => {
        cross.setAttribute("x1", x(i));
        cross.setAttribute("x2", x(i));
        cross.setAttribute("visibility", "visible");
        tip.replaceChildren(node.labels[i], ...node.series.map((one, k) => {
          return dye(el("div", "", ...(node.series.length > 1 ? [el("i")] : []), el("b", "", one.texts[i] || "–"), one.title), k);
        }));
        tip.hidden = false;
        const from = x(i) + 14 + tip.offsetWidth > width ? x(i) - 14 - tip.offsetWidth : x(i) + 14;
        tip.style.left = `${Math.max(0, from)}px`;
      };
      const leave = () => {
        cross.setAttribute("visibility", "hidden");
        tip.hidden = true;
      };
      plot.addEventListener("pointermove", (e) => {
        const at = (e.clientX - plot.getBoundingClientRect().left - left) / (width - left - right);
        point(Math.min(count - 1, Math.max(0, Math.round(at * (count - 1)))));
      });
      plot.addEventListener("pointerleave", leave);
      made.querySelector("svg")?.remove();
      made.prepend(plot);
    };
    new ResizeObserver(draw).observe(made);
    // The same for people who do not see the lines.
    const table = el("table", "", ...node.labels.map((name, i) =>
      el("tr", "", el("th", "", name), ...node.series.map((one) => el("td", "", `${one.title} ${one.texts[i]}`)))));
    made.append(tip, el("div", "unseen", table));
    return made;
  }

  // -------------------------------------------------------------- the windows

  function show(found) {
    if (found === null) {
      end(words.stopped ?? "");
      return;
    }
    if (found.words) {
      words = found.words;
      document.documentElement.lang = words.language;
    }
    take(found);
    const { windows } = found;
    for (const timer of timers.values()) timer.there = false;
    if (windows.length > 1 && !app.querySelector("[role=tablist]")) addTabs(windows);
    windows.forEach((one, i) => {
      const w = i + 1;
      let panel = document.getElementById(`window-${w}`);
      if (!panel) {
        panel = el("main", "window", el("h1"), el("div", "nodes"));
        panel.id = `window-${w}`;
        panel.hidden = i !== chosen;
        if (windows.length > 1) {
          panel.setAttribute("role", "tabpanel");
          panel.setAttribute("aria-labelledby", `tab-${w}`);
        }
        app.append(panel);
      }
      const name = one.title || (windows.length === 1 ? title : String(w));
      setText(panel.firstChild, name);
      panel.firstChild.classList.toggle("unseen", windows.length > 1);
      panel.classList.toggle("held", one.held);
      paint(panel, one.c);
      panel.classList.toggle("with-big", JSON.stringify(one.nodes).includes('"k":"big"'));
      fill(panel.lastChild, grouped(one.nodes), w);
      if (i === chosen) document.title = name;
    });
    colors = windows.map((one) => one.c);
    dress();
    for (const [key, timer] of timers) {
      if (!timer.there) {
        clearInterval(timer.every);
        timers.delete(key);
      }
    }
    if (found.ended !== null) end(windows.length > 0 ? words.ended : "");
  }

  // It is night now, or day.
  function dressAnew() {
    dress();
    for (const made of app.querySelectorAll(".picture")) made.redraw?.();
  }

  // The page has the color of the window that is in view.
  function dress() {
    paint(document.body, colors[chosen]);
    const look = getComputedStyle(document.body);
    const icon = document.querySelector("link[rel=icon]");
    const accent = encodeURIComponent(look.getPropertyValue("--accent").trim());
    const drawn = icon?.getAttribute("href").replace(/fill='%23[0-9a-f]{6}'/, `fill='${accent}'`);
    if (icon && icon.getAttribute("href") !== drawn) icon.href = drawn;
    document.querySelector("meta[name=theme-color]").content = look.backgroundColor;
  }

  function addTabs(windows) {
    const list = el("div");
    list.setAttribute("role", "tablist");
    const choose = (i, focus) => {
      chosen = i;
      [...list.children].forEach((tab, k) => {
        tab.setAttribute("aria-selected", String(k === i));
        tab.tabIndex = k === i ? 0 : -1;
        const panel = document.getElementById(`window-${k + 1}`);
        if (panel) panel.hidden = k !== i;
      });
      const tab = list.children[i];
      document.title = tab.textContent;
      list.scrollLeft = tab.offsetLeft - (list.clientWidth - tab.offsetWidth) / 2;
      dress();
      if (focus) tab.focus({ preventScroll: true });
    };
    // When there is no room for all, the ends say that there are more.
    const fade = () => {
      list.classList.toggle("before", list.scrollLeft > 4);
      list.classList.toggle("after", list.scrollLeft < list.scrollWidth - list.clientWidth - 4);
    };
    list.addEventListener("scroll", fade, { passive: true });
    new ResizeObserver(fade).observe(list);
    windows.forEach((one, i) => {
      const tab = el("button", "", one.title || String(i + 1));
      tab.type = "button";
      tab.id = `tab-${i + 1}`;
      tab.setAttribute("role", "tab");
      tab.setAttribute("aria-controls", `window-${i + 1}`);
      tab.addEventListener("click", () => choose(i));
      tab.addEventListener("keydown", (e) => {
        const to = { ArrowRight: i + 1, ArrowLeft: i - 1 }[e.key];
        if (to !== undefined) choose((to + windows.length) % windows.length, true);
      });
      list.append(tab);
    });
    app.prepend(list);
    choose(0);
  }

  function end(text) {
    if (over) return;
    over = true;
    for (const timer of timers.values()) clearInterval(timer.every);
    if (text) {
      const note = el("p", "ended", text);
      note.setAttribute("role", "status");
      app.before(note);
    }
  }

  return {
    // Shows windows that nobody asked for: the program is another one now.
    show,
    // The page has become dark or light without the browser knowing it.
    dressAnew,
    // Shows the windows for the first time.
    async open() {
      show(await answer([]));
    },
    // The program does not run any more.
    stop() {
      end(words.stopped ?? "");
    },
    // What the program printed outside its windows, and its mistakes.
    print(text, isWrong = false) {
      const last = app.previousElementSibling;
      const name = isWrong ? "output wrong" : "output";
      if (last?.className === name) last.textContent += text;
      else app.before(el("div", name, text));
    },
  };
}
