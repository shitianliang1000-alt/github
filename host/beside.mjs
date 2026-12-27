// The other end of worker.mjs, for a page or an editor that shows programs
// beside what somebody writes.

// A program that prints more characters than this is not meant to.
const MOST_PRINTED = 5_000_000;

// Asks a worker one thing after the other.
//   worker   a web worker, or something with the same three functions
//   print    gets what is printed
//   typed    gives a line that somebody types for the program, or undefined
//            when they want to stop it
export function talk(worker, { print, typed }) {
  let printed = 0;
  let listen = null;
  let over = false;
  let last = Promise.resolve();

  const send = (message) => new Promise((ended) => {
    if (over) {
      ended({ stopped: true });
      return;
    }
    listen = (answer) => {
      if (answer.text !== undefined) {
        print(answer.text);
        printed += answer.text.length;
        if (printed <= MOST_PRINTED) return;
      }
      listen = null;
      ended(answer.text === undefined ? answer : { tooMuch: true });
    };
    worker.postMessage(message);
  });
  worker.onmessage = ({ data }) => listen?.(data);
  worker.onerror = (e) => listen?.({ failed: String(e.message) });

  const stop = () => {
    over = true;
    worker.terminate();
    listen?.({ stopped: true });
  };
  return {
    stop,
    // What a message came to: see worker.mjs. {stopped} says that somebody
    // stopped the worker, and {tooMuch} that the program prints without end.
    ask(message) {
      last = last.then(async () => {
        let answer = await send(message);
        while (answer.asks) {
          const line = await typed();
          if (line === undefined) stop();
          answer = await send({ line });
        }
        return answer;
      });
      return last;
    },
  };
}

// What a field shows, as its event would say it.
const VALUES = { field: "text", check: "on", slider: "at", select: "at" };

function fieldsOf(nodes) {
  return nodes.flatMap((node) => (node.nodes ? fieldsOf(node.nodes) : [node]))
    .filter((node) => VALUES[node.k]);
}

// What somebody has typed into the fields of windows, so that the program can
// get it again when it has been changed.
export function fieldsTyped() {
  // The newest event of each field.
  const typed = new Map();
  return {
    // Somebody did this.
    heard(events) {
      for (const event of events) {
        if ("v" in event) typed.set(`${event.w} ${event.id}`, event);
      }
    },
    // These are the windows now. What the program has changed itself is no
    // longer what somebody typed.
    seen(windows) {
      for (const [key, { w, id, v }] of typed) {
        const field = fieldsOf(windows[w - 1]?.nodes ?? []).find((node) => node.id === id);
        if (field && field[VALUES[field.k]] !== v) typed.delete(key);
      }
    },
    again: () => [...typed.values()],
  };
}

// Two answers with windows as one. The first has words for the page, and either
// has pictures that the other does not repeat.
export function both(first, last) {
  return {
    ...first, ...last,
    photos: { ...first.photos, ...last.photos },
    drawings: { ...first.drawings, ...last.drawings },
  };
}
