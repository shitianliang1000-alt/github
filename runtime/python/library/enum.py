"""Names for a fixed set of values."""

import sys
from types import MappingProxyType

__all__ = ["EnumType", "EnumMeta", "EnumDict", "Enum", "IntEnum", "StrEnum",
           "Flag", "IntFlag", "ReprEnum", "auto", "unique", "property",
           "verify", "member", "nonmember", "FlagBoundary", "STRICT",
           "CONFORM", "EJECT", "KEEP", "global_enum", "global_flag_repr",
           "global_enum_repr", "global_str", "EnumCheck", "CONTINUOUS",
           "NAMED_FLAGS", "UNIQUE", "pickle_by_global_name",
           "pickle_by_enum_name"]

_NOTHING = object()


class nonmember:
    """A value in the class that does not become a member."""

    def __init__(self, value):
        self.value = value


class member:
    """A value that becomes a member, whatever it is."""

    def __init__(self, value):
        self.value = value


class auto:
    """A member whose value _generate_next_value_ makes."""

    def __init__(self, value=_NOTHING):
        self.value = value

    def __repr__(self):
        value = "_auto_null" if self.value is _NOTHING else self.value
        return f"auto({value})"


# ---------------------------------------------------------------- how it is made

_RESERVED = ("_order_", "_generate_next_value_", "_numeric_repr_", "_missing_",
             "_ignore_", "_iter_member_", "_iter_member_by_value_",
             "_iter_member_by_def_", "_add_alias_", "_add_value_alias_")


def _is_sunder(name):
    return (len(name) > 2 and name[0] == name[-1] == "_" and name[1] != "_"
            and name[-2] != "_")


def _is_dunder(name):
    return (len(name) > 4 and name[:2] == name[-2:] == "__" and name[2] != "_"
            and name[-3] != "_")


# What the statements of the class fill: it knows which names are members.
class EnumDict(dict):
    def __init__(self, cls_name=None):
        super().__init__()
        self._cls_name = cls_name
        self._member_names = {}
        self._last_values = []
        self._ignore = []
        self._auto_called = False
        self._generate_next_value = None

    @property
    def member_names(self):
        return list(self._member_names)

    def _made(self, key, value):
        if value.value is not _NOTHING:
            return value.value
        self._auto_called = True
        value.value = self._generate_next_value(
            key, 1, len(self._member_names), self._last_values[:])
        return value.value

    def _is_plain(self, key, value):
        if self._cls_name and key.startswith(f"_{self._cls_name}__") \
                and not key.endswith("__"):
            return True
        if _is_dunder(key) or key in self._ignore:
            return True
        if isinstance(value, member):
            return False
        if isinstance(value, type):
            # A class that is written inside the enumeration.
            return (self._cls_name is not None and getattr(
                value, "__qualname__", "").endswith(
                    f"{self._cls_name}.{value.__name__}"))
        return (hasattr(value, "__get__") or hasattr(value, "__set__")
                or hasattr(value, "__delete__"))

    def __setitem__(self, key, value):
        if _is_sunder(key):
            if key not in _RESERVED:
                raise ValueError(f"_sunder_ names, such as {key!r}, are "
                                 "reserved for future Enum use")
            if key == "_generate_next_value_":
                if self._auto_called:
                    raise TypeError("_generate_next_value_ must be defined "
                                    "before members")
                self._generate_next_value = getattr(value, "__func__", value)
            elif key == "_ignore_":
                if isinstance(value, str):
                    value = value.replace(",", " ").split()
                else:
                    value = list(value)
                self._ignore = value
                already = set(value) & set(self._member_names)
                if already:
                    raise ValueError("_ignore_ cannot specify already set "
                                     f"names: {already!r}")
        elif key in self._member_names:
            raise TypeError(f"{key!r} already defined as {self[key]!r}")
        elif isinstance(value, nonmember):
            value = value.value
        elif not self._is_plain(key, value):
            if key in self:
                raise TypeError(f"{key!r} already defined as {self[key]!r}")
            if isinstance(value, member):
                value = value.value
            elif isinstance(value, auto):
                value = self._made(key, value)
            elif type(value) is tuple:
                value = tuple([self._made(key, x) if isinstance(x, auto)
                               else x for x in value])
            self._member_names[key] = None
            self._last_values.append(value)
        super().__setitem__(key, value)

    def update(self, members, **more_members):
        for name, value in dict(members, **more_members).items():
            self[name] = value


