"""More kinds of containers: Counter, defaultdict, deque, namedtuple …"""

from . import abc
from ._chain import ChainMap
from ._counter import Counter
from ._deque import deque
from ._dicts import OrderedDict, defaultdict
from ._named import namedtuple
from ._user import UserDict, UserList, UserString

__all__ = ["ChainMap", "Counter", "OrderedDict", "UserDict", "UserList",
           "UserString", "defaultdict", "deque", "namedtuple"]
