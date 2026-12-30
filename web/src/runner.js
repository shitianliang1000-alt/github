// Runs the program that is being written, and its tests, in web workers (see
// ../../host/worker.mjs), and says what comes of it.

import { both, fieldsTyped, talk } from "../../host/beside.mjs";
import { serve } from "../../host/worker.mjs";
import { tools } from "./engine.js";
import { readerNow } from "./words.js";

// How long a program that somebody is still writing may take.
const PATIENCE_MS = 5000;

let allowed = true;
let works = false;

// A worker runs the script of this page. Where a page may have no workers,
// programs run in the page itself; nothing can stop one that does not end.
function newWorker() {
  if (allowed) {
    const code = new Blob([document.getElementById("script").textContent], { type: "text/javascript" });
    try {
      return new Worker(URL.createObjectURL(code));
    } catch {
      allowed = false;
    }
  }
  const worker = {
    postMessage: (data) => setTimeout(() => port.onmessage({ data })),
    terminate() {
      worker.onmessage = null;
    },
  };
  const port = { postMessage: (data) => queueMicrotask(() => worker.onmessage?.({ data })) };
  serve(port);
  return worker;
}

// What a program is asked to do goes first to a worker, to see that it works.
// `made` gets what can stop it.
async function firstAnswer(hear, message, made) {
  const here = talk(newWorker(), hear);
  made(here);
  const answer = await here.ask(message);
  if (works || !allowed || !answer.failed) {
    works ||= !answer.failed && !answer.stopped;
    return [here, answer];
  }
  here.stop();
  allowed = false;
  return firstAnswer(hear, message, made);
}

const writes = (needs) => needs.filter(([use]) => use === "files.write").map(([, folder]) => folder);

// `page` shows what comes of programs:
//   started()          a program takes the place of the one before
//   print(text)        it prints this
//   asks()             it wants a line: gives a promise of it
//   opened(windows)    its windows, for a page that begins anew
//   changed(windows)   the windows, for the page that shows them already
//   done(answer)       the program has ended: see worker.mjs and `talk`
//   wrote(files)       these files were written
//   waits(folders)     it has changed, but does not start by itself: it writes
//                      files in these
export function newRunner(page) {
  // The program that is shown: {here, name, windows, ended, fields}.
  let shown = null;
  // The one that is to take its place.
  let next = null;
  // The lines that were typed for the program, to be given again when it has
  // changed.
  let lines = [];

  const noted = (answer) => {
    if (answer.wrote) page.wrote(answer.wrote);
    return answer;
  };

  // Somebody has had enough of it.
  function stop() {
    if (next) next.end({ stopped: true });
    else shown?.here.stop();
  }

  // Starts the program, `why` being one of these:
  //   run      somebody has pressed Run
  //   opened   it is another program than before: one that writes files waits
  //            until somebody presses Run
  //   changed  it is the same with a change: it waits as well, what they
  //            typed for it is kept, and as long as it has a mistake the page
  //            stays as it is
  // Gives false when it has a mistake.
  async function start({ name, program, files }, why) {
    const isNew = why !== "changed";
    next?.stop();
    let said = "";
    let live = false;
    let given = 0;
    if (isNew) lines = [];
    let over = false;
    const mine = {
      stop() {
        over = true;
        mine.here?.stop();
      },
      // Stops it, and says why.
      end(why) {
        take();
        mine.stop();
        shown = null;
        next = null;
        page.done(why);
      },
    };
    next = mine;

    // From now on the page shows this program and not the one before.
    function take() {
      if (live || over) return;
      live = true;
      shown?.here.stop();
      page.started();
      if (said) page.print(said);
    }
    const [here, built] = await firstAnswer({
      print(text) {
        if (live) page.print(text);
        else said += text;
      },
      async typed() {
        if (over) return undefined;
        if (given === lines.length) {
          clearTimeout(late);
          take();
          lines.push(await page.asks());
        }
        given += 1;
        return lines[given - 1];
      },
    }, { build: name, program, files, reader: readerNow(), ...tools }, (worker) => {
      mine.here = worker;
    });
    if (over) return true;
    // Once the program has begun, what it printed so far can be seen.
    let late = null;
    if (built.needs && why !== "run") {
      const folders = writes(built.needs);
      if (folders.length > 0) {
        if (isNew) {
          take();
          shown = null;
        }
        here.stop();
        next = null;
        page.waits(folders);
        return true;
      }
      if (!isNew) late = setTimeout(() => mine.end({ stopped: true }), PATIENCE_MS);
    }
    if (!built.needs) {
      here.stop();
      next = null;
      if (isNew) {
        take();
        page.done(built);
      }
      return false;
    }
    if (isNew) take();
    const answer = noted(await here.ask({ start: true, colors: true }));
    clearTimeout(late);
    if (over) return true;
    next = null;
    const old = shown;
    take();
    if (!answer.opened) {
      shown = null;
      here.stop();
      page.done(answer);
      return true;
    }
    shown = {
      here, ended: false, windows: answer.opened.windows,
      fields: isNew || !old?.fields ? fieldsTyped() : old.fields,
    };
    const one = shown;
    let now = answer.opened;
    const events = one.fields.again();
    if (events.length > 0) {
      const last = await after(events, one);
      if (one !== shown) return true;
      now = last && both(now, last);
    }
    if (!now) return true;
    note(one, now);
    if (!isNew && old?.fields && !old.ended && old.windows.length === now.windows.length) page.changed(now);
    else page.opened(now);
    return true;
  }

  // The windows after some events; null when the program can no longer be
  // asked.
  async function after(events, one) {
    const answer = noted(await one.here.ask({ events }));
    if (answer.windows) return answer.windows;
    one.here.stop();
    if (one === shown) page.done(answer);
    return null;
  }

  function note(one, { windows, ended }) {
    one.windows = windows;
    one.ended = ended !== null;
    one.fields.seen(windows);
    if (one.ended) one.here.stop();
  }

  return {
    start,
    stop,
    // Somebody did this in the windows. Gives them as they are then.
    async act(events) {
      const one = shown;
      if (!one?.fields) return null;
      one.fields.heard(events);
      const found = await after(events, one);
      if (one !== shown) return undefined;
      if (found) note(one, found);
      return found;
    },
  };
}

// Runs the osumium command, for what is not a program that runs: its tests, or a
// file to take away. Gives {done, wrote} and what it printed as `text`; `made`
// gets what can stop it.
export async function runCommand(args, files, made = () => {}) {
  let text = "";
  const [here, answer] = await firstAnswer({
    print(some) {
      text += some;
    },
    typed: async () => undefined,
  }, { run: args, files, reader: readerNow(), colors: true, ...tools }, made);
  here.stop();
  return { ...answer, text };
}
