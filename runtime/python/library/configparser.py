"""Settings in files with [sections] and names with values."""

from collections.abc import MutableMapping

__all__ = ("NoSectionError", "DuplicateOptionError", "DuplicateSectionError",
           "NoOptionError", "InterpolationError", "InterpolationDepthError",
           "InterpolationMissingOptionError", "InterpolationSyntaxError",
           "ParsingError", "MissingSectionHeaderError",
           "MultilineContinuationError", "UnnamedSectionDisabledError",
           "ConfigParser", "RawConfigParser", "Interpolation",
           "BasicInterpolation", "ExtendedInterpolation", "SectionProxy",
           "ConverterMapping", "DEFAULTSECT", "MAX_INTERPOLATION_DEPTH",
           "UNNAMED_SECTION")

DEFAULTSECT = "DEFAULT"
MAX_INTERPOLATION_DEPTH = 10


# ---------------------------------------------------------------- mistakes

class Error(Exception):
    def __init__(self, msg=""):
        self.message = msg
        Exception.__init__(self, msg)

    def __repr__(self):
        return self.message

    __str__ = __repr__


class NoSectionError(Error):
    def __init__(self, section):
        Error.__init__(self, f"No section: {section!r}")
        self.section = section
        self.args = section,


class DuplicateSectionError(Error):
    def __init__(self, section, source=None, lineno=None):
        text = [repr(section), " already exists"]
        if source is not None:
            text = ["While reading from ", repr(source)]
            if lineno is not None:
                text.append(f" [line {lineno:2d}]")
            text += [": section ", repr(section), " already exists"]
        else:
            text.insert(0, "Section ")
        Error.__init__(self, "".join(text))
        self.section = section
        self.source = source
        self.lineno = lineno
        self.args = section, source, lineno


class DuplicateOptionError(Error):
    def __init__(self, section, option, source=None, lineno=None):
        text = f"option {option!r} in section {section!r} already exists"
        if source is not None:
            line = "" if lineno is None else f" [line {lineno:2d}]"
            text = f"While reading from {source!r}{line}: {text}"
        else:
            text = "Option" + text[6:]
        Error.__init__(self, text)
        self.section = section
        self.option = option
        self.source = source
        self.lineno = lineno
        self.args = section, option, source, lineno


class NoOptionError(Error):
    def __init__(self, option, section):
        Error.__init__(self, f"No option {option!r} in section: {section!r}")
        self.option = option
        self.section = section
        self.args = option, section


class InterpolationError(Error):
    def __init__(self, option, section, msg):
        Error.__init__(self, msg)
        self.option = option
        self.section = section
        self.args = option, section, msg


class InterpolationMissingOptionError(InterpolationError):
    def __init__(self, option, section, rawval, reference):
        InterpolationError.__init__(
            self, option, section,
            "Bad value substitution: option {!r} in section {!r} contains "
            "an interpolation key {!r} which is not a valid option name. "
            "Raw value: {!r}".format(option, section, reference, rawval))
        self.reference = reference
        self.args = option, section, rawval, reference


class InterpolationSyntaxError(InterpolationError):
    pass


class InterpolationDepthError(InterpolationError):
    def __init__(self, option, section, rawval):
        InterpolationError.__init__(
            self, option, section,
            "Recursion limit exceeded in value substitution: option {!r} "
            "in section {!r} contains an interpolation key which cannot be "
            "substituted in {} steps. Raw value: {!r}".format(
                option, section, MAX_INTERPOLATION_DEPTH, rawval))
        self.args = option, section, rawval


class ParsingError(Error):
    def __init__(self, source, *args):
        Error.__init__(self, f"Source contains parsing errors: {source!r}")
        self.source = source
        self.errors = []
        self.args = source,
        if args:
            self.append(*args)

    def append(self, lineno, line):
        self.errors.append((lineno, line))
        self.message += f"\n\t[line {lineno:2d}]: {line!r}"

    def combine(self, others):
        for other in others:
            for error in other.errors:
                self.append(*error)
        return self