# Makes the members when the class is there, before its __init_subclass__.
class _Members:
    def __init__(self, values, kind, new_member, use_args):
        self.values = values
        self.kind = kind
        self.new_member = new_member
        self.use_args = use_args

    def __set_name__(self, cls, name):
        type.__delattr__(cls, name)
        for name, value in self.values.items():
            self.make(cls, name, value)

    def make(self, cls, name, value):
        args = value if isinstance(value, tuple) else (value,)
        if self.kind is tuple:
            args = (args,)
        x = self.new_member(cls, *args) if self.use_args \
            else self.new_member(cls)
        if not hasattr(x, "_value_"):
            if self.kind is object:
                x._value_ = value
            else:
                try:
                    x._value_ = self.kind(*args)
                except Exception as e:
                    raise TypeError("_value_ not set in __new__, unable to "
                                    "create it") from e
        value = x._value_
        x._name_ = name
        x.__objclass__ = cls
        x.__init__(*args)
        same = _known(cls, value)
        if same is None:
            x._sort_order_ = len(cls._member_names_)
            cls._new_member(x, value)
        else:
            x = same
        cls._member_map_[name] = x
        for base in cls.__mro__[1:]:
            old = base.__dict__.get(name)
            if isinstance(old, property):
                # The members still have what the base gives this name.
                type.__setattr__(cls, name, _both(old, name))
                break
        else:
            type.__setattr__(cls, name, x)
        try:
            cls._value2member_map_.setdefault(value, x)
        except TypeError:
            if same is None:
                cls._unhashable_values_.append((value, x))


def _both(old, name):
    new = property(old.fget, old.fset, old.fdel)
    new.name = name
    return new


# The member with this value, or None.
def _known(cls, value):
    try:
        return cls._value2member_map_.get(value)
    except TypeError:
        for other, x in cls._unhashable_values_:
            if other == value:
                return x
        return None


# What a class of the bases says that the values are: int, str …
def _kind_of_values(name, bases):
    found = []
    for base in bases:
        candidate = None
        for c in base.__mro__:
            if c is object:
                continue
            if isinstance(c, EnumType):
                if c._member_type_ is not object:
                    found.append(c._member_type_)
                    break
            elif (c.__module__ == "builtins" or "__new__" in c.__dict__
                    or "__dataclass_fields__" in c.__dict__):
                found.append(candidate or c)
                break
            else:
                candidate = candidate or c
    found = list(dict.fromkeys(found))
    if len(found) > 1:
        raise TypeError(f"too many data types for {name!r}: "
                        f"{{{', '.join([repr(c) for c in found])}}}")
    return found[0] if found else object


