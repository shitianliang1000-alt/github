"""Asks for a password without showing it."""

import os
import sys

__all__ = ["getpass", "getuser", "GetPassWarning"]


class GetPassWarning(UserWarning):
    pass


def getpass(prompt="Password: ", stream=None):
    if stream is None:
        stream = sys.stderr
    if os.name == "nt" or not sys.stdin.isatty() or \
            os.system("stty -echo 2>/dev/null") != 0:
        # Nobody can hide what is typed here.
        import warnings
        warnings.warn("Can not control echo on the terminal.",
                      GetPassWarning, stacklevel=2)
        print("Warning: Password input may be echoed.", file=stream)
        line = _ask(prompt, stream)
        if os.name != "nt":
            stream.write("\n")
        return line
    try:
        return _ask(prompt, stream)
    finally:
        os.system("stty echo 2>/dev/null")
        stream.write("\n")
        stream.flush()


def _ask(prompt, stream):
    if prompt:
        stream.write(str(prompt))
        stream.flush()
    line = sys.stdin.readline()
    if not line:
        raise EOFError
    if line[-1] == "\n":
        line = line[:-1]
    return line


def getuser():
    """The name with which somebody is logged in."""
    for name in "LOGNAME", "USER", "LNAME", "USERNAME":
        user = os.environ.get(name)
        if user:
            return user
    number = str(os.getuid()) if os.name != "nt" else ""
    try:
        with open("/etc/passwd", encoding="utf-8",
                  errors="surrogateescape") as f:
            for line in f:
                parts = line.split(":")
                if len(parts) > 2 and parts[2] == number:
                    return parts[0]
    except OSError:
        pass
    raise OSError("No username set in the environment")
