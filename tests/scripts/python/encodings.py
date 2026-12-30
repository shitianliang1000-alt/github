# All codes of the encodings that have a table, read and written, and what
# cannot be read or written.
import hashlib

NAMES = [
    "shift_jis", "cp932", "euc_jp", "gb2312", "gbk", "gb18030", "big5", "cp950", "euc_kr",
    "cp949", "cp1250", "cp1251", "cp1252", "cp1253", "cp1254", "cp1255", "cp1256", "cp1257",
    "cp1258", "iso8859_2", "iso8859_3", "iso8859_4", "iso8859_5", "iso8859_6", "iso8859_7",
    "iso8859_8", "iso8859_9", "iso8859_10", "iso8859_11", "iso8859_13", "iso8859_14",
    "iso8859_15", "iso8859_16", "cp437", "cp720", "cp737", "cp775", "cp850", "cp852", "cp855",
    "cp856", "cp857", "cp858", "cp860", "cp861", "cp862", "cp863", "cp865", "cp866", "cp869",
    "cp874", "cp1125", "koi8_r", "koi8_t", "koi8_u", "kz1048", "mac_cyrillic", "mac_greek",
    "mac_iceland", "mac_latin2", "mac_roman", "mac_turkish", "ptcp154", "tis_620",
    "hp_roman8", "palmos"
]
WIDE = {"shift_jis", "cp932", "euc_jp", "gb2312", "gbk", "gb18030", "big5", "cp950", "euc_kr", "cp949"}


def read(data, name):
    try:
        return data.decode(name)
    except UnicodeDecodeError as e:
        return str(e)


def write(text, name):
    try:
        return text.encode(name).hex()
    except UnicodeEncodeError as e:
        return str(e)


def digest(parts):
    return hashlib.md5("|".join(parts).encode("utf-8", "surrogatepass")).hexdigest()


for name in NAMES:
    codes = [bytes([a]) for a in range(256)]
    if name in WIDE:
        codes += [bytes([a, b]) for a in range(128, 256) for b in range(48, 256)]
    chars = [chr(c) for c in range(0x10000) if not 0xd800 <= c < 0xe000]
    print(name, digest([read(x, name) for x in codes]), digest([write(x, name) for x in chars]))
print(digest([read(bytes([0x8f, a, b]), "euc_jp") for a in range(0xa0, 0x100) for b in range(0x9f, 0x100)]))
print(digest([read(bytes([a, b, c, 0x35]), "gb18030") for a in range(0x81, 0x100, 9) for b in range(0x30, 0x3a) for c in range(0x80, 0x100)]))
print(digest([write(chr(c), "gb18030") for c in range(0x10000, 0x110000, 97)]))
print(read(bytes.fromhex("a4d4a4a8a4c7a4b1"), "euc_kr"), write("한똠뷁", "euc-kr"), write("한똠뷁", "cp949"))

SAMPLES = ["日本語①〜～", "カﾅ€é", "中文€𠮷", "한국어똠", "\udc81x", ""]
for name in ("cp932", "euc_jp", "gbk", "gb18030", "big5", "cp949", "windows-1252", "iso8859-15"):
    for way in ("replace", "ignore", "backslashreplace", "xmlcharrefreplace", "surrogateescape"):
        parts = []
        for x in SAMPLES:
            try:
                parts.append(x.encode(name, way).hex())
            except UnicodeEncodeError as e:
                parts.append(str(e))
        print(name, way, parts)
    for data in (b"ab\x81", b"\x81\xff\xffz", b"\x8f\xa1\xe9\n", bytes(range(0xfd, 0x100))):
        print(name, data, [ascii(data.decode(name, way)) for way in ("replace", "ignore", "backslashreplace", "surrogateescape")], ascii(read(data, name)))
for data in (b"\\n\\t\\x41\\101\\u3042\\U0001f600\\\\\\'", b"\\x4", b"\\u12", b"\\U00110000", b"end\\", b"caf\xe9"):
    print(data, ascii(read(data, "unicode_escape")), ascii(read(data, "raw_unicode_escape")))
print("é\n\t\r\\あ😀\x00~".encode("unicode_escape"), "é\nあ😀".encode("raw_unicode_escape"))
try:
    b"abc\x81".decode("cp932")
except UnicodeDecodeError as e:
    print(repr(e), e.__notes__, e.encoding, e.start, e.end, e.reason)
print("가".encode("cp932"))
