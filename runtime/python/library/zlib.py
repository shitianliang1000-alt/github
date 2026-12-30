"""Packs and unpacks bytes, compatible with zlib and gzip."""

import _digests
import _zlib
from _digests import adler32 as _adler32

DEFLATED = 8
DEF_BUF_SIZE = 16384
DEF_MEM_LEVEL = 8
MAX_WBITS = 15
ZLIB_VERSION = "1.3.1"
ZLIB_RUNTIME_VERSION = "1.3.1"
Z_NO_COMPRESSION = 0
Z_BEST_SPEED = 1
Z_BEST_COMPRESSION = 9
Z_DEFAULT_COMPRESSION = -1
Z_DEFAULT_STRATEGY = 0
Z_FILTERED = 1
Z_HUFFMAN_ONLY = 2
Z_RLE = 3
Z_FIXED = 4
Z_NO_FLUSH = 0
Z_PARTIAL_FLUSH = 1
Z_SYNC_FLUSH = 2
Z_FULL_FLUSH = 3
Z_FINISH = 4
Z_BLOCK = 5
Z_TREES = 6


class error(Exception):
    __module__ = "zlib"


def crc32(data, value=0, /):
    return _digests.crc32(data, value & 0xFFFFFFFF)


def adler32(data, value=1, /):
    return _adler32(data, value & 0xFFFFFFFF)


def _is_width(wbits, reads):
    if reads:
        return (wbits in (0, 32) or 8 <= wbits <= 15 or -15 <= wbits <= -8 or
                24 <= wbits <= 31 or 40 <= wbits <= 47)
    return 9 <= wbits <= 15 or -15 <= wbits <= -9 or 25 <= wbits <= 31 or wbits == 8


def compress(data, /, level=Z_DEFAULT_COMPRESSION, wbits=MAX_WBITS):
    if not -1 <= level <= 9:
        raise error("Bad compression level")
    if not _is_width(wbits, False):
        raise error("Error -2 while compressing data: inconsistent stream state")
    return _zlib.pack(_zlib.packer(level, wbits, 8, 0, None), data, Z_FINISH)


def decompress(data, /, wbits=MAX_WBITS, bufsize=DEF_BUF_SIZE):
    bufsize = int(bufsize)
    if bufsize < 0:
        raise ValueError("bufsize must be non-negative")
    if not _is_width(wbits, True):
        raise error("Error -2 while preparing to decompress data: "
                    "inconsistent stream state")
    found = _unpacked(_zlib.unpacker(wbits, None), data, 0)
    if found[2] != 0:
        raise error("Error -5 while decompressing data: "
                    "incomplete or truncated stream")
    return found[0]


def _unpacked(state, data, most):
    found = _zlib.unpack(state, data, most)
    if found is None:
        raise error("Error 2 while decompressing data")
    if isinstance(found, str):
        raise error("Error -3 while decompressing data: " + found)
    return found


class Compress:
    __module__ = "zlib"

    def __init__(self, state):
        self._state = state

    def compress(self, data, /):
        if self._state is None:
            raise error("Error -2 while compressing data: "
                        "inconsistent stream state")
        return _zlib.pack(self._state, data, Z_NO_FLUSH)

    def flush(self, mode=Z_FINISH, /):
        if mode == Z_NO_FLUSH:
            return b""
        if self._state is None:
            raise error("Error -2 while flushing: inconsistent stream state")
        found = _zlib.pack(self._state, b"", mode)
        if mode == Z_FINISH:
            self._state = None
        return found

    def copy(self):
        if self._state is None:
            raise ValueError("Inconsistent stream state")
        return Compress(_zlib.copy(self._state))

    __copy__ = copy

    def __deepcopy__(self, memo, /):
        return self.copy()


class Decompress:
    __module__ = "zlib"

    def __init__(self, state):
        self._state = state
        self._rest = b""
        self.unused_data = b""
        self.unconsumed_tail = b""
        self.eof = False

    def decompress(self, data, /, max_length=0):
        max_length = int(max_length)
        if max_length < 0:
            raise ValueError("max_length must be non-negative")
        data = bytes(data)
        if self.eof:
            self.unused_data += data
            self.unconsumed_tail = b""
            return b""
        if self._rest:
            data = self._rest + data
            self._rest = b""
        found, left, how = _unpacked(self._state, data, max_length)
        tail = data[len(data) - left:]
        self.unconsumed_tail = b""
        if how == 0:
            self.eof = True
            self.unused_data += tail
        elif how == 1:
            self._rest = tail
        else:
            self.unconsumed_tail = tail
        return found

    def flush(self, length=DEF_BUF_SIZE, /):
        if length <= 0:
            raise ValueError("length must be greater than zero")
        return self.decompress(self.unconsumed_tail)

    def copy(self):
        other = Decompress(_zlib.copy(self._state))
        other._rest = self._rest
        other.unused_data = self.unused_data
        other.unconsumed_tail = self.unconsumed_tail
        other.eof = self.eof
        return other

    __copy__ = copy

    def __deepcopy__(self, memo, /):
        return self.copy()


def compressobj(level=Z_DEFAULT_COMPRESSION, method=DEFLATED, wbits=MAX_WBITS,
                memLevel=DEF_MEM_LEVEL, strategy=Z_DEFAULT_STRATEGY, zdict=None):
    if not (-1 <= level <= 9 and method == DEFLATED and 1 <= memLevel <= 9 and
            0 <= strategy <= 4 and _is_width(wbits, False)):
        raise ValueError("Invalid initialization option")
    return Compress(_zlib.packer(level, wbits, memLevel, strategy, zdict))


def decompressobj(wbits=MAX_WBITS, zdict=b""):
    if not _is_width(wbits, True):
        raise ValueError("Invalid initialization option")
    return Decompress(_zlib.unpacker(wbits, zdict or None))
