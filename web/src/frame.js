// The page with the windows of the program, which is a frame in the
// playground. What comes before this is runtime/page/window.js, and `chosen`:
// the device whose design they have, if it is not this one. The playground gets
// each question, and says how the windows are then; it also says so by itself,
// when the program has changed.

let waiting = null;
const page = start({
  title: document.title,
  ...(chosen && { device: chosen }),
  answer(events) {
    parent.postMessage({ events }, "*");
    return new Promise((done) => {
      waiting = done;
    });
  },
});
addEventListener("message", ({ source, data }) => {
  if (source !== parent) return;
  const done = waiting ?? page.show;
  waiting = null;
  done(data);
});
page.open();
