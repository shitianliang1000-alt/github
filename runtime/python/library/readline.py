"""The history of what was typed. The keys themselves are those of the
terminal: Osumium does not edit lines yet."""

_lines = []
_most = -1
_completer = None
_delimiters = " \t\n\"\\'`@$><=;|&{("


def parse_and_bind(string, /):
    pass


def read_init_file(filename=None, /):
    pass


def get_line_buffer():
    return ""


def insert_text(string, /):
    pass


def redisplay():
    pass


def _place(filename):
    import os
    return os.path.expanduser("~/.history") if filename is None else filename


def read_history_file(filename=None, /):
    with open(_place(filename), encoding="utf-8") as f:
        _lines.extend(f.read().splitlines())


def write_history_file(filename=None, /):
    lines = _lines if _most < 0 else _lines[len(_lines) - _most:]
    with open(_place(filename), "w", encoding="utf-8") as f:
        f.writelines([x + "\n" for x in lines])


def append_history_file(nelements, filename=None, /):
    with open(_place(filename), "a", encoding="utf-8") as f:
        f.writelines([x + "\n" for x in _lines[-nelements:]])


def get_history_length():
    return _most


def set_history_length(length, /):
    global _most
    _most = length


def get_current_history_length():
    return len(_lines)


def get_history_item(index, /):
    return _lines[index - 1] if 0 < index <= len(_lines) else None


def remove_history_item(pos, /):
    if not 0 <= pos < len(_lines):
        raise ValueError(f"No history item at position {pos}")
    del _lines[pos]


def replace_history_item(pos, line, /):
    if not 0 <= pos < len(_lines):
        raise ValueError(f"No history item at position {pos}")
    _lines[pos] = line


def add_history(string, /):
    _lines.append(string)


def set_auto_history(enabled, /):
    pass


def clear_history():
    _lines.clear()


def set_startup_hook(function=None, /):
    pass


def set_pre_input_hook(function=None, /):
    pass


def set_completer(function=None, /):
    global _completer
    _completer = function


def get_completer():
    return _completer


def get_completion_type():
    return 0


def get_begidx():
    return 0


def get_endidx():
    return 0


def set_completer_delims(string, /):
    global _delimiters
    _delimiters = string


def get_completer_delims():
    return _delimiters


def set_completion_display_matches_hook(function=None, /):
    pass