class EnumType(type):
    @classmethod
    def __prepare__(metacls, cls, bases, **kwds):
        if not bases:
            # Enum itself.
            return {}
        for base in bases:
            _check_open(cls, base)
        if not isinstance(bases[-1], EnumType):
            raise TypeError(
                "new enumerations should be created as "
                "`EnumName([mixin_type, ...] [data_type,] enum_type)`")
        ns = EnumDict(cls)
        ns._generate_next_value = bases[-1]._next_value_
        return ns

    def __new__(metacls, cls, bases, classdict, *, boundary=None, **kwds):
        if not bases:
            return super().__new__(metacls, cls, bases, classdict, **kwds)
        first = bases[-1]
        names = classdict._member_names
        order = classdict.get("_order_")
        ignore = classdict._ignore
        ns = {key: value for key, value in dict.items(classdict)
              if key not in names and key not in ignore
              and key not in ("_ignore_", "_order_")}
        wrong = set(names) & {"mro", ""}
        if wrong:
            raise ValueError("invalid enum member name(s) "
                             f"{','.join([repr(n) for n in wrong])}")
        next_value = ns.get("_generate_next_value_")
        if next_value is not None:
            ns["_generate_next_value_"] = staticmethod(next_value)
        kind = _kind_of_values(cls, bases)
        # The function that makes a member: one of the program, or of the
        # type of the values.
        new_member = ns.pop("__new__", None)
        use_args = True
        if new_member is not None:
            ns["__new_member__"] = new_member
        else:
            new_member = getattr(first, "__new_member__", None)
            if new_member is None:
                new_member = kind.__new__
                use_args = kind is not object
        ns.update(
            _member_names_=[], _member_map_={}, _value2member_map_={},
            _unhashable_values_=[], _member_type_=kind, _new_=new_member,
            _boundary_=boundary or getattr(first, "_boundary_", None),
            _next_value_=getattr(next_value, "__func__", next_value)
            or first._next_value_)
        ns["_members_"] = _Members({name: classdict[name] for name in names},
                                   kind, new_member, use_args)
        try:
            made = super().__new__(metacls, cls, bases, ns, **kwds)
        except RuntimeError as e:
            raise e.__cause__ or e
        for name in _own_methods(made):
            if name not in ns:
                for c in made.__mro__:
                    if c.__module__ == "builtins":
                        # The enumeration says how members are shown, not
                        # the type of their values.
                        type.__setattr__(made, name, getattr(first, name))
                        break
                    if name in c.__dict__:
                        break
        if order is not None:
            if isinstance(order, str):
                order = order.replace(",", " ").split()
            order = [name for name in order if name not in made._member_map_
                     or name in made._member_names_]
            if order != made._member_names_:
                raise TypeError("member order does not match _order_:\n"
                                f"  {made._member_names_!r}\n  {order!r}")
        return made

    def __init__(cls, *args, **kwds):
        pass

    def __call__(cls, value, names=_NOTHING, *values, module=None,
                 qualname=None, type=None, start=1, boundary=None):
        if cls._member_map_:
            if names is not _NOTHING:
                value = (value, names) + values
            return cls.__new__(cls, value)
        if names is _NOTHING and type is None:
            raise TypeError(f"{cls} has no members; specify `names=()` if you "
                            "meant to create a new, empty, enum")
        return _from_names(cls, value, () if names is _NOTHING else names,
                           module, qualname, type, start, boundary)

    def __bool__(cls):
        return True

    def __contains__(cls, value):
        return isinstance(value, cls) or cls._has_value(value)

    def __getitem__(cls, name):
        return cls._member_map_[name]

    def __iter__(cls):
        return iter([cls._member_map_[name] for name in cls._member_names_])

    def __reversed__(cls):
        return reversed([cls._member_map_[name]
                         for name in cls._member_names_])

    def __len__(cls):
        return len(cls._member_names_)

    @property
    def __members__(cls):
        return MappingProxyType(cls._member_map_)

    def __repr__(cls):
        return f"<{cls._what_} {cls.__name__!r}>"

    def __dir__(cls):
        names = {"__class__", "__contains__", "__doc__", "__getitem__",
                 "__iter__", "__len__", "__members__", "__module__",
                 "__name__", "__qualname__", *cls._member_names_}
        if cls._member_type_ is not object:
            names.update(dir(cls._member_type_))
        elif "__new_member__" not in cls.__dict__:
            names.add("__init_subclass__")
        return sorted(names)

    def __setattr__(cls, name, value):
        if name in cls.__dict__.get("_member_map_", ()):
            raise AttributeError(f"cannot reassign member {name!r}")
        super().__setattr__(name, value)

    def __delattr__(cls, name):
        if name in cls.__dict__.get("_member_map_", ()):
            raise AttributeError(f"{cls.__name__!r} cannot delete member "
                                 f"{name!r}.")
        super().__delattr__(name)


EnumMeta = EnumType


