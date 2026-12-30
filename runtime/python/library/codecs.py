"""Texts and bytes in different encodings."""

import io as _io
from _osumium import real_name as _real_name

BOM_UTF8 = b"\xef\xbb\xbf"
BOM_UTF16_LE = BOM_LE = b"\xff\xfe"
BOM_UTF16_BE = BOM_BE = b"\xfe\xff"
BOM_UTF16 = BOM = BOM_UTF16_LE
BOM_UTF32_LE = b"\xff\xfe\x00\x00"
BOM_UTF32_BE = b"\x00\x00\xfe\xff"
BOM_UTF32 = BOM_UTF32_LE


def _short(name):
    return name.lower().replace("-", "_").replace(" ", "_")


def _rot13(text):
    out = []
    for c in text:
        n = ord(c)
        if 65 <= n <= 90:
            c = chr((n - 52) % 26 + 65)
        elif 97 <= n <= 122:
            c = chr((n - 84) % 26 + 97)
        out.append(c)
    return "".join(out)


def _other(name, encode):
    """What changes texts to texts or bytes to bytes, or None."""
    if name in ("rot13", "rot_13"):
        return _rot13
    if name in ("hex", "hex_codec"):
        import binascii
        return binascii.b2a_hex if encode else binascii.a2b_hex
    if name in ("base64", "base64_codec", "base_64"):
        import base64
        return base64.encodebytes if encode else base64.decodebytes
    return None


def encode(obj, encoding="utf-8", errors="strict"):
    f = _other(_short(encoding), True)
    if f:
        return f(obj)
    if not isinstance(obj, str):
        raise TypeError(f"{_short(encoding)}_encode() argument 1 must be str, "
                        f"not {type(obj).__name__}")
    return obj.encode(encoding, errors)


def decode(obj, encoding="utf-8", errors="strict"):
    f = _other(_short(encoding), False)
    if f:
        return f(obj)
    if isinstance(obj, str):
        raise TypeError("a bytes-like object is required, not 'str'")
    return bytes(obj).decode(encoding, errors)


class CodecInfo(tuple):
    def __new__(cls, encode, decode, streamreader=None, streamwriter=None,
                incrementalencoder=None, incrementaldecoder=None, name=None):
        self = tuple.__new__(cls, (encode, decode, streamreader,
                                   streamwriter))
        self.name = name
        self.encode = encode
        self.decode = decode
        self.streamreader = streamreader
        self.streamwriter = streamwriter
        self.incrementalencoder = incrementalencoder
        self.incrementaldecoder = incrementaldecoder
        return self

    def __repr__(self):
        return f"<codecs.CodecInfo object for encoding {self.name} at " \
            f"{id(self):#x}>"


def lookup(encoding, /):
    name = _short(encoding)
    if not _other(name, True):
        name = _real_name(encoding)

    def one_way(text, errors="strict"):
        return encode(text, encoding, errors), len(text)

    def other_way(data, errors="strict"):
        return decode(data, encoding, errors), len(data)
    return CodecInfo(one_way, other_way, getreader(encoding),
                     getwriter(encoding), None, None, name)


def getencoder(encoding):
    return lookup(encoding).encode


def getdecoder(encoding):
    return lookup(encoding).decode


class _Stream:
    def __init__(self, stream, errors="strict"):
        self.stream = stream
        self.errors = errors

    def __getattr__(self, name):
        return getattr(self.stream, name)

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.stream.close()


def getwriter(encoding):
    class StreamWriter(_Stream):
        def write(self, object):
            self.stream.write(encode(object, encoding, self.errors))

        def writelines(self, list):
            self.write("".join(list))
    return StreamWriter


def getreader(encoding):
    class StreamReader(_Stream):
        _rest = ""

        def read(self, size=-1, chars=-1, firstline=False):
            text = self._rest + decode(self.stream.read(), encoding,
                                       self.errors)
            n = max(size, chars)
            if n < 0:
                n = len(text)
            self._rest = text[n:]
            return text[:n]

        def readline(self, size=None, keepends=True):
            line = decode(self.stream.readline(), encoding, self.errors)
            return line if keepends else line.rstrip("\r\n")

        def readlines(self, sizehint=None, keepends=True):
            return self.read().splitlines(keepends)

        def __iter__(self):
            return self

        def __next__(self):
            line = self.readline()
            if not line:
                raise StopIteration
            return line
    return StreamReader


def open(filename, mode="r", encoding=None, errors="strict", buffering=-1):
    if encoding is None:
        return _io.open(filename, mode, buffering)
    return _io.open(filename, mode.replace("b", ""), buffering, encoding,
                    errors, "")


def iterencode(iterator, encoding, errors="strict", **kwargs):
    for x in iterator:
        yield encode(x, encoding, errors)


def iterdecode(iterator, encoding, errors="strict", **kwargs):
    for x in iterator:
        yield decode(x, encoding, errors)


class IncrementalDecoder:
    """Decodes UTF-8 that comes in pieces."""

    def __init__(self, errors="strict"):
        self.errors = errors
        self._rest = b""

    def decode(self, input, final=False):
        data = self._rest + bytes(input)
        n = len(data)
        if not final:
            # A character that has only begun waits for its end.
            for back in range(1, min(4, n) + 1):
                c = data[n - back]
                if c >= 192:
                    if back < (2 if c < 224 else 3 if c < 240 else 4):
                        n -= back
                    break
                if c < 128:
                    break
        self._rest = data[n:]
        return data[:n].decode("utf-8", self.errors)

    def reset(self):
        self._rest = b""


def getincrementaldecoder(encoding):
    if lookup(encoding).name == "utf-8":
        return IncrementalDecoder
    raise NotImplementedError("Osumium decodes only utf-8 piece by piece yet")
