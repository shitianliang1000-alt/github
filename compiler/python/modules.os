# The modules that programs can import without having a file for them, and
# what is in each: names and how the runtime (../../runtime/python) does it.
#
# A text describes a function, as in library.os. Of the other ways:
#   {bits: 5}, {whole: 5}, {text: "abc"}, {value: 4}   a constant (bits: those
#       of a number with a point; value: what the runtime has for it)
#   {made: "m_sys.argv"}   what this function returns when the program starts
#   {type: "deque"}        a type of library.os
#   {module: "os.path"}    another module
#   {same: "print"}        a function or type that every program knows
#   {constant: "Ellipsis"} a constant that every program knows

import "library"

let LETTERS = "abcdefghijklmnopqrstuvwxyz"
let CAPITALS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
let DIGITS = "0123456789"
let SIGNS = "!\"#$%&'()*+,-./:;<=>?@[\\]^_`\{|}~"
let SPACES = " \t\n\r\u{b}\u{c}"

let MODULES = {
  # What every program knows: see item().
  builtins: {},
  __future__: {},
  # Not in Python: for the modules in ../../runtime/python/library.
  _osumium: {
    BuiltinFunctionType: {type: "builtin_function_or_method"},
    CellType: {type: "cell"}, CodeType: {type: "code"},
    EllipsisType: {type: "ellipsis"}, FrameType: {type: "frame"},
    FunctionType: {type: "function"}, GeneratorType: {type: "generator"},
    CoroutineType: {type: "coroutine"}, AsyncGeneratorType: {type: "async_generator"},
    GenericAlias: {type: "types.GenericAlias"},
    MethodDescriptorType: {type: "method_descriptor"},
    MethodType: {type: "method"}, ModuleType: {type: "module"},
    NoneType: {type: "NoneType"},
    NotImplementedType: {type: "NotImplementedType"},
    PropertyType: {type: "property"}, TracebackType: {type: "traceback"},
    UnionType: {type: "types.UnionType"},
    values_of: "m_making.values_of e o names",
    data_init: "m_making.data_init t *args",
    at_end: "m_making.at_end o functions",
    each_thread: "m_making.each_thread e set make", thread: "m_making.thread n",
    hold: "m_making.hold n", let_go: "m_making.let_go n",
    real_name: "codecs.real_name o encoding"
  },
  _regex: {
    find: "m_regex.find t *args",
    find_all: "m_regex.find_all e code text start end",
    replace: "m_regex.replace e code text parts count",
    pack: "m_regex.pack o code", as_text: "m_regex.as_text o data",
    small_of: "m_regex.small_of o character"
  },
  math: {
    pi: {bits: 4614256656552045848}, e: {bits: 4613303445314885481},
    tau: {bits: 4618760256179416344}, inf: {bits: 9218868437227405312},
    nan: {bits: 9221120237041090560},
    sqrt: "m_math.sqrt o x", floor: "m_math.floor o x",
    ceil: "m_math.ceil o x", trunc: "m_math.trunc o x",
    fabs: "m_math.fabs o x", factorial: "m_math.factorial o n",
    gcd: "m_math.gcd t *integers", lcm: "m_math.lcm t *integers",
    comb: "m_math.comb e n k", perm: "m_math.perm e n k?",
    isqrt: "m_math.isqrt o n", exp: "m_math.exp o x", exp2: "m_math.exp2 o x",
    expm1: "m_math.expm1 o x", log: "m_math.log e x base?",
    log2: "m_math.log2 o x", log10: "m_math.log10 o x",
    log1p: "m_math.log1p o x", pow: "m_math.pow e x y",
    sin: "m_math.sin o x", cos: "m_math.cos o x", tan: "m_math.tan o x",
    asin: "m_math.asin o x", acos: "m_math.acos o x", atan: "m_math.atan o x",
    atan2: "m_math.atan2 e y x", sinh: "m_math.sinh o x",
    cosh: "m_math.cosh o x", tanh: "m_math.tanh o x",
    asinh: "m_math.asinh o x", acosh: "m_math.acosh o x",
    atanh: "m_math.atanh o x", hypot: "m_math.hypot t *coordinates",
    dist: "m_math.dist e p q", degrees: "m_math.degrees o x",
    radians: "m_math.radians o x", copysign: "m_math.copysign e x y",
    fmod: "m_math.fmod e x y", remainder: "m_math.remainder e x y",
    modf: "m_math.modf o x", frexp: "m_math.frexp o x",
    ldexp: "m_math.ldexp e x i", isnan: "m_math.isnan o x",
    isinf: "m_math.isinf o x", isfinite: "m_math.isfinite o x",
    isclose: "m_math.isclose m a b * rel_tol? abs_tol?",
    prod: "m_math.prod t iterable / * start?", fsum: "m_math.fsum o seq",
    sumprod: "m_math.sumprod e p q", erf: "m_math.erf o x",
    erfc: "m_math.erfc o x", gamma: "m_math.gamma o x",
    lgamma: "m_math.lgamma o x", cbrt: "m_math.cbrt o x",
    nextafter: "m_math.nextafter t x y / * steps?", ulp: "m_math.ulp o x",
    fma: "m_math.fma e x y z"
  },
  sys: {
    argv: {made: "m_sys.argv"}, path: {made: "m_sys.path"},
    modules: {made: "m_sys.modules"}, version: {made: "m_sys.version"},
    version_info: {made: "m_sys.version_info"},
    float_info: {made: "m_sys.float_info"}, int_info: {made: "m_sys.int_info"},
    hash_info: {made: "m_sys.hash_info"},
    flags: {made: "m_sys.flags"}, warnoptions: {made: "m_sys.nothing"},
    executable: {made: "m_sys.executable"}, orig_argv: {made: "m_sys.argv"},
    platform: {made: "m_sys.platform"}, byteorder: {text: "little"},
    maxsize: {whole: 9223372036854775807}, maxunicode: {whole: 1114111},
    hexversion: {whole: 51188464}, api_version: {whole: 1013},
    copyright: {text: "The Osumium contributors"}, prefix: {text: "/usr"},
    exec_prefix: {text: "/usr"}, base_prefix: {text: "/usr"},
    dont_write_bytecode: {value: 2}, float_repr_style: {text: "short"},
    stdin: {made: "m_sys.stdin"}, stdout: {made: "m_sys.stdout"},
    stderr: {made: "m_sys.stderr"}, __stdin__: {made: "m_sys.stdin"},
    __stdout__: {made: "m_sys.stdout"}, __stderr__: {made: "m_sys.stderr"},
    exit: "functions.b_exit e status?",
    getrecursionlimit: "m_sys.getrecursionlimit n",
    setrecursionlimit: "m_sys.setrecursionlimit o limit",
    getswitchinterval: "m_sys.getswitchinterval n",
    setswitchinterval: "m_sys.setswitchinterval o interval",
    getsizeof: "m_sys.getsizeof t object default?",
    getdefaultencoding: "m_sys.utf_8 n",
    getfilesystemencoding: "m_sys.utf_8 n",
    exc_info: "m_sys.exc_info n", exception: "m_sys.exception n",
    intern: "m_sys.intern o string", getrefcount: "m_sys.getrefcount o object",
    set_int_max_str_digits: "m_sys.set_int_max_str_digits t maxdigits",
    get_int_max_str_digits: "m_sys.get_int_max_str_digits n",
    settrace: "m_sys.ignore_one o function",
    setprofile: "m_sys.ignore_one o function", gettrace: "m_sys.nothing_there n",
    _getframe: "m_sys.no_frame e depth?",
    excepthook: "m_sys.excepthook e exctype value traceback",
    displayhook: "m_sys.displayhook o object"
  },
  time: {
    struct_time: {type: "time.struct_time"},
    time: "m_time.time n", time_ns: "m_time.time_ns n",
    perf_counter: "m_time.perf_counter n",
    perf_counter_ns: "m_time.perf_counter_ns n",
    monotonic: "m_time.perf_counter n", monotonic_ns: "m_time.perf_counter_ns n",
    process_time: "m_time.process_time n",
    process_time_ns: "m_time.process_time_ns n",
    thread_time: "m_time.process_time n", sleep: "m_time.sleep o seconds",
    localtime: "m_time.localtime e seconds?", gmtime: "m_time.gmtime e seconds?",
    mktime: "m_time.mktime o tuple", strftime: "m_time.strftime e format tuple?",
    strptime: "m_time.b_strptime e string format?",
    # For the module datetime.
    _parts_of: "m_time.parts_of e string format",
    asctime: "m_time.asctime e tuple?", ctime: "m_time.b_ctime e seconds?",
    timezone: {made: "m_time.timezone"}, altzone: {made: "m_time.altzone"},
    daylight: {made: "m_time.daylight"}, tzname: {made: "m_time.tzname"}
  },
  io: {
    open: {same: "open"}, StringIO: {type: "_io.StringIO"},
    BytesIO: {type: "_io.BytesIO"}, TextIOWrapper: {type: "_io.TextIOWrapper"},
    BufferedReader: {type: "_io.BufferedReader"},
    BufferedWriter: {type: "_io.BufferedWriter"},
    BufferedRandom: {type: "_io.BufferedRandom"},
    FileIO: {type: "_io.FileIO"},
    UnsupportedOperation: {type: "io.UnsupportedOperation"},
    SEEK_SET: {whole: 0}, SEEK_CUR: {whole: 1}, SEEK_END: {whole: 2},
    DEFAULT_BUFFER_SIZE: {whole: 8192}
  },
  _os: {
    fspath: "m_system.fspath o path",
    act: "m_system.act e who n name a b",
    works: "m_system.works e who n name a",
    act_two: "m_system.act_two e who n name other",
    act_number: "m_system.act_number e n a b c",
    about: "m_system.about e n what",
    about_or_none: "m_system.about_or_none e n what",
    about_disk: "m_system.about_disk o name",
    names_in: "m_system.names_in e who name all",
    getcwd: "m_system.getcwd n", readlink: "m_system.readlink o name",
    utime: "m_system.utime e name a b follow",
    read: "m_system.read e fd n", write: "m_system.write e fd data",
    isatty: "m_system.isatty o fd",
    terminal_size: "m_system.terminal_size o fd",
    urandom: "m_system.urandom o n", variables: "m_system.variables n",
    shell: "m_system.shell e command variables",
    processors: "m_system.processors n", uname: "m_system.uname n",
    leave: "m_system.leave o code", strerror: "m_system.strerror o code"
  },
  _traces: {
    caller: "m_tracing.caller o depth", warned: "m_tracing.warned o depth", stack: "m_tracing.stack n",
    steps: "m_tracing.steps o traceback",
    last_lines: "m_tracing.last_lines o exception",
    text_of: "m_tracing.text_of o exception",
    stack_text: "m_tracing.stack_text n"
  },
  _evaluated: {
    add: "m_evaluated.add e exception shape line variables names usual",
    function: "m_evaluated.new e body shape values named variables",
    generator: "m_evaluated.as_generator e generator shape variables"
  },
  _signals: {
    beside: "m_processes.beside n", set: "m_interrupts.set e n f",
    timer: "m_interrupts.timer e which first again",
    time_left: "m_interrupts.time_left o which", pause: "m_interrupts.pause n"
  },
  _processes: {
    beside: "m_processes.beside n", pipe: "m_processes.pipe n",
    start: "m_processes.start e paths words names folder ends session",
    wait: "m_processes.wait e child block",
    ready: "m_processes.ready e read write limit",
    run: "m_processes.run e words names folder input ways shell limit"
  },
  _threads: {
    start: "m_threads.start e function name", can_start: "m_threads.can_start n", me: "m_threads.me n",
    pause: "m_threads.pause o time", wake: "m_threads.b_wake o thread",
    set_name: "m_threads.set_name e thread name",
    stack_size: "m_threads.stack_size n",
    set_stack_size: "m_threads.set_stack_size o size",
    at_end: "m_threads.at_end o function", report: "m_threads.report o error"
  },
  _binary: {
    from_float: "m_binary.from_float e x size",
    to_float: "m_binary.to_float o data"
  },
  _digests: {
    new: "m_hashes.new e which size parameters",
    more: "m_hashes.more e state data", copy: "m_hashes.copy o state",
    end: "m_hashes.end e state size",
    stretch: "m_hashes.stretch e state size block password salt rounds length",
    to_64: "m_hashes.to_64 o data", from_64: "m_hashes.from_64 e data strict",
    crc32: "m_hashes.crc32 e data start",
    adler32: "m_hashes.adler32 e data start"
  },
  _zlib: {
    packer: "m_deflate.new e level wbits memory strategy dictionary",
    pack: "m_deflate.pack e state data flush",
    copy: "m_deflate.copy o state",
    unpacker: "m_inflate.new e wbits dictionary",
    unpack: "m_inflate.unpack e state data most"
  },
  _string: {
    ascii_letters: {text: LETTERS + CAPITALS}, ascii_lowercase: {text: LETTERS},
    ascii_uppercase: {text: CAPITALS}, digits: {text: DIGITS},
    hexdigits: {text: DIGITS + "abcdefABCDEF"}, octdigits: {text: "01234567"},
    punctuation: {text: SIGNS}, whitespace: {text: SPACES},
    printable: {text: DIGITS + LETTERS + CAPITALS + SIGNS + SPACES},
    capwords: "m_string.capwords p s sep?"
  },
  random: {
    Random: {type: "Random"}, SystemRandom: {type: "SystemRandom"},
    binomialvariate: "m_random.binomialvariate p n? p?",
    random: "m_random.random n", seed: "m_random.seed p a? version?",
    randint: "m_random.randint p a b",
    randrange: "m_random.randrange p start stop? step?",
    choice: "m_random.choice p seq",
    choices: "m_random.choices p population weights? * cum_weights? k?",
    shuffle: "m_random.shuffle p x",
    sample: "m_random.sample p population k * counts?",
    uniform: "m_random.uniform p a b", gauss: "m_random.gauss p mu? sigma?",
    normalvariate: "m_random.normalvariate p mu? sigma?",
    triangular: "m_random.triangular p low? high? mode?",
    expovariate: "m_random.expovariate p lambd?",
    lognormvariate: "m_random.lognormvariate p mu? sigma?",
    paretovariate: "m_random.paretovariate p alpha",
    weibullvariate: "m_random.weibullvariate p alpha beta",
    gammavariate: "m_random.gammavariate p alpha beta",
    betavariate: "m_random.betavariate p alpha beta",
    vonmisesvariate: "m_random.vonmisesvariate p mu kappa",
    getrandbits: "m_random.getrandbits o k",
    randbytes: "m_random.randbytes p n",
    getstate: "m_random.getstate p", setstate: "m_random.setstate p state"
  }
}

