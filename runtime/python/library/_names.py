"""Numbers that have names, as those that the module enum makes, for modules
in which nothing else needs enum."""


class KindOfNumbers(type):
    """What such a class has in common with the classes of enum. Its _names
    are texts with one number after the other from _first on, or a dict."""

    def __init__(cls, name, bases, members):
        cls._all = made = []
        names = members.get("_names", ())
        if not isinstance(names, dict):
            names = {x: i for i, x in enumerate(names, members["_first"])}
        for name, i in names.items():
            x = int.__new__(cls, i)
            x.name = x._name_ = name
            x._value_ = i
            type.__setattr__(cls, name, x)
            made.append(x)

    def __call__(cls, value):
        for x in cls._all:
            if x == value:
                return x
        raise ValueError(repr(value) + " is not a valid " + cls.__name__)

    def __iter__(cls):
        return iter(cls._all)

    def __reversed__(cls):
        return reversed(cls._all)

    def __len__(cls):
        return len(cls._all)

    def __contains__(cls, value):
        return value in cls._all

    def __getitem__(cls, name):
        for x in cls._all:
            if x.name == name:
                return x
        raise KeyError(name)

    def __repr__(cls):
        return "<enum " + repr(cls.__name__) + ">"

    @property
    def __members__(cls):
        return {x.name: x for x in cls._all}


class Number(int):
    """A number that shows its name."""

    def __repr__(self):
        return "<" + type(self).__name__ + "." + self.name + ": " + \
            str(int(self)) + ">"

    def __str__(self):
        return str(int(self))

    @property
    def value(self):
        return int(self)

    def __reduce__(self):
        return type(self), (int(self),)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self
