# Random patterns in random texts: checksums of what re finds.
import re

seed = 11
def add(total, out):
    for x in out:
        for c in x:
            total = (total * 31 + ord(c)) % 4294967296
    return total
def rnd(n):
    global seed
    seed = (seed * 1103515245 + 12345) % 2147483648
    return (seed >> 8) % n
def pick(x): return x[rnd(len(x))]
TEXTS = ["", "a", "b", "ab", "ba", "aab", "abab", "aabb ab", "ab\nab\n", "Ab aB", "a-b_c", "aaaa", "bbbaaa", "cab12 b", "éÉa ßſsS", "kKK a", "a b\tc", "\n", "ab12\n", "xaybz"]
def atom(d):
    k = rnd(24 if d > 0 else 14)
    if k < 5: return pick("abcAB1 ")
    if k == 5: return "."
    if k == 6: return pick(["[ab]", "[^a]", "[a-c]", "[^\\s]", "[\\w-]", "[A-Z1]", "[é-ÿ]", "[^é]", "[\\W]", "[^\\Wa]"])
    if k == 7: return pick(["\\w", "\\d", "\\s", "\\W", "\\D", "\\S"])
    if k == 8: return pick(["\\b", "\\B", "^", "$", "\\A", "\\Z"])
    if k == 9: return pick(["\\1", "\\2"])
    if k < 14: return pick("ab")
    if k < 18: return "(" + alt(d - 1) + ")"
    if k == 18: return "(?:" + alt(d - 1) + ")"
    if k == 19: return pick(["(?=", "(?!", "(?=", "(?!", "(?<=", "(?<!"]) + alt(d - 1) + ")"
    if k == 20: return "(?>" + alt(d - 1) + ")"
    if k == 21: return "(?(1)" + seq(d - 1) + "|" + seq(d - 1) + ")"
    if k == 22: return "(?" + pick(["i", "s", "m", "a", "-i", "x"]) + ":" + alt(d - 1) + ")"
    return "(" + alt(d - 1) + ")"
def rep(d):
    a = atom(d)
    k = rnd(12)
    if k < 6: return a
    return a + pick(["*", "+", "?", "{2}", "{1,2}", "{0,2}", "{1,}"]) + pick(["", "", "", "?", "?", "+"])
def seq(d): return "".join([rep(d) for i in range(rnd(4))])
def alt(d): return "|".join([seq(d) for i in range(1 if rnd(3) else 1 + rnd(3))])

total = 0
for i in range(3000):
    if i % 100 == 0 and i:
        print(i, total)
        total = 0
    p = alt(3)
    f = pick([0, 0, 0, re.I, re.M, re.S, re.I | re.A, re.M | re.S])
    out = [repr(p), str(int(f))]
    try:
        c = re.compile(p, f)
    except re.error as e:
        out.append(str(e))
        total = add(total, out)
        continue
    for x in range(4):
        s = pick(TEXTS)
        m = c.search(s)
        out.append(repr(m and (m.span(), m.groups(), m.lastindex)))
        m = c.fullmatch(s)
        out.append(repr(m and (m.span(), m.groups())))
        out.append(repr(c.findall(s)))
        out.append(repr(c.sub("-", s)))
        out.append(repr(c.split(s)))
    total = add(total, out)
print(total)
