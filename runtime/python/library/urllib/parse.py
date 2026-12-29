"""Takes addresses of the web apart and puts them together."""

__all__ = ["urlparse", "urlunparse", "urljoin", "urldefrag", "urlsplit",
           "urlunsplit", "urlencode", "parse_qs", "parse_qsl", "quote",
           "quote_plus", "quote_from_bytes", "unquote", "unquote_plus",
           "unquote_to_bytes", "DefragResult", "ParseResult", "SplitResult",
           "DefragResultBytes", "ParseResultBytes", "SplitResultBytes"]

uses_relative = ["", "ftp", "http", "gopher", "nntp", "imap", "wais", "file",
                 "https", "shttp", "mms", "prospero", "rtsp", "rtsps",
                 "rtspu", "sftp", "svn", "svn+ssh", "ws", "wss"]
uses_netloc = ["", "ftp", "http", "gopher", "nntp", "telnet", "imap", "wais",
               "file", "mms", "https", "shttp", "snews", "prospero", "rtsp",
               "rtsps", "rtspu", "rsync", "svn", "svn+ssh", "sftp", "nfs",
               "git", "git+ssh", "ws", "wss", "itms-services"]
uses_params = ["", "ftp", "hdl", "prospero", "http", "imap", "https",
               "shttp", "rtsp", "rtsps", "rtspu", "sip", "sips", "mms",
               "sftp", "tel"]
scheme_chars = ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
                "0123456789+-.")
MAX_CACHE_SIZE = 20


def clear_cache():
    pass


# ---------------------------------------------------------------- texts and bytes

def _as_text(*args):
    """All of them as texts, and the function that makes a result what was
    given: texts or bytes."""
    is_text = isinstance(args[0], str)
    for x in args[1:]:
        if x and isinstance(x, str) != is_text:
            raise TypeError("Cannot mix str and non-str arguments")
    if is_text:
        return args + (_same,)
    return tuple([x.decode("ascii", "strict") if x else "" for x in args]) + \
        (_encoded,)


def _same(x):
    return x


def _encoded(x):
    if isinstance(x, str):
        return x.encode("ascii", "strict")
    return x.encode("ascii", "strict")


# ---------------------------------------------------------------- the parts

class _Parts(tuple):
    _fields = ()

    def __new__(cls, *args, **named):
        names = cls._fields
        if len(args) + len(named) != len(names) or named:
            values = dict(zip(names, args))
            for name in named:
                if name not in names or name in values:
                    raise TypeError(f"{cls.__name__}.__new__() got an "
                                    f"unexpected keyword argument '{name}'")
                values[name] = named[name]
            missing = [repr(x) for x in names if x not in values]
            if len(args) > len(names):
                raise TypeError(f"{cls.__name__}.__new__() takes "
                                f"{len(names) + 1} positional arguments but "
                                f"{len(args) + 1} were given")
            if missing:
                last = missing[-1]
                if len(missing) > 1:
                    last = ", ".join(missing[:-1]) + \
                        ("," if len(missing) > 2 else "") + " and " + last
                raise TypeError(f"{cls.__name__}.__new__() missing "
                                f"{len(missing)} required positional "
                                f"argument{'s' if len(missing) > 1 else ''}: "
                                + last)
            args = [values[x] for x in names]
        return tuple.__new__(cls, args)

    @classmethod
    def _make(cls, iterable):
        return cls(*iterable)

    def _replace(self, /, **named):
        values = [named.pop(name, value)
                  for name, value in zip(self._fields, self)]
        if named:
            raise TypeError("Got unexpected field names: " +
                            repr(list(named)))
        return type(self)(*values)

    def _asdict(self):
        return dict(zip(self._fields, self))

    def __getnewargs__(self):
        return tuple(self)

    def __repr__(self):
        return type(self).__name__ + "(" + ", ".join(
            [a + "=" + repr(b) for a, b in zip(self._fields, self)]) + ")"


