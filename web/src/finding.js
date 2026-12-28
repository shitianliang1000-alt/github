// What the library has: the answer to `parts` of language/editor.lang, in one
// list, and what of it fits the words that somebody looks for.

// A text as it is compared: ボタン is found by ぼたん, and botón by boton.
const plain = (text) => text.normalize("NFD").replace(/(\p{Script=Latin})\p{M}+/gu, "$1")
  .normalize("NFKC").toLowerCase()
  .replace(/[ァ-ヶ]/g, (letter) => String.fromCharCode(letter.charCodeAt(0) - 0x60));

export function everything(all) {
  return [
    ...all.parts.flatMap((group) => group.items), ...all.looks.items,
    ...all.words.flatMap((group) => group.items).filter(({ id }) => !id.startsWith("part:")
      || id === "part:color" || id === "part:design"),
    ...all.units.items.flatMap((one) => one.items), ...all.colors.items,
  ];
}

// How well something fits: 1 when the words are names of it, 2 when names begin
// with them, 3 when they are inside of names, 4 when they are in its
// explanation, and 0 when one of them is nowhere.
function fit(item, asked) {
  const names = plain([item.name ?? "", item.word, item.find ?? ""].join(" "));
  const first = names.split(/[ _]/);
  return asked.reduce((worst, word) => {
    const now = first.includes(word) ? 1 : first.some((name) => name.startsWith(word)) ? 2
      : names.includes(word) ? 3 : item.about && plain(item.about).includes(word) ? 4 : 0;
    return worst === 0 || now === 0 ? 0 : Math.max(worst, now);
  }, 1);
}

// What fits, each with how well, and the best first.
export function found(all, words) {
  const asked = plain(words).trim().split(/\s+/);
  return everything(all).map((item) => [fit(item, asked), item]).filter(([how]) => how > 0)
    .sort(([a], [b]) => a - b);
}
