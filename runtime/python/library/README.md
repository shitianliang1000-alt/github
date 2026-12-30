# Modules of Python, written in Python

A script that says `import collections` gets the module from here. Osumium compiles these files together with the script, with its own support for Python (`compiler/python`); Python itself is not needed. Of each module only the parts that the script uses are taken in, so that it starts quickly.

Names, behaviour and messages follow the [documentation of Python 3.13](https://docs.python.org/3.13/library/); the code was written for Osumium. The modules `math`, `sys`, `time`, `random`, `io` and `builtins` are part of the runtime itself (`../modules`, `compiler/python/modules.os`), and so is what has to be fast in others: the matching of `re`, the digests of `hashlib`, the packing of `zlib`.

The tests are in `tests/scripts/python`. `node tests/scripts.mjs --with python3` runs them with Python, which is where the expected results come from.