class _Place:
    """What is in the part with the name of the computer."""

    def _user(self):
        place = self.netloc
        at = "@" if isinstance(place, str) else b"@"
        colon = ":" if isinstance(place, str) else b":"
        user, found, host = place.rpartition(at)
        if not found:
            return None, None
        name, found, password = user.partition(colon)
        return name, password if found else None

    def _host(self):
        place = self.netloc
        if isinstance(place, str):
            at, colon, left, right = "@", ":", "[", "]"
        else:
            at, colon, left, right = b"@", b":", b"[", b"]"
        host = place.rpartition(at)[2]
        before, bracket, rest = host.partition(left)
        if bracket:
            name, bracket, port = rest.partition(right)
            port = port.partition(colon)[2]
        else:
            name, colon, port = host.partition(colon)
        return name, port or None

    @property
    def username(self):
        return self._user()[0]

    @property
    def password(self):
        return self._user()[1]

    @property
    def hostname(self):
        name = self._host()[0]
        if not name:
            return None
        # What is behind a % is the name of a network, not of a computer.
        percent = "%" if isinstance(name, str) else b"%"
        name, sign, zone = name.partition(percent)
        return name.lower() + sign + zone

    @property
    def port(self):
        port = self._host()[1]
        if port is None:
            return None
        if not (port.isdigit() and port.isascii()):
            if isinstance(port, bytes):
                port = port.decode("ascii")
            raise ValueError("Port could not be cast to integer value as " +
                             repr(port))
        port = int(port)
        if not 0 <= port <= 65535:
            raise ValueError("Port out of range 0-65535")
        return port


def _field(i):
    return property(lambda self: tuple.__getitem__(self, i))


class DefragResult(_Parts):
    _fields = "url", "fragment"
    url = _field(0)
    fragment = _field(1)

    def geturl(self):
        if self.fragment:
            return self.url + "#" + self.fragment
        return self.url

    def encode(self, encoding="ascii", errors="strict"):
        return DefragResultBytes(*[x.encode(encoding, errors) for x in self])


class SplitResult(_Parts, _Place):
    _fields = "scheme", "netloc", "path", "query", "fragment"
    scheme = _field(0)
    netloc = _field(1)
    path = _field(2)
    query = _field(3)
    fragment = _field(4)

    def geturl(self):
        return urlunsplit(self)

    def encode(self, encoding="ascii", errors="strict"):
        return SplitResultBytes(*[x.encode(encoding, errors) for x in self])


class ParseResult(_Parts, _Place):
    _fields = "scheme", "netloc", "path", "params", "query", "fragment"
    scheme = _field(0)
    netloc = _field(1)
    path = _field(2)
    params = _field(3)
    query = _field(4)
    fragment = _field(5)

    def geturl(self):
        return urlunparse(self)

    def encode(self, encoding="ascii", errors="strict"):
        return ParseResultBytes(*[x.encode(encoding, errors) for x in self])


class DefragResultBytes(_Parts):
    _fields = DefragResult._fields
    url = _field(0)
    fragment = _field(1)

    def geturl(self):
        if self.fragment:
            return self.url + b"#" + self.fragment
        return self.url

    def decode(self, encoding="ascii", errors="strict"):
        return DefragResult(*[x.decode(encoding, errors) for x in self])


class SplitResultBytes(_Parts, _Place):
    _fields = SplitResult._fields
    scheme = _field(0)
    netloc = _field(1)
    path = _field(2)
    query = _field(3)
    fragment = _field(4)

    def geturl(self):
        return urlunsplit(self)

    def decode(self, encoding="ascii", errors="strict"):
        return SplitResult(*[x.decode(encoding, errors) for x in self])


class ParseResultBytes(_Parts, _Place):
    _fields = ParseResult._fields
    scheme = _field(0)
    netloc = _field(1)
    path = _field(2)
    params = _field(3)
    query = _field(4)
    fragment = _field(5)

    def geturl(self):
        return urlunparse(self)

    def decode(self, encoding="ascii", errors="strict"):
        return ParseResult(*[x.decode(encoding, errors) for x in self])


# ---------------------------------------------------------------- taking apart