class MissingSectionHeaderError(ParsingError):
    def __init__(self, filename, lineno, line):
        Error.__init__(self, "File contains no section headers.\nfile: "
                       f"{filename!r}, line: {lineno}\n{line!r}")
        self.source = filename
        self.lineno = lineno
        self.line = line
        self.args = filename, lineno, line


class MultilineContinuationError(ParsingError):
    def __init__(self, filename, lineno, line):
        Error.__init__(self, "Key without value continued with an indented "
                       f"line.\nfile: {filename!r}, line: {lineno}\n"
                       f"{line!r}")
        self.source = filename
        self.lineno = lineno
        self.line = line
        self.args = filename, lineno, line


class _UnnamedSection:
    def __repr__(self):
        return "<UNNAMED_SECTION>"


class UnnamedSectionDisabledError(Error):
    def __init__(self):
        Error.__init__(self, "Support for UNNAMED_SECTION is disabled.")


UNNAMED_SECTION = _UnnamedSection()
_UNSET = object()


# ---------------------------------------------------------------- values in values

class Interpolation:
    def before_get(self, parser, section, option, value, defaults):
        return value

    def before_set(self, parser, section, option, value):
        return value

    def before_read(self, parser, section, option, value):
        return value

    def before_write(self, parser, section, option, value):
        return value


def _name_in(text, i):
    """The name between ( and )s, and where it ends; None without one."""
    if text[i:i + 1] != "(":
        return None, i
    j = text.find(")", i)
    if j <= i + 1 or text[j + 1:j + 2] != "s":
        return None, i
    return text[i + 1:j], j + 2


class BasicInterpolation(Interpolation):
    """%(name)s"""

    def before_get(self, parser, section, option, value, defaults):
        parts = []
        self._fill(parser, option, parts, value, section, defaults, 1)
        return "".join(parts)

    def before_set(self, parser, section, option, value):
        rest = value.replace("%%", "")
        i = rest.find("%")
        while i >= 0:
            name, end = _name_in(rest, i + 1)
            if name is None:
                # What is left once all right names are out.
                while name is None and i >= 0:
                    at = i
                    i = rest.find("%", i + 1)
                    if i >= 0:
                        name, end = _name_in(rest, i + 1)
                        if name is not None:
                            rest = rest[:i] + rest[end:]
                            name = None
                            i = at
                at = rest.find("%")
                raise ValueError(f"invalid interpolation syntax in {value!r} "
                                 f"at position {at}")
            rest = rest[:i] + rest[end:]
            i = rest.find("%")
        return value

    def _fill(self, parser, option, parts, rest, section, map, depth):
        raw = parser.get(section, option, raw=True, fallback=rest)
        if depth > MAX_INTERPOLATION_DEPTH:
            raise InterpolationDepthError(option, section, raw)
        while rest:
            i = rest.find("%")
            if i < 0:
                parts.append(rest)
                return
            if i > 0:
                parts.append(rest[:i])
                rest = rest[i:]
            c = rest[1:2]
            if c == "%":
                parts.append("%")
                rest = rest[2:]
            elif c == "(":
                name, end = _name_in(rest, 1)
                if name is None:
                    raise InterpolationSyntaxError(
                        option, section, "bad interpolation variable "
                        f"reference {rest!r}")
                name = parser.optionxform(name)
                rest = rest[end:]
                try:
                    value = map[name]
                except KeyError:
                    raise InterpolationMissingOptionError(
                        option, section, raw, name) from None
                if "%" in value:
                    self._fill(parser, option, parts, value, section, map,
                               depth + 1)
                else:
                    parts.append(value)
            else:
                raise InterpolationSyntaxError(
                    option, section,
                    f"'%' must be followed by '%' or '(', found: {rest!r}")


