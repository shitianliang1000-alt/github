"""What people write after the name of a program: options such as --size 3
and other arguments, with a help text and errors that say what is wrong."""

import sys as _sys

__all__ = [
    "ArgumentParser", "ArgumentError", "ArgumentTypeError",
    "BooleanOptionalAction", "FileType", "HelpFormatter",
    "ArgumentDefaultsHelpFormatter", "RawDescriptionHelpFormatter",
    "RawTextHelpFormatter", "MetavarTypeHelpFormatter", "Namespace",
    "Action", "ONE_OR_MORE", "OPTIONAL", "PARSER", "REMAINDER", "SUPPRESS",
    "ZERO_OR_MORE",
]

SUPPRESS = "==SUPPRESS=="
OPTIONAL = "?"
ZERO_OR_MORE = "*"
ONE_OR_MORE = "+"
PARSER = "A..."
REMAINDER = "..."
_UNRECOGNIZED_ARGS_ATTR = "_unrecognized_args"


class _AttributeHolder:
    """Shows itself with the values that were given to it."""

    def __repr__(self):
        parts = [repr(x) for x in self._get_args()]
        odd = {}
        for name, value in self._get_kwargs():
            if name.isidentifier():
                parts.append(name + "=" + repr(value))
            else:
                odd[name] = value
        if odd:
            parts.append("**" + repr(odd))
        return type(self).__name__ + "(" + ", ".join(parts) + ")"

    def _get_kwargs(self):
        return list(self.__dict__.items())

    def _get_args(self):
        return []


class Namespace(_AttributeHolder):
    """The values that were found, each under its name."""

    def __init__(self, **kwargs):
        for name, value in kwargs.items():
            setattr(self, name, value)

    def __eq__(self, other):
        if not isinstance(other, Namespace):
            return NotImplemented
        return self.__dict__ == other.__dict__

    def __contains__(self, key):
        return key in self.__dict__


class ArgumentTypeError(Exception):
    """Raised by a function for `type` when it cannot use a text."""


def _name_of(action):
    """What an error calls an argument."""
    if action is None:
        return None
    if action.option_strings:
        return "/".join(action.option_strings)
    if action.metavar not in (None, SUPPRESS):
        name = action.metavar
        if not isinstance(name, tuple):
            return name
        if (action.nargs == ZERO_OR_MORE and len(name) == 2 or
                action.nargs == ONE_OR_MORE):
            return "%s[, %s]" % name
        return ", ".join(name)
    if action.dest not in (None, SUPPRESS):
        return action.dest
    if action.choices:
        return "{" + ",".join(action.choices) + "}"
    return None


_get_action_name = _name_of


class ArgumentError(Exception):
    """An argument that cannot be used."""

    def __init__(self, argument, message):
        self.argument_name = _name_of(argument)
        self.message = message

    def __str__(self):
        if self.argument_name is None:
            return self.message
        return "argument " + self.argument_name + ": " + self.message


# ---------------------------------------------------------------- what is done with an argument

class Action(_AttributeHolder):
    """What happens when an argument is found."""

    def __init__(self, option_strings, dest, nargs=None, const=None,
                 default=None, type=None, choices=None, required=False,
                 help=None, metavar=None, deprecated=False):
        self.option_strings = option_strings
        self.dest = dest
        self.nargs = nargs
        self.const = const
        self.default = default
        self.type = type
        self.choices = choices
        self.required = required
        self.help = help
        self.metavar = metavar
        self.deprecated = deprecated

    def _get_kwargs(self):
        return [("option_strings", self.option_strings), ("dest", self.dest),
                ("nargs", self.nargs), ("const", self.const),
                ("default", self.default), ("type", self.type),
                ("choices", self.choices), ("required", self.required),
                ("help", self.help), ("metavar", self.metavar),
                ("deprecated", self.deprecated)]

    def format_usage(self):
        return self.option_strings[0]

    def __call__(self, parser, namespace, values, option_string=None):
        raise NotImplementedError(".__call__() not defined")


