import unicodedata as u

for c in "Aaé½²٣四あア가한ﬁＡ①㌔ \u0301\u200b\U0001f600€\ue000":
    print(ascii(c), u.category(c), u.east_asian_width(c), u.combining(c), u.bidirectional(c), u.mirrored(c), repr(u.decomposition(c)),
          u.numeric(c, None), u.digit(c, None), u.decimal(c, None))
for s in ["Crème Brûlée à São", "ｱｲｳガﾊﾟＡＢＣ１２３㌔①ﬁ", "각힣가", "\u1e69\u0323\u0307s", "\u212b\u2126\u0958", "a\u0327\u0301\u0300", "plain"]:
    print([ascii(u.normalize(f, s)) for f in ("NFC", "NFD", "NFKC", "NFKD")], [u.is_normalized(f, s) for f in ("NFC", "NFD", "NFKC", "NFKD")])
print("".join(c for c in u.normalize("NFD", "Crème Brûlée à São Þ") if u.category(c) != "Mn"), u.unidata_version)
print(sum(2 if u.east_asian_width(c) in "FWA" else 1 for c in "表 table ﾃｰﾌﾞﾙ"))
acc = 0
for i in range(0, 0x32000):
    c = chr(i)
    for x in (u.category(c), u.east_asian_width(c), u.combining(c), u.bidirectional(c), u.decomposition(c), u.numeric(c, None)):
        for ch in str(x):
            acc = (acc * 31 + ord(ch)) % 1000000007
print(acc)
for f in ("NFC", "NFD", "NFKC", "NFKD"):
    acc = 0
    for i in range(0xa0, 0xd800):
        for ch in u.normalize(f, chr(i)):
            acc = (acc * 31 + ord(ch)) % 1000000007
    print(f, acc)
for bad in (lambda: u.category("ab"), lambda: u.category(5), lambda: u.numeric("a"), lambda: u.digit("½"), lambda: u.normalize("X", "é")):
    try:
        bad()
    except (TypeError, ValueError) as e:
        print(type(e).__name__, e)
