# raw
# The kinds of objects of programs written in Python, and what is in them.
#
# None, False and True are Osumium's nil, false and true (0, 2 and 4). Whole
# numbers and numbers with a point are kept as Osumium keeps them, and texts
# and lists are Osumium's too (see ../core.os). 6 stands for something that
# is not there: an argument that was not given, a variable without a value,
# the end of what a loop goes through.
#
# Every object starts with its kind (4 bytes) and a number (4 bytes).

let NONE = 0
let FALSE = 2
let TRUE = 4
let MISSING = 6
let ZERO = 1
let ONE = 3

let TEXT = 1
let LIST = 2
let BIG = 6
let CELL = 7
let FLOAT = 9
# +4 how many, +8 the items.
let TUPLE = 16
# See dicts.os and sets.os.
let DICT = 17
let SET = 18
let FROZENSET = 19
# +4 how many, +8 the hash (0: not known), +16 where the bytes are, +24 room
# for how many (bytearray).
let BYTES = 20
let BYTEARRAY = 21
# +8 start, +16 stop, +24 step, +32 how many there are.
let RANGE = 22
# +8 start, +16 stop, +24 step.
let SLICE = 23
# See types.os.
let TYPE = 24
let INSTANCE = 25
# See calls.os.
let FUNCTION = 26
let BUILTIN = 27
# +8 the function, +16 what it belongs to: the first argument.
let BOUND = 28
# See loops.os.
let GENERATOR = 29
let ITER = 30
# +8 name, +16 its dict.
let MODULE = 31
# +8 get, +16 set, +24 delete, +32 doc.
let PROPERTY = 32
# A text whose characters are somewhere else: +4 how many, +8 hash, +16 where
# they are, +24 the buffer. bit_and(kind, 31) is 1 for this one too.
let VIEW = 33
# +8 the function.
let CLASSMETHOD = 34
let STATICMETHOD = 35
# +8 the type, +16 the object, +24 the type of the object.
let SUPER = 36
# What an exception has besides its attributes: see errors.os.
let RECORD = 37
let FILE = 38
# +8 and +16 the two parts (bits).
let COMPLEX = 39
let ELLIPSIS = 40
let NOT_IMPLEMENTED = 41
# What keys(), values() and items() of a dict give: +8 the dict.
let KEYS = 42
let VALUES = 43
let ITEMS = 44
let TRACEBACK = 45
# list[int]: +8 the type, +16 what is in the brackets (a tuple).
let GENERIC = 46
# int | str: +8 a tuple of types.
let UNION = 47
let MEMORYVIEW = 48
# A re pattern, a match, a random generator and others that the modules make.
let PATTERN = 49
let MATCH = 50
let CODE = 51
let FRAME = 52
# A method of a built-in type without an object, like str.upper: +8 the
# function, +16 the type.
let UNBOUND = 53
# What an object of a type of a module (random.Random, collections.deque)
# has inside; +4 the number of its type.
let THING = 54
# How instances look: see types.os.
let SHAPE = 60
# A coroutine or an asynchronous generator: a generator that `for` does not go
# through. bit_and(kind, 31) is that of GENERATOR.
let WAITING = 61
let KINDS = 64

# The types, in the order in which compiler/python/library.os lists them.
let OBJECT_TYPE = 0
let TYPE_TYPE = 1
let INT_TYPE = 2
let BOOL_TYPE = 3
let FLOAT_TYPE = 4
let COMPLEX_TYPE = 5
let TEXT_TYPE = 6
let BYTES_TYPE = 7
let BYTEARRAY_TYPE = 8
let LIST_TYPE = 9
let TUPLE_TYPE = 10
let DICT_TYPE = 11
let SET_TYPE = 12
let FROZENSET_TYPE = 13
let RANGE_TYPE = 14
let SLICE_TYPE = 15
let NONE_TYPE = 16
let FUNCTION_TYPE = 17
let BUILTIN_TYPE = 18
let METHOD_TYPE = 19
let GENERATOR_TYPE = 20
let MODULE_TYPE = 21
let PROPERTY_TYPE = 22
let CLASSMETHOD_TYPE = 23
let STATICMETHOD_TYPE = 24
let SUPER_TYPE = 25
let ENUMERATE_TYPE = 26
let ZIP_TYPE = 27
let MAP_TYPE = 28
let FILTER_TYPE = 29
let REVERSED_TYPE = 30
let KEYS_TYPE = 31
let VALUES_TYPE = 32
let ITEMS_TYPE = 33
let ELLIPSIS_TYPE = 34
let NOT_IMPLEMENTED_TYPE = 35
let FILE_TYPE = 36
let TRACEBACK_TYPE = 37
let CELL_TYPE = 38
let ITER_TYPE = 39
let GENERIC_TYPE = 40
let UNION_TYPE = 41
let MEMORYVIEW_TYPE = 42
let PATTERN_TYPE = 43
let MATCH_TYPE = 44
let CODE_TYPE = 45
let FRAME_TYPE = 46
let COROUTINE_TYPE = 47
let ASYNC_GENERATOR_TYPE = 48
let METHOD_DESCRIPTOR_TYPE = 49
let LIST_ITERATOR_TYPE = 50
let TUPLE_ITERATOR_TYPE = 51
let RANGE_ITERATOR_TYPE = 52
let TEXT_ITERATOR_TYPE = 53
let BYTES_ITERATOR_TYPE = 54
let KEY_ITERATOR_TYPE = 55
let VALUE_ITERATOR_TYPE = 56
let ITEM_ITERATOR_TYPE = 57
let SET_ITERATOR_TYPE = 58
let CALL_ITERATOR_TYPE = 59
let LIST_REVERSED_TYPE = 60
let STRING_IO_TYPE = 61
let BYTES_IO_TYPE = 62

