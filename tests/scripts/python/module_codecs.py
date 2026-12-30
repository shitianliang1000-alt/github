import codecs
import os

for name in ("utf-8", "UTF8", "utf_8", "latin-1", "ascii", "cp1252", "utf-16", "utf-8-sig", "shift_jis", "utf-32"):
    print(name, codecs.lookup(name).name, codecs.encode("aé" if name not in ("ascii", "shift_jis") else "a", name), codecs.getencoder(name)("abc"))
print(codecs.encode("Hello, World!", "rot13"), codecs.decode("Uryyb", "rot_13"), codecs.encode(b"abc", "hex"), codecs.decode(b"616263", "hex"), codecs.decode("616263", "hex"), codecs.encode(b"hello", "base64"), codecs.decode(b"aGVsbG8=", "base64"))
for f in (lambda: codecs.lookup("nope"), lambda: codecs.encode("a", "nope"), lambda: codecs.decode(b"\xff", "utf-8"), lambda: codecs.decode(b"\xff", "utf-8", "replace"), lambda: codecs.encode("é", "ascii"), lambda: codecs.encode("é", "ascii", "ignore"), lambda: codecs.decode(b"\xff", errors="ignore")):
    try:
        print(f())
    except (LookupError, ValueError) as e:
        print(type(e).__name__, e)
with codecs.open("d1.txt", "w", "utf-8") as f:
    f.write("grüße\nzwei\n")
    f.write("drei")
with codecs.open("d1.txt", encoding="utf-8") as f:
    print(f.read(), f.read())
with codecs.open("d1.txt", "r", "utf-8") as f:
    print([line for line in f], codecs.BOM_UTF8, codecs.BOM_UTF16)
with codecs.open("d1.txt", "a", "latin-1") as f:
    f.write("ü")
print(open("d1.txt", "rb").read())
with open("d1.txt", "wb") as f:
    w = codecs.getwriter("utf-8")(f)
    w.write("äö\n")
    w.writelines(["a\n", "b\n"])
with open("d1.txt", "rb") as f:
    rd = codecs.getreader("utf-8")(f)
    print(repr(rd.readline()), rd.readlines())
os.remove("d1.txt")
d = codecs.getincrementaldecoder("utf-8")()
data = "aé€😀z".encode()
print([d.decode(data[i:i + 1]) for i in range(len(data))], d.decode(b"", True), list(codecs.iterencode(["a", "é"], "utf-8")), list(codecs.iterdecode([b"a", b"b"], "ascii")))
for n in ("cp932", "Shift_JIS", "SJIS", "windows-31j", "euc-jp", "GBK", "gb18030", "big5", "euc-kr", "cp949", "windows-1252",
          "iso-8859-15", "koi8-r", "mac-roman", "unicode_escape", "cp437", "latin1", "us-ascii", "u8"):
    print(n, codecs.lookup(n).name)
