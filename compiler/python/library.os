# What Python programs find without making it themselves: the built-in types
# with their methods and attributes, and the built-in functions. The
# functions are in ../../runtime/python.
#
# A function is described in one line:
#
#   lists.l_index e x start? stop?
#
# This is the function in the runtime, how messages speak of a wrong number
# of arguments, and the parameters. The one letter is
#
#   n  "x() takes no arguments (1 given)"
#   o  "x() takes exactly one argument (0 given)"
#   e  "x expected at least 1 argument, got 0"
#   t  "x() takes at most 2 arguments (3 given)"
#   m  "x() missing required argument 'y' (pos 1)"
#   p  as a function written in Python: "x() missing 1 required positional
#      argument: 'y'"
#   a  no function but an attribute, with the function that changes it after
#      it when there is one
#
# With n, o and e no argument can be given by its name; with t, m and p those
# after a / can, or all if there is none. A parameter with ? may be left out,
# those after * can only be given by name, *x gets all other arguments as a
# tuple, and **x those with other names as a dict. The function in the
# runtime gets them in the order in which they are written here.

let LIKE_PYTHON = 6
# Flags of types, as in runtime/python/types.os.
let NO_BASE = 2
let ERROR = 4
let CLOSED = 32
let GENERIC = 64

# The types in the order of runtime/python/kinds.os: name, number of the
# type that it is made from, flags, the kind of the object that instances of
# a class made from it have inside, the kind of its objects (0: they say
# themselves which type they have), how one is made, and the module that it
# says it comes from when that is not in its name.
let TYPES = [
  ["object", 0, 32, 0, 0, "classes.b_object t *args **named"],
  ["type", 0, 64, 24, 24, "classes.b_type t *args **named"],
  ["int", 0, 32, 6, 6, "functions.b_int t x? / base?"],
  ["bool", 2, 34, 0, 0, "functions.b_bool e x?"],
  ["float", 0, 32, 9, 9, "functions.b_float e x?"],
  ["complex", 0, 32, 39, 39, "functions.b_complex t real? imag?"],
  ["str", 0, 32, 1, 1, "functions.b_str t object? encoding? errors?"],
  ["bytes", 0, 32, 20, 20, "bytes.b_bytes t source? encoding? errors?"],
  ["bytearray", 0, 32, 21, 21, "bytes.b_bytearray t source? encoding? errors?"],
  ["list", 0, 96, 2, 2, "functions.b_list e iterable?"],
  ["tuple", 0, 96, 16, 16, "functions.b_tuple e iterable?"],
  ["dict", 0, 96, 17, 17, "functions.b_dict t *args **named"],
  ["set", 0, 96, 18, 18, "functions.b_set e iterable?"],
  ["frozenset", 0, 96, 19, 19, "functions.b_frozenset e iterable?"],
  ["range", 0, 34, 0, 22, "loops.b_range e start stop? step?"],
  ["slice", 0, 34, 0, 23, "functions.b_slice e start stop? step?"],
  ["NoneType", 0, 34, 0, 0, ""],
  ["function", 0, 2, 0, 26, ""],
  ["builtin_function_or_method", 0, 2, 0, 27, ""],
  ["method", 0, 2, 0, 28, "types.b_method e function instance"],
  ["generator", 0, 34, 0, 0, ""],
  ["module", 0, 2, 0, 31, "imports.b_module p name doc?"],
  ["property", 0, 34, 0, 32, "classes.b_property t fget? fset? fdel? doc?"],
  ["classmethod", 0, 2, 0, 34, "classes.b_classmethod e function"],
  ["staticmethod", 0, 2, 0, 35, "classes.b_staticmethod e function"],
  ["super", 0, 34, 0, 36, "classes.b_super e type? object?"],
  ["enumerate", 0, 98, 0, 0, "loops.b_enumerate m iterable start?"],
  ["zip", 0, 34, 0, 0, "loops.b_zip t *iterables strict?"],
  ["map", 0, 34, 0, 0, "loops.b_map t function? / *iterables"],
  ["filter", 0, 34, 0, 0, "loops.b_filter e function iterable"],
  ["reversed", 0, 34, 0, 0, "loops.b_reversed e object"],
  ["dict_keys", 0, 34, 0, 42, ""],
  ["dict_values", 0, 34, 0, 43, ""],
  ["dict_items", 0, 34, 0, 44, ""],
  ["ellipsis", 0, 34, 0, 40, ""],
  ["NotImplementedType", 0, 34, 0, 41, ""],
  ["_io.TextIOWrapper", 0, 2, 0, 0, ""],
  ["traceback", 0, 34, 0, 45, ""],
  ["cell", 0, 34, 0, 7, "fields.b_cell e contents?"],
  ["iterator", 0, 34, 0, 0, ""],
  ["types.GenericAlias", 0, 34, 0, 46, "generics.b_generic e origin args"],
  ["types.UnionType", 0, 34, 0, 47, ""],
  ["memoryview", 0, 34, 0, 48, "bytes.b_memoryview m object"],
  ["re.Pattern", 0, 98, 0, 49, ""],
  ["re.Match", 0, 98, 0, 50, ""],
  ["code", 0, 34, 0, 51, ""],
  ["frame", 0, 34, 0, 52, ""],
  ["coroutine", 0, 34, 0, 0, ""],
  ["async_generator", 0, 34, 0, 0, ""],
  ["method_descriptor", 0, 34, 0, 53, ""],
  ["list_iterator", 0, 34, 0, 0, ""],
  ["tuple_iterator", 0, 34, 0, 0, ""],
  ["range_iterator", 0, 34, 0, 0, ""],
  ["str_iterator", 0, 34, 0, 0, ""],
  ["bytes_iterator", 0, 34, 0, 0, ""],
  ["dict_keyiterator", 0, 34, 0, 0, ""],
  ["dict_valueiterator", 0, 34, 0, 0, ""],
  ["dict_itemiterator", 0, 34, 0, 0, ""],
  ["set_iterator", 0, 34, 0, 0, ""],
  ["callable_iterator", 0, 34, 0, 0, ""],
  ["list_reverseiterator", 0, 34, 0, 0, ""],
  ["_io.StringIO", 0, 2, 0, 0, "files.b_string_io t initial_value? newline?"],
  ["_io.BytesIO", 0, 2, 0, 0, "files.b_bytes_io t initial_bytes?"],
  ["BaseException", 0], ["Exception", 63], ["SystemExit", 63],
  ["KeyboardInterrupt", 63], ["GeneratorExit", 63], ["StopIteration", 64],
  ["StopAsyncIteration", 64], ["ArithmeticError", 64],
  ["FloatingPointError", 70], ["OverflowError", 70],
  ["ZeroDivisionError", 70], ["AssertionError", 64], ["AttributeError", 64],
  ["BufferError", 64], ["EOFError", 64], ["ImportError", 64],
  ["ModuleNotFoundError", 78], ["LookupError", 64], ["IndexError", 80],
  ["KeyError", 80], ["MemoryError", 64], ["NameError", 64],
  ["UnboundLocalError", 84], ["OSError", 64], ["BlockingIOError", 86],
  ["ChildProcessError", 86], ["ConnectionError", 86], ["BrokenPipeError", 89],
  ["ConnectionAbortedError", 89], ["ConnectionRefusedError", 89],
  ["ConnectionResetError", 89], ["FileExistsError", 86],
  ["FileNotFoundError", 86], ["InterruptedError", 86],
  ["IsADirectoryError", 86], ["NotADirectoryError", 86],
  ["PermissionError", 86], ["ProcessLookupError", 86], ["TimeoutError", 86],
  ["ReferenceError", 64], ["RuntimeError", 64], ["NotImplementedError", 103],
  ["RecursionError", 103], ["SyntaxError", 64], ["IndentationError", 106],
  ["TabError", 107], ["SystemError", 64], ["TypeError", 64],
  ["ValueError", 64], ["UnicodeError", 111], ["UnicodeDecodeError", 112],
  ["UnicodeEncodeError", 112], ["UnicodeTranslateError", 112],
  ["Warning", 64], ["DeprecationWarning", 116], ["FutureWarning", 116],
  ["ImportWarning", 116], ["PendingDeprecationWarning", 116],
  ["ResourceWarning", 116], ["RuntimeWarning", 116], ["SyntaxWarning", 116],
  ["UnicodeWarning", 116], ["UserWarning", 116], ["BytesWarning", 116],
  ["EncodingWarning", 116], ["BaseExceptionGroup", 63], ["ExceptionGroup", 64],
  ["PythonFinalizationError", 103], ["io.UnsupportedOperation", 86],
  ["_io.BufferedReader", 0, 2, 0, 0, ""], ["_io.BufferedWriter", 0, 2, 0, 0, ""],
  ["_io.BufferedRandom", 0, 2, 0, 0, ""], ["_io.FileIO", 0, 2, 0, 0, ""]
]
let FIRST_ERROR = 63

