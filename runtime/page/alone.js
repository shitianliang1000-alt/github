// Runs a program that is in the page itself, as `osumium build app.os app.html`
// makes it. What comes before this is ../../host/osumium.mjs and window.js.

const about = document.getElementById("program");
const unpacked = (text) => Uint8Array.from(atob(text), (c) => c.charCodeAt(0));
const bytes = unpacked(about.textContent);
// The files that it takes with it: its pictures, and what --with added.
const added = JSON.parse(document.getElementById("files")?.textContent ?? "{}");
const files = inMemory(Object.fromEntries(Object.entries(added).map(([name, text]) => [name, unpacked(text)])));
// What a page wrote would be lost when it is closed.
files.write = files.append = () => {
  throw Object.assign(new Error("a page saves nothing"), { code: "EROFS" });
};
const decoders = [null, new TextDecoder(), new TextDecoder()];
let page = null;
let early = [];
const write = (fd, data) => {
  const text = decoders[fd].decode(data, { stream: true });
  // Mistakes in windows are shown there.
  if (page === null) early.push([text, fd === 2]);
  else if (fd === 1) page.print(text);
};
WebAssembly.compile(bytes).then((module) => {
  const program = open(module, { name: about.dataset.name, write, files });
  page = start({ answer: (events) => program.answer(events), title: about.dataset.name });
  for (const [text, isWrong] of early) page.print(text, isWrong);
  early = [];
  if (program.windows) page.open();
});