class _StoreAction(Action):
    def __init__(self, option_strings, dest, nargs=None, const=None,
                 default=None, type=None, choices=None, required=False,
                 help=None, metavar=None, deprecated=False):
        if nargs == 0:
            raise ValueError("nargs for store actions must be != 0; if you "
                             "have nothing to store, actions such as store "
                             "true or store const may be more appropriate")
        if const is not None and nargs != OPTIONAL:
            raise ValueError("nargs must be '?' to supply const")
        Action.__init__(self, option_strings, dest, nargs, const, default,
                        type, choices, required, help, metavar, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        setattr(namespace, self.dest, values)


class _StoreConstAction(Action):
    def __init__(self, option_strings, dest, const=None, default=None,
                 required=False, help=None, metavar=None, deprecated=False):
        Action.__init__(self, option_strings, dest, 0, const, default, None,
                        None, required, help, None, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        setattr(namespace, self.dest, self.const)


class _StoreTrueAction(_StoreConstAction):
    def __init__(self, option_strings, dest, default=False, required=False,
                 help=None, deprecated=False):
        _StoreConstAction.__init__(self, option_strings, dest, True, default,
                                   required, help, None, deprecated)


class _StoreFalseAction(_StoreConstAction):
    def __init__(self, option_strings, dest, default=True, required=False,
                 help=None, deprecated=False):
        _StoreConstAction.__init__(self, option_strings, dest, False,
                                   default, required, help, None, deprecated)


def _list_for(namespace, dest):
    """A list of its own with what is there already."""
    found = getattr(namespace, dest, None)
    if found is None:
        return []
    if type(found) is list:
        return found[:]
    import copy
    return copy.copy(found)


class _AppendAction(Action):
    def __init__(self, option_strings, dest, nargs=None, const=None,
                 default=None, type=None, choices=None, required=False,
                 help=None, metavar=None, deprecated=False):
        if nargs == 0:
            raise ValueError("nargs for append actions must be != 0; if arg "
                             "strings are not supplying the value to append, "
                             "the append const action may be more "
                             "appropriate")
        if const is not None and nargs != OPTIONAL:
            raise ValueError("nargs must be '?' to supply const")
        Action.__init__(self, option_strings, dest, nargs, const, default,
                        type, choices, required, help, metavar, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        found = _list_for(namespace, self.dest)
        found.append(values)
        setattr(namespace, self.dest, found)


class _AppendConstAction(Action):
    def __init__(self, option_strings, dest, const=None, default=None,
                 required=False, help=None, metavar=None, deprecated=False):
        Action.__init__(self, option_strings, dest, 0, const, default, None,
                        None, required, help, metavar, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        found = _list_for(namespace, self.dest)
        found.append(self.const)
        setattr(namespace, self.dest, found)


class _ExtendAction(_AppendAction):
    def __call__(self, parser, namespace, values, option_string=None):
        found = _list_for(namespace, self.dest)
        found.extend(values)
        setattr(namespace, self.dest, found)


class _CountAction(Action):
    def __init__(self, option_strings, dest, default=None, required=False,
                 help=None, deprecated=False):
        Action.__init__(self, option_strings, dest, 0, None, default, None,
                        None, required, help, None, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        found = getattr(namespace, self.dest, None)
        setattr(namespace, self.dest, (0 if found is None else found) + 1)


class _HelpAction(Action):
    def __init__(self, option_strings, dest=SUPPRESS, default=SUPPRESS,
                 help=None, deprecated=False):
        Action.__init__(self, option_strings, dest, 0, None, default, None,
                        None, False, help, None, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        parser.print_help()
        parser.exit()


class _VersionAction(Action):
    def __init__(self, option_strings, version=None, dest=SUPPRESS,
                 default=SUPPRESS, help=None, deprecated=False):
        if help is None:
            help = "show program's version number and exit"
        Action.__init__(self, option_strings, dest, 0, None, default, None,
                        None, False, help)
        self.version = version

    def __call__(self, parser, namespace, values, option_string=None):
        version = self.version
        if version is None:
            version = parser.version
        formatter = parser._get_formatter()
        formatter.add_text(version)
        parser._print_message(formatter.format_help(), _sys.stdout)
        parser.exit()


class BooleanOptionalAction(Action):
    """--name and --no-name."""

    def __init__(self, option_strings, dest, default=None, type=None,
                 choices=None, required=False, help=None, metavar=None,
                 deprecated=False):
        names = []
        for x in option_strings:
            names.append(x)
            if x.startswith("--"):
                names.append("--no-" + x[2:])
        Action.__init__(self, names, dest, 0, None, default, type, choices,
                        required, help, metavar, deprecated)

    def __call__(self, parser, namespace, values, option_string=None):
        if option_string in self.option_strings:
            setattr(namespace, self.dest,
                    not option_string.startswith("--no-"))

    def format_usage(self):
        return " | ".join(self.option_strings)


class _SubParsersAction(Action):
    """A command, such as `add` in `git add`, with arguments of its own."""

    class _ChoicesPseudoAction(Action):
        def __init__(self, name, aliases, help):
            metavar = name
            if aliases:
                metavar += " (" + ", ".join(aliases) + ")"
            Action.__init__(self, [], name, help=help, metavar=metavar)

    def __init__(self, option_strings, prog, parser_class, dest=SUPPRESS,
                 required=False, help=None, metavar=None):
        self._prog_prefix = prog
        self._parser_class = parser_class
        self._name_parser_map = {}
        self._choices_actions = []
        self._deprecated = set()
        Action.__init__(self, option_strings, dest, PARSER, None, None, None,
                        self._name_parser_map, required, help, metavar)

    def add_parser(self, name, *, deprecated=False, **kwargs):
        if kwargs.get("prog") is None:
            kwargs["prog"] = self._prog_prefix + " " + name
        aliases = kwargs.pop("aliases", ())
        if name in self._name_parser_map:
            raise ValueError(f"conflicting subparser: {name}")
        for x in aliases:
            if x in self._name_parser_map:
                raise ValueError(f"conflicting subparser alias: {x}")
        if "help" in kwargs:
            self._choices_actions.append(self._ChoicesPseudoAction(
                name, aliases, kwargs.pop("help")))
        parser = self._parser_class(**kwargs)
        self._name_parser_map[name] = parser
        for x in aliases:
            self._name_parser_map[x] = parser
        if deprecated:
            self._deprecated.add(name)
            self._deprecated.update(aliases)
        return parser

    def _get_subactions(self):
        return self._choices_actions

    def __call__(self, parser, namespace, values, option_string=None):
        name = values[0]
        if self.dest is not SUPPRESS:
            setattr(namespace, self.dest, name)
        try:
            subparser = self._name_parser_map[name]
        except KeyError:
            raise ArgumentError(self, "unknown parser " + repr(name) +
                                " (choices: " +
                                ", ".join(self._name_parser_map) + ")")
        if name in self._deprecated:
            parser._warning("command '" + name + "' is deprecated")
        found, more = subparser.parse_known_args(values[1:], None)
        for key, value in vars(found).items():
            setattr(namespace, key, value)
        if more:
            if not hasattr(namespace, _UNRECOGNIZED_ARGS_ATTR):
                setattr(namespace, _UNRECOGNIZED_ARGS_ATTR, [])
            getattr(namespace, _UNRECOGNIZED_ARGS_ATTR).extend(more)


class FileType:
    """For `type`: opens the file that is named; - is what is typed, or the
    terminal."""

    def __init__(self, mode="r", bufsize=-1, encoding=None, errors=None):
        self._mode = mode
        self._bufsize = bufsize
        self._encoding = encoding
        self._errors = errors

    def __call__(self, string):
        if string == "-":
            if "r" in self._mode:
                return (_sys.stdin.buffer if "b" in self._mode else
                        _sys.stdin)
            if any(c in self._mode for c in "wax"):
                return (_sys.stdout.buffer if "b" in self._mode else
                        _sys.stdout)
            raise ValueError('argument "-" with mode ' + repr(self._mode))
        try:
            return open(string, self._mode, self._bufsize, self._encoding,
                        self._errors)
        except OSError as e:
            raise ArgumentTypeError("can't open '" + string + "': " + str(e))

    def __repr__(self):
        parts = [repr(self._mode)]
        if self._bufsize != -1:
            parts.append(repr(self._bufsize))
        if self._encoding is not None:
            parts.append("encoding=" + repr(self._encoding))
        if self._errors is not None:
            parts.append("errors=" + repr(self._errors))
        return type(self).__name__ + "(" + ", ".join(parts) + ")"


# ---------------------------------------------------------------- the help text

class HelpFormatter:
    """Writes the usage line and the list of arguments."""

    def __init__(self, prog, indent_increment=2, max_help_position=24,
                 width=None):
        if width is None:
            import shutil
            width = shutil.get_terminal_size().columns - 2
        self._prog = prog
        self._indent_increment = indent_increment
        self._max_help_position = min(max_help_position,
                                      max(width - 20, indent_increment * 2))
        self._width = width
        self._current_indent = 0
        self._level = 0
        self._action_max_length = 0
        # The sections that are open: (heading, list of functions that write).
        self._open = [(None, [])]

    def _indent(self):
        self._current_indent += self._indent_increment
        self._level += 1

    def _dedent(self):
        self._current_indent -= self._indent_increment
        self._level -= 1

    def start_section(self, heading):
        self._indent()
        self._open.append((heading, []))

    def end_section(self):
        heading, items = self._open.pop()
        self._dedent()
        indent = self._current_indent

        def written():
            self._indent()
            text = "".join([x() for x in items])
            self._dedent()
            if not text:
                return ""
            if heading is not SUPPRESS and heading is not None:
                return "\n" + " " * indent + heading + ":\n" + text + "\n"
            return "\n" + text + "\n"

        self._open[-1][1].append(written)

    def add_text(self, text):
        if text is not SUPPRESS and text is not None:
            self._open[-1][1].append(lambda: self._format_text(text))

    def add_usage(self, usage, actions, groups, prefix=None):
        if usage is not SUPPRESS:
            self._open[-1][1].append(
                lambda: self._format_usage(usage, actions, groups, prefix))

    def add_argument(self, action):
        if action.help is SUPPRESS:
            return
        longest = len(self._format_action_invocation(action)) + \
            self._current_indent
        for x in _inner_of(action):
            longest = max(longest, len(self._format_action_invocation(x)) +
                          self._current_indent + self._indent_increment)
        self._action_max_length = max(self._action_max_length, longest)
        self._open[-1][1].append(lambda: self._format_action(action))

    def add_arguments(self, actions):
        for action in actions:
            self.add_argument(action)

    def format_help(self):
        text = "".join([x() for x in self._open[0][1]])
        if not text:
            return ""
        # Never more than one empty line.
        while "\n\n\n" in text:
            text = text.replace("\n\n\n", "\n\n")
        return text.strip("\n") + "\n"

    # ---------------------------------------------- the usage

    def _format_usage(self, usage, actions, groups, prefix):
        if prefix is None:
            prefix = "usage: "
        if usage is not None:
            usage = usage % {"prog": self._prog}
        elif not actions:
            usage = self._prog
        else:
            options = [x for x in actions if x.option_strings]
            others = [x for x in actions if not x.option_strings]
            parts = self._usage_parts(options + others, groups)
            many = len([x for x in options if x.help is not SUPPRESS])
            options = parts[:many]
            others = parts[many:]
            usage = " ".join([self._prog] + options + others)
            width = self._width - self._current_indent
            if len(prefix) + len(usage) > width:
                usage = "\n".join(self._usage_lines(options, others, prefix,
                                                    width))
        return prefix + usage + "\n\n"

    def _usage_lines(self, options, others, prefix, width):
        prog = self._prog
        if len(prefix) + len(prog) <= 0.75 * width:
            indent = " " * (len(prefix) + len(prog) + 1)
            if options:
                lines = _filled([prog] + options, indent, width, prefix)
                return lines + _filled(others, indent, width)
            if others:
                return _filled([prog] + others, indent, width, prefix)
            return [prog]
        indent = " " * len(prefix)
        lines = _filled(options + others, indent, width)
        if len(lines) > 1:
            lines = (_filled(options, indent, width) +
                     _filled(others, indent, width))
        return [prog] + lines

    def _usage_parts(self, actions, groups):
        """How each argument is written in the usage."""
        around = {}
        grouped = set()
        for group in groups:
            members = group._group_actions
            if not members:
                raise ValueError("empty group " + repr(group))
            if members[0] not in actions:
                continue
            start = actions.index(members[0])
            end = start + len(members)
            if actions[start:end] != members:
                continue
            shown = [x for x in range(start, end)
                     if actions[x].help is not SUPPRESS]
            grouped.update(members)
            if group.required and len(shown) < 2:
                continue
            for x in shown:
                a, b = around.get(x, ("", ""))
                if x == shown[0]:
                    a = ("(" if group.required else "[") + a
                if x == shown[-1]:
                    b += ")" if group.required else "]"
                else:
                    b += " |"
                around[x] = a, b
        parts = []
        for i, action in enumerate(actions):
            if action.help is SUPPRESS:
                continue
            if not action.option_strings:
                part = self._format_args(
                    action, self._get_default_metavar_for_positional(action))
                if (action in grouped and part[0] == "[" and
                        part[-1] == "]"):
                    part = part[1:-1]
            else:
                if action.nargs == 0:
                    part = action.format_usage()
                else:
                    part = action.option_strings[0] + " " + \
                        self._format_args(
                            action,
                            self._get_default_metavar_for_optional(action))
                if not action.required and action not in grouped:
                    part = "[" + part + "]"
            a, b = around.get(i, ("", ""))
            parts.append(a + part + b)
        return parts

    # ---------------------------------------------- texts and arguments

    def _format_text(self, text):
        if "%(prog)" in text:
            text = text % {"prog": self._prog}
        width = max(self._width - self._current_indent, 11)
        return self._fill_text(text, width, " " * self._current_indent) + \
            "\n\n"

    def _format_action(self, action):
        place = min(self._action_max_length + 2, self._max_help_position)
        width = max(self._width - place, 11)
        room = place - self._current_indent - 2
        header = self._format_action_invocation(action)
        front = " " * self._current_indent
        if not action.help:
            parts = [front + header + "\n"]
            first = 0
        elif len(header) <= room:
            parts = [front + header.ljust(room) + "  "]
            first = 0
        else:
            parts = [front + header + "\n"]
            first = place
        if action.help and action.help.strip():
            text = self._expand_help(action)
            if text:
                lines = self._split_lines(text, width)
                parts.append(" " * first + lines[0] + "\n")
                for line in lines[1:]:
                    parts.append(" " * place + line + "\n")
        elif not parts[-1].endswith("\n"):
            parts.append("\n")
        inner = _inner_of(action)
        if inner:
            self._indent()
            for x in inner:
                parts.append(self._format_action(x))
            self._dedent()
        return "".join(parts)

    def _format_action_invocation(self, action):
        if not action.option_strings:
            return " ".join(self._metavar_formatter(
                action, self._get_default_metavar_for_positional(action))(1))
        names = ", ".join(action.option_strings)
        if action.nargs == 0:
            return names
        return names + " " + self._format_args(
            action, self._get_default_metavar_for_optional(action))

    def _metavar_formatter(self, action, default_metavar):
        if action.metavar is not None:
            found = action.metavar
        elif action.choices is not None:
            found = "{" + ",".join(map(str, action.choices)) + "}"
        else:
            found = default_metavar
        return lambda many: (found if isinstance(found, tuple) else
                             (found,) * many)

    def _format_args(self, action, default_metavar):
        names = self._metavar_formatter(action, default_metavar)
        nargs = action.nargs
        if nargs is None:
            return "%s" % names(1)
        if nargs == OPTIONAL:
            return "[%s]" % names(1)
        if nargs == ZERO_OR_MORE:
            found = names(1)
            if len(found) == 2:
                return "[%s [%s ...]]" % found
            return "[%s ...]" % found
        if nargs == ONE_OR_MORE:
            return "%s [%s ...]" % names(2)
        if nargs == REMAINDER:
            return "..."
        if nargs == PARSER:
            return "%s ..." % names(1)
        if nargs == SUPPRESS:
            return ""
        if not isinstance(nargs, int):
            raise ValueError("invalid nargs value")
        return " ".join(["%s"] * nargs) % names(nargs)

    def _expand_help(self, action):
        text = self._get_help_string(action)
        if "%" not in text:
            return text
        values = dict(vars(action), prog=self._prog)
        for name in list(values):
            value = values[name]
            if value is SUPPRESS:
                del values[name]
            elif hasattr(value, "__name__"):
                values[name] = value.__name__
        if values.get("choices") is not None:
            values["choices"] = ", ".join(map(str, values["choices"]))
        return text % values

    def _split_lines(self, text, width):
        import textwrap
        return textwrap.wrap(" ".join(text.split()), width)

    def _fill_text(self, text, width, indent):
        import textwrap
        return textwrap.fill(" ".join(text.split()), width,
                             initial_indent=indent, subsequent_indent=indent)

    def _get_help_string(self, action):
        return action.help

    def _get_default_metavar_for_optional(self, action):
        return action.dest.upper()

    def _get_default_metavar_for_positional(self, action):
        return action.dest


def _inner_of(action):
    """The commands of an action for commands."""
    if isinstance(action, _SubParsersAction):
        return action._choices_actions
    return []


def _filled(parts, indent, width, prefix=None):
    """The parts in lines that are not longer than the width."""
    lines = []
    line = []
    size = len(prefix) - 1 if prefix is not None else len(indent) - 1
    for part in parts:
        if size + 1 + len(part) > width and line:
            lines.append(indent + " ".join(line))
            line = []
            size = len(indent) - 1
        line.append(part)
        size += len(part) + 1
    if line:
        lines.append(indent + " ".join(line))
    if prefix is not None and lines:
        lines[0] = lines[0][len(indent):]
    return lines


class RawDescriptionHelpFormatter(HelpFormatter):
    """Leaves the lines of the description as they are."""

    def _fill_text(self, text, width, indent):
        return "".join([indent + line
                        for line in text.splitlines(keepends=True)])


class RawTextHelpFormatter(RawDescriptionHelpFormatter):
    """Leaves the lines of every text as they are."""

    def _split_lines(self, text, width):
        return text.splitlines()


class ArgumentDefaultsHelpFormatter(HelpFormatter):
    """Says what is used when an argument is not given."""

    def _get_help_string(self, action):
        text = action.help
        if text is None:
            text = ""
        if ("%(default)" not in text and action.default is not SUPPRESS and
                not action.required and
                (action.option_strings or
                 action.nargs in (OPTIONAL, ZERO_OR_MORE))):
            text += " (default: %(default)s)"
        return text


class MetavarTypeHelpFormatter(HelpFormatter):
    """Shows the type in the place of the value."""

    def _get_default_metavar_for_optional(self, action):
        return action.type.__name__

    def _get_default_metavar_for_positional(self, action):
        return action.type.__name__


# ---------------------------------------------------------------- arguments and groups

_ACTIONS = {
    None: _StoreAction, "store": _StoreAction,
    "store_const": _StoreConstAction, "store_true": _StoreTrueAction,
    "store_false": _StoreFalseAction, "append": _AppendAction,
    "append_const": _AppendConstAction, "count": _CountAction,
    "help": _HelpAction, "version": _VersionAction,
    "parsers": _SubParsersAction, "extend": _ExtendAction,
}


class _ActionsContainer:
    def __init__(self, description, prefix_chars, argument_default,
                 conflict_handler):
        self.description = description
        self.argument_default = argument_default
        self.prefix_chars = prefix_chars
        self.conflict_handler = conflict_handler
        self._registries = {"action": dict(_ACTIONS), "type": {None: None}}
        self._handler()
        self._actions = []
        self._option_string_actions = {}
        self._action_groups = []
        self._mutually_exclusive_groups = []
        self._defaults = {}
        self._has_negative_number_optionals = []

    def register(self, registry_name, value, object):
        self._registries.setdefault(registry_name, {})[value] = object

    def set_defaults(self, **kwargs):
        self._defaults.update(kwargs)
        for action in self._actions:
            if action.dest in kwargs:
                action.default = kwargs[action.dest]

    def get_default(self, dest):
        for action in self._actions:
            if action.dest == dest and action.default is not None:
                return action.default
        return self._defaults.get(dest, None)

    def add_argument(self, *args, **kwargs):
        """add_argument("name") or add_argument("-n", "--name"), with
        action, nargs, const, default, type, choices, required, help,
        metavar and dest."""
        chars = self.prefix_chars
        if not args or len(args) == 1 and args[0][0] not in chars:
            if args and "dest" in kwargs:
                raise ValueError("dest supplied twice for positional "
                                 "argument")
            kwargs = self._for_argument(*args, **kwargs)
        else:
            kwargs = self._for_option(*args, **kwargs)
        if "default" not in kwargs:
            dest = kwargs["dest"]
            if dest in self._defaults:
                kwargs["default"] = self._defaults[dest]
            elif self.argument_default is not None:
                kwargs["default"] = self.argument_default
        given = kwargs.pop("action", None)
        make = self._registries["action"].get(given, given)
        if not callable(make):
            raise ValueError('unknown action "' + str(given) + '"')
        action = make(**kwargs)
        kind = self._registries["type"].get(action.type, action.type)
        if kind is not None:
            if not callable(kind):
                raise ValueError(repr(kind) + " is not callable")
            if kind is FileType:
                raise ValueError(repr(kind) + " is a FileType class object, "
                                 "instance of it must be passed")
        # Whether the names for the usage fit the number of arguments.
        if hasattr(self, "_get_formatter"):
            try:
                HelpFormatter("", width=80)._format_args(action, None)
            except TypeError:
                raise ValueError("length of metavar tuple does not match "
                                 "nargs")
        return self._add_action(action)

    def _for_argument(self, dest, **kwargs):
        if "required" in kwargs:
            raise TypeError("'required' is an invalid argument for "
                            "positionals")
        nargs = kwargs.get("nargs")
        if nargs not in (OPTIONAL, ZERO_OR_MORE, REMAINDER, SUPPRESS):
            kwargs["required"] = True
        return dict(kwargs, dest=dest, option_strings=[])

    def _for_option(self, *args, **kwargs):
        chars = self.prefix_chars
        long = None
        for x in args:
            if x[0] not in chars:
                raise ValueError("invalid option string " + repr(x) +
                                 ": must start with a character " +
                                 repr(chars))
            if long is None and len(x) > 1 and x[1] in chars:
                long = x
        dest = kwargs.pop("dest", None)
        if dest is None:
            name = args[0] if long is None else long
            dest = name.lstrip(chars)
            if not dest:
                raise ValueError("dest= is required for options like " +
                                 repr(name))
            dest = dest.replace("-", "_")
        return dict(kwargs, dest=dest, option_strings=list(args))

    def add_argument_group(self, *args, **kwargs):
        group = _ArgumentGroup(self, *args, **kwargs)
        self._action_groups.append(group)
        return group

    def add_mutually_exclusive_group(self, **kwargs):
        group = _MutuallyExclusiveGroup(self, **kwargs)
        self._mutually_exclusive_groups.append(group)
        return group

    def _add_action(self, action):
        self._check_conflict(action)
        self._actions.append(action)
        action.container = self
        for x in action.option_strings:
            self._option_string_actions[x] = action
            if _is_negative_number(x):
                if not self._has_negative_number_optionals:
                    self._has_negative_number_optionals.append(True)
        return action

    def _remove_action(self, action):
        self._actions.remove(action)

    def _handler(self):
        if self.conflict_handler not in ("error", "resolve"):
            raise ValueError("invalid conflict_resolution value: " +
                             repr(self.conflict_handler))

    def _check_conflict(self, action):
        known = self._option_string_actions
        found = [(x, known[x]) for x in action.option_strings if x in known]
        if not found:
            return
        if self.conflict_handler == "error":
            raise ArgumentError(action, "conflicting option string" +
                                ("s" if len(found) > 1 else "") + ": " +
                                ", ".join([x for x, other in found]))
        for x, other in found:
            other.option_strings.remove(x)
            known.pop(x, None)
            if not other.option_strings:
                other.container._remove_action(other)

    def _add_container_actions(self, container):
        """Takes the arguments of another parser."""
        titles = {}
        for group in self._action_groups:
            if group.title in titles:
                raise ValueError("cannot merge actions - two groups are "
                                 f"named {group.title!r}")
            titles[group.title] = group
        places = {}
        for group in container._action_groups:
            if group.title not in titles:
                titles[group.title] = self.add_argument_group(
                    title=group.title, description=group.description,
                    conflict_handler=group.conflict_handler)
            for action in group._group_actions:
                places[action] = titles[group.title]
        for group in container._mutually_exclusive_groups:
            if group._container is container:
                target = self
            else:
                target = titles[group._container.title]
            mine = target.add_mutually_exclusive_group(
                required=group.required)
            for action in group._group_actions:
                places[action] = mine
        for action in container._actions:
            places.get(action, self)._add_action(action)


class _ArgumentGroup(_ActionsContainer):
    def __init__(self, container, title=None, description=None, **kwargs):
        if "prefix_chars" in kwargs:
            import warnings
            warnings.warn("The use of the undocumented 'prefix_chars' "
                          "parameter in ArgumentParser.add_argument_group() "
                          "is deprecated.", DeprecationWarning, 3)
        _ActionsContainer.__init__(
            self, description,
            kwargs.pop("prefix_chars", container.prefix_chars),
            kwargs.pop("argument_default", container.argument_default),
            kwargs.pop("conflict_handler", container.conflict_handler),
            **kwargs)
        self.title = title
        self._group_actions = []
        self._container = container
        self._registries = container._registries
        self._actions = container._actions
        self._option_string_actions = container._option_string_actions
        self._defaults = container._defaults
        self._has_negative_number_optionals = \
            container._has_negative_number_optionals
        self._mutually_exclusive_groups = container._mutually_exclusive_groups

    def _add_action(self, action):
        action = _ActionsContainer._add_action(self, action)
        self._group_actions.append(action)
        return action

    def _remove_action(self, action):
        _ActionsContainer._remove_action(self, action)
        self._group_actions.remove(action)


class _MutuallyExclusiveGroup(_ArgumentGroup):
    def __init__(self, container, required=False):
        _ArgumentGroup.__init__(self, container)
        self.required = required

    def _add_action(self, action):
        if action.required:
            raise ValueError("mutually exclusive arguments must be optional")
        action = self._container._add_action(action)
        self._group_actions.append(action)
        return action

    def _remove_action(self, action):
        self._container._remove_action(action)
        self._group_actions.remove(action)


def _digits(text):
    parts = text.split("_")
    return all([x.isdecimal() for x in parts])


def _is_negative_number(text):
    """-5, -1_000, -2.5 or -.5"""
    if text[:1] != "-":
        return False
    whole, point, part = text[1:].partition(".")
    if not point:
        return _digits(whole)
    return (not whole or _digits(whole)) and _digits(part)


# ---------------------------------------------------------------- the parser

class ArgumentParser(_AttributeHolder, _ActionsContainer):
    """Reads the arguments of a program."""

    def __init__(self, prog=None, usage=None, description=None, epilog=None,
                 parents=[], formatter_class=HelpFormatter, prefix_chars="-",
                 fromfile_prefix_chars=None, argument_default=None,
                 conflict_handler="error", add_help=True, allow_abbrev=True,
                 exit_on_error=True):
        _ActionsContainer.__init__(self, description, prefix_chars,
                                   argument_default, conflict_handler)
        if prog is None:
            from os import path
            prog = path.basename(_sys.argv[0])
        self.prog = prog
        self.usage = usage
        self.epilog = epilog
        self.formatter_class = formatter_class
        self.fromfile_prefix_chars = fromfile_prefix_chars
        self.add_help = add_help
        self.allow_abbrev = allow_abbrev
        self.exit_on_error = exit_on_error
        self._positionals = self.add_argument_group("positional arguments")
        self._optionals = self.add_argument_group("options")
        self._subparsers = None
        if add_help:
            x = "-" if "-" in prefix_chars else prefix_chars[0]
            self.add_argument(x + "h", x * 2 + "help", action="help",
                              default=SUPPRESS,
                              help="show this help message and exit")
        for parent in parents:
            if not isinstance(parent, ArgumentParser):
                raise TypeError("parents must be a list of ArgumentParser")
            self._add_container_actions(parent)
            self._defaults.update(parent._defaults)

    def _get_kwargs(self):
        return [("prog", self.prog), ("usage", self.usage),
                ("description", self.description),
                ("formatter_class", self.formatter_class),
                ("conflict_handler", self.conflict_handler),
                ("add_help", self.add_help)]

    def _add_action(self, action):
        if action.option_strings:
            self._optionals._add_action(action)
        else:
            self._positionals._add_action(action)
        return action

    def add_subparsers(self, **kwargs):
        """Commands, each with arguments of its own."""
        if self._subparsers is not None:
            raise ValueError("cannot have multiple subparser arguments")
        kwargs.setdefault("parser_class", type(self))
        if "title" in kwargs or "description" in kwargs:
            self._subparsers = self.add_argument_group(
                kwargs.pop("title", "subcommands"),
                kwargs.pop("description", None))
        else:
            self._subparsers = self._positionals
        if kwargs.get("prog") is None:
            formatter = self._get_formatter()
            formatter.add_usage(self.usage, self._get_positional_actions(),
                                self._mutually_exclusive_groups, "")
            kwargs["prog"] = formatter.format_help().strip()
        given = kwargs.pop("action", "parsers")
        make = self._registries["action"].get(given, given)
        action = make(option_strings=[], **kwargs)
        self._subparsers._add_action(action)
        return action

    def _get_positional_actions(self):
        return [x for x in self._actions if not x.option_strings]

    def _get_optional_actions(self):
        return [x for x in self._actions if x.option_strings]

    # ---------------------------------------------- reading

    def parse_args(self, args=None, namespace=None):
        """The values; the program ends when something is wrong."""
        found, more = self.parse_known_args(args, namespace)
        self._nothing_left(more)
        return found

    def _nothing_left(self, more):
        if more:
            message = "unrecognized arguments: " + " ".join(more)
            if self.exit_on_error:
                self.error(message)
            raise ArgumentError(None, message)

    def parse_known_args(self, args=None, namespace=None):
        """The values, and a list of the arguments that nobody knows."""
        return self._parse(args, namespace, False)

    def parse_intermixed_args(self, args=None, namespace=None):
        found, more = self.parse_known_intermixed_args(args, namespace)
        self._nothing_left(more)
        return found

    def parse_known_intermixed_args(self, args=None, namespace=None):
        others = self._get_positional_actions()
        if any(x.nargs in (PARSER, REMAINDER) for x in others):
            raise TypeError("parse_intermixed_args: positional arg with "
                            "nargs=" + [x for x in others if x.nargs in
                                        (PARSER, REMAINDER)][0].nargs)
        return self._parse(args, namespace, True)

    def _parse(self, args, namespace, mixed):
        args = _sys.argv[1:] if args is None else list(args)
        if namespace is None:
            namespace = Namespace()
        for action in self._actions:
            if (action.dest is not SUPPRESS and
                    not hasattr(namespace, action.dest) and
                    action.default is not SUPPRESS):
                setattr(namespace, action.dest, action.default)
        for dest, value in self._defaults.items():
            if not hasattr(namespace, dest):
                setattr(namespace, dest, value)
        if self.exit_on_error:
            try:
                more = _Reader(self, namespace, args, mixed).read()
            except ArgumentError as e:
                self.error(str(e))
        else:
            more = _Reader(self, namespace, args, mixed).read()
        if hasattr(namespace, _UNRECOGNIZED_ARGS_ATTR):
            more.extend(getattr(namespace, _UNRECOGNIZED_ARGS_ATTR))
            delattr(namespace, _UNRECOGNIZED_ARGS_ATTR)
        return namespace, more

    def convert_arg_line_to_args(self, arg_line):
        return [arg_line]

    def _get_value(self, action, text):
        kind = self._registries["type"].get(action.type, action.type)
        if kind is None:
            return text
        if not callable(kind):
            raise ArgumentError(action, repr(kind) + " is not callable")
        try:
            return kind(text)
        except ArgumentTypeError as e:
            raise ArgumentError(action, str(e))
        except (TypeError, ValueError):
            name = getattr(action.type, "__name__", repr(action.type))
            raise ArgumentError(action, "invalid " + name + " value: " +
                                repr(text))

    def _check_value(self, action, value):
        choices = action.choices
        if choices is None:
            return
        if isinstance(choices, str):
            choices = iter(choices)
        if value not in choices:
            raise ArgumentError(action, "invalid choice: " +
                                repr(str(value)) + " (choose from " +
                                ", ".join([repr(str(x))
                                           for x in action.choices]) + ")")

    def _get_values(self, action, texts):
        nargs = action.nargs
        is_option = action.option_strings
        if not texts and nargs == OPTIONAL:
            value = action.const if is_option else action.default
            if isinstance(value, str) and value is not SUPPRESS:
                value = self._get_value(action, value)
                self._check_value(action, value)
        elif not texts and nargs == ZERO_OR_MORE and not is_option:
            value = action.default
            if value is None:
                value = []
            else:
                self._check_value(action, value)
        elif len(texts) == 1 and nargs in (None, OPTIONAL):
            value = self._get_value(action, texts[0])
            self._check_value(action, value)
        elif nargs == SUPPRESS:
            value = SUPPRESS
        else:
            value = [self._get_value(action, x) for x in texts]
            if nargs == PARSER:
                self._check_value(action, value[0])
            elif nargs != REMAINDER:
                for x in value:
                    self._check_value(action, x)
        return value

    # ---------------------------------------------- help and errors

    def _get_formatter(self):
        return self.formatter_class(prog=self.prog)

    def format_usage(self):
        formatter = self._get_formatter()
        formatter.add_usage(self.usage, self._actions,
                            self._mutually_exclusive_groups)
        return formatter.format_help()

    def format_help(self):
        formatter = self._get_formatter()
        formatter.add_usage(self.usage, self._actions,
                            self._mutually_exclusive_groups)
        formatter.add_text(self.description)
        for group in self._action_groups:
            formatter.start_section(group.title)
            formatter.add_text(group.description)
            formatter.add_arguments(group._group_actions)
            formatter.end_section()
        formatter.add_text(self.epilog)
        return formatter.format_help()

    def print_usage(self, file=None):
        self._print_message(self.format_usage(),
                            _sys.stdout if file is None else file)

    def print_help(self, file=None):
        self._print_message(self.format_help(),
                            _sys.stdout if file is None else file)

    def _print_message(self, message, file=None):
        if message:
            if file is None:
                file = _sys.stderr
            try:
                file.write(message)
            except (AttributeError, OSError):
                pass

    def exit(self, status=0, message=None):
        if message:
            self._print_message(message, _sys.stderr)
        _sys.exit(status)

    def error(self, message):
        self.print_usage(_sys.stderr)
        self.exit(2, self.prog + ": error: " + message + "\n")

    def _warning(self, message):
        self._print_message(self.prog + ": warning: " + message + "\n",
                            _sys.stderr)


class _Reader:
    """Goes through the arguments once. Each of them is an option (O), a
    value (A), or the -- after which everything is a value (-)."""

    def __init__(self, parser, namespace, args, mixed):
        self.parser = parser
        self.namespace = namespace
        if parser.fromfile_prefix_chars is not None:
            args = self.from_files(args)
        self.args = args
        self.mixed = mixed
        self.seen = set()
        self.given = set()
        self.warned = set()
        self.more = []
        self.others = parser._get_positional_actions()
        self.against = {}
        for group in parser._mutually_exclusive_groups:
            members = group._group_actions
            for action in members:
                self.against.setdefault(action, []).extend(
                    [x for x in members if x is not action])

    def from_files(self, args):
        """@name stands for the lines of a file."""
        found = []
        for x in args:
            if not x or x[0] not in self.parser.fromfile_prefix_chars:
                found.append(x)
                continue
            try:
                with open(x[1:]) as file:
                    lines = []
                    for line in file.read().splitlines():
                        lines.extend(
                            self.parser.convert_arg_line_to_args(line))
            except OSError as e:
                raise ArgumentError(None, str(e))
            found.extend(self.from_files(lines))
        return found

    # ---------------------------------------------- what is an option?

    def option(self, text):
        """None for a value; else a list of what the option can be:
        (action or None, its name, "=" or "", the value after it)."""
        parser = self.parser
        known = parser._option_string_actions
        if not text or text[0] not in parser.prefix_chars:
            return None
        if text in known:
            return [(known[text], text, None, None)]
        if len(text) == 1:
            return None
        name, sign, value = text.partition("=")
        if sign and name in known:
            return [(known[name], name, sign, value)]
        found = self.like(text)
        if found:
            return found
        if (_is_negative_number(text) and
                not parser._has_negative_number_optionals):
            return None
        if " " in text:
            return None
        return [(None, text, None, None)]

    def like(self, text):
        """Options that begin like this, or -x with a value after it."""
        parser = self.parser
        chars = parser.prefix_chars
        found = []
        name, sign, value = text.partition("=")
        if not sign:
            sign = value = None
        if text[1] in chars:
            if parser.allow_abbrev:
                for x, action in parser._option_string_actions.items():
                    if x.startswith(name):
                        found.append((action, x, sign, value))
            return found
        for x, action in parser._option_string_actions.items():
            if x == text[:2]:
                found.append((action, x, "", text[2:]))
            elif parser.allow_abbrev and x.startswith(name):
                found.append((action, x, sign, value))
        return found

    # ---------------------------------------------- going through

    def read(self):
        args = self.args
        options = {}
        kinds = []
        for i, x in enumerate(args):
            if x == "--":
                kinds.append("-")
                kinds.extend("A" * (len(args) - i - 1))
                break
            found = self.option(x)
            if found is not None:
                options[i] = found
            kinds.append("A" if found is None else "O")
        self.kinds = "".join(kinds)
        self.options = options
        last = max(options) if options else -1
        at = 0
        while at <= last:
            # First the values in front of the next option.
            following = at
            while following not in options:
                following += 1
            if at != following and not self.mixed:
                end = self.take_others(at)
                if end > at:
                    at = end
                    continue
            if at not in options:
                self.more.extend([(x, "A") for x in args[at:following]])
                at = following
            at = self.take_option(at)
        if self.mixed:
            return self.end_mixed(at)
        at = self.take_others(at)
        self.more.extend([(x, "A") for x in args[at:]])
        self.check()
        return [x for x, kind in self.more]

    def end_mixed(self, at):
        """Values may stand between the options: they are only given out now,
        all at once."""
        kinds = self.kinds
        rest = [(x, kinds[at + i]) for i, x in enumerate(self.args[at:])]
        everything = self.more + rest
        self.args = [x for x, kind in everything if kind != "O"]
        self.kinds = "".join([kind for x, kind in everything if kind != "O"])
        end = self.take_others(0)
        left = self.args[end:]
        found = []
        place = 0
        for x, kind in everything:
            if kind == "O":
                found.append(x)
            else:
                if place >= end:
                    found.append(x)
                place += 1
        self.check()
        return found

    def take(self, action, texts, name=None):
        parser = self.parser
        self.seen.add(action)
        value = parser._get_values(action, texts)
        if action.option_strings or texts:
            self.given.add(action)
            for other in self.against.get(action, ()):
                if other in self.given:
                    raise ArgumentError(action, "not allowed with argument " +
                                        _name_of(other))
        if value is not SUPPRESS:
            action(parser, self.namespace, value, name)

    def take_option(self, at):
        """The option in this place with its values: where to go on."""
        found = self.options[at]
        if len(found) > 1:
            raise ArgumentError(None, "ambiguous option: " + self.args[at] +
                                " could match " +
                                ", ".join([x[1] for x in found]))
        action, name, sign, value = found[0]
        if action is None:
            self.more.append((self.args[at], "O"))
            return at + 1
        parser = self.parser
        chars = parser.prefix_chars
        todo = []
        while value is not None:
            many = _how_many(action, "A")
            if many == 1:
                todo.append((action, [value], name))
                break
            if many != 0 or name[1] in chars or value == "":
                raise ArgumentError(action, "ignored explicit argument " +
                                    repr(value))
            # -abc is the same as -a -b -c.
            if sign or value[0] in chars:
                raise ArgumentError(action, "ignored explicit argument " +
                                    repr(value))
            todo.append((action, [], name))
            name = name[0] + value[0]
            if name not in parser._option_string_actions:
                self.more.append((name[0] + value, "O"))
                break
            action = parser._option_string_actions[name]
            value = value[1:]
            if not value:
                value = None
            elif value[0] == "=":
                sign = "="
                value = value[1:]
            else:
                sign = ""
        end = at + 1
        if value is None:
            many = _how_many(action, self.kinds[at + 1:])
            end += many
            todo.append((action, self.args[at + 1:end], name))
        for action, texts, name in todo:
            if action.deprecated and name not in self.warned:
                self.warned.add(name)
                parser._warning("option '" + name + "' is deprecated")
            self.take(action, texts, name)
        return end

    def take_others(self, at):
        """The values in this place for the arguments without a name."""
        kinds = self.kinds[at:]
        counts = _counts(self.others, kinds)
        for action, many in zip(self.others, counts):
            texts = self.args[at:at + many]
            if action.nargs == PARSER:
                if self.kinds[at] == "-":
                    texts.remove("--")
            elif action.nargs != REMAINDER and \
                    "-" in self.kinds[at:at + many]:
                texts.remove("--")
            at += many
            if texts and action.deprecated:
                self.parser._warning("argument '" + action.dest +
                                     "' is deprecated")
            self.take(action, texts)
        self.others = self.others[len(counts):]
        return at

    def check(self):
        """Whether everything is there that has to be."""
        parser = self.parser
        namespace = self.namespace
        missing = []
        for action in parser._actions:
            if action in self.seen:
                continue
            if action.required:
                missing.append(_name_of(action))
            elif (isinstance(action.default, str) and
                    hasattr(namespace, action.dest) and
                    action.default is getattr(namespace, action.dest)):
                setattr(namespace, action.dest,
                        parser._get_value(action, action.default))
        if missing:
            raise ArgumentError(None, "the following arguments are "
                                "required: " + ", ".join(missing))
        for group in parser._mutually_exclusive_groups:
            if group.required and not any(x in self.given
                                          for x in group._group_actions):
                names = [_name_of(x) for x in group._group_actions
                         if x.help is not SUPPRESS]
                raise ArgumentError(None, "one of the arguments " +
                                    " ".join(names) + " is required")


def _spans(action, kinds, at):
    """The numbers of places that the argument can take from here on, the
    largest first. Arguments without a name take a -- along that stands
    beside their values."""
    nargs = action.nargs
    is_option = bool(action.option_strings)
    rest = kinds[at:]
    if is_option:
        rest = rest.partition("-")[0]
    if nargs == REMAINDER:
        return list(range(len(rest), -1, -1))
    if nargs is None or isinstance(nargs, int):
        # An option with a number takes everything, options too.
        fits = "AO" if is_option and nargs is not None else "A"
        many = 1 if nargs is None else nargs
        size = 0
        for i in range(many):
            if rest[size:size + 1] == "-":
                size += 1
            if size >= len(rest) or rest[size] not in fits:
                return []
            size += 1
        return [size + 1, size] if rest[size:size + 1] == "-" else [size]
    if nargs == SUPPRESS:
        return [1, 0] if rest[:1] == "-" else [0]
    first = 1 if rest[:1] == "-" else 0
    if nargs == OPTIONAL:
        if rest[first:first + 1] == "A":
            first += 1
            if rest[first:first + 1] == "-":
                first += 1
        return list(range(first, -1, -1))
    if nargs == PARSER:
        if rest[first:first + 1] != "A":
            return []
        return list(range(len(rest), first, -1))
    values = len(rest.partition("O")[0])
    if nargs == ZERO_OR_MORE:
        return list(range(values, -1, -1))
    if nargs != ONE_OR_MORE:
        raise ValueError("invalid nargs value")
    return list(range(values, first, -1)) if values > first else []


def _how_many(action, kinds):
    """How many places an option takes; an error when there are too few."""
    found = _spans(action, kinds, 0)
    if found:
        return found[0]
    nargs = action.nargs
    if nargs is None:
        message = "expected one argument"
    elif nargs == OPTIONAL:
        message = "expected at most one argument"
    elif nargs == ONE_OR_MORE:
        message = "expected at least one argument"
    else:
        message = "expected " + str(nargs) + " argument" + \
            ("" if nargs == 1 else "s")
    raise ArgumentError(action, message)


def _match(actions, kinds, at):
    """How many places each of these arguments takes, or None."""
    if not actions:
        return []
    for many in _spans(actions[0], kinds, at):
        rest = _match(actions[1:], kinds, at + many)
        if rest is not None:
            return [many] + rest
    return None


def _counts(actions, kinds):
    """The same for as many arguments as possible, from the first on."""
    for n in range(len(actions), 0, -1):
        found = _match(actions[:n], kinds, 0)
        if found is not None:
            end = sum(found)
            if end < len(kinds) and kinds[end] == "O":
                while found and not found[-1]:
                    found.pop()
            return found
    return []