# The methods that members have from the enumeration, not from the type of
# their values.
def _own_methods(cls):
    if cls._what_ == "flag":
        return ("__repr__", "__str__", "__format__", "__or__", "__and__",
                "__xor__", "__ror__", "__rand__", "__rxor__", "__invert__")
    return "__repr__", "__str__", "__format__"


def _check_open(name, base):
    for c in base.__mro__:
        if isinstance(c, EnumType) and c._member_names_:
            raise TypeError(f"<enum {name!r}> cannot extend {c!r}")


# Enum("Color", "RED GREEN"): a class without a class statement.
def _from_names(cls, class_name, names, module, qualname, kind, start,
                boundary):
    bases = (cls,) if kind is None else (kind, cls)
    ns = type(cls).__prepare__(class_name, bases)
    if isinstance(names, str):
        names = names.replace(",", " ").split()
    if isinstance(names, (tuple, list)) and names \
            and isinstance(names[0], str):
        values = []
        for count, name in enumerate(names):
            value = ns._generate_next_value(name, start, count, values[:])
            values.append(value)
            ns[name] = value
    else:
        for item in names:
            if isinstance(item, str):
                ns[item] = names[item]
            else:
                name, value = item
                ns[name] = value
    ns["__module__"] = module or sys._getframe(2).f_globals["__name__"]
    if qualname is not None:
        ns["__qualname__"] = qualname
    return type(cls).__new__(type(cls), class_name, bases, ns,
                             boundary=boundary)


# ---------------------------------------------------------------- what members have

class property:
    """Like the usual one, but a member may have the same name."""

    def __init__(self, fget=None, fset=None, fdel=None, doc=None):
        self.fget = fget
        self.fset = fset
        self.fdel = fdel
        self.__doc__ = doc
        self.name = None
        self.clsname = None

    def __set_name__(self, owner, name):
        self.name = name
        self.clsname = owner.__name__

    def __get__(self, instance, owner=None):
        if instance is not None and self.fget is not None:
            return self.fget(instance)
        found = owner._member_map_.get(self.name) if instance is None \
            else None
        if found is None:
            raise AttributeError(f"{owner!r} has no attribute {self.name!r}")
        return found

    def __set__(self, instance, value):
        if self.fset is None:
            raise AttributeError(f"<enum {self.clsname!r}> cannot set "
                                 f"attribute {self.name!r}")
        self.fset(instance, value)

    def __delete__(self, instance):
        if self.fdel is None:
            raise AttributeError(f"<enum {self.clsname!r}> cannot delete "
                                 f"attribute {self.name!r}")
        self.fdel(instance)

    def setter(self, fset):
        return type(self)(self.fget, fset, self.fdel)

    def deleter(self, fdel):
        return type(self)(self.fget, self.fset, fdel)


