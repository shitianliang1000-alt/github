# Text: makes a text of 200,000 words, then counts them and sorts the counts.
fn make(count) {
  parts = []
  seed = 7
  repeat count {
    seed = (seed * 1103515245 + 12345) mod 2147483648
    push(parts, "w" + seed mod 5003)
  }
  return join(parts, " ")
}

fn frequencies(text) {
  counts = {}
  for word in split(text, " ") {
    counts[word] = get(counts, word, 0) + 1
  }
  return counts
}

text = make(200000)
print(len(text))
counts = frequencies(text)
pairs = []
for word, n in counts {
  push(pairs, [-n, word])
}
sort(pairs)
print(len(pairs), pairs[1], pairs[2], pairs[len(pairs)])
letters = 0
for c in text {
  if c == "1" {
    letters += 1
  }
}
print(letters)
