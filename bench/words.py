def make(count):
    parts = []
    seed = 7
    for _ in range(count):
        seed = (seed * 1103515245 + 12345) % 2147483648
        parts.append("w" + str(seed % 5003))
    return " ".join(parts)

def frequencies(text):
    counts = {}
    for word in text.split(" "):
        counts[word] = counts.get(word, 0) + 1
    return counts

text = make(200000)
print(len(text))
counts = frequencies(text)
pairs = []
for word, n in counts.items():
    pairs.append([-n, word])
pairs.sort()
print(len(pairs), pairs[0], pairs[1], pairs[len(pairs) - 1])
letters = 0
for c in text:
    if c == "1":
        letters += 1
print(letters)