class ExtendedInterpolation(Interpolation):
    """${name} and ${section:name}"""

    def before_get(self, parser, section, option, value, defaults):
        parts = []
        self._fill(parser, option, parts, value, section, defaults, 1)
        return "".join(parts)

    def before_set(self, parser, section, option, value):
        rest = value.replace("$$", "")
        i = rest.find("${")
        while i >= 0:
            end = rest.find("}", i)
            if end <= i + 2:
                break
            rest = rest[:i] + rest[end + 1:]
            i = rest.find("${")
        if "$" in rest:
            raise ValueError(f"invalid interpolation syntax in {value!r} at "
                             f"position {rest.find('$')}")
        return value

    def _fill(self, parser, option, parts, rest, section, map, depth):
        raw = parser.get(section, option, raw=True, fallback=rest)
        if depth > MAX_INTERPOLATION_DEPTH:
            raise InterpolationDepthError(option, section, raw)
        while rest:
            i = rest.find("$")
            if i < 0:
                parts.append(rest)
                return
            if i > 0:
                parts.append(rest[:i])
                rest = rest[i:]
            c = rest[1:2]
            if c == "$":
                parts.append("$")
                rest = rest[2:]
            elif c == "{":
                end = rest.find("}")
                if end <= 2:
                    raise InterpolationSyntaxError(
                        option, section, "bad interpolation variable "
                        f"reference {rest!r}")
                path = rest[2:end].split(":")
                rest = rest[end + 1:]
                where = section
                name = option
                try:
                    if len(path) == 1:
                        name = parser.optionxform(path[0])
                        value = map[name]
                    elif len(path) == 2:
                        where = path[0]
                        name = parser.optionxform(path[1])
                        value = parser.get(where, name, raw=True)
                    else:
                        raise InterpolationSyntaxError(
                            option, section, "More than one ':' found: "
                            f"{rest!r}")
                except (KeyError, NoSectionError, NoOptionError):
                    raise InterpolationMissingOptionError(
                        option, section, raw, ":".join(path)) from None
                if value is None:
                    continue
                if "$" in value:
                    self._fill(parser, name, parts, value, where,
                               dict(parser.items(where, raw=True)),
                               depth + 1)
                else:
                    parts.append(value)
            else:
                raise InterpolationSyntaxError(
                    option, section,
                    f"'$' must be followed by '$' or '{{', found: {rest!r}")


# ---------------------------------------------------------------- the file

class _Lines:
    """What has been read so far."""

    def __init__(self, source):
        self.source = source
        self.section = None
        self.name = None
        self.option = None
        self.number = 0
        self.indent = 0
        self.errors = []
        self.seen = set()


def _comment_free(line, prefixes, inline):
    """The line without its comment, and whether it is only a comment."""
    text = line.strip()
    for x in prefixes:
        if text.startswith(x):
            return "", True
    end = len(line)
    for x in inline:
        i = line.find(x)
        while 0 <= i < end:
            if i == 0 or line[i - 1].isspace():
                end = i
                break
            i = line.find(x, i + 1)
    if end < len(line):
        return line[:end].strip(), True
    return text, False


