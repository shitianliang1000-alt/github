"""namedtuple."""

from keyword import iskeyword


def namedtuple(typename, field_names, *, rename=False, defaults=None,
               module=None):
    if isinstance(field_names, str):
        field_names = field_names.replace(",", " ").split()
    field_names = list(map(str, field_names))
    typename = str(typename)
    if rename:
        seen = set()
        for i, name in enumerate(field_names):
            if (not name.isidentifier() or iskeyword(name) or
                    name.startswith("_") or name in seen):
                field_names[i] = f"_{i}"
            seen.add(name)
    for name in [typename] + field_names:
        if not name.isidentifier():
            raise ValueError("Type names and field names must be valid "
                             f"identifiers: {name!r}")
        if iskeyword(name):
            raise ValueError("Type names and field names cannot be a "
                             f"keyword: {name!r}")
    seen = set()
    for name in field_names:
        if name.startswith("_") and not rename:
            raise ValueError("Field names cannot start with an underscore: "
                             f"{name!r}")
        if name in seen:
            raise ValueError(f"Encountered duplicate field name: {name!r}")
        seen.add(name)
    fields = tuple(field_names)
    size = len(fields)
    field_defaults = {}
    if defaults is not None:
        defaults = tuple(defaults)
        if len(defaults) > size:
            raise TypeError("Got more default values than field names")
        field_defaults = dict(zip(fields[size - len(defaults):], defaults))

    def __new__(_cls, *args, **kwargs):
        if len(args) == size and not kwargs:
            return tuple.__new__(_cls, args)
        if len(args) > size:
            least = size - len(field_defaults)
            takes = f"{size + 1}"
            if field_defaults:
                takes = f"from {least + 1} to {size + 1}"
            raise TypeError(
                f"{typename}.__new__() takes {takes} positional "
                f"argument{'s' if size else ''} but {len(args) + 1} were given")
        values = list(args)
        missing = []
        for name in fields[len(args):]:
            if name in kwargs:
                values.append(kwargs.pop(name))
            elif name in field_defaults:
                values.append(field_defaults[name])
            else:
                missing.append(repr(name))
        for name in kwargs:
            if name in fields:
                raise TypeError(f"{typename}.__new__() got multiple values "
                                f"for argument {name!r}")
            raise TypeError(f"{typename}.__new__() got an unexpected keyword "
                            f"argument {name!r}")
        if missing:
            many = len(missing)
            if many > 1:
                missing[-1] = "and " + missing[-1]
            names = (" " if many == 2 else ", ").join(missing)
            raise TypeError(
                f"{typename}.__new__() missing {many} required positional "
                f"argument{'s' if many > 1 else ''}: {names}")
        return tuple.__new__(_cls, values)

    @classmethod
    def _make(cls, iterable):
        values = tuple(iterable)
        if len(values) != size:
            raise TypeError(f"Expected {size} arguments, got {len(values)}")
        return tuple.__new__(cls, values)

    def _replace(self, /, **kwds):
        result = self._make(map(kwds.pop, fields, self))
        if kwds:
            raise TypeError(f"Got unexpected field names: {list(kwds)!r}")
        return result

    def __repr__(self):
        shown = ", ".join([f"{name}={value!r}"
                           for name, value in zip(fields, self)])
        return f"{self.__class__.__name__}({shown})"

    def _asdict(self):
        return dict(zip(self._fields, self))

    def __getnewargs__(self):
        return tuple(self)

    space = {
        "__doc__": f"{typename}({', '.join(fields)})",
        "__slots__": (),
        "_fields": fields,
        "_field_defaults": field_defaults,
        "__new__": __new__,
        "_make": _make,
        "_replace": _replace,
        "__replace__": _replace,
        "__repr__": __repr__,
        "_asdict": _asdict,
        "__getnewargs__": __getnewargs__,
        "__match_args__": fields,
        "__module__": module or "__main__",
    }
    for i, name in enumerate(fields):
        space[name] = _field(i)
    return type(typename, (tuple,), space)


def _field(i):
    return property(lambda self: self[i])
