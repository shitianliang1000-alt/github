from urllib.parse import (urlparse, urlsplit, urlunsplit, urlunparse, urljoin, urldefrag, quote, quote_plus, unquote,
                          unquote_plus, urlencode, parse_qs, parse_qsl, unquote_to_bytes)
import html
from html.entities import name2codepoint, codepoint2name, html5

def t(f, *a, **k):
    try:
        return f(*a, **k)
    except Exception as e:
        return type(e).__name__, str(e)

u = urlparse("https://user:pw@www.example.com:8080/a/b;p?q=1&r=%E3%81%82#frag")
print(u, u.hostname, u.port, u.username, u.password, u.geturl(), u._replace(query="", fragment="").geturl())
for x in ("//host/p", "mailto:a@b.c", "HTTP://EX.com/?", "http://[::1]:80/x", "http://[::1", "http://h:x/", "a b", ""):
    print(repr(x), t(urlsplit, x), t(lambda: urlsplit(x).port), t(urldefrag, x))
print([urljoin("http://a/b/c/d;p?q", r) for r in ("g", "./g", "g/", "/g", "//g", "?y", "#s", "..", "../../../g", "", "g;x=1/../y", "http://z/")])
print(urlunsplit(("http", "a", "b", "c=d", "")), urlunparse(("http", "a", "/b", "p", "q", "f")), urlsplit(b"http://a/b"))
print(quote("a b/é&日本"), quote("a/b", safe=""), quote_plus("a b/c+d"), unquote("%E6%97%A5+x%zz"), unquote_plus("a+b%2B"),
      quote("é", encoding="latin-1"), unquote("%ff"), unquote_to_bytes("a%20%ff"), quote(b"\xff"), t(quote, 5))
print(urlencode({"q": "a b", "n": 5, "é": "&="}), urlencode({"a": [1, 2]}, doseq=True), urlencode([("a", 1), ("a", 2)]), t(urlencode, 5))
print(parse_qs("a=1&b=2&a=3&c="), parse_qs("c=", keep_blank_values=True), parse_qsl("a=%20+x;b=1", separator=";"),
      t(parse_qsl, "a", strict_parsing=True), t(parse_qsl, "a=1&b=2", max_num_fields=1))
print(html.escape("<a href='x'>\"&</a>"), html.escape("'\"", quote=False),
      html.unescape("&lt;p&gt; &amp;amp; &eacute;&copy;&#233;&#xe9;&#128; &notit; &not; &nosuch; &hellip &#0; &#; &"))
print(name2codepoint["eacute"], codepoint2name[233], html5["gt;"], len(html5))
