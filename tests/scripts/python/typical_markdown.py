#!/usr/bin/env python3
"""A tiny Markdown to HTML converter."""
import html
import re

INLINE = [
    (re.compile(r"\*\*(.+?)\*\*"), r"<strong>\1</strong>"),
    (re.compile(r"\*(.+?)\*"), r"<em>\1</em>"),
    (re.compile(r"`([^`]+)`"), r"<code>\1</code>"),
    (re.compile(r"!\[([^\]]*)\]\(([^)]+)\)"), r'<img src="\2" alt="\1">'),
    (re.compile(r"\[([^\]]+)\]\(([^)]+)\)"), r'<a href="\2">\1</a>'),
]


def inline(text):
    text = html.escape(text, quote=False)
    for pattern, replacement in INLINE:
        text = pattern.sub(replacement, text)
    return text


def slugify(text):
    return re.sub(r"[^\w-]+", "-", text.lower()).strip("-")


def convert(markdown):
    out, paragraph, list_type, in_code = [], [], None, False

    def flush():
        nonlocal paragraph
        if paragraph:
            out.append("<p>" + inline(" ".join(paragraph)) + "</p>")
            paragraph = []

    def close_list():
        nonlocal list_type
        if list_type:
            out.append(f"</{list_type}>")
            list_type = None

    for line in markdown.splitlines():
        if line.startswith("```"):
            flush()
            close_list()
            out.append("</code></pre>" if in_code else f'<pre><code class="{line[3:].strip() or "text"}">')
            in_code = not in_code
        elif in_code:
            out.append(html.escape(line))
        elif m := re.match(r"^(#{1,6})\s+(.*)", line):
            flush()
            close_list()
            level = len(m[1])
            out.append(f'<h{level} id="{slugify(m[2])}">{inline(m[2])}</h{level}>')
        elif m := re.match(r"^\s*(?:([-*])|(\d+)\.)\s+(.*)", line):
            flush()
            wanted = "ul" if m.group(1) else "ol"
            if list_type != wanted:
                close_list()
                out.append(f"<{wanted}>")
                list_type = wanted
            out.append(f"  <li>{inline(m.group(3))}</li>")
        elif not line.strip():
            flush()
            close_list()
        else:
            paragraph.append(line.strip())
    flush()
    close_list()
    return "\n".join(out)


print(convert("""# Hello *World* & Co.

This is **bold**, *italic* and `code <b>`.
Second line with a [link](https://example.com/?a=1&b=2).

- first
- second ![pic](a.png)
1. one
2. two

```python
if a < b and c > d:
    print("x")
```
## Größe über alles!
The end"""))