# How many of them a program knows by their names; the others are in modules.
let NAMELESS = {
  NoneType: true, function: true, builtin_function_or_method: true,
  method: true, generator: true, module: true, ellipsis: true,
  NotImplementedType: true, traceback: true, cell: true, iterator: true,
  code: true, frame: true, coroutine: true, async_generator: true,
  method_descriptor: true, dict_keys: true, dict_values: true,
  dict_items: true, callable_iterator: true
}

let FUNCTIONS = {
  abs: "functions.b_abs o x",
  all: "functions.b_all o iterable",
  any: "functions.b_any o iterable",
  ascii: "show.b_ascii o obj",
  bin: "show.b_bin o number",
  callable: "functions.b_callable o obj",
  chr: "functions.b_chr o i",
  delattr: "functions.b_delattr e obj name",
  dir: "functions.b_dir e object?",
  divmod: "functions.b_divmod e x y",
  exit: "functions.b_exit t code?",
  format: "functions.b_format e value format_spec?",
  getattr: "functions.b_getattr e object name default?",
  hasattr: "functions.b_hasattr e obj name",
  hash: "functions.b_hash o obj",
  hex: "show.b_hex o number",
  id: "functions.b_id o obj",
  input: "functions.b_input e prompt?",
  isinstance: "classes.b_isinstance e obj class_or_tuple",
  issubclass: "classes.b_issubclass e cls class_or_tuple",
  iter: "loops.b_iter e object sentinel?",
  len: "functions.b_len o obj",
  max: "functions.b_max t *args key? default?",
  min: "functions.b_min t *args key? default?",
  next: "loops.b_next e iterator default?",
  oct: "show.b_oct o number",
  open: "files.b_open m file mode? buffering? encoding? errors? newline? closefd? opener?",
  ord: "functions.b_ord o c",
  pow: "functions.b_pow m base exp mod?",
  print: "functions.b_print t *values sep? end? file? flush?",
  quit: "functions.b_exit t code?",
  repr: "show.repr o obj",
  round: "functions.b_round m number ndigits?",
  setattr: "functions.b_setattr e obj name value",
  sorted: "functions.b_sorted e iterable * key? reverse?",
  sum: "functions.b_sum t iterable / start?",
  vars: "functions.b_vars e object?"
}

