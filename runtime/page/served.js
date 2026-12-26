// The page of a program that runs on the same computer, as `lang app.lang`
// does it (see ../server.lang). What comes before this is window.js.

const page = start({
  title: document.title,
  async answer(events) {
    try {
      const said = await fetch("", { method: "POST", body: JSON.stringify(events) });
      return said.ok ? await said.json() : null;
    } catch {
      return null;
    }
  },
});
// As long as this connection is there, the program knows that somebody has
// the page open. When it breaks, the browser tries again by itself.
const alive = new EventSource("alive");
let missed = 0;
alive.addEventListener("open", () => {
  missed = 0;
});
alive.addEventListener("error", () => {
  missed += 1;
  if (missed === 3) {
    alive.close();
    page.stop();
  }
});
page.open();
