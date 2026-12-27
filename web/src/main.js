// The playground: a program on one side, and what it does on the other.

import { serve } from "../../host/worker.mjs";
import { newEditor } from "./editor.js";
import { ask, loadLanguage, loadTools, tools } from "./engine.js";
import { newOutput, reportParts } from "./output.js";
import { find, icon, make } from "./parts.js";
import { newRunner, runCommand } from "./runner.js";
import { fromLink, handOver, linkOf } from "./share.js";
import { LANGUAGES, memory, read, readerNow, say } from "./words.js";

// Files of the program that are longer than this are not remembered.
const MOST_KEPT = 1_000_000;

// The worker of this page has the same script.
export const serveHere = () => serve(self);

export async function startPage() {
  const examples = JSON.parse(find("examples").textContent);
  // {name, program, files, example}: what somebody works on. `example` is the
  // name of the example that it is, until it is changed.
  let work = null;
  // The file that is open; "" is the program.
  let tab = "";
  // What the right side shows: run, test or explain.
  let mode = "run";
  let ready = false;

  // ------------------------------------------------------------ the parts

  const editor = newEditor({
    label: say("code"), isProgram: true,
    onChange() {
      work.program = editor.text;
      work.example = null;
      keep();
      if (location.hash) history.replaceState(null, "", location.href.split("#")[0]);
    },
    onProblems: showProblems,
    onRun: runNow,
  });
  const table = newEditor({
    label: say("file"), isProgram: false,
    onChange() {
      work.files[tab] = table.text;
      work.example = null;
      keep();
      soon();
    },
    onRun: runNow,
  });
  const picture = make("div.picture");
  find("sheet").prepend(editor.element, table.element, picture);

  const output = newOutput((file, line, column) => {
    openTab(file === work.name ? "" : file);
    showSide("code");
    (tab === "" ? editor : table).jump(line, column);
  });
  const tests = newOutput((_, line, column) => {
    openTab("");
    showSide("code");
    editor.jump(line, column);
  });
  const report = make("div.report", { tabindex: "0" });
  const stage = make("div.stage");
  find("result").append(output.element, stage, tests.element, report);

  // ------------------------------------------------------------- the words

  function speak() {
    const language = readerNow();
    document.documentElement.lang = language;
    document.title = say("title");
    for (const part of document.querySelectorAll("[data-t]")) part.textContent = say(part.dataset.t);
    for (const part of document.querySelectorAll("[data-label]")) {
      part.setAttribute("aria-label", say(part.dataset.label));
      if (part.tagName === "BUTTON") part.title = say(part.dataset.label);
    }
    editor.rename(say("code"));
    table.rename(say("file"));
    find("ui").value = language;
    listExamples();
    showTabs();
    showFeatures();
  }

  // ----------------------------------------------------------- the program

  function keep() {
    const files = Object.entries(work.files)
      .filter(([, data]) => typeof data === "string" && data.length < MOST_KEPT);
    memory.set("work", JSON.stringify({ ...work, files: Object.fromEntries(files) }));
  }

  function kept() {
    try {
      const { name, program, files, example = null } = JSON.parse(memory.get("work"));
      // An example may have become a better one since then.
      if (example && examples.programs[example]) return exampleWork(example);
      return example === null && typeof program === "string" ? { name, program, files, example } : null;
    } catch {
      return null;
    }
  }

  const bytesOf = (text) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0));

  function exampleWork(example) {
    const { program, files = {}, photos = {} } = examples.programs[example];
    return {
      name: example.split("/").at(-1), program, example,
      files: {
        ...files, ...Object.fromEntries(Object.entries(photos).map(([name, data]) => [name, bytesOf(data)])),
      },
    };
  }

  function open(next, view = "run", side = document.body.dataset.side) {
    work = next;
    find("ex").value = work.example ?? "";
    keep();
    openTab("");
    editor.set(work.program);
    showLanguage();
    const isSame = mode === view;
    showMode(view, side);
    if (isSame) run(true);
  }

  function listExamples() {
    const list = find("ex");
    const groups = examples.groups.map(([key, names]) => {
      const group = make("optgroup", { label: say(key) });
      const shown = names.filter((name) => (examples.programs[name].for ?? readerNow()).includes(readerNow()));
      group.append(...shown.map((name) => make("option", { value: name }, examples.programs[name].title[readerNow()]
        ?? examples.programs[name].title.en)));
      return group;
    });
    list.replaceChildren(make("option", { value: "", hidden: true }, say("own")), ...groups);
    list.value = work?.example ?? "";
  }

  // ------------------------------------------------- the language of it

  const strip = find("strip");
  strip.append(...LANGUAGES.map((language) => make("button", {
    type: "button", role: "radio", lang: language, value: language, "aria-checked": "false",
    onclick: () => translate(language),
  }, examples.languages[language])));
  strip.addEventListener("keydown", (e) => {
    const step = { ArrowRight: 1, ArrowDown: 1, ArrowLeft: -1, ArrowUp: -1 }[e.key];
    if (!step) return;
    e.preventDefault();
    const all = [...strip.querySelectorAll("button")];
    const next = all[(all.indexOf(document.activeElement) + step + all.length) % all.length];
    next.focus();
    next.click();
  });

  function showLanguage(language = ask("language", work.program) ?? readerNow()) {
    let now = null;
    for (const button of strip.querySelectorAll("button")) {
      const isIt = button.value === language;
      if (isIt) now = button;
      button.setAttribute("aria-checked", String(isIt));
      button.tabIndex = isIt ? 0 : -1;
    }
    strip.style.setProperty("--from", `${now.offsetLeft}px`);
    strip.style.setProperty("--wide", `${now.offsetWidth}px`);
    strip.scrollTo?.({ left: now.offsetLeft - (strip.clientWidth - now.offsetWidth) / 2, behavior: "smooth" });
  }

  function translate(language) {
    openTab("");
    const made = ask("translate", editor.text, 0, language);
    if (!made?.text) {
      const problem = made?.problem;
      tell(say("blocked"));
      if (problem) editor.jump(problem.line, problem.col);
      return;
    }
    const name = work.name;
    const { example } = work;
    editor.element.classList.remove("turned");
    if (made.text !== editor.text) {
      editor.become(made.text);
      void editor.element.offsetWidth;
      editor.element.classList.add("turned");
    }
    work.name = name;
    work.example = example;
    find("ex").value = example ?? "";
    showLanguage(language);
    document.activeElement?.blur?.();
    strip.querySelector("[aria-checked=true]").focus({ preventScroll: true });
    run(false);
  }

  // ------------------------------------------------------------- mistakes

  const bar = find("problem");
  let troubles = [];

  function showProblems(found) {
    if (found === null) return;
    troubles = found;
    const [first] = [...found.filter(({ level }) => level === "error"), ...found];
    bar.hidden = !first;
    if (first) {
      const { line, col, level, message, hint, fixes } = first;
      bar.className = level;
      bar.replaceChildren(
        icon("wrong"),
        make("button.message", { type: "button", onclick: () => editor.jump(line, col) },
          make("b", {}, message), ...(hint ? [make("span", {}, hint)] : [])),
        ...(found.length > 1 ? [make("span.more", {}, say("more", found.length - 1))] : []),
        ...(fixes.length > 0 ? [make("button.small", {
          type: "button",
          onclick() {
            for (const { from, to, text } of [...fixes].reverse()) editor.replace(from, to, text);
            editor.check();
          },
        }, say("fix"))] : []),
      );
    }
    if (!work) return;
    showLanguage();
    if (ready && !found.some(({ level }) => level === "error")) run(false);
  }

  let timer = null;
  function soon() {
    clearTimeout(timer);
    timer = setTimeout(() => run(false), 400);
  }

  // -------------------------------------------------------------- running

  let frame = null;
  // Whether the frame still shows a program from before.
  let isOld = false;

  // How many programs are at work. After a moment there is a button to stop
  // them.
  let going = 0;
  let slow = null;
  function atWork(more) {
    going += more;
    clearTimeout(slow);
    if (going > 0) slow = setTimeout(() => document.body.classList.add("busy"), 400);
    else document.body.classList.remove("busy");
  }
  async function during(task) {
    atWork(1);
    try {
      return await task;
    } finally {
      atWork(-1);
    }
  }

  function windowPage() {
    const part = (name) => tools.runtime[`runtime/page/${name}`];
    const words = {
      policy: "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:",
      title: "Lang", style: part("window.css"), program: "",
      script: `${part("window.js").replace(/^export /gm, "")}\n${tools.runtime["frame.js"]}`,
    };
    return Object.entries(words)
      .reduce((page, [name, text]) => page.replace(`{{${name}}}`, () => text), part("window.html"));
  }

  const runner = newRunner({
    started() {
      output.clear();
      isOld = true;
      find("waits").hidden = true;
    },
    print(text) {
      output.print(text);
      show();
    },
    asks() {
      forget();
      show();
      atWork(-1);
      return output.ask().finally(() => atWork(1));
    },
    opened() {
      frame?.remove();
      frame = make("iframe", { sandbox: "allow-scripts allow-modals", title: say("out"), srcdoc: windowPage() });
      stage.append(frame);
      isOld = false;
      show();
    },
    changed(windows) {
      isOld = false;
      frame.contentWindow.postMessage(windows, "*");
      show();
    },
    done({ done, failed, stopped, tooMuch }) {
      forget();
      if (failed) output.note(`${say("crash")}\n${failed}`);
      else if (stopped) output.note(say("stopped"));
      else if (tooMuch) output.note(say("toomuch"));
      else if (done !== undefined && output.isEmpty) output.note(say("nothing"));
      show();
    },
    wrote(files) {
      for (const [name, data] of Object.entries(files)) {
        let text = data;
        if (typeof data !== "string") {
          try {
            text = new TextDecoder("utf-8", { fatal: true }).decode(data);
          } catch {
            // Not a text.
          }
        }
        work.files[name] = text;
        if (tab === name && typeof text === "string" && table.text !== text) table.set(text);
      }
      keep();
      showTabs();
    },
    waits() {
      find("waits").hidden = false;
    },
  });
  addEventListener("message", async ({ source, data }) => {
    if (!frame || source !== frame.contentWindow || !data?.events) return;
    const windows = await during(runner.act(data.events));
    if (windows !== undefined && source === frame?.contentWindow) source.postMessage(windows, "*");
  });

  // The windows of a program from before are gone for good.
  function forget() {
    if (!isOld) return;
    frame?.remove();
    frame = null;
    isOld = false;
  }

  function show() {
    const isRun = mode === "run";
    stage.hidden = !isRun || !frame;
    output.element.hidden = !isRun || (output.isEmpty && Boolean(frame));
    output.element.classList.toggle("beside", Boolean(frame));
    tests.element.hidden = mode !== "test";
    report.hidden = mode !== "explain";
  }

  // Somebody wants to see it run.
  function runNow() {
    if (mode === "explain") {
      showMode("run");
      return;
    }
    editor.check();
    showSide("result");
    run(true);
  }

  // `byHand` says that it starts from the beginning; otherwise it has changed,
  // and what somebody typed for it stays.
  function run(byHand) {
    if (!ready) return;
    clearTimeout(timer);
    if (mode === "test") during(runTests());
    else if (mode === "explain") explain();
    else during(runner.start({ name: work.name, program: work.program, files: work.files }, byHand));
  }

  // The worker that the newest tests run in.
  let testing = null;
  async function runTests() {
    testing?.stop();
    let mine = null;
    const { text, done, failed, stopped } = await runCommand(["test", "--allow", work.name],
      { ...work.files, [work.name]: work.program }, (worker) => {
        mine = worker;
        testing = worker;
      });
    if (mine !== testing) return;
    tests.clear();
    if (failed) tests.note(`${say("crash")}\n${failed}`);
    else tests.print(text);
    if (stopped) tests.note(say("stopped"));
    if (done === 0 && !/[✓]/.test(text)) {
      tests.note(say("notests"), make("code", {}, ask("translate", 'test "2 + 3" {\n  expect 2 + 3 == 5\n}', 0,
        ask("language", work.program) ?? readerNow())?.text.replace(/^# lang.*\n+/, "") ?? ""));
    }
  }

  function explain() {
    const texts = Object.entries(work.files).filter(([name]) => name.endsWith(".lang")).flat();
    const made = ask("explain", work.program, 0, ...texts);
    if (made?.text) report.replaceChildren(...reportParts(made.text));
    else report.replaceChildren(make("p.note", {}, made?.problem?.message ?? ""));
  }

  function showMode(next, side = "result") {
    const isSame = mode === next;
    mode = next;
    showSide(side);
    if (isSame) return;
    show();
    run(mode === "run");
  }

  // On a phone there is room for one side at a time: `side` is code or result.
  const isNarrow = matchMedia("(max-width: 800px)");
  function showSide(side = document.body.dataset.side) {
    document.body.dataset.side = side;
    const now = isNarrow.matches && side === "code" ? "code" : mode;
    for (const button of find("modes").children) button.setAttribute("aria-pressed", String(button.value === now));
  }
  isNarrow.addEventListener("change", () => showSide());
  for (const button of find("modes").children) {
    button.addEventListener("click", () => (button.value === "code" ? showSide("code") : showMode(button.value)));
  }

  // ---------------------------------------------------------------- files

  function showTabs() {
    if (!work) return;
    find("tabs").replaceChildren(
      ...["", ...Object.keys(work.files)].map((name) => make("div.tab", {},
        make("button", {
          type: "button", "aria-pressed": String(name === tab), onclick: () => openTab(name),
        }, name || work.name),
        ...(name !== "" && name === tab ? [
          make("button.tool", { type: "button", "aria-label": say("keepfile", name), title: say("keepfile", name), onclick: () => handOver(name, work.files[name]) }, icon("save")),
          make("button.tool", { type: "button", "aria-label": say("removefile", name), title: say("removefile", name), onclick: () => remove(name) }, icon("close")),
        ] : []))),
    );
  }

  function openTab(name) {
    tab = name in work.files ? name : "";
    const data = work.files[tab];
    editor.element.hidden = tab !== "";
    table.element.hidden = typeof data !== "string";
    picture.hidden = tab === "" || typeof data === "string";
    bar.hidden = tab !== "" || troubles.length === 0;
    if (typeof data === "string") table.set(data);
    else if (data) picture.replaceChildren(make("img", { src: URL.createObjectURL(new Blob([data], { type: typeOf(tab) })), alt: tab }));
    showTabs();
  }

  const typeOf = (name) => (name.endsWith(".svg") ? "image/svg+xml" : `image/${name.split(".").at(-1).toLowerCase().replace("jpg", "jpeg")}`);

  function remove(name) {
    delete work.files[name];
    work.example = null;
    keep();
    openTab("");
    run(false);
  }

  find("add").addEventListener("click", () => find("file").click());
  find("file").addEventListener("change", async () => {
    for (const file of find("file").files) await take(file);
    find("file").value = "";
    keep();
    run(false);
  });

  async function take(file) {
    let bytes;
    try {
      bytes = new Uint8Array(await file.arrayBuffer());
    } catch {
      // A folder, or a file that is gone.
      tell(say("unreadable", file.name));
      return;
    }
    let data = bytes;
    try {
      data = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
    } catch {
      // A picture, or a text in another encoding, which Lang can read as well.
    }
    if (file.name.endsWith(".lang") && typeof data === "string" && !/\bimport\b/.test(work.program)) {
      open({ name: file.name, program: data, files: work.files, example: null });
      return;
    }
    work.files[file.name] = data;
    work.example = null;
    openTab(file.name);
  }
  // A file can be dropped anywhere.
  addEventListener("dragover", (e) => {
    if (e.dataTransfer?.types.includes("Files")) e.preventDefault();
  });
  addEventListener("drop", async (e) => {
    if (!e.dataTransfer?.files.length) return;
    e.preventDefault();
    for (const file of e.dataTransfer.files) await take(file);
    run(false);
  });

  // ------------------------------------------------------------ the header

  const notice = find("notice");
  let gone = null;
  function tell(words) {
    notice.textContent = words;
    notice.hidden = false;
    clearTimeout(gone);
    gone = setTimeout(() => {
      notice.hidden = true;
    }, 3500);
  }

  find("ex").addEventListener("change", () => open(exampleWork(find("ex").value)));
  // Its label opens it, too.
  find("ex").previousElementSibling.addEventListener("click", () => {
    try {
      find("ex").showPicker();
    } catch {
      // Then the label only puts the focus there.
    }
  });
  find("run").addEventListener("click", runNow);
  find("again").addEventListener("click", runNow);
  find("stop").addEventListener("click", () => {
    if (mode === "test") testing?.stop();
    else runner.stop();
  });
  find("share").addEventListener("click", async () => {
    const link = await linkOf(work);
    try {
      await navigator.clipboard.writeText(link);
      tell(say("shared"));
    } catch {
      // The address of the page is the link then.
      history.replaceState(null, "", link);
      tell(say("sharedhere"));
    }
  });
  const saving = find("saving");
  find("save.lang").addEventListener("click", () => {
    saving.hidePopover();
    handOver(work.name, work.program);
  });
  find("save.html").addEventListener("click", async () => {
    saving.hidePopover();
    const made = work.name.replace(/\.lang$/, "") + ".html";
    const files = Object.keys(work.files);
    const { wrote, text, failed } = await runCommand(
      ["build", work.name, made, ...(files.length > 0 ? ["--with", ...files] : [])],
      { ...work.files, [work.name]: work.program });
    if (wrote?.[made]) {
      handOver(made, wrote[made]);
      return;
    }
    showMode("run");
    output.clear();
    if (failed) output.note(`${say("crash")}\n${failed}`);
    else output.print(text);
    show();
  });
  find("ui").append(...LANGUAGES.map((language) => make("option", { value: language, lang: language },
    examples.languages[language])));
  find("ui").addEventListener("change", () => {
    const wasFirst = work.example === examples.first[readerNow()];
    read(find("ui").value);
    speak();
    // An example that nobody has changed follows the page into its language.
    if (wasFirst) open(exampleWork(examples.first[readerNow()]));
    else {
      editor.check();
      run(true);
    }
  });

  // ------------------------------------------------------ below the program

  function showFeatures() {
    for (const part of document.querySelectorAll("[data-sample]")) {
      const [code, result] = say(part.dataset.sample).split("\n→ ");
      const colors = ask("colors", code) ?? [];
      const line = make("code");
      let at = 0;
      for (const [from, to, color] of colors) {
        line.append(code.slice(at, from), make(`span.${color}`, {}, code.slice(from, to)));
        at = to;
      }
      line.append(code.slice(at));
      part.replaceChildren(make("pre", {}, line), ...(result ? [make("samp", {}, result)] : []),
        make("button.small", {
          type: "button",
          onclick() {
            open({ name: "app.lang", program: code, files: {}, example: null }, part.dataset.mode, "result");
            scrollTo({ top: 0, behavior: "smooth" });
          },
        }, say("try")));
    }
  }
  for (const button of document.querySelectorAll(".copy")) {
    const code = button.parentNode.querySelector("code");
    button.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(code.textContent);
        tell(say("copied"));
      } catch {
        getSelection().selectAllChildren(code);
      }
    });
  }
  // The visitor's own kind of computer first.
  if (/^win/i.test(navigator.userAgentData?.platform || navigator.platform || "")) {
    find("oses").prepend(find("win"));
  }

  // ------------------------------------------------------------- beginning

  showSide("code");
  work = await fromLink(location.hash) ?? kept() ?? exampleWork(examples.first[readerNow()]);
  find("ex").value = work.example ?? "";
  if (typeof WebAssembly !== "object" || typeof DecompressionStream !== "function") {
    speak();
    editor.set(work.program);
    openTab("");
    output.note(say("nowasm"));
    show();
    return;
  }
  editor.set(work.program);
  await loadLanguage();
  speak();
  openTab("");
  editor.check();
  showLanguage();
  document.body.classList.add("moving");
  await loadTools();
  ready = true;
  run(true);
}
