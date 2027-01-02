// The playground: a program on one side, and what it does on the other.

import { serve } from "../../host/worker.mjs";
import { newEditor } from "./editor.js";
import { ask, loadLanguage, loadTools, tools } from "./engine.js";
import { newLibrary } from "./library.js";
import { newOutput } from "./output.js";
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
  // What the right side shows: run or test.
  let mode = "run";
  let ready = false;

  // ------------------------------------------------------------ the parts

  const editor = newEditor({
    label: say("code"), hint: say("empty"), isProgram: true,
    onChange() {
      work.program = editor.text;
      work.example = null;
      change();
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
      change();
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
  // The windows, and a choice of devices to see them as on another one.
  const stage = find("stage");
  const device = find("device");
  device.addEventListener("change", () => {
    if (frame) frame.srcdoc = windowPage();
  });
  find("result").append(output.element, stage, tests.element);

  const library = newLibrary({
    editor,
    language: () => ask("language", work.program) ?? readerNow(),
    putIn({ edits, select, after }) {
      openTab("");
      let text = editor.text;
      let more = 0;
      const news = edits.map(({ from, to, text: put }) => {
        const start = from + more;
        more += put.length - (to - from);
        // Without the ends of lines around it.
        return [start + /^\n*/.exec(put)[0].length, start + put.trimEnd().length];
      });
      for (const { from, to, text: put } of edits.toReversed()) text = text.slice(0, from) + put + text.slice(to);
      editor.become(text);
      editor.check();
      editor.select(...select, after, news.filter(([from, to]) => from < to));
    },
    askPhoto: () => askFile("image/*,.svg"),
  });

  // ------------------------------------------------------------- the words

  function speak() {
    const language = readerNow();
    document.documentElement.lang = language;
    document.title = say("title");
    for (const part of document.querySelectorAll("[data-t]")) part.textContent = say(part.dataset.t);
    for (const part of document.querySelectorAll("[data-label]")) {
      part.setAttribute("aria-label", say(part.dataset.label));
      if (part.tagName === "BUTTON") part.title = say(part.dataset.label);
      if (/INPUT|TEXTAREA/.test(part.tagName)) part.placeholder = say(part.dataset.label);
    }
    editor.rename(say("code"), say("empty"));
    table.rename(say("file"));
    find("ui").value = language;
    if (frame) frame.title = say("out");
    listExamples();
    showTabs();
    showLanguage();
    showFeatures();
    library.refresh();
  }

  // ----------------------------------------------------------- the program

  // How often somebody has changed the program or its files, and which of
  // these versions the result is of.
  let version = 0;
  let ran = 0;
  function change() {
    version += 1;
    // An example that has been changed can be chosen again.
    find("ex").value = work.example ?? "";
    keep();
  }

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

  function open(next, side = document.body.dataset.side) {
    work = next;
    change();
    openTab("");
    editor.set(work.program);
    library.forget();
    showLanguage();
    mode = "run";
    showSide(side);
    show();
    run("opened");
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
    list.replaceChildren(make("option", { value: "", hidden: true }, say("own")),
      make("option", { value: "new" }, say("new")), make("option", { value: "ai" }, `${say("ai")}…`), ...groups);
    list.value = work?.example ?? "";
  }

  // ------------------------------------------------- the language of it

  // It is found from what is written. Choosing another one translates.
  const into = find("into");
  let shown = "";

  function showLanguage() {
    const now = ask("language", work.program) ?? readerNow();
    if (shown === `${now} ${readerNow()}`) return;
    shown = `${now} ${readerNow()}`;
    library.refresh();
    const option = (language) => make("option", { value: language, lang: language }, examples.languages[language]);
    into.replaceChildren(
      make("optgroup", { label: say("found") }, option(now)),
      make("optgroup", { label: say("into") }, ...LANGUAGES.filter((language) => language !== now).map(option)),
    );
    into.value = now;
    const name = find("found");
    if (name.lang === now) return;
    name.lang = now;
    name.textContent = examples.languages[now];
    again(name, "new");
  }

  // Lets the motion of a class start from its beginning.
  function again(element, name) {
    element.classList.remove(name);
    void element.offsetWidth;
    element.classList.add(name);
  }

  into.addEventListener("change", () => {
    openTab("");
    const made = ask("translate", editor.text, 0, into.value);
    if (!made?.text) {
      into.value = find("found").lang;
      tell(say("blocked"));
      if (made?.problem) editor.jump(made.problem.line, made.problem.col);
      return;
    }
    const { example } = work;
    if (made.text !== editor.text) {
      editor.become(made.text);
      again(editor.element, "turned");
    }
    work.example = example;
    find("ex").value = example ?? "";
    showLanguage();
    run("changed");
  });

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
          onclick: () => mend(fixes),
        }, say("fix"))] : []),
        ...(found.filter((one) => one.level === "error" && one.fixes.length > 0).length > 1 ? [
          make("button.small", { type: "button", onclick: () => mend() }, say("fixall")),
        ] : []),
      );
    }
    if (!work) return;
    showLanguage();
    if (ready && !found.some(({ level }) => level === "error")) run("changed");
  }

  // Makes these changes, or all that the mistakes of the program come with. One
  // that is written in another language is right only when all of it is mended.
  function mend(fixes) {
    const whole = ask("mend", editor.text);
    if (whole && (!fixes || whole.elsewhere)) editor.become(whole.text);
    else for (const { from, to, text } of [...fixes ?? []].reverse()) editor.replace(from, to, text);
    editor.check();
  }

  let timer = null;
  function soon() {
    clearTimeout(timer);
    timer = setTimeout(() => run("changed"), 400);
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
      title: "Osumium", style: part("devices.css") + part("window.css"), program: "",
      script: `const chosen = ${JSON.stringify(device.value)};
${part("window.js").replace(/^export /gm, "")}
${tools.runtime["frame.js"]}`,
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
      stage.prepend(frame);
      isOld = false;
      show();
    },
    changed(windows) {
      isOld = false;
      frame.contentWindow.postMessage(windows, "*");
      show();
    },
    done({ done, failed, stopped, tooMuch, missing = [] }) {
      forget();
      if (failed) output.note(`${say("crash")}\n${failed}`);
      else if (stopped) output.note(say("stopped"));
      else if (tooMuch) output.note(say("toomuch"));
      else if (done > 0 && missing.length > 0) offerFile(missing.at(-1));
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
    waits(folders) {
      const named = folders.filter((folder) => folder !== "." && folder !== "/").join(", ");
      find("waits").firstElementChild.textContent = named ? say("waitsin", named) : say("waits");
      find("waits").hidden = false;
      forget();
      show();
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
  }

  // Somebody wants to see it run.
  function runNow() {
    editor.check();
    showSide("result");
    run("run");
  }

  // `why` is run, opened or changed: see runner.js.
  function run(why) {
    if (!ready) return;
    clearTimeout(timer);
    if (mode === "test") {
      during(runTests());
      return;
    }
    ran = version;
    during(runner.start({ name: work.name, program: work.program, files: work.files }, why));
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

  function showMode(next) {
    const isSame = mode === next;
    mode = next;
    showSide("result");
    if (isSame) return;
    show();
    if (mode === "test" || ran !== version) run("changed");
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
    change();
    openTab("");
    run("changed");
  }

  find("add").addEventListener("click", () => find("file").click());
  find("file").addEventListener("change", async () => {
    for (const file of find("file").files) await take(file);
    find("file").value = "";
    run("changed");
  });

  // Lets somebody choose one file of a kind. Gives the name that it has here
  // then, or null if it cannot be read.
  function askFile(accept, name) {
    return new Promise((answer) => {
      const input = find("one");
      input.accept = accept;
      input.onchange = async () => {
        const [file] = input.files;
        input.value = "";
        answer(await take(file, false, name));
      };
      input.click();
    });
  }

  // The program has stopped because it reads a file that is not here.
  function offerFile(path) {
    const name = path.replace(/^(\.?\/)+/, "");
    output.note("", make("button.small", {
      type: "button",
      async onclick() {
        if (await askFile("", name)) runNow();
      },
    }, say("choosefile", name)), make("span", {}, say("stays")));
  }

  // A program that reads "./data/sales.csv" finds sales.csv there.
  function placeOf(name) {
    const named = [...work.program.matchAll(/["'「]([^"'「」\n]+)["'」]/g)].map(([, path]) => path)
      .find((path) => path.split("/").at(-1) === name);
    return named?.replace(/^(\.?\/)+/, "") ?? name;
  }

  // The name that the file has here now, or null if it cannot be read. It is
  // shown then, unless `isShown` is false.
  async function take(file, isShown = true, name = placeOf(file.name)) {
    let bytes;
    try {
      bytes = new Uint8Array(await file.arrayBuffer());
    } catch {
      // A folder, or a file that is gone.
      tell(say("unreadable", file.name));
      return null;
    }
    let data = bytes;
    try {
      data = new TextDecoder("utf-8", { fatal: true }).decode(bytes);
    } catch {
      // A picture, or a text in another encoding, which Osumium can read as well.
    }
    if (/\.(os|lang|ktb)$/.test(file.name) && typeof data === "string" && !/\bimport\b/.test(work.program)) {
      open({ name: file.name, program: data, files: work.files, example: null });
      return file.name;
    }
    work.files[name] = data;
    work.example = null;
    change();
    if (isShown) openTab(name);
    else showTabs();
    return name;
  }
  // A file can be dropped anywhere.
  addEventListener("dragover", (e) => {
    if (e.dataTransfer?.types.includes("Files")) e.preventDefault();
  });
  addEventListener("drop", async (e) => {
    if (!e.dataTransfer?.files.length) return;
    e.preventDefault();
    for (const file of e.dataTransfer.files) await take(file);
    run("changed");
  });

  // -------------------------------------------- what is above the two sides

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

  find("ex").addEventListener("change", () => {
    if (find("ex").value === "ai") {
      find("ex").value = work.example ?? "";
      askAnAI();
      return;
    }
    if (find("ex").value !== "new") {
      open(exampleWork(find("ex").value));
      return;
    }
    // An empty one, and what can be put into it.
    open({ name: "app.os", program: "", files: {}, example: null }, "code");
    library.open(true, false);
    editor.focus();
  });
  // Its label opens it, too.
  find("ex").previousElementSibling.addEventListener("click", () => {
    try {
      find("ex").showPicker();
    } catch {
      // Then the label only puts the focus there.
    }
  });

  // The text that teaches an AI Osumium is there to be copied, and the answer of
  // the AI becomes the program.
  function askAnAI() {
    find("teach").textContent = say("aicopy");
    find("lesson").hidden = true;
    find("answer").value = "";
    find("ai").showModal();
  }
  find("teach").addEventListener("click", async () => {
    const lesson = find("lesson");
    lesson.value = ask("lesson", "") ?? "";
    try {
      await navigator.clipboard.writeText(lesson.value);
      find("teach").textContent = say("copied");
    } catch {
      // Then it is there to be copied by hand.
      lesson.hidden = false;
      lesson.select();
    }
  });
  find("answer").addEventListener("input", ({ inputType }) => {
    const answer = find("answer").value;
    if (!inputType?.startsWith("insertFrom") && !answer.includes("\n")) return;
    find("ai").close();
    open({
      name: "app.os", program: ask("program", answer) ?? answer, files: work.example ? {} : work.files, example: null,
    }, "code");
    editor.check();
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
  // It opens below its button.
  saving.addEventListener("beforetoggle", () => {
    const { bottom, right } = find("save").getBoundingClientRect();
    saving.style.inset = `${bottom + 6}px ${Math.max(document.documentElement.clientWidth - right, 0)}px auto auto`;
  });
  find("save.os").addEventListener("click", () => {
    saving.hidePopover();
    handOver(work.name, work.program);
  });
  find("save.html").addEventListener("click", async () => {
    saving.hidePopover();
    const made = work.name.replace(/\.os$/, "") + ".html";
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
      run("changed");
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
            open({ name: "app.os", program: code, files: {}, example: null }, "result");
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
  if (library.wasOpen) library.open(true);
  document.body.classList.add("moving");
  await loadTools();
  ready = true;
  run("opened");
}