# The modules that Python itself has loaded when a program starts, or finds
# before any file: a file of the program with such a name is not found.
let FIRST = {
  sys: true, builtins: true, time: true, os: true, io: true, abc: true,
  codecs: true, stat: true, itertools: true, errno: true, gc: true,
  atexit: true, marshal: true, signal: true
}

# The files in ../../runtime/python/modules, those that a module needs when
# that is not the one with its name, and the modules that others need.
let FILES = [
  "math", "sys", "time", "string", "random", "records", "strptime", "deflate", "digests", "making",
  "regex", "system", "hashes", "inflate", "tracing", "binary", "processes",
  "interrupts", "evaluated", "threads"
]
let USES = {
  _osumium: ["making"], _regex: ["regex"], _string: ["string"], _os: ["system"],
  _digests: ["digests", "hashes"], _zlib: ["digests", "hashes", "deflate", "inflate"], _traces: ["tracing"], _evaluated: ["evaluated"],
  _binary: ["math", "binary"], _processes: ["system", "processes"],
  _signals: ["system", "processes", "interrupts"], _threads: ["system", "making", "threads"],
  sys: ["records", "sys"], time: ["records", "strptime", "time"],
  random: ["digests", "random"]
}
let NEEDS = {
}

# What types of modules are, as in runtime/python/types.os: they have
# methods of their own (512) and get no other attributes (32); objects are
# made empty and __init__ fills them (1024).
let OF_MODULE = 544
let OPEN = 512
let FILLED = 1536
# The kinds of what their objects have inside.
let TUPLE = 16
let THING = 54