# Built-in functions that need to know more than their arguments, or that are
# not there yet: what they are when they are not called by their names. Those
# with a point in front are for calls that the compiler makes itself.
let SPECIAL = {
  globals: "functions.b_globals n", locals: "functions.b_locals n",
  eval: "functions.b_eval t *args **named", exec: "functions.b_exec t *args **named",
  compile: "functions.b_compile t *args **named",
  breakpoint: "functions.b_breakpoint t *args **named",
  help: "functions.b_help t *args **named",
  __import__: "functions.b_import t *args **named",
  __build_class__: "functions.b_build_class t *args **named",
  aiter: "waiting.b_aiter o object", anext: "waiting.b_anext e aiterator default?",
  copyright: "functions.b_copyright n", credits: "functions.b_credits n",
  license: "functions.b_license n",
  ".globals": "", ".locals": ""
}
# These are in _eval.py: where a call of them goes, and what they are as
# values: a function that gives it when it gets the variables of the file.
let IN_LIBRARY = {
  eval: ["eval_in", "eval_for"], exec: ["exec_in", "exec_for"], compile: ["compile"]
}
let CONSTANTS = {Ellipsis: true, NotImplemented: true, __debug__: true}

# What each type has: "TYPES FUNCTION …; TYPES FUNCTION …". The types are
# separated by commas; object:m says that m is no method that gets an object
# (class: it gets the type; static: nothing).
let SEQUENCES = "str,bytes,bytearray,list,tuple,range"
let LENGTHS = "str,bytes,bytearray,list,tuple,dict,set,frozenset,range,dict_keys,dict_values,dict_items,memoryview"
let NUMBERS = "int,float,complex"
let SETS = "set,frozenset,dict_keys,dict_items"
let TEXTS = "str strings.s_"
let BINARY = "_io.BufferedReader,_io.BufferedWriter,_io.BufferedRandom,_io.FileIO,_io.BytesIO"
let ALL_FILES = "_io.TextIOWrapper,_io.StringIO,_io.BufferedReader,_io.BufferedWriter,_io.BufferedRandom,_io.FileIO,_io.BytesIO"
let ITERATORS = "enumerate,zip,map,filter,reversed,list_iterator,tuple_iterator,range_iterator,str_iterator,bytes_iterator,dict_keyiterator,dict_valueiterator,dict_itemiterator,set_iterator,callable_iterator,list_reverseiterator"

