// Characters that nobody sees in a test, such as those of no width, and marks
// that an editor would put together with the letter before them: ⟨301⟩ stands
// for the character with this number in base 16.

export function characters(text) {
  return text.replace(/⟨([0-9a-f]{2,6})⟩/g, (_, n) => String.fromCodePoint(parseInt(n, 16)));
}

// The same the other way round, for the answers that a test is given.
export function visible(text) {
  return text.replace(/[\p{Cf}\p{Zl}\p{Zp}\u{115f}\u{1160}\u{3164}\u{ffa0}]/gu,
    (c) => `⟨${c.codePointAt(0).toString(16)}⟩`);
}