# Tuples whose items have names; the last ones are not seen as items. No
# program makes a class from them (2).
fn record(number, of, name, how, fields, hidden) {
  things = {__repr__: "whole m_records.show n", __match_args__: "names " + fields}
  for i, f in split(trim(fields + " " + hidden), " ") {
    things[f] = "field " + (i - 1)
  }
  return {number: number, of: of, row: [name, 10, OF_MODULE + 2, TUPLE, 0, how], things: things}
}

# The types that come with modules: their numbers (as in
# ../../runtime/python/kinds.os), the module, a row as in library.os's
# TYPES, and their methods and attributes. A description may have something
# in front: "class" or "static" for methods that get the class or nothing,
# "whole" for those that get the object and not only what it has inside, and
# "none" says that there is no such method.
let TYPES = [
  record(136, "sys", "sys.version_info", "", "major minor micro releaselevel serial", ""),
  record(137, "sys", "sys.float_info", "", "max max_exp max_10_exp min min_exp min_10_exp dig mant_dig epsilon radix rounds", ""),
  record(138, "sys", "sys.int_info", "", "bits_per_digit sizeof_digit default_max_str_digits str_digits_check_threshold", ""),
  record(139, "sys", "sys.hash_info", "", "width modulus inf nan imag algorithm hash_bits seed_bits cutoff", ""),
  record(140, "sys", "sys.flags", "", "debug inspect interactive optimize dont_write_bytecode no_user_site no_site ignore_environment verbose bytes_warning quiet hash_randomization isolated dev_mode utf8_mode warn_default_encoding safe_path int_max_str_digits", ""),
  record(141, "time", "time.struct_time", "m_time.b_struct_time t iterable", "tm_year tm_mon tm_mday tm_hour tm_min tm_sec tm_wday tm_yday tm_isdst", "tm_zone tm_gmtoff"),
  {
    number: 142, of: "random", row: ["Random", 0, FILLED, THING, 0, "m_random.b_random p x?", "random"],
    things: {
      __init__: "m_random.r_init p x?",
      random: "m_random.r_random n", seed: "m_random.r_seed p a? version?",
      randint: "m_random.r_randint p a b",
      randrange: "m_random.r_randrange p start stop? step?",
      choice: "m_random.r_choice p seq",
      choices: "m_random.r_choices p population weights? * cum_weights? k?",
      shuffle: "m_random.r_shuffle p x",
      sample: "m_random.r_sample p population k * counts?",
      uniform: "m_random.r_uniform p a b",
      gauss: "m_random.r_gauss p mu? sigma?",
      normalvariate: "m_random.r_normalvariate p mu? sigma?",
      triangular: "m_random.r_triangular p low? high? mode?",
      expovariate: "m_random.r_expovariate p lambd?",
      lognormvariate: "m_random.r_lognormvariate p mu? sigma?",
      paretovariate: "m_random.r_paretovariate p alpha",
      weibullvariate: "m_random.r_weibullvariate p alpha beta",
      gammavariate: "m_random.r_gammavariate p alpha beta",
      betavariate: "m_random.r_betavariate p alpha beta",
      vonmisesvariate: "m_random.r_vonmisesvariate p mu kappa",
      binomialvariate: "m_random.r_binomialvariate p n? p?",
      getrandbits: "m_random.r_getrandbits o k",
      randbytes: "m_random.r_randbytes p n",
      getstate: "m_random.r_getstate p", setstate: "m_random.r_setstate p state"
    }
  },
  {
    number: 144, of: "random", things: {},
    row: ["SystemRandom", 142, FILLED, THING, 0, "m_random.b_system_random p x?", "random"]
  }
]