class RawConfigParser(MutableMapping):
    _DEFAULT_INTERPOLATION = Interpolation()
    BOOLEAN_STATES = {"1": True, "yes": True, "true": True, "on": True,
                      "0": False, "no": False, "false": False, "off": False}

    def __init__(self, defaults=None, dict_type=dict, allow_no_value=False, *,
                 delimiters=("=", ":"), comment_prefixes=("#", ";"),
                 inline_comment_prefixes=None, strict=True,
                 empty_lines_in_values=True, default_section=DEFAULTSECT,
                 interpolation=_UNSET, converters=_UNSET,
                 allow_unnamed_section=False):
        self._dict = dict_type
        self._sections = dict_type()
        self._defaults = dict_type()
        self._converters = ConverterMapping(self)
        self._proxies = dict_type()
        self._proxies[default_section] = SectionProxy(self, default_section)
        self._delimiters = tuple(delimiters)
        self._comment_prefixes = tuple(comment_prefixes or ())
        self._inline_comment_prefixes = tuple(inline_comment_prefixes or ())
        self._strict = strict
        self._allow_no_value = allow_no_value
        self._empty_lines_in_values = empty_lines_in_values
        self.default_section = default_section
        self._interpolation = interpolation
        if interpolation is _UNSET:
            self._interpolation = self._DEFAULT_INTERPOLATION
        if self._interpolation is None:
            self._interpolation = Interpolation()
        if not isinstance(self._interpolation, Interpolation):
            raise TypeError("interpolation= must be None or an instance of "
                            "Interpolation; got an object of type " +
                            str(type(self._interpolation)))
        if converters is not _UNSET:
            self._converters.update(converters)
        if defaults:
            self._read_defaults(defaults)
        self._allow_unnamed_section = allow_unnamed_section

    def defaults(self):
        return self._defaults

    def sections(self):
        return list(self._sections.keys())

    def add_section(self, section):
        if section == self.default_section:
            raise ValueError(f"Invalid section name: {section!r}")
        if section is UNNAMED_SECTION and not self._allow_unnamed_section:
            raise UnnamedSectionDisabledError
        if section in self._sections:
            raise DuplicateSectionError(section)
        self._sections[section] = self._dict()
        self._proxies[section] = SectionProxy(self, section)

    def has_section(self, section):
        return section in self._sections

    def options(self, section):
        if section not in self._sections:
            raise NoSectionError(section)
        names = self._sections[section].copy()
        names.update(self._defaults)
        return list(names.keys())

    def optionxform(self, optionstr):
        return optionstr.lower()

    # ------------------------------------------------ reading

    def read(self, filenames, encoding=None):
        if isinstance(filenames, (str, bytes)) or \
                hasattr(filenames, "__fspath__"):
            filenames = [filenames]
        done = []
        for name in filenames:
            try:
                with open(name, encoding=encoding) as f:
                    self._read(f, name)
            except OSError:
                continue
            if hasattr(name, "__fspath__"):
                name = name.__fspath__()
            done.append(name)
        return done

    def read_file(self, f, source=None):
        if source is None:
            source = getattr(f, "name", "<???>")
        self._read(f, source)

    def read_string(self, string, source="<string>"):
        self._read(string.splitlines(True), source)

    def read_dict(self, dictionary, source="<dict>"):
        seen = set()
        for section, keys in dictionary.items():
            section = str(section)
            try:
                self.add_section(section)
            except (DuplicateSectionError, ValueError):
                if self._strict and section in seen:
                    raise
            seen.add(section)
            for key, value in keys.items():
                key = self.optionxform(str(key))
                if value is not None:
                    value = str(value)
                if self._strict and (section, key) in seen:
                    raise DuplicateOptionError(section, key, source)
                seen.add((section, key))
                self.set(section, key, value)

    def _read_defaults(self, defaults):
        # Without looking for values in values.
        kept = self._interpolation
        self._interpolation = Interpolation()
        self.read_dict({self.default_section: defaults})
        self._interpolation = kept

    def _read(self, lines, source):
        st = _Lines(source)
        if self._allow_unnamed_section:
            self._open_section(st, UNNAMED_SECTION)
        try:
            self._read_lines(st, lines, source)
        finally:
            self._join_values()
        if st.errors:
            raise ParsingError(source, *st.errors[0]).combine(
                [ParsingError(source, *x) for x in st.errors[1:]])

    def _read_lines(self, st, lines, source):
        for st.number, line in enumerate(lines, 1):
            text, is_comment = _comment_free(line, self._comment_prefixes,
                                             self._inline_comment_prefixes)
            if not text:
                if not self._empty_lines_in_values:
                    st.indent = 1 << 60
                elif not is_comment and st.section is not None and \
                        st.option and st.section[st.option] is not None:
                    st.section[st.option].append("")
                continue
            indent = len(line) - len(line.lstrip())
            if st.section is not None and st.option and indent > st.indent:
                if st.section[st.option] is None:
                    raise MultilineContinuationError(source, st.number, line)
                st.section[st.option].append(text)
                continue
            st.indent = indent
            if text[0] == "[" and text.rfind("]") > 1:
                self._open_section(st, text[1:text.rfind("]")])
            elif st.section is None:
                raise MissingSectionHeaderError(source, st.number, line)
            else:
                self._read_option(st, text, line)

    def _open_section(self, st, name):
        st.name = name
        st.option = None
        if name == self.default_section:
            st.section = self._defaults
        elif name in self._sections:
            if self._strict and name in st.seen:
                raise DuplicateSectionError(name, st.source, st.number)
            st.section = self._sections[name]
            st.seen.add(name)
        else:
            st.section = self._dict()
            self._sections[name] = st.section
            self._proxies[name] = SectionProxy(self, name)
            st.seen.add(name)

    def _read_option(self, st, text, line):
        at = -1
        size = 0
        for x in self._delimiters:
            i = text.find(x)
            if i >= 0 and (at < 0 or i < at):
                at = i
                size = len(x)
        value = None
        if at >= 0:
            name = text[:at].rstrip()
            value = text[at + size:]
        elif self._allow_no_value:
            name = text
        else:
            st.errors.append((st.number, line))
            return
        if not name:
            st.errors.append((st.number, line))
        name = self.optionxform(name.rstrip())
        if self._strict and (st.name, name) in st.seen:
            raise DuplicateOptionError(st.name, name, st.source, st.number)
        st.seen.add((st.name, name))
        st.option = name
        st.section[name] = None if value is None else [value.strip()]

    def _join_values(self):
        sections = [(self.default_section, self._defaults)]
        sections += list(self._sections.items())
        for section, options in sections:
            for name, value in options.items():
                if isinstance(value, list):
                    value = "\n".join(value).rstrip()
                options[name] = self._interpolation.before_read(
                    self, section, name, value)

    # ------------------------------------------------ values

    def get(self, section, option, *, raw=False, vars=None, fallback=_UNSET):
        try:
            found = self._all_of(section, vars)
        except NoSectionError:
            if fallback is _UNSET:
                raise
            return fallback
        option = self.optionxform(option)
        try:
            value = found[option]
        except KeyError:
            if fallback is _UNSET:
                raise NoOptionError(option, section) from None
            return fallback
        if raw or value is None:
            return value
        return self._interpolation.before_get(self, section, option, value,
                                              found)

    def _all_of(self, section, vars):
        """The options of a section with the defaults and `vars`."""
        found = dict(self._defaults)
        try:
            found.update(self._sections[section])
        except KeyError:
            if section != self.default_section:
                raise NoSectionError(section) from None
        if vars:
            for key, value in vars.items():
                if value is not None:
                    value = str(value)
                found[self.optionxform(key)] = value
        return found

    def _converted(self, section, conv, option, raw, vars, fallback, kwargs):
        try:
            return conv(self.get(section, option, raw=raw, vars=vars,
                                 **kwargs))
        except (NoSectionError, NoOptionError):
            if fallback is _UNSET:
                raise
            return fallback

    def getint(self, section, option, *, raw=False, vars=None,
               fallback=_UNSET, **kwargs):
        return self._converted(section, int, option, raw, vars, fallback,
                               kwargs)

    def getfloat(self, section, option, *, raw=False, vars=None,
                 fallback=_UNSET, **kwargs):
        return self._converted(section, float, option, raw, vars, fallback,
                               kwargs)

    def getboolean(self, section, option, *, raw=False, vars=None,
                   fallback=_UNSET, **kwargs):
        return self._converted(section, self._convert_to_boolean, option, raw,
                               vars, fallback, kwargs)

    def _convert_to_boolean(self, value):
        if value.lower() not in self.BOOLEAN_STATES:
            raise ValueError("Not a boolean: " + value)
        return self.BOOLEAN_STATES[value.lower()]

    def items(self, section=_UNSET, raw=False, vars=None):
        if section is _UNSET:
            return super().items()
        found = dict(self._defaults)
        try:
            found.update(self._sections[section])
        except KeyError:
            if section != self.default_section:
                raise NoSectionError(section) from None
        names = list(found.keys())
        if vars:
            for key, value in vars.items():
                found[self.optionxform(key)] = value
        if raw:
            return [(name, found[name]) for name in names]
        return [(name, self._interpolation.before_get(
            self, section, name, found[name], found)) for name in names]

    def popitem(self):
        for key in self.sections():
            value = self[key]
            del self[key]
            return key, value
        raise KeyError

    def has_option(self, section, option):
        if not section or section == self.default_section:
            return self.optionxform(option) in self._defaults
        if section not in self._sections:
            return False
        option = self.optionxform(option)
        return option in self._sections[section] or option in self._defaults

    def set(self, section, option, value=None):
        if value:
            value = self._interpolation.before_set(self, section, option,
                                                   value)
        if not section or section == self.default_section:
            options = self._defaults
        else:
            try:
                options = self._sections[section]
            except KeyError:
                raise NoSectionError(section) from None
        options[self.optionxform(option)] = value

    def remove_option(self, section, option):
        if not section or section == self.default_section:
            options = self._defaults
        else:
            try:
                options = self._sections[section]
            except KeyError:
                raise NoSectionError(section) from None
        option = self.optionxform(option)
        existed = option in options
        if existed:
            del options[option]
        return existed

    def remove_section(self, section):
        existed = section in self._sections
        if existed:
            del self._sections[section]
            del self._proxies[section]
        return existed

    def write(self, fp, space_around_delimiters=True):
        sign = self._delimiters[0]
        if space_around_delimiters:
            sign = f" {sign} "
        if self._defaults:
            self._write_section(fp, self.default_section,
                                self._defaults.items(), sign)
        if UNNAMED_SECTION in self._sections and \
                self._sections[UNNAMED_SECTION]:
            self._write_section(fp, UNNAMED_SECTION,
                                self._sections[UNNAMED_SECTION].items(), sign,
                                True)
        for section in self._sections:
            if section is not UNNAMED_SECTION:
                self._write_section(fp, section,
                                    self._sections[section].items(), sign)

    def _write_section(self, fp, name, items, delimiter, unnamed=False):
        if not unnamed:
            fp.write(f"[{name}]\n")
        for key, value in items:
            value = self._interpolation.before_write(self, name, key, value)
            if value is not None or not self._allow_no_value:
                value = delimiter + str(value).replace("\n", "\n\t")
            else:
                value = ""
            fp.write(f"{key}{value}\n")
        fp.write("\n")

    # ------------------------------------------------ like a dict

    def __getitem__(self, key):
        if key != self.default_section and not self.has_section(key):
            raise KeyError(key)
        return self._proxies[key]

    def __setitem__(self, key, value):
        if key in self and self[key] is value:
            return
        if key == self.default_section:
            self._defaults.clear()
        elif key in self._sections:
            self._sections[key].clear()
        self.read_dict({key: value})

    def __delitem__(self, key):
        if key == self.default_section:
            raise ValueError("Cannot remove the default section.")
        if not self.has_section(key):
            raise KeyError(key)
        self.remove_section(key)

    def __contains__(self, key):
        return key == self.default_section or self.has_section(key)

    def __len__(self):
        return len(self._sections) + 1

    def __iter__(self):
        yield self.default_section
        yield from self._sections

    @property
    def converters(self):
        return self._converters