class Enum(metaclass=EnumType):
    _what_ = "enum"
    _member_names_ = []
    _member_map_ = {}
    _value2member_map_ = {}
    _unhashable_values_ = []
    _member_type_ = object

    def __new__(cls, value):
        if type(value) is cls:
            return value
        found = _known(cls, value)
        if found is not None:
            return found
        try:
            found = cls._missing_(value)
        except ValueError:
            raise
        except Exception as e:
            e.__context__ = _not_valid(cls, value)
            raise e
        if isinstance(found, cls) or cls._lets_out(found):
            return found
        if found is None:
            raise _not_valid(cls, value)
        e = TypeError(f"error in {cls.__name__}._missing_: returned {found!r} "
                      "instead of None or a valid member")
        e.__context__ = _not_valid(cls, value)
        raise e

    def __init__(self, *args, **kwds):
        pass

    def _generate_next_value_(name, start, count, last_values):
        if not last_values:
            return start
        try:
            last = max(last_values)
        except TypeError:
            raise TypeError("unable to sort non-numeric values") from None
        try:
            return last + 1
        except TypeError:
            raise TypeError(f"unable to increment {last!r}") from None

    @classmethod
    def _missing_(cls, value):
        return None

    @classmethod
    def _lets_out(cls, value):
        return False

    @classmethod
    def _has_value(cls, value):
        return _known(cls, value) is not None

    @classmethod
    def _new_member(cls, x, value):
        cls._member_names_.append(x._name_)

    def _add_alias_(self, name):
        cls = type(self)
        if name in cls._member_map_:
            if cls._member_map_[name] is not self:
                raise NameError(f"{name!r} is already bound: "
                                f"{cls._member_map_[name]!r}")
            return
        type.__setattr__(cls, name, self)
        cls._member_map_[name] = self

    def _add_value_alias_(self, value):
        cls = type(self)
        old = _known(cls, value)
        if old is not None:
            if old is not self:
                raise ValueError(f"{value!r} is already bound: {old!r}")
            return
        try:
            cls._value2member_map_[value] = self
        except TypeError:
            cls._unhashable_values_.append((value, self))

    def __repr__(self):
        return (f"<{self.__class__.__name__}.{self._name_}: "
                f"{self._value_!r}>")

    def __str__(self):
        return f"{self.__class__.__name__}.{self._name_}"

    def __format__(self, format_spec):
        return str.__format__(str(self), format_spec)

    def __dir__(self):
        found = {"__class__", "__doc__", "__eq__", "__hash__", "__module__"}
        if type(self)._member_type_ is not object:
            found |= set(object.__dir__(self))
        for name in getattr(self, "__dict__", ()):
            if name[0] != "_":
                found.add(name)
        for cls in type(self).__mro__:
            for name, x in cls.__dict__.items():
                if name[0] == "_" or name in self._member_map_:
                    continue
                found.add(name)
        return sorted(found)

    def __hash__(self):
        return hash(self._name_)

    def __copy__(self):
        return self

    def __deepcopy__(self, memo):
        return self

    @property
    def name(self):
        return self._name_

    @property
    def value(self):
        return self._value_


Enum._next_value_ = staticmethod(Enum.__dict__["_generate_next_value_"])


def _not_valid(cls, value):
    return ValueError(f"{value!r} is not a valid {cls.__qualname__}")


class ReprEnum(Enum):
    """Members are written the way of their values."""


class IntEnum(int, ReprEnum):
    pass


class StrEnum(str, ReprEnum):
    def __new__(cls, *values):
        if len(values) > 3:
            raise TypeError(f"too many arguments for str(): {values!r}")
        if not isinstance(values[0], str):
            raise TypeError(f"{values[0]!r} is not a string")
        if len(values) >= 2 and not isinstance(values[1], str):
            raise TypeError(f"encoding must be a string, not {values[1]!r}")
        if len(values) == 3 and not isinstance(values[2], str):
            raise TypeError(f"errors must be a string, not {values[2]!r}")
        value = str(*values)
        x = str.__new__(cls, value)
        x._value_ = value
        return x

    def _generate_next_value_(name, start, count, last_values):
        return name.lower()


IntEnum.__str__ = int.__repr__
IntEnum.__format__ = int.__format__
StrEnum.__str__ = str.__str__
StrEnum.__format__ = str.__format__


def unique(enumeration):
    """Says that there may not be two names for one value."""
    twice = [f"{name} -> {x._name_}"
             for name, x in enumeration._member_map_.items()
             if name != x._name_]
    if twice:
        raise ValueError(f"duplicate values found in {enumeration!r}: "
                         f"{', '.join(twice)}")
    return enumeration


# ---------------------------------------------------------------- flags

class FlagBoundary(StrEnum):
    """What happens to bits that no member has."""

    STRICT = auto()
    CONFORM = auto()
    EJECT = auto()
    KEEP = auto()


STRICT, CONFORM, EJECT, KEEP = FlagBoundary


def _bits(value):
    return [1 << i for i in range(value.bit_length()) if value >> i & 1]


# 5 of three bits: '0b0 101'; -5: '0b1 011'
def _binary(value, size):
    sign = "0"
    if value < 0:
        sign = "1"
        value = (1 << max(size, (~value).bit_length())) + value
        return f"0b{sign} {value:0{size}b}"
    return f"0b{sign} {value:0{size}b}"


