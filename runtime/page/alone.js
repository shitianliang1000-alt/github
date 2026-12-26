// Runs a program that is in the page itself, as `lang build app.lang app.html`
// makes it. What comes before this is ../../host/lang.mjs and window.js.

const about = document.getElementById("program");
const bytes = Uint8Array.from(atob(about.textContent), (c) => c.charCodeAt(0));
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
  const program = open(module, { name: about.dataset.name, write });
  page = start({ answer: (events) => program.answer(events), title: about.dataset.name });
  for (const [text, isWrong] of early) page.print(text, isWrong);
  early = [];
  if (program.windows) page.open();
});