class ConfigParser(RawConfigParser):
    """Only texts can be values, and %(name)s stands for another value."""

    _DEFAULT_INTERPOLATION = BasicInterpolation()

    def set(self, section, option, value=None):
        if not isinstance(option, str):
            raise TypeError("option keys must be strings")
        if not self._allow_no_value or value:
            if not isinstance(value, str):
                raise TypeError("option values must be strings")
        RawConfigParser.set(self, section, option, value)

    def add_section(self, section):
        if not isinstance(section, str):
            raise TypeError("section names must be strings")
        RawConfigParser.add_section(self, section)


class SectionProxy(MutableMapping):
    """One section, like a dict."""

    def __init__(self, parser, name):
        self._parser = parser
        self._name = name
        for conv in parser.converters:
            if conv not in ("boolean", "float", "int"):
                self._add_getter(conv, getattr(parser, "get" + conv))

    def _add_getter(self, conv, getter):
        def one(option, fallback=None, *, raw=False, vars=None, **kwargs):
            return self.get(option, fallback, raw=raw, vars=vars,
                            _impl=getter, **kwargs)
        setattr(self, "get" + conv, one)

    def __repr__(self):
        return f"<Section: {self._name}>"

    def __getitem__(self, key):
        if not self._parser.has_option(self._name, key):
            raise KeyError(key)
        return self._parser.get(self._name, key)

    def __setitem__(self, key, value):
        if not self._parser._allow_no_value or value:
            if not isinstance(value, str):
                raise TypeError("option values must be strings")
        self._parser.set(self._name, key, value)

    def __delitem__(self, key):
        if not (self._parser.has_option(self._name, key) and
                self._parser.remove_option(self._name, key)):
            raise KeyError(key)

    def __contains__(self, key):
        return self._parser.has_option(self._name, key)

    def _options(self):
        if self._name != self._parser.default_section:
            return self._parser.options(self._name)
        return list(self._parser.defaults())

    def __len__(self):
        return len(self._options())

    def __iter__(self):
        return iter(self._options())

    @property
    def parser(self):
        return self._parser

    @property
    def name(self):
        return self._name

    def get(self, option, fallback=None, *, raw=False, vars=None, _impl=None,
            **kwargs):
        if not _impl:
            _impl = self._parser.get
        return _impl(self._name, option, raw=raw, vars=vars,
                     fallback=fallback, **kwargs)

    def getint(self, option, fallback=None, *, raw=False, vars=None):
        return self._parser.getint(self._name, option, raw=raw, vars=vars,
                                   fallback=fallback)

    def getfloat(self, option, fallback=None, *, raw=False, vars=None):
        return self._parser.getfloat(self._name, option, raw=raw, vars=vars,
                                     fallback=fallback)

    def getboolean(self, option, fallback=None, *, raw=False, vars=None):
        return self._parser.getboolean(self._name, option, raw=raw, vars=vars,
                                       fallback=fallback)


class ConverterMapping(MutableMapping):
    """The functions behind parser.getNAME."""

    def __init__(self, parser):
        self._parser = parser
        self._data = {"boolean": None, "float": None, "int": None}
        # Those that the class of the parser has of its own.
        for cls in type(parser).__mro__:
            if cls is RawConfigParser:
                break
            for name in cls.__dict__:
                if name[:3] == "get" and name[3:].isidentifier() and \
                        callable(getattr(parser, name)):
                    self._data[name[3:]] = None

    def __getitem__(self, key):
        return self._data[key]

    def __setitem__(self, key, value):
        if not callable(value):
            raise ValueError("Incompatible key: " + key)
        self._data[key] = value
        parser = self._parser

        def getter(section, option, *, raw=False, vars=None, fallback=_UNSET,
                   **kwargs):
            return parser._converted(section, value, option, raw, vars,
                                     fallback, kwargs)

        setattr(parser, "get" + key, getter)
        for proxy in parser._proxies.values():
            proxy._add_getter(key, getter)

    def __delitem__(self, key):
        del self._data[key]
        delattr(self._parser, "get" + key)

    def __iter__(self):
        return iter(self._data)

    def __len__(self):
        return len(self._data)