class Flag(Enum, boundary=STRICT):
    def _generate_next_value_(name, start, count, last_values):
        if not last_values:
            return start if start is not None else 1
        last = max(last_values)
        try:
            return 1 << last.bit_length()
        except Exception:
            raise TypeError(f"invalid flag value {last!r}") from None

    @classmethod
    def _new_member(cls, x, value):
        if isinstance(value, int):
            if value > 0 and value & value - 1 == 0:
                cls._member_names_.append(x._name_)
                cls._singles_mask_ |= value
            if value > 0:
                cls._flag_mask_ |= value
                cls._all_bits_ = (1 << cls._flag_mask_.bit_length()) - 1
        elif cls._member_type_ is object:
            raise TypeError(f"{value!r} is not a flag") from None

    @classmethod
    def _lets_out(cls, value):
        return cls._boundary_ is EJECT and isinstance(value, int)

    @classmethod
    def _has_value(cls, value):
        try:
            return _known(cls, value) is not None \
                or isinstance(cls._missing_(value), cls)
        except ValueError:
            return False

    # In the order in which the class has them.
    @classmethod
    def _iter_member_(cls, value):
        for name in cls._member_names_:
            if cls._member_map_[name]._value_ & value:
                yield cls._member_map_[name]

    @classmethod
    def _missing_(cls, value):
        if not isinstance(value, int):
            raise _not_valid(cls, value)
        mask = cls._flag_mask_
        every = cls._all_bits_
        if not ~every <= value <= every or value & (every ^ mask):
            if cls._boundary_ is STRICT:
                size = max(value.bit_length(), mask.bit_length())
                raise ValueError(
                    f"{cls!r} invalid value {value!r}\n"
                    f"    given {_binary(value, size)}\n"
                    f"  allowed {_binary(mask, size)}")
            if cls._boundary_ is EJECT:
                return value
            if cls._boundary_ is CONFORM:
                value &= mask
            elif value < 0:
                value += max(every + 1, 1 << value.bit_length())
        if value < 0:
            if cls._boundary_ is KEEP:
                value += every + 1
            else:
                value &= cls._singles_mask_
        found = cls._value2member_map_.get(value)
        if found is not None:
            return found
        if cls._member_type_ is object:
            x = object.__new__(cls)
        else:
            x = cls._member_type_.__new__(cls, value)
        x._value_ = value
        names = [m._name_ for m in cls._iter_member_(value)]
        more = value & ~mask
        if names and more:
            names.append(cls._numeric_repr_(more))
        x._name_ = "|".join(names) if names else None
        return cls._value2member_map_.setdefault(value, x)

    def __contains__(self, other):
        if not isinstance(other, self.__class__):
            raise TypeError("unsupported operand type(s) for 'in': "
                            f"{type(other).__qualname__!r} and "
                            f"{self.__class__.__qualname__!r}")
        return other._value_ & self._value_ == other._value_

    def __iter__(self):
        yield from self._iter_member_(self._value_)

    def __len__(self):
        return self._value_.bit_count()

    def __repr__(self):
        name = "" if self._name_ is None else "." + self._name_
        return f"<{self.__class__.__name__}{name}: {self._value_!r}>"

    def __str__(self):
        if self._name_ is None:
            return f"{self.__class__.__name__}({self._value_!r})"
        return f"{self.__class__.__name__}.{self._name_}"

    def __bool__(self):
        return bool(self._value_)

    # The number of the other side, or NotImplemented.
    def _number(self, other):
        if isinstance(other, self.__class__):
            return other._value_
        if self._member_type_ is not object \
                and isinstance(other, self._member_type_):
            return other
        return NotImplemented

    def __or__(self, other):
        other = self._number(other)
        if other is NotImplemented:
            return other
        return self.__class__(self._value_ | other)

    def __and__(self, other):
        other = self._number(other)
        if other is NotImplemented:
            return other
        return self.__class__(self._value_ & other)

    def __xor__(self, other):
        other = self._number(other)
        if other is NotImplemented:
            return other
        return self.__class__(self._value_ ^ other)

    def __invert__(self):
        if self._boundary_ in (EJECT, KEEP):
            return self.__class__(~self._value_)
        return self.__class__(self._singles_mask_ & ~self._value_)

    __ror__ = __or__
    __rand__ = __and__
    __rxor__ = __xor__


