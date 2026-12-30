// The words of the page, in the language of the person who reads it.

import TEXT from "../text.json" with { type: "json" };

export const LANGUAGES = ["en", "ja", "zh", "ko", "es", "fr", "pt"];

// What the page remembers. A browser can forbid that.
export const memory = {
  get(key) {
    try {
      return localStorage.getItem(`osumium.${key}`);
    } catch {
      return null;
    }
  },
  set(key, value) {
    try {
      localStorage.setItem(`osumium.${key}`, value);
    } catch {
      // Then the next visit begins anew.
    }
  },
};

// The language that was chosen here before, or else the first one of the
// browser's that the page speaks.
function firstLanguage() {
  const wanted = [memory.get("ui"), ...navigator.languages ?? [navigator.language ?? ""]];
  return wanted.map((l) => String(l).toLowerCase().split("-")[0])
    .find((l) => LANGUAGES.includes(l)) ?? "en";
}

let reader = firstLanguage();
export const readerNow = () => reader;
export function read(language) {
  reader = language;
  memory.set("ui", language);
}

export const say = (key, value = "") => {
  const words = TEXT[key];
  if (!words) throw new Error(`no words for ${key}`);
  return (words[reader] ?? words.en).replaceAll("{0}", () => value);
};