let THINGS = {
  # object and type
  __init__: "object classes.m_init t *args **named",
  __new__: "object:static classes.m_new t cls? / *args **named",
  __init_subclass__: "object:class classes.m_init_subclass t *args **named",
  __subclasshook__: "object:class classes.m_subclasshook t *args",
  __repr__: "object classes.m_repr n",
  __str__: "object classes.m_str n; BaseException classes.m_str n",
  __format__: "object classes.m_format o format_spec",
  __hash__: "object classes.m_hash n; int,float,complex,str,bytes,tuple,frozenset classes.m_hash n; list,dict,set,bytearray:none",
  __eq__: "object classes.m_eq o value; " + LENGTHS + "," + NUMBERS + " methods.eq o value",
  __ne__: "object classes.m_ne o value; " + LENGTHS + "," + NUMBERS + " methods.ne o value",
  __lt__: SEQUENCES + "," + SETS + "," + NUMBERS + " methods.lt o value",
  __le__: SEQUENCES + "," + SETS + "," + NUMBERS + " methods.le o value",
  __gt__: SEQUENCES + "," + SETS + "," + NUMBERS + " methods.gt o value",
  __ge__: SEQUENCES + "," + SETS + "," + NUMBERS + " methods.ge o value",
  __getattribute__: "object classes.m_getattribute o name",
  __setattr__: "object classes.m_setattr e name value",
  __delattr__: "object classes.m_delattr o name",
  __dir__: "object functions.b_dir n",
  __call__: "type classes.m_call_type t *args **named; function,builtin_function_or_method,method,method_descriptor methods.call t *args **named",
  __instancecheck__: "type methods.instance_of o instance",
  __subclasscheck__: "type methods.part_of o subclass",
  __subclasses__: "type classes.m_subclasses n",
  mro: "type classes.m_mro n",
  __get__: "function,property,classmethod,staticmethod,method_descriptor methods.get e instance owner?",
  __set__: "property classes.p_set e instance value",
  __delete__: "property classes.p_delete o instance",
  __class_getitem__: "type,list,tuple,dict,set,frozenset,enumerate,generator,re.Pattern,re.Match:class generics.b_generic o object",

  # what operators and built-in functions call
  __len__: LENGTHS + " functions.b_len n",
  __getitem__: SEQUENCES + ",dict,memoryview ops.item o key",
  __setitem__: "list,dict,bytearray methods.set_item e key value",
  __delitem__: "list,dict,bytearray methods.delete_item o key",
  __contains__: LENGTHS + " methods.contains o key",
  __iter__: LENGTHS + " loops.iter n; " + ITERATORS + ",generator loops.i_iter n; " + ALL_FILES + " files.m_iter n",
  __next__: ITERATORS + ",generator loops.i_next n; " + ALL_FILES + " files.m_next n",
  __reversed__: "list,dict,range loops.b_reversed n",
  __length_hint__: ITERATORS + " methods.length_hint n",
  __bool__: "int,float,complex,NoneType,range functions.b_bool n",
  __int__: "int,float methods.whole_of n",
  __float__: "int,float functions.b_float n",
  __complex__: "complex methods.complex_of n",
  __index__: "int ops.index n",
  __abs__: NUMBERS + " functions.b_abs n",
  __neg__: NUMBERS + " ops.negative n",
  __pos__: NUMBERS + " ops.positive n",
  __invert__: "int ops.invert n",
  __round__: "int,float methods.round_of e ndigits?",
  __trunc__: "int,float methods.whole_of n",
  __floor__: "int,float methods.floor_of n",
  __ceil__: "int,float methods.ceil_of n",
  __divmod__: "int,float functions.b_divmod o value",
  __add__: SEQUENCES + "," + NUMBERS + " methods.add o value",
  __radd__: NUMBERS + " methods.r_add o value",
  __sub__: SETS + "," + NUMBERS + " methods.sub o value",
  __rsub__: SETS + "," + NUMBERS + " methods.r_sub o value",
  __mul__: SEQUENCES + "," + NUMBERS + " methods.mul o value",
  __rmul__: SEQUENCES + "," + NUMBERS + " methods.r_mul o value",
  __truediv__: NUMBERS + " methods.div o value",
  __rtruediv__: NUMBERS + " methods.r_div o value",
  __floordiv__: "int,float methods.floor o value",
  __rfloordiv__: "int,float methods.r_floor o value",
  __mod__: "int,float,str,bytes,bytearray methods.modulo o value",
  __rmod__: "int,float methods.r_modulo o value",
  __pow__: NUMBERS + " methods.power o value",
  __rpow__: NUMBERS + " methods.r_power o value",
  __lshift__: "int methods.left o value",
  __rlshift__: "int methods.r_left o value",
  __rshift__: "int methods.right o value",
  __rrshift__: "int methods.r_right o value",
  __and__: "int," + SETS + " methods.both o value",
  __rand__: "int," + SETS + " methods.r_both o value",
  __or__: "int,dict,type," + SETS + " methods.either o value",
  __ror__: "int,dict,type," + SETS + " methods.r_either o value",
  __xor__: "int," + SETS + " methods.differ o value",
  __rxor__: "int," + SETS + " methods.r_differ o value",
  __iadd__: "list,bytearray methods.i_add o value",
  __imul__: "list,bytearray methods.i_mul o value",
  __isub__: "set methods.i_sub o value",
  __iand__: "set methods.i_both o value",
  __ior__: "set,dict methods.i_either o value",
  __ixor__: "set methods.i_differ o value",

  # numbers
  real: "int,float,complex fields.n_real a",
  imag: "int,float,complex fields.n_imag a",
  numerator: "int fields.n_numerator a",
  denominator: "int fields.n_denominator a",
  bit_length: "int methods.bit_length n",
  bit_count: "int methods.bit_count n",
  conjugate: "int,float methods.same_number n; complex methods.same_complex n",
  as_integer_ratio: "int,float methods.ratio n",
  is_integer: "int methods.yes n; float methods.is_integer n",
  from_bytes: "int:class bytes.i_from_bytes m bytes byteorder? * signed?",
  to_bytes: "int bytes.i_to_bytes t length? byteorder? * signed?",
  fromhex: "float:class methods.from_hex o string; bytes,bytearray:class bytes.m_fromhex o string",
  hex: "float methods.hex_of n; bytes,bytearray bytes.m_hex t sep? bytes_per_sep?; memoryview bytes.v_hex t sep? bytes_per_sep?",

  # texts and bytes
  capitalize: "str strings.s_capitalize n; bytes,bytearray bytes.m_capitalize n",
  casefold: "str strings.s_casefold n",
  center: "str strings.s_center e width fillchar?; bytes,bytearray bytes.m_center e width fillchar?",
  count: "str strings.s_count e sub start? end?; bytes,bytearray bytes.m_count e sub start? end?; list lists.l_count o value; tuple lists.t_count o value; range loops.r_count o value",
  decode: "bytes,bytearray bytes.m_decode t encoding? errors?",
  encode: "str strings.s_encode t encoding? errors?",
  endswith: "str strings.s_endswith e suffix start? end?; bytes,bytearray bytes.m_endswith e suffix start? end?",
  expandtabs: "str strings.s_expandtabs t tabsize?; bytes,bytearray bytes.m_expandtabs t tabsize?",
  find: "str strings.s_find e sub start? end?; bytes,bytearray bytes.m_find e sub start? end?",
  format: "str strings.s_format t *args **kwargs; memoryview fields.v_format a",
  format_map: "str strings.s_format_map o mapping",
  index: "str strings.s_index e sub start? end?; bytes,bytearray bytes.m_index e sub start? end?; list lists.l_index e value start? stop?; tuple lists.t_index e value start? stop?; range loops.r_index o value",
  isalnum: "str strings.s_isalnum n; bytes,bytearray bytes.m_isalnum n",
  isalpha: "str strings.s_isalpha n; bytes,bytearray bytes.m_isalpha n",
  isascii: "str strings.s_isascii n; bytes,bytearray bytes.m_isascii n",
  isdecimal: "str strings.s_isdecimal n",
  isdigit: "str strings.s_isdigit n; bytes,bytearray bytes.m_isdigit n",
  isidentifier: "str strings.s_isidentifier n",
  islower: "str strings.s_islower n; bytes,bytearray bytes.m_islower n",
  isnumeric: "str strings.s_isnumeric n",
  isprintable: "str strings.s_isprintable n",
  isspace: "str strings.s_isspace n; bytes,bytearray bytes.m_isspace n",
  istitle: "str strings.s_istitle n; bytes,bytearray bytes.m_istitle n",
  isupper: "str strings.s_isupper n; bytes,bytearray bytes.m_isupper n",
  join: "str strings.s_join o iterable; bytes,bytearray bytes.m_join o iterable_of_bytes",
  ljust: "str strings.s_ljust e width fillchar?; bytes,bytearray bytes.m_ljust e width fillchar?",
  lower: "str strings.s_lower n; bytes,bytearray bytes.m_lower n",
  lstrip: "str strings.s_lstrip e chars?; bytes,bytearray bytes.m_lstrip e bytes?",
  maketrans: "str:static strings.b_maketrans e x y? z?; bytes,bytearray:static bytes.m_maketrans e frm to",
  partition: "str strings.s_partition o sep; bytes,bytearray bytes.m_partition o sep",
  removeprefix: "str strings.s_removeprefix o prefix; bytes,bytearray bytes.m_removeprefix o prefix",
  removesuffix: "str strings.s_removesuffix o suffix; bytes,bytearray bytes.m_removesuffix o suffix",
  replace: "str strings.s_replace t old new / count?; bytes,bytearray bytes.m_replace e old new count?",
  rfind: "str strings.s_rfind e sub start? end?; bytes,bytearray bytes.m_rfind e sub start? end?",
  rindex: "str strings.s_rindex e sub start? end?; bytes,bytearray bytes.m_rindex e sub start? end?",
  rjust: "str strings.s_rjust e width fillchar?; bytes,bytearray bytes.m_rjust e width fillchar?",
  rpartition: "str strings.s_rpartition o sep; bytes,bytearray bytes.m_rpartition o sep",
  rsplit: "str strings.s_rsplit t sep? maxsplit?; bytes,bytearray bytes.m_rsplit t sep? maxsplit?",
  rstrip: "str strings.s_rstrip e chars?; bytes,bytearray bytes.m_rstrip e bytes?",
  split: "str strings.s_split t sep? maxsplit?; bytes,bytearray bytes.m_split t sep? maxsplit?; BaseExceptionGroup fields.g_split o condition",
  splitlines: "str strings.s_splitlines t keepends?; bytes,bytearray bytes.m_splitlines t keepends?",
  startswith: "str strings.s_startswith e prefix start? end?; bytes,bytearray bytes.m_startswith e prefix start? end?",
  strip: "str strings.s_strip e chars?; bytes,bytearray bytes.m_strip e bytes?",
  swapcase: "str strings.s_swapcase n; bytes,bytearray bytes.m_swapcase n",
  title: "str strings.s_title n; bytes,bytearray bytes.m_title n",
  translate: "str strings.s_translate o table; bytes,bytearray bytes.m_translate t table / delete?",
  upper: "str strings.s_upper n; bytes,bytearray bytes.m_upper n",
  zfill: "str strings.s_zfill o width; bytes,bytearray bytes.m_zfill o width",
  tolist: "memoryview bytes.v_tolist n",
  tobytes: "memoryview bytes.v_tobytes n",
  release: "memoryview bytes.v_release n",
  nbytes: "memoryview fields.v_nbytes a",
  readonly: "memoryview fields.v_readonly a",
  itemsize: "memoryview fields.v_itemsize a",

  # lists, dicts and sets
  append: "list lists.l_append o object; bytearray bytes.a_append o item",
  clear: "list lists.l_clear n; dict dicts.d_clear n; set sets.s_clear n; bytearray bytes.a_clear n",
  copy: "list lists.l_copy n; dict dicts.d_copy n; set,frozenset sets.s_copy n; bytearray bytes.a_copy n",
  extend: "list lists.l_extend o iterable; bytearray bytes.a_extend o iterable_of_ints",
  insert: "list lists.l_insert e index object; bytearray bytes.a_insert e index item",
  pop: "list lists.l_pop e index?; dict dicts.d_pop e key default?; set sets.s_pop n; bytearray bytes.a_pop e index?",
  remove: "list lists.l_remove o value; set sets.s_remove o object; bytearray bytes.a_remove o value",
  reverse: "list lists.l_reverse n; bytearray bytes.a_reverse n",
  sort: "list lists.l_sort t * key? reverse?",
  fromkeys: "dict:class methods.from_keys e iterable value?",
  get: "dict dicts.d_get e key default?",
  items: "dict dicts.d_items n",
  keys: "dict dicts.d_keys n",
  popitem: "dict dicts.d_popitem n",
  setdefault: "dict dicts.d_setdefault e key default?",
  update: "dict dicts.d_update t *args **named; set sets.s_update t *others",
  values: "dict dicts.d_values n",
  add: "set sets.s_add o object",
  difference: "set,frozenset sets.s_difference t *others",
  difference_update: "set sets.s_difference_update t *others",
  discard: "set sets.s_discard o object",
  intersection: "set,frozenset sets.s_intersection t *others",
  intersection_update: "set sets.s_intersection_update t *others",
  isdisjoint: "set,frozenset sets.s_isdisjoint o other",
  issubset: "set,frozenset sets.s_issubset o other",
  issuperset: "set,frozenset sets.s_issuperset o other",
  symmetric_difference: "set,frozenset sets.s_symmetric_difference o other",
  symmetric_difference_update: "set sets.s_symmetric_difference_update o other",
  union: "set,frozenset sets.s_union t *others",

  # ranges and slices
  start: "range fields.r_start a; slice fields.first a; UnicodeDecodeError,UnicodeEncodeError fields.u_start a",
  stop: "range fields.r_stop a; slice fields.second a",
  step: "range fields.r_step a; slice fields.third a",
  indices: "slice fields.s_indices o length",

  # functions, methods, generators and properties
  __name__: "builtin_function_or_method,method_descriptor fields.b_name a; property,classmethod,staticmethod fields.d_name a; generator,coroutine,async_generator fields.g_name a fields.set_g_name",
  __doc__: "property,classmethod,staticmethod fields.d_doc a",
  __qualname__: "builtin_function_or_method,method_descriptor fields.b_qualname a; generator,coroutine,async_generator fields.g_qualname a fields.set_g_qualname",
  __self__: "method fields.second a; builtin_function_or_method fields.b_self a",
  __func__: "method,classmethod,staticmethod fields.first a",
  __wrapped__: "classmethod,staticmethod fields.first a",
  fget: "property fields.first a",
  fset: "property fields.second a",
  fdel: "property fields.third a",
  getter: "property classes.p_getter o function",
  setter: "property classes.p_setter o function",
  deleter: "property classes.p_deleter o function",
  send: "generator,coroutine loops.g_send o value",
  throw: "generator,coroutine loops.g_throw e type value? traceback?",
  close: "generator,coroutine loops.g_close n; " + ALL_FILES + " files.m_close n",
  gi_running: "generator fields.g_running a",
  gi_frame: "generator fields.g_frame a",
  gi_suspended: "generator fields.g_suspended a",
  gi_code: "generator fields.g_code a",
  gi_yieldfrom: "generator fields.g_yieldfrom a",
  __await__: "coroutine loops.m_await n",
  cr_running: "coroutine fields.g_running a",
  cr_frame: "coroutine fields.g_frame a",
  cr_suspended: "coroutine fields.g_suspended a",
  cr_code: "coroutine fields.g_code a",
  cr_await: "coroutine fields.g_yieldfrom a",
  __aiter__: "async_generator loops.i_iter n",
  __anext__: "async_generator waiting.m_anext n",
  asend: "async_generator waiting.m_asend o value",
  athrow: "async_generator waiting.m_athrow e type value? traceback?",
  aclose: "async_generator waiting.m_aclose n",
  ag_running: "async_generator fields.g_running a",
  ag_frame: "async_generator fields.g_frame a",
  ag_suspended: "async_generator fields.g_suspended a",
  ag_code: "async_generator fields.g_code a",
  ag_await: "async_generator fields.g_yieldfrom a",
  cell_contents: "cell fields.cell_contents a",
  __type_params__: "function,type fields.no_type_params a",
  __args__: "types.UnionType generics.union_args a",
  __parameters__: "types.UnionType generics.union_parameters a",
  tb_next: "traceback fields.t_next a",
  tb_lineno: "traceback fields.t_lineno a",
  tb_frame: "traceback fields.t_frame a",
  f_lineno: "frame fields.f_lineno a",
  f_globals: "frame fields.f_globals a",
  f_locals: "frame fields.f_locals a",
  f_back: "frame fields.f_back a",
  f_code: "frame fields.f_code a",
  co_name: "code fields.c_name a",
  co_qualname: "code fields.c_qualname a",
  co_firstlineno: "code fields.c_firstlineno a",
  co_argcount: "code fields.c_argcount a",
  co_kwonlyargcount: "code fields.c_kwonlyargcount a",
  co_posonlyargcount: "code fields.c_posonlyargcount a",
  co_flags: "code fields.c_flags a",
  co_nlocals: "code fields.c_nlocals a",
  co_varnames: "code fields.c_varnames a",
  co_filename: "code fields.c_filename a",

  # exceptions
  args: "BaseException fields.e_args a fields.set_e_args",
  __traceback__: "BaseException fields.e_traceback a fields.set_e_traceback",
  __cause__: "BaseException fields.e_cause a fields.set_e_cause",
  __context__: "BaseException fields.e_context a fields.set_e_context",
  __suppress_context__: "BaseException fields.e_suppress a fields.set_e_suppress",
  __notes__: "BaseException fields.e_notes a fields.set_e_notes",
  with_traceback: "BaseException fields.e_with_traceback o tb",
  add_note: "BaseException fields.e_add_note o note",
  errno: "OSError fields.e_first a fields.set_e_first",
  strerror: "OSError fields.e_second a fields.set_e_second",
  filename: "OSError fields.e_third a fields.set_e_third; SyntaxError fields.y_filename a fields.set_y_filename",
  filename2: "OSError fields.e_fourth a fields.set_e_fourth",
  value: "StopIteration fields.e_first a fields.set_e_first",
  code: "SystemExit fields.e_first a fields.set_e_first",
  obj: "AttributeError fields.e_third a fields.set_e_third",
  msg: "ImportError,SyntaxError fields.e_first a fields.set_e_first",
  path: "ImportError fields.e_third a fields.set_e_third",
  lineno: "SyntaxError fields.y_lineno a fields.set_y_lineno",
  offset: "SyntaxError fields.y_offset a fields.set_y_offset",
  text: "SyntaxError fields.y_text a fields.set_y_text",
  end_lineno: "SyntaxError fields.y_end_lineno a fields.set_y_end_lineno",
  end_offset: "SyntaxError fields.y_end_offset a fields.set_y_end_offset",
  print_file_and_line: "SyntaxError fields.y_how a fields.set_y_how",
  encoding: "UnicodeDecodeError,UnicodeEncodeError fields.u_encoding a; _io.TextIOWrapper,_io.StringIO files.a_encoding a",
  object: "UnicodeDecodeError,UnicodeEncodeError fields.u_object a",
  end: "UnicodeDecodeError,UnicodeEncodeError fields.u_end a",
  reason: "UnicodeDecodeError,UnicodeEncodeError fields.u_reason a",
  message: "BaseExceptionGroup fields.g_message a",
  exceptions: "BaseExceptionGroup fields.g_exceptions a",
  derive: "BaseExceptionGroup fields.g_derive o exceptions",
  subgroup: "BaseExceptionGroup fields.g_subgroup o condition",

  # files
  name: "NameError,AttributeError,ImportError fields.e_second a fields.set_e_second; _io.TextIOWrapper," + BINARY + " files.a_name a",
  mode: "_io.TextIOWrapper," + BINARY + " files.a_mode a",
  errors: "_io.TextIOWrapper,_io.StringIO files.a_errors a",
  closed: ALL_FILES + " files.a_closed a",
  line_buffering: "_io.TextIOWrapper,_io.StringIO files.a_line_buffering a",
  newlines: "_io.TextIOWrapper,_io.StringIO files.a_newlines a",
  buffer: "_io.TextIOWrapper files.a_buffer a",
  read: ALL_FILES + " files.m_read e size?",
  read1: BINARY + " files.m_read e size?",
  readline: ALL_FILES + " files.m_readline e size?",
  readlines: ALL_FILES + " files.m_readlines e hint?",
  peek: "_io.BufferedReader,_io.BufferedRandom files.m_peek e size?",
  readinto: BINARY + " files.m_readinto o buffer",
  write: ALL_FILES + " files.m_write o text",
  writelines: ALL_FILES + " files.m_writelines o lines",
  flush: ALL_FILES + " files.m_flush n",
  __enter__: ALL_FILES + " files.m_enter n",
  __exit__: ALL_FILES + " files.m_exit t type? value? traceback?",
  tell: ALL_FILES + " files.m_tell n",
  seek: ALL_FILES + " files.m_seek e offset whence?",
  truncate: ALL_FILES + " files.m_truncate e size?",
  fileno: ALL_FILES + " files.m_fileno n",
  isatty: ALL_FILES + " files.m_isatty n",
  readable: ALL_FILES + " files.m_readable n",
  writable: ALL_FILES + " files.m_writable n",
  seekable: ALL_FILES + " files.m_seekable n",
  reconfigure: "_io.TextIOWrapper files.m_reconfigure t * encoding? errors? newline? line_buffering? write_through?",
  detach: "_io.TextIOWrapper files.m_detach n",
  getvalue: "_io.StringIO,_io.BytesIO files.m_getvalue n"
}