# The names of modules that are not those in MODULES.
let SHOWN = {
  "os.path": "posixpath"
}

# All modules that Python brings: a program may ask for one that is not
# there yet.
let STANDARD = (
  "abc antigravity argparse array ast asyncio atexit base64 bdb binascii " +
  "bisect builtins bz2 cProfile calendar cmath cmd code codecs codeop " +
  "collections colorsys compileall concurrent configparser contextlib " +
  "contextvars copy copyreg csv ctypes curses dataclasses datetime dbm " +
  "decimal difflib dis doctest email encodings ensurepip enum errno " +
  "faulthandler fcntl filecmp fileinput fnmatch fractions ftplib functools gc " +
  "genericpath getopt getpass gettext glob graphlib grp gzip hashlib heapq " +
  "hmac html http idlelib imaplib importlib inspect io ipaddress itertools " +
  "json keyword linecache locale logging lzma mailbox marshal math mimetypes " +
  "mmap modulefinder msvcrt multiprocessing netrc nt ntpath nturl2path " +
  "numbers opcode operator optparse os pathlib pdb pickle pickletools pkgutil " +
  "platform plistlib poplib posix posixpath pprint profile pstats pty pwd " +
  "py_compile pyclbr pydoc pydoc_data pyexpat queue quopri random re readline " +
  "reprlib resource rlcompleter runpy sched secrets select selectors shelve " +
  "shlex shutil signal site smtplib socket socketserver sqlite3 sre_compile " +
  "sre_constants sre_parse ssl stat statistics string stringprep struct " +
  "subprocess symtable sys sysconfig syslog tabnanny tarfile tempfile termios " +
  "textwrap this threading time timeit tkinter token tokenize tomllib trace " +
  "traceback tracemalloc tty turtle turtledemo types typing unicodedata " +
  "unittest urllib uuid venv warnings wave weakref webbrowser winreg winsound " +
  "wsgiref xml xmlrpc zipapp zipfile zipimport zlib zoneinfo"
)

