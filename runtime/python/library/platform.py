"""What the program runs on."""

import os
import sys

__copyright__ = ""
__version__ = "1.0.8"


def uname():
    global _uname
    if _uname is None:
        _uname = uname_result(*_read_uname())
    return _uname


_uname = None


def _read_uname():
    if os.name == "nt":
        name = os.environ.get("COMPUTERNAME", "")
        machine = os.environ.get("PROCESSOR_ARCHITEW6432") or \
            os.environ.get("PROCESSOR_ARCHITECTURE", "")
        release, version = _windows()
        return "Windows", name, release, version, machine
    found = os.uname()
    return found[0], found[1], found[2], found[3], found[4]


def _windows():
    """The release and version, as the command ver shows them."""
    from _os import uname
    found = uname()
    version = str(found[2])
    parts = version.split(".")
    release = parts[0]
    if len(parts) > 2 and parts[0] == "10" and parts[2].isdecimal():
        release = "11" if int(parts[2]) >= 22000 else "10"
    return release, version


class uname_result(tuple):
    _fields = ("system", "node", "release", "version", "machine")

    def __new__(cls, system, node, release, version, machine):
        return tuple.__new__(cls, (system, node, release, version, machine))

    system = property(lambda self: tuple.__getitem__(self, 0))
    node = property(lambda self: tuple.__getitem__(self, 1))
    release = property(lambda self: tuple.__getitem__(self, 2))
    version = property(lambda self: tuple.__getitem__(self, 3))
    machine = property(lambda self: tuple.__getitem__(self, 4))

    @property
    def processor(self):
        if self.system == "Windows":
            return os.environ.get("PROCESSOR_IDENTIFIER", self.machine)
        if self.system == "Darwin":
            return "arm" if self.machine == "arm64" else "i386"
        return self.machine

    def __iter__(self):
        return iter([tuple.__getitem__(self, i) for i in range(5)] +
                    [self.processor])

    def __getitem__(self, i):
        return tuple(iter(self))[i]

    def __len__(self):
        return 6

    def _asdict(self):
        return dict(zip(self._fields, self))

    def __repr__(self):
        return "uname_result(" + ", ".join(
            [a + "=" + repr(b) for a, b in zip(self._fields, self)]) + ")"


def system():
    return uname().system


def node():
    return uname().node


def release():
    return uname().release


def version():
    return uname().version


def machine():
    return uname().machine


def processor():
    return uname().processor


def architecture(executable=None, bits="", linkage=""):
    if os.name == "nt":
        return "64bit", "WindowsPE"
    return "64bit", "Mach-O" if sys.platform == "darwin" else "ELF"


def platform(aliased=False, terse=False):
    """All of it in one text."""
    system, node, release, version, machine, processor = uname()
    if system == "Windows":
        parts = ["Windows", release] if terse else \
            ["Windows", release, version, "SP0"]
    elif system == "Linux":
        parts = ["Linux", release, machine, "with", "".join(libc_ver())]
    else:
        if system == "Darwin":
            found = mac_ver()[0]
            system = "macOS" if found else system
            release = found or release
        parts = [system, release] if terse else \
            [system, release, machine, processor, *architecture()]
    text = "-".join([x.strip() for x in parts if x])
    for c in ' /\\:;"()':
        text = text.replace(c, "_" if c in " " else "-")
    while "--" in text:
        text = text.replace("--", "-")
    return text.replace("unknown", "").rstrip("-")


def libc_ver(executable=None, lib="", version="", chunksize=16384):
    if sys.platform != "linux":
        return lib, version
    # Programs of Osumium do not need one; this is the one of the system.
    for folder in ("/lib/x86_64-linux-gnu", "/lib/aarch64-linux-gnu",
                   "/lib64", "/usr/lib"):
        try:
            with open(folder + "/libc.so.6", "rb") as f:
                data = f.read()
        except OSError:
            continue
        at = data.find(b"stable release version ")
        if at >= 0:
            end = data.find(b".\n", at)
            return "glibc", data[at + 23:end].decode("latin-1")
    return lib, version


def mac_ver(release="", versioninfo=("", "", ""), machine=""):
    if sys.platform != "darwin":
        return release, versioninfo, machine
    try:
        with open("/System/Library/CoreServices/SystemVersion.plist",
                  encoding="utf-8") as f:
            text = f.read()
    except OSError:
        return release, versioninfo, machine
    at = text.find("<key>ProductVersion</key>")
    a = text.find("<string>", at)
    b = text.find("</string>", at)
    if at >= 0 and a >= 0:
        release = text[a + 8:b]
    return release, versioninfo, os.uname()[4]


def win32_ver(release="", version="", csd="", ptype=""):
    if os.name != "nt":
        return release, version, csd, ptype
    release, version = _windows()
    return release, version, "SP0", "Multiprocessor Free"


def win32_edition():
    return None


def freedesktop_os_release():
    for path in "/etc/os-release", "/usr/lib/os-release":
        try:
            with open(path, encoding="utf-8") as f:
                lines = f.read().split("\n")
        except OSError:
            continue
        found = {"NAME": "Linux", "ID": "linux", "PRETTY_NAME": "Linux"}
        for line in lines:
            name, sign, value = line.partition("=")
            if not sign or not name.replace("_", "a").isalnum():
                continue
            if value[:1] in ("'", '"') and value[-1:] == value[:1]:
                value = value[1:-1]
            for c in '\\$"\'`':
                value = value.replace("\\" + c, c)
            found[name] = value
        return found
    raise OSError(2, "Unable to read files /etc/os-release, "
                     "/usr/lib/os-release")


def python_implementation():
    return "CPython"


def python_version():
    v = sys.version_info
    return f"{v[0]}.{v[1]}.{v[2]}"


def python_version_tuple():
    return tuple(python_version().split("."))


def python_branch():
    return ""


def python_revision():
    return ""


def python_build():
    return "main", ""


def python_compiler():
    return "Osumium"
