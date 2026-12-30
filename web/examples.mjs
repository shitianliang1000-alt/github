// The programs of examples/ that the playground offers.
//   title  its key in text.json
//   for    the languages of the readers who see it; all when there are none
//   files  what it needs, from the folder of the program

const OTHERS = ["en", "zh", "ko", "es", "fr", "pt"];

export const EXAMPLES = [
  { name: "windows/share_ja.os", title: "w.share", for: ["ja"] },
  { name: "windows/split_bill.os", title: "w.share", for: ["en"] },
  ...["zh", "ko", "es", "fr", "pt"].map((language) => (
    { name: `windows/split_bill_${language}.os`, title: "w.share", for: [language] })),
  { name: "windows/pancakes_ja.os", title: "w.pancakes", for: ["ja"], files: ["photos/pancakes.svg"] },
  { name: "windows/pancakes.os", title: "w.pancakes", for: OTHERS, files: ["photos/pancakes.svg"] },
  { name: "windows/calculator_ja.os", title: "w.calculator", for: ["ja"] },
  { name: "windows/calculator.os", title: "w.calculator", for: OTHERS },
  { name: "windows/power_ja.os", title: "w.power", for: ["ja"] },
  { name: "windows/budget_ja.os", title: "w.budget", for: ["ja"], files: ["data/家計簿.csv"] },
  { name: "windows/budget.os", title: "w.budget", for: OTHERS, files: ["data/spending.csv"] },
  { name: "windows/todo_ja.os", title: "w.todo", for: ["ja"] },
].map((example) => ({ group: "g.windows", ...example })).concat([
  { name: "hello.os", title: "ex.first", for: ["en"] },
  ...["ja", "zh", "ko", "es", "fr", "pt"].map((language) => (
    { name: `hello_${language}.os`, title: "ex.first", for: [language] })),
  { name: "natural_ja.os", title: "ex.natural", for: ["ja"] },
  { name: "everyday_ja.os", title: "ex.everyday", for: ["ja"] },
  { name: "exact_ja.os", title: "ex.exact", for: ["ja"] },
  { name: "power_ja.os", title: "ex.bill", for: ["ja"] },
  { name: "electricity.os", title: "ex.power" },
  { name: "share_ja.os", title: "ex.share", for: ["ja"] },
  { name: "split_bill.os", title: "ex.split", for: OTHERS },
  { name: "train_fare.os", title: "ex.fare" },
  { name: "recipe.os", title: "ex.recipe" },
  { name: "viaje.os", title: "ex.trip" },
  { name: "budget.os", title: "ex.budget", files: ["data/家計簿.csv"] },
  { name: "passed_ja.os", title: "ex.passed", for: ["ja"] },
  { name: "library.os", title: "ex.library" },
].map((example) => ({ group: "g.text", ...example })));

// The one that a new visitor sees.
export const FIRST = {
  en: "windows/split_bill.os", ja: "windows/share_ja.os",
  ...Object.fromEntries(["zh", "ko", "es", "fr", "pt"]
    .map((language) => [language, `windows/split_bill_${language}.os`])),
};