fn all_files() {
  return FILES
}

fn files_of(name) {
  if has(USES, name) {
    return USES[name]
  }
  if name in FILES {
    return [name]
  }
  return []
}

fn types_of(name) {
  return filter(TYPES, t => t.of == name)
}

# What a type has with this name: {how, line}, as library.things says it.
fn thing(t, name) {
  line = t.things[name]
  how = ""
  for first in ["class", "static", "whole", "none"] {
    if line == first or starts_with(line, first + " ") {
      how = first
      line = trim(line[len(first) + 1..len(line)])
    }
  }
  return {how: how, line: line}
}

# What a name of a module is, or nil.
# These are words of the language, and names in builtins too.
let WORDS = {None: 0, False: 2, True: 4}

fn item(module, name) {
  if module == "builtins" {
    if has(WORDS, name) {
      return {value: WORDS[name]}
    }
    how = get(library.known(), name)
    if how == nil {
      return nil
    }
    if how == "constant" {
      return {constant: name}
    }
    return {same: name}
  }
  return get(MODULES[module], name)
}

fn names_in(module) {
  if module == "builtins" {
    # Those with a point in front are for the compiler alone.
    return keys(WORDS) + filter(keys(library.known()), x => not starts_with(x, "."))
  }
  return keys(MODULES[module])
}

# The names that "from … import *" gives.
fn given(module) {
  return filter(names_in(module), x => not starts_with(x, "_"))
}

# Whether there are modules with this name and a point in front.
fn has_parts(module) {
  return any(keys(MODULES), x => starts_with(x, module + "."))
}

fn shown(module) {
  return get(SHOWN, module, module)
}

fn is_standard(name) {
  return contains(" " + STANDARD + " ", " " + name + " ")
}