# The exceptions come after them.
let FIRST_ERROR = 63
let BASE_EXCEPTION = 63
let EXCEPTION = 64
let SYSTEM_EXIT = 65
let KEYBOARD_INTERRUPT = 66
let GENERATOR_EXIT = 67
let STOP_ITERATION = 68
let STOP_ASYNC_ITERATION = 69
let ARITHMETIC_ERROR = 70
let FLOATING_POINT_ERROR = 71
let OVERFLOW_ERROR = 72
let ZERO_DIVISION_ERROR = 73
let ASSERTION_ERROR = 74
let ATTRIBUTE_ERROR = 75
let BUFFER_ERROR = 76
let EOF_ERROR = 77
let IMPORT_ERROR = 78
let MODULE_NOT_FOUND_ERROR = 79
let LOOKUP_ERROR = 80
let INDEX_ERROR = 81
let KEY_ERROR = 82
let MEMORY_ERROR = 83
let NAME_ERROR = 84
let UNBOUND_LOCAL_ERROR = 85
let OS_ERROR = 86
let BLOCKING_IO_ERROR = 87
let CHILD_PROCESS_ERROR = 88
let CONNECTION_ERROR = 89
let BROKEN_PIPE_ERROR = 90
let CONNECTION_ABORTED_ERROR = 91
let CONNECTION_REFUSED_ERROR = 92
let CONNECTION_RESET_ERROR = 93
let FILE_EXISTS_ERROR = 94
let FILE_NOT_FOUND_ERROR = 95
let INTERRUPTED_ERROR = 96
let IS_A_DIRECTORY_ERROR = 97
let NOT_A_DIRECTORY_ERROR = 98
let PERMISSION_ERROR = 99
let PROCESS_LOOKUP_ERROR = 100
let TIMEOUT_ERROR = 101
let REFERENCE_ERROR = 102
let RUNTIME_ERROR = 103
let NOT_IMPLEMENTED_ERROR = 104
let RECURSION_ERROR = 105
let SYNTAX_ERROR = 106
let INDENTATION_ERROR = 107
let TAB_ERROR = 108
let SYSTEM_ERROR = 109
let TYPE_ERROR = 110
let VALUE_ERROR = 111
let UNICODE_ERROR = 112
let UNICODE_DECODE_ERROR = 113
let UNICODE_ENCODE_ERROR = 114
let UNICODE_TRANSLATE_ERROR = 115
let WARNING = 116
let DEPRECATION_WARNING = 117
let FUTURE_WARNING = 118
let IMPORT_WARNING = 119
let PENDING_DEPRECATION_WARNING = 120
let RESOURCE_WARNING = 121
let RUNTIME_WARNING = 122
let SYNTAX_WARNING = 123
let UNICODE_WARNING = 124
let USER_WARNING = 125
let BYTES_WARNING = 126
let ENCODING_WARNING = 127
let BASE_EXCEPTION_GROUP = 128
let EXCEPTION_GROUP = 129
let PYTHON_FINALIZATION_ERROR = 130
let UNSUPPORTED_OPERATION = 131
# More types of files, and those of modules.
let BUFFERED_READER_TYPE = 132
let BUFFERED_WRITER_TYPE = 133
let BUFFERED_RANDOM_TYPE = 134
let FILE_IO_TYPE = 135
# The types of ../../compiler/python/modules.os.
let VERSION_INFO_TYPE = 136
let FLOAT_INFO_TYPE = 137
let INT_INFO_TYPE = 138
let HASH_INFO_TYPE = 139
let FLAGS_TYPE = 140
let STRUCT_TIME_TYPE = 141
let RANDOM_TYPE = 142
let NAMESPACE_TYPE = 143
let SYSTEM_RANDOM_TYPE = 144
let TYPES = 200