# ---------------------------------------------------------------- reading them

# A description as a record: `name` of the function in the runtime, how
# messages speak of it (1 to 5, see runtime/python/calls.os), its
# parameters in the order of the runtime, each {name, k, may, slot} with k
# "plain", "named", "rest" or "others" and slot its place among all of them,
# and how many there are of each kind. `more` stands for a method: its first
# argument is the object.
fn read(line, more) {
  words = split(line, " ")
  kind = words[2]
  how = {n: 1, o: 2, e: 3, t: 4, m: 5, p: LIKE_PYTHON, a: 0}[kind]
  r = {
    name: words[1], how: how, params: [], needed: 0, plain: 0, named: 0,
    only: 0, rest: nil, others: nil, change: nil
  }
  if kind == "a" {
    if len(words) > 2 {
      r.change = words[3]
    }
    return r
  }
  if more {
    push(r.params, {name: "self", k: "plain", may: false, slot: 0})
  }
  by_name = false
  only = kind != "t" and kind != "m" and kind != "p"
  for i in 3..len(words) {
    w = words[i]
    if w == "/" {
      r.only = len(r.params)
      continue
    }
    if w == "*" {
      by_name = true
      continue
    }
    p = {name: w, k: "plain", may: false, slot: 0}
    if starts_with(w, "**") {
      p.k = "others"
      p.name = w[3..len(w)]
      r.others = p
    } else if starts_with(w, "*") {
      p.k = "rest"
      p.name = w[2..len(w)]
      r.rest = p
      by_name = true
    } else {
      if ends_with(w, "?") {
        p.may = true
        p.name = w[1..len(w) - 1]
      }
      if by_name {
        p.k = "named"
      }
    }
    push(r.params, p)
  }
  slot = 0
  for p in r.params {
    if p.k == "plain" {
      p.slot = slot
      slot += 1
      r.plain += 1
      if not p.may {
        r.needed += 1
      }
    }
  }
  if only {
    r.only = r.plain
  } else if more and r.only == 0 {
    r.only = 1
  }
  for p in r.params {
    if p.k == "named" {
      p.slot = slot
      slot += 1
      r.named += 1
    }
  }
  if r.rest != nil {
    r.rest.slot = slot
    slot += 1
  }
  if r.others != nil {
    r.others.slot = slot
  }
  return r
}

# What the types have with this name: {types, how, line} each, where how is
# "" for a method, or "class", "static" or "none".
fn things(name) {
  found = []
  text = get(THINGS, name)
  if text == nil {
    return found
  }
  for part in split(text, ";") {
    part = trim(part)
    how = ""
    end = 1
    while end <= len(part) and part[end] != " " {
      end += 1
    }
    types = part[1..end - 1]
    if contains(types, ":") {
      both = split(types, ":")
      types = both[1]
      how = both[2]
    }
    push(found, {types: split(types, ","), how: how, line: part[end + 1..len(part)]})
  }
  return found
}

# All names that a program can use without making them.
fn known() {
  names = {}
  for row in TYPES {
    if not has(NAMELESS, row[1]) and not contains(row[1], ".") and not ends_with(row[1], "iterator") {
      names[row[1]] = "type"
    }
  }
  names.IOError = "type"
  names.EnvironmentError = "type"
  for name in keys(FUNCTIONS) {
    names[name] = "function"
  }
  for name in keys(SPECIAL) {
    names[name] = "special"
  }
  for name in keys(CONSTANTS) {
    names[name] = "constant"
  }
  return names
}