def urlparse(url, scheme="", allow_fragments=True):
    url, scheme, as_given = _as_text(url, scheme)
    scheme, place, path, query, fragment = _split(url, scheme,
                                                  allow_fragments)
    params = ""
    if scheme in uses_params and ";" in path:
        path, params = _params(path)
    return as_given(ParseResult(scheme, place, path, params, query, fragment))


def _params(path):
    """What stands behind the ; in the last piece."""
    if "/" in path:
        i = path.find(";", path.rfind("/"))
        if i < 0:
            return path, ""
    else:
        i = path.find(";")
    return path[:i], path[i + 1:]


def urlsplit(url, scheme="", allow_fragments=True):
    url, scheme, as_given = _as_text(url, scheme)
    return as_given(SplitResult(*_split(url, scheme, allow_fragments)))


def _split(url, scheme, allow_fragments):
    # Browsers take these away too.
    i = 0
    while i < len(url) and url[i] <= " ":
        i += 1
    url = url[i:]
    scheme = scheme.strip("".join([chr(x) for x in range(33)]))
    for c in "\t\r\n":
        url = url.replace(c, "")
        scheme = scheme.replace(c, "")
    place = query = fragment = ""
    i = url.find(":")
    if i > 0 and url[0].isascii() and url[0].isalpha():
        for c in url[:i]:
            if c not in scheme_chars:
                break
        else:
            scheme = url[:i].lower()
            url = url[i + 1:]
    if url[:2] == "//":
        end = len(url)
        for c in "/?#":
            i = url.find(c, 2)
            if 0 <= i < end:
                end = i
        place = url[2:end]
        url = url[end:]
        if ("[" in place) != ("]" in place):
            raise ValueError("Invalid IPv6 URL")
        if "[" in place:
            _check_host(place)
    if allow_fragments and "#" in url:
        url, sign, fragment = url.partition("#")
    if "?" in url:
        url, sign, query = url.partition("?")
    if place and not place.isascii():
        _check_place(place)
    return scheme, place, url, query, fragment


def _check_host(place):
    """An address in brackets: [::1]."""
    host = place.rpartition("@")[2]
    before, sign, rest = host.partition("[")
    inside, sign, after = rest.partition("]")
    if before or after and after[0] != ":":
        raise ValueError("Invalid IPv6 URL")
    if inside[:1] == "v":
        number, sign, address = inside[1:].partition(".")
        if not sign or not address or not number or \
                [x for x in number if x not in "0123456789abcdefABCDEF"]:
            raise ValueError("IPvFuture address is invalid")
        return
    name = inside.partition("%")[0]
    if ":" not in name:
        kind = "IPv4" if name.count(".") == 3 and \
            name.replace(".", "").isdecimal() else None
        if kind:
            raise ValueError("An IPv4 address cannot be in brackets")
        raise ValueError(repr(inside) + " does not appear to be an IPv4 or "
                         "IPv6 address")
    if not _is_address(name):
        raise ValueError(repr(inside) + " does not appear to be an IPv4 or "
                         "IPv6 address")


def _is_address(name):
    parts = name.split(":")
    if "." in parts[-1]:
        last = parts.pop().split(".")
        if len(last) != 4 or [x for x in last if not x.isdecimal() or
                              int(x) > 255]:
            return False
        parts += ["0", "0"]
    if name.count("::") > 1 or ":::" in name:
        return False
    if "::" in name:
        if len(parts) > 9:
            return False
    elif len(parts) != 8:
        return False
    if name[0] == ":" and name[:2] != "::" or \
            name[-1] == ":" and name[-2:] != "::":
        return False
    for x in parts:
        if len(x) > 4 or [c for c in x
                          if c not in "0123456789abcdefABCDEF"]:
            return False
    return True


def _check_place(place):
    """Signs that mean something in an address once they are written in the
    usual way."""
    for c in place:
        if c in "\u2100\u2101\u2105\u2106\u2048\u2049\uff0f\uff1f\uff03" \
                "\uff20\uff1a\u2047\ufe13\ufe16\ufe55\ufe56\ufe5f\ufe6b":
            raise ValueError("netloc '" + place + "' contains invalid "
                             "characters under NFKC normalization")