Flag._what_ = "flag"
Flag._numeric_repr_ = staticmethod(repr)
# All bits that members have, the bits that have a member of their own, and
# those up to the highest one.
Flag._flag_mask_ = Flag._singles_mask_ = Flag._all_bits_ = 0


class IntFlag(int, ReprEnum, Flag, boundary=KEEP):
    pass


IntFlag.__str__ = int.__repr__
IntFlag.__format__ = int.__format__


def show_flag_values(value):
    return _bits(value)


# ---------------------------------------------------------------- checks

class EnumCheck(StrEnum):
    CONTINUOUS = "no skipped integer values"
    NAMED_FLAGS = "multi-flag aliases may not contain unnamed flags"
    UNIQUE = "one name per value"


CONTINUOUS, NAMED_FLAGS, UNIQUE = EnumCheck


class verify:
    def __init__(self, *checks):
        self.checks = checks

    def __call__(self, enumeration):
        cls = enumeration
        for check in self.checks:
            if check is UNIQUE:
                twice = [f"{name} -> {x._name_}"
                         for name, x in cls._member_map_.items()
                         if name != x._name_]
                if twice:
                    raise ValueError("aliases found in "
                                     f"{cls!r}: {', '.join(twice)}")
            elif check is CONTINUOUS:
                values = sorted({x._value_ for x in cls})
                if len(values) < 2:
                    continue
                if issubclass(cls, Flag):
                    lacking = [1 << i for i in range(
                        values[0].bit_length(), values[-1].bit_length() - 1)
                        if 1 << i not in values]
                else:
                    lacking = [i for i in range(values[0] + 1, values[-1])
                               if i not in values]
                if lacking:
                    text = ", ".join([str(i) for i in lacking])
                    raise ValueError(f"invalid {cls._what_} {cls.__name__!r}: "
                                     f"missing values {text}"[:256])
            elif check is NAMED_FLAGS:
                wrong = []
                lacking = 0
                for name, x in cls._member_map_.items():
                    more = x._value_ & ~cls._singles_mask_
                    if name == x._name_ and x._value_ > 0 and more:
                        wrong.append(name)
                        lacking |= more
                if wrong:
                    if len(wrong) == 1:
                        text = f"alias {wrong[0]} is missing"
                    else:
                        text = (f"aliases {', '.join(wrong[:-1])} and "
                                f"{wrong[-1]} are missing")
                    n = len(_bits(lacking))
                    raise ValueError(
                        f"invalid Flag {cls.__name__!r}: {text} "
                        + (f"value 0x{lacking:x}" if n == 1 else
                           f"combined values of 0x{lacking:x}")
                        + " [use enum.show_flag_values(value) for details]")
        return enumeration


# ---------------------------------------------------------------- global_enum

def global_enum_repr(self):
    return f"{type(self).__module__.split('.')[-1]}.{self._name_}"


def global_flag_repr(self):
    module = type(self).__module__.split(".")[-1]
    if self._name_ is None:
        return f"{module}.{type(self).__name__}({self._value_!r})"
    return "|".join([f"{module}.{name}" for name in self._name_.split("|")])


def global_str(self):
    if self._name_ is None:
        return f"{type(self).__name__}({self._value_!r})"
    return self._name_


def global_enum(cls, update_str=False):
    cls.__repr__ = global_flag_repr if issubclass(cls, Flag) \
        else global_enum_repr
    if not issubclass(cls, ReprEnum) or update_str:
        cls.__str__ = global_str
    sys.modules[cls.__module__].__dict__.update(cls.__members__)
    return cls


def pickle_by_global_name(self, proto):
    return self.name


def pickle_by_enum_name(self, proto):
    return getattr, (self.__class__, self._name_)
