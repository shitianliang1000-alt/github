// The programs of examples/ that the playground offers.
//   title  its key in text.json
//   for    the languages of the readers who see it; all when there are none
//   files  what it needs, from the folder of the program

const OTHERS = ["en", "zh", "ko", "es", "fr", "pt"];

export const EXAMPLES = [
  { name: "windows/share_ja.lang", title: "w.share", for: ["ja"] },
  { name: "windows/split_bill.lang", title: "w.share", for: ["en"] },
  ...["zh", "ko", "es", "fr", "pt"].map((language) => (
    { name: `windows/split_bill_${language}.lang`, title: "w.share", for: [language] })),
  { name: "windows/pancakes_ja.lang", title: "w.pancakes", for: ["ja"], files: ["photos/pancakes.svg"] },
  { name: "windows/pancakes.lang", title: "w.pancakes", for: OTHERS, files: ["photos/pancakes.svg"] },
  { name: "windows/calculator_ja.lang", title: "w.calculator", for: ["ja"] },
  { name: "windows/calculator.lang", title: "w.calculator", for: OTHERS },
  { name: "windows/power_ja.lang", title: "w.power", for: ["ja"] },
  { name: "windows/budget_ja.lang", title: "w.budget", for: ["ja"], files: ["data/家計簿.csv"] },
  { name: "windows/budget.lang", title: "w.budget", for: OTHERS, files: ["data/spending.csv"] },
  { name: "windows/todo_ja.lang", title: "w.todo", for: ["ja"] },
].map((example) => ({ group: "g.windows", ...example })).concat([
  { name: "hello.lang", title: "ex.first", for: ["en"] },
  ...["ja", "zh", "ko", "es", "fr", "pt"].map((language) => (
    { name: `hello_${language}.lang`, title: "ex.first", for: [language] })),
  { name: "natural_ja.lang", title: "ex.natural", for: ["ja"] },
  { name: "everyday_ja.lang", title: "ex.everyday", for: ["ja"] },
  { name: "exact_ja.lang", title: "ex.exact", for: ["ja"] },
  { name: "power_ja.lang", title: "ex.bill", for: ["ja"] },
  { name: "electricity.lang", title: "ex.power" },
  { name: "share_ja.lang", title: "ex.share", for: ["ja"] },
  { name: "split_bill.lang", title: "ex.split", for: OTHERS },
  { name: "train_fare.lang", title: "ex.fare" },
  { name: "recipe.lang", title: "ex.recipe" },
  { name: "viaje.lang", title: "ex.trip" },
  { name: "budget.lang", title: "ex.budget", files: ["data/家計簿.csv"] },
  { name: "passed_ja.lang", title: "ex.passed", for: ["ja"] },
  { name: "library.lang", title: "ex.library" },
].map((example) => ({ group: "g.text", ...example })));

// The one that a new visitor sees.
export const FIRST = {
  en: "windows/split_bill.lang", ja: "windows/share_ja.lang",
  ...Object.fromEntries(["zh", "ko", "es", "fr", "pt"]
    .map((language) => [language, `windows/split_bill_${language}.lang`])),
};