# ---------------------------------------------------------------- putting together

def urlunparse(components):
    scheme, place, url, params, query, fragment, as_given = \
        _as_text(*components)
    if params:
        url = url + ";" + params
    return as_given(_join(scheme, place, url, query, fragment))


def urlunsplit(components):
    scheme, place, url, query, fragment, as_given = _as_text(*components)
    return as_given(_join(scheme, place, url, query, fragment))


def _join(scheme, place, url, query, fragment):
    if place:
        if url and url[:1] != "/":
            url = "/" + url
        url = "//" + place + url
    elif url[:2] == "//":
        url = "//" + url
    elif scheme and scheme in uses_netloc and (not url or url[:1] == "/"):
        url = "//" + url
    if scheme:
        url = scheme + ":" + url
    if query:
        url = url + "?" + query
    if fragment:
        url = url + "#" + fragment
    return url


def urljoin(base, url, allow_fragments=True):
    """The address that `url` means on the page `base`."""
    if not base:
        return url
    if not url:
        return base
    base, url, as_given = _as_text(base, url)
    first, first_place, first_path, first_params, first_query, _ = \
        urlparse(base, "", allow_fragments)
    scheme, place, path, params, query, fragment = \
        urlparse(url, first, allow_fragments)
    if scheme != first or scheme not in uses_relative:
        return as_given(url)
    if scheme in uses_netloc:
        if place:
            return as_given(urlunparse((scheme, place, path, params, query,
                                        fragment)))
        place = first_place
    if not path and not params:
        path = first_path
        params = first_params
        if not query:
            query = first_query
        return as_given(urlunparse((scheme, place, path, params, query,
                                    fragment)))
    before = first_path.split("/")
    if before[-1] != "":
        # The last piece is the page itself.
        del before[-1]
    if path[:1] == "/":
        pieces = path.split("/")
    else:
        pieces = before + path.split("/")
        pieces[1:-1] = [x for x in pieces[1:-1] if x]
    result = []
    for x in pieces:
        if x == "..":
            if result:
                result.pop()
        elif x != ".":
            result.append(x)
    if pieces[-1] in (".", ".."):
        result.append("")
    return as_given(urlunparse((scheme, place, "/".join(result) or "/",
                                params, query, fragment)))


def urldefrag(url):
    url, as_given = _as_text(url)
    fragment = ""
    if "#" in url:
        s, n, p, a, q, fragment = urlparse(url)
        url = urlunparse((s, n, p, a, q, ""))
    return as_given(DefragResult(url, fragment))


# ---------------------------------------------------------------- %41

_SAFE = (b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
         b"0123456789_.-~")


def quote(string, safe="/", encoding=None, errors=None):
    if isinstance(string, str):
        if not string:
            return string
        string = string.encode(encoding or "utf-8", errors or "strict")
    else:
        if encoding is not None:
            raise TypeError("quote() doesn't support 'encoding' for bytes")
        if errors is not None:
            raise TypeError("quote() doesn't support 'errors' for bytes")
    return quote_from_bytes(string, safe)


def quote_plus(string, safe="", encoding=None, errors=None):
    space = " " if isinstance(string, str) else b" "
    if space not in string:
        return quote(string, safe, encoding, errors)
    text = quote(string, safe + (" " if isinstance(safe, str) else b" "),
                 encoding, errors)
    return text.replace(" ", "+")


def quote_from_bytes(bs, safe="/"):
    if not isinstance(bs, (bytes, bytearray)):
        raise TypeError("quote_from_bytes() expected bytes")
    if not bs:
        return ""
    if isinstance(safe, str):
        safe = safe.encode("ascii", "ignore")
    else:
        safe = bytes([c for c in safe if c < 128])
    allowed = _SAFE + safe
    if not bs.rstrip(allowed):
        return bs.decode()
    return "".join([chr(c) if c in allowed else "%{:02X}".format(c)
                    for c in bs])


