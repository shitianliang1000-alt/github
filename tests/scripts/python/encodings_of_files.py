# CSV files as Excel in Japan, China and Korea saves them.
import csv
import os

rows = [["名前", "金額", "備考"], ["山田 花子", "1,200", "①㈱"], ["佐藤", "980", "カード～"]]
for enc in ("cp932", "shift_jis", "euc-jp", "utf-8-sig", "utf-16"):
    with open("e.csv", "w", encoding=enc, newline="", errors="replace") as f:
        csv.writer(f).writerows(rows)
    print(enc, open("e.csv", "rb").read()[:60])
    with open("e.csv", encoding=enc, newline="") as f:
        print(list(csv.reader(f)), f.encoding, f.errors)
    with open("e.csv", encoding=enc) as f:
        print([line.rstrip("\n") for line in f])
    with open("e.csv", encoding=enc) as f:
        print(repr(f.read(5)), repr(f.readline()), repr(f.read()))
with open("e.csv", "w", encoding="cp932") as f:
    f.write("一行目\n二行目\n")
with open("e.csv", "a", encoding="cp932") as f:
    f.write("三行目\n")
for enc in ("utf-8", "cp932", "ascii", "euc_jp", "gbk"):
    try:
        with open("e.csv", encoding=enc) as f:
            print(enc, f.read().split())
    except UnicodeDecodeError as e:
        print(enc, type(e).__name__, e, "|", e.encoding, e.start, e.end, e.reason, e.object[:4])
def read_any(path):
    for enc in ["utf-8", "cp932", "euc_jp", "latin-1"]:
        try:
            with open(path, encoding=enc) as f:
                return enc, f.read()
        except UnicodeDecodeError:
            continue
print(read_any("e.csv"))
os.remove("e.csv")
for enc, word in (("gbk", "项目"), ("gb18030", "食品😀"), ("cp949", "항목"), ("euc-kr", "식비"), ("big5", "項目"), ("cp1252", "café €"), ("cp1251", "Еда")):
    with open("e.csv", "w", encoding=enc) as f:
        print(word, "12,50", sep=";", file=f)
    with open("e.csv", encoding=enc) as f:
        print(enc, next(csv.DictReader(f, ["what", "price"], delimiter=";")), os.path.getsize("e.csv"))
os.remove("e.csv")