def unquote_to_bytes(string):
    if not string:
        string.split
        return b""
    if isinstance(string, str):
        string = string.encode("utf-8")
    parts = string.split(b"%")
    if len(parts) == 1:
        return bytes(string)
    result = [parts[0]]
    for x in parts[1:]:
        number = _two(x)
        if number < 0:
            result.append(b"%" + x)
        else:
            result.append(bytes((number,)) + x[2:])
    return b"".join(result)


def _two(x):
    """The number that two digits mean, or -1."""
    if len(x) < 2:
        return -1
    number = 0
    for c in x[:2]:
        digit = b"0123456789abcdef".find(bytes((c,)).lower())
        if digit < 0:
            return -1
        number = number * 16 + digit
    return number


def unquote(string, encoding="utf-8", errors="replace"):
    if isinstance(string, bytes):
        return unquote_to_bytes(string).decode(encoding or "utf-8",
                                               errors or "replace")
    if "%" not in string:
        string.split
        return string
    encoding = encoding or "utf-8"
    errors = errors or "replace"
    result = []
    start = 0
    n = len(string)
    while start < n:
        # Pieces that are ASCII can hold letters written with %.
        i = start
        while i < n and string[i].isascii():
            i += 1
        if i > start:
            result.append(unquote_to_bytes(string[start:i])
                          .decode(encoding, errors))
        start = i
        while i < n and not string[i].isascii():
            i += 1
        result.append(string[start:i])
        start = i
    return "".join(result)


def unquote_plus(string, encoding="utf-8", errors="replace"):
    return unquote(string.replace("+", " "), encoding, errors)


# ---------------------------------------------------------------- a=1&b=2

def urlencode(query, doseq=False, safe="", encoding=None, errors=None,
              quote_via=quote_plus):
    if hasattr(query, "items"):
        query = query.items()
    else:
        try:
            if len(query) and not isinstance(query[0], tuple):
                raise TypeError
        except TypeError as e:
            raise TypeError("not a valid non-string sequence or mapping "
                            "object") from e

    def one(x):
        if isinstance(x, bytes):
            return quote_via(x, safe)
        return quote_via(str(x), safe, encoding, errors)

    parts = []
    for key, value in query:
        key = one(key)
        if doseq and not isinstance(value, (str, bytes)):
            try:
                len(value)
            except TypeError:
                pass
            else:
                for x in value:
                    parts.append(key + "=" + one(x))
                continue
        parts.append(key + "=" + one(value))
    return "&".join(parts)


def parse_qs(qs, keep_blank_values=False, strict_parsing=False,
             encoding="utf-8", errors="replace", max_num_fields=None,
             separator="&"):
    found = {}
    for name, value in parse_qsl(qs, keep_blank_values, strict_parsing,
                                 encoding=encoding, errors=errors,
                                 max_num_fields=max_num_fields,
                                 separator=separator):
        if name in found:
            found[name].append(value)
        else:
            found[name] = [value]
    return found


def parse_qsl(qs, keep_blank_values=False, strict_parsing=False,
              encoding="utf-8", errors="replace", max_num_fields=None,
              separator="&"):
    if not separator or not isinstance(separator, (str, bytes)):
        raise ValueError("Separator must be of type string or bytes.")
    if isinstance(qs, str):
        if not isinstance(separator, str):
            separator = str(separator, "ascii")
        is_sign, empty = "=", ""
    else:
        if not qs:
            return []
        qs = bytes(memoryview(qs)) if not isinstance(qs, (bytes, bytearray)) \
            else bytes(qs)
        if isinstance(separator, str):
            separator = separator.encode("ascii")
        is_sign, empty = b"=", b""
    if not qs:
        return []
    if max_num_fields is not None:
        if max_num_fields < 1 + qs.count(separator):
            raise ValueError("Max number of fields exceeded")

    def one(x):
        if isinstance(x, str):
            return unquote(x.replace("+", " "), encoding, errors)
        return unquote_to_bytes(x.replace(b"+", b" "))

    result = []
    for part in qs.split(separator):
        if not part and not strict_parsing:
            continue
        name, sign, value = part.partition(is_sign)
        if not sign and strict_parsing:
            raise ValueError("bad query field: " + repr(part))
        if value or keep_blank_values:
            result.append((one(name), one(value)))
    return result
