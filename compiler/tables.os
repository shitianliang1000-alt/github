# What the code generator looks things up in: the built-in functions, the
# operators, and what the host gives the program.

# What the host gives the program: [name, number of 32-bit arguments].
# Each returns one 32-bit number.
let HOST = [
  ["write", 3], ["exit", 1], ["arg_count", 0], ["arg_size", 1],
  ["arg_copy", 2], ["file_size", 2], ["file_read", 4], ["file_write", 4],
  ["file_exists", 2], ["calls", 3]
]

# For programs in C and Python there is one more, for everything else: the
# number of what the program wants, and where it is in memory (see
# runtime/host.os).
let MORE_HOST = [["system", 2]]
# And one for those with threads: to go on with another one, given its number
# and that of this one (see runtime/python/modules/threads.os).
let THREADS_HOST = [["change", 2]]

# The built-in functions: for each number of arguments, the runtime
# function that does it ("any": all the arguments, as one list).
let BUILTINS = {
  print: {any: "core.b_print"},
  len: {"1": "core.b_len"},
  str: {"1": "core.b_str"},
  type: {"1": "core.b_type"},
  push: {"2": "core.b_push", any: "core.b_push_all"},
  pop: {"1": "core.b_pop", "2": "core.b_pop_at"},
  insert: {"3": "core.b_insert"},
  remove: {"2": "core.b_remove"},
  keys: {"1": "core.b_keys"},
  values: {"1": "core.b_values"},
  has: {"2": "core.b_contains"},
  get: {"2": "core.b_get", "3": "core.b_get_or"},
  join: {"1": "core.b_join", "2": "core.b_join_with"},
  split: {"1": "core.b_split", "2": "core.b_split_at"},
  split_lines: {"1": "prelude.split_lines"},
  chars: {"1": "core.b_chars"},
  code_point: {"1": "core.b_code_point"},
  from_code_point: {"1": "core.b_from_code_point"},
  contains: {"2": "core.b_contains"},
  index_of: {"2": "core.b_index_of"},
  starts_with: {"2": "core.b_starts_with"},
  ends_with: {"2": "core.b_ends_with"},
  replace: {"3": "prelude.replace"},
  upper: {"1": "core.b_upper"},
  lower: {"1": "core.b_lower"},
  trim: {"1": "core.b_trim"},
  reverse: {"1": "core.b_reverse"},
  first: {"1": "prelude.first", "2": "prelude.first_n"},
  last: {"1": "prelude.last", "2": "prelude.last_n"},
  steps: {"3": "prelude.steps"},
  min: {any: "prelude.min"},
  max: {any: "prelude.max"},
  abs: {"1": "prelude.abs"},
  floor: {"1": "numbers.b_floor", "2": "numbers.b_floor_to"},
  round: {"1": "numbers.b_round", "2": "numbers.b_round_to"},
  ceil: {"1": "numbers.b_ceil", "2": "numbers.b_ceil_to"},
  gcd: {any: "prelude.gcd"},
  lcm: {any: "prelude.lcm"},
  factorial: {"1": "prelude.factorial"},
  shift_left: {"2": "core.b_shift_left"},
  shift_right: {"2": "core.b_shift_right"},
  bit_and: {"2": "core.b_bit_and"},
  bit_or: {"2": "core.b_bit_or"},
  bit_xor: {"2": "core.b_bit_xor"},
  bit_not: {"1": "core.b_bit_not"},
  args: {"0": "core.b_args"},
  exit: {"0": "core.b_exit0", "1": "core.b_exit"},
  # What `osumium eval` does with the value of the last statement. No program can
  # call it by this name.
  "(answer)": {"1": "core.b_answer"},
  # The same in the interactive mode.
  "(shown)": {"1": "core.b_shown"},
  # What `osumium test` makes of a `test` block.
  "(test)": {"2": "tests.b_test"},
  error: {"1": "core.b_error"},
  read_text: {"1": "encodings.b_read_text"},
  read_lines: {"1": "encodings.b_read_lines"},
  write_text: {"2": "core.b_write_text"},
  read_bytes: {"1": "core.b_read_bytes"},
  write_bytes: {"2": "core.b_write_bytes"},
  file_exists: {"1": "core.b_file_exists"},
  # A program that uses one of these gets command.os. Those after env are
  # only for the osumium command itself (compiler/main.os).
  env: {"1": "command.b_env"},
  complain: {"1": "command.b_complain"},
  own_path: {"0": "command.b_own_path"},
  working_folder: {"0": "command.b_working_folder"},
  is_file: {"1": "command.b_is_file"},
  text_or_nil: {"1": "command.b_text_or_nil"},
  base64_of: {"1": "command.b_base64_of"},
  real_folder: {"1": "command.b_real_folder"},
  ask: {"1": "command.b_ask"},
  run_program: {"3": "command.b_run_program"},
  watch_files: {"0": "command.b_watch_files"},
  watched_files: {"0": "command.b_watched_files"},
  file_hash: {"1": "command.b_file_hash"},
  file_stamp: {"1": "command.b_file_stamp"},
  private_folder: {"1": "command.b_private_folder"},
  rename_file: {"2": "command.b_rename_file"},
  remove_file: {"1": "command.b_remove_file"},
  run_kept: {"4": "command.b_run_kept"},
  deep_calls: {"0": "command.b_deep_calls"},
  start_again: {"1": "command.b_start_again"},
  make_slots: {"0": "command.b_make_slots"},
  slot_put: {"2": "command.b_slot_put"},
  slot_text: {"1": "command.b_slot_text"},
  swap_slots: {"2": "command.b_swap_slots"},
  is_terminal: {"1": "command.b_is_terminal"},
  has_colors: {"1": "command.b_has_colors"},
  read_typed: {"1": "command.b_read_typed"},
  start_input: {"1": "command.b_start_input"},
  run_shell: {"2": "command.b_run_shell"},
  milliseconds: {"0": "command.b_milliseconds"},
  num: {"1": "numbers.b_num", "2": "numbers.b_num_with"},
  approx: {"1": "numbers.b_approx"},
  exact: {"1": "numbers.b_exact"},
  format: {"1": "numbers.b_format", "2": "numbers.b_format_to", "3": "numbers.b_format_with"},
  table: {"1": "grid.b_table"},
  align: {"2": "grid.b_align", "3": "grid.b_align_to"},
  normalize: {"1": "tidy.b_normalize"},
  sqrt: {"1": "numbers.b_sqrt"},
  exp: {"1": "numbers.b_exp"},
  log: {"1": "numbers.b_log", "2": "numbers.b_log_base"},
  sin: {"1": "numbers.b_sin"},
  cos: {"1": "numbers.b_cos"},
  tan: {"1": "numbers.b_tan"},
  asin: {"1": "numbers.b_asin"},
  acos: {"1": "numbers.b_acos"},
  atan: {"1": "numbers.b_atan"},
  atan2: {"2": "numbers.b_atan2"},
  radians: {"1": "numbers.b_radians"},
  # The approximate number 3.141592653589793 (see core.pack).
  pi: {value: -9202806931857512254},
  map: {"2": "prelude.map"},
  filter: {"2": "prelude.filter"},
  any: {"1": "prelude.any_true", "2": "prelude.any"},
  all: {"1": "prelude.all_true", "2": "prelude.all"},
  count: {"1": "prelude.count", "2": "prelude.count_of"},
  reduce: {"2": "prelude.reduce", "3": "prelude.reduce_from"},
  unique: {"1": "prelude.unique"},
  group: {"2": "prelude.group", "3": "prelude.group_into"},
  copy: {"1": "prelude.copy"},
  zip: {any: "prelude.zip"},
  sum: {any: "prelude.sum"},
  avg: {any: "prelude.avg"},
  median: {any: "prelude.median"},
  sort: {
    "1": "prelude.sort", "2": "prelude.sort_by", "3": "prelude.sort_by_two"
  },
  sorted: {
    "1": "prelude.sorted", "2": "prelude.sorted_by",
    "3": "prelude.sorted_by_two"
  },
  hex: {"1": "prelude.hex"},
  bin: {"1": "prelude.bin"},
  oct: {"1": "prelude.oct"},
  union: {"2": "prelude.union"},
  intersection: {"2": "prelude.intersection"},
  difference: {"2": "prelude.difference"},
  # A program that uses one of these gets the file of the runtime that is
  # named here, which others do not have.
  input: {
    "0": "world.b_input", "1": "world.b_input_after", "2": "fields.b_input_or"
  },
  random: {"0": "world.b_random"},
  random_int: {"2": "world.b_random_int"},
  choice: {"1": "world.b_choice"},
  shuffle: {"1": "world.b_shuffle"},
  sleep: {"1": "world.b_sleep"},
  append_text: {"2": "world.b_append_text"},
  list_files: {"0": "world.b_list_files", "1": "world.b_list_files_in"},
  now: {"0": "clock.now"},
  today: {"0": "clock.today"},
  # A program with dates gets the part of the runtime for them.
  date: {"1": "dates.date", "2": "dates.date_in_order", "3": "dates.date_from"},
  years_between: {"2": "dates.years_between"},
  months_between: {"2": "dates.months_between"},
  time: {"1": "amounts.time_in_text", "2": "amounts.time_from"},
  json_parse: {"1": "json.b_json_parse"},
  json_text: {"1": "json.b_json_text", "2": "json.b_json_text_with"},
  read_csv: {"1": "csv.b_read_csv", "2": "csv.b_read_csv_with"},
  write_csv: {"2": "csv.b_write_csv", "3": "csv.b_write_csv_with"},
  # A program that uses one of the functions in `amounts` gets the part of the
  # runtime for numbers with units.
  unit: {"1": "core.b_unit"},
  value: {"1": "core.b_value", "2": "amounts.value_in"},
  degrees: {"1": "amounts.degrees"},
  # A program that uses one of these, or @, gets the part of the runtime for
  # matrices.
  matrix: {"1": "matrix.b_matrix"},
  vector: {"1": "matrix.b_vector"},
  zeros: {"1": "matrix.b_zeros", "2": "matrix.b_zeros_2"},
  ones: {"1": "matrix.b_ones", "2": "matrix.b_ones_2"},
  identity: {"1": "matrix.b_identity"},
  random_matrix: {"2": "matrix.b_random_matrix", "3": "matrix.b_random_from"},
  normal_matrix: {"2": "matrix.b_normal_matrix", "3": "matrix.b_normal_from"},
  shape: {"1": "matrix.b_shape"},
  reshape: {"3": "matrix.b_reshape"},
  transpose: {"1": "matrix.b_transpose"},
  column: {"2": "matrix.b_column"},
  dot: {"2": "matrix.b_dot"},
  tanh: {"1": "matrix.b_tanh"},
  sigmoid: {"1": "matrix.b_sigmoid"},
  relu: {"1": "matrix.b_relu"},
  softmax: {"1": "matrix.b_softmax"},
  row_sums: {"1": "matrix.b_row_sums"},
  column_sums: {"1": "matrix.b_column_sums"},
  index_of_max: {"1": "matrix.b_index_of_max"},
  # A program that uses one of these gets the part for windows.
  window: {"1": "windows.b_window_only", "2": "windows.b_window"},
  button: {"1": "windows.b_button_only", "2": "windows.b_button"},
  row: {"1": "windows.b_row"},
  card: {"1": "windows.b_card_only", "2": "windows.b_card"},
  color: {"1": "windows.b_color", "2": "windows.b_color_in"},
  design: {any: "windows.b_design"},
  image: {"1": "windows.b_image", "2": "windows.b_image_about"},
  heading: {"1": "windows.b_heading"},
  checkbox: {"1": "windows.b_checkbox", "2": "windows.b_checkbox_or"},
  slider: {"2": "windows.b_slider", "3": "windows.b_slider_from"},
  select: {"2": "windows.b_select", "3": "windows.b_select_from"},
  chart: {"1": "windows.b_chart"},
  line_chart: {"1": "windows.b_line_chart"},
  show_big: {"1": "windows.b_big_only", "2": "windows.b_big"},
  reset: {"0": "windows.b_reset", "1": "windows.b_reset_one"},
  timer: {"2": "windows.b_timer"}
}

# x.date is a column of a table, and never what the function makes of x.
let NOT_AFTER_A_POINT = ["date", "time"]

# In such a program these take matrices too.
let WITH_MATRICES = {
  exp: {"1": "matrix.b_exp"},
  log: {"1": "matrix.b_log", "2": "matrix.b_log_base"},
  sqrt: {"1": "matrix.b_sqrt"},
  sin: {"1": "matrix.b_sin"},
  cos: {"1": "matrix.b_cos"},
  abs: {"1": "matrices.abs"},
  sum: {any: "matrices.sum"},
  avg: {any: "matrices.avg"},
  min: {any: "matrices.min"},
  max: {any: "matrices.max"}
}

# In a program with windows, these are for them too.
let WITH_WINDOWS = {
  input: {
    "0": "world.b_input", "1": "windows.b_input", "2": "windows.b_input_or"
  },
  table: {"1": "windows.b_table"}
}

# In a program with windows, these take how the thing that they make looks, as
# arguments by name: heading("Menu", size: 34). ../runtime/designs.os knows
# the names. For design(button, size: 20), button stands for all buttons.
let DESIGNED = [
  "window", "button", "row", "card", "heading", "image", "checkbox", "slider", "select", "table",
  "chart", "line_chart", "show_big", "input", "print", "design"
]

# Built-in functions that always make a new matrix. Nothing else has it, so
# what uses it next can put its own result in the same place.
let MAKE_NEW = [
  "matrix", "vector", "zeros", "ones", "identity", "random_matrix",
  "normal_matrix", "reshape", "transpose", "column", "tanh", "sigmoid",
  "relu", "softmax", "row_sums", "column_sums", "exp", "log", "sqrt", "abs",
  "sin", "cos"
]
# Built-in functions that change their first argument.
let CHANGE = ["push", "pop", "insert", "remove", "sort", "shuffle"]
# With one argument, these give a number or a list of numbers.
let ONLY_LOOK = ["sum", "avg", "min", "max", "shape", "index_of_max", "len"]
# The operators that can do that, and the functions, with their numbers in
# vectors.os.
let AGAIN = {
  "+": "matrix.add_again", "-": "matrix.subtract_again",
  "*": "matrix.multiply_again", "/": "matrix.divide_again",
  "^": "matrix.power_again"
}
let EACH_AGAIN = {sqrt: 11, exp: 13, log: 14, tanh: 15, sigmoid: 16, relu: 17}

# Operators and the runtime functions that do them.
let BINARY = {
  "+": "core.op_add", "-": "core.op_sub", "*": "core.op_mul",
  "/": "core.op_div", mod: "core.op_mod", "^": "core.op_pow",
  "@": "matrix.op_product"
}
let COMPARE = {
  "==": "core.op_eq", "!=": "core.op_ne", "<": "core.op_lt",
  "<=": "core.op_le", ">": "core.op_gt", ">=": "core.op_ge", in: "core.op_in"
}

# The same in raw mode: machine instructions.
let RAW_BINARY = {"+": 124, "-": 125, "*": 126, "/": 127, mod: 129}
let RAW_COMPARE = {"==": 81, "!=": 82, "<": 83, "<=": 87, ">": 85, ">=": 89}

# Raw mode only: [instruction, number of arguments].
let RAW_OPS = {
  bit_and: [131, 2], bit_or: [132, 2], bit_xor: [133, 2],
  shift_left: [134, 2], shift_right: [135, 2], shift_right_u: [136, 2],
  rotate_left: [137, 2], rotate_right: [138, 2],
  leading_zeros: [121, 1], divide_u: [128, 2], remainder_u: [130, 2],
  # The lowest 8, 16 or 32 bits as a number with a sign.
  extend8: [194, 1], extend16: [195, 1], extend32: [196, 1]
}
# The same for tests, which are true or false. divide_u, remainder_u and
# below take the numbers as 0 or more.
let RAW_TESTS = {below: 84}

# Raw mode also knows numbers with a point, of 64 bits ("f"), and a few of
# them side by side ("v"); plain whole numbers are "i". For each function on
# them: what it takes, what it gives, and the instruction. From 256 on
# those are WebAssembly's instructions for several numbers at once, which
# have a number of their own after the byte 0xFD.
let RAW_TYPED = {
  # The same 64 bits as a number of the other kind.
  as_float: ["i", "f", 191], bits: ["f", "i", 189],
  # The same number.
  to_float: ["i", "f", 185], truncate: ["f", "i", 176],
  square_root: ["f", "f", 159],
  load_float: ["i", "f", 43], store_float: ["if", "", 57],
  load_vector: ["i", "v", 256], store_vector: ["iv", "", 267],
  # The same number at every place.
  spread: ["f", "v", 276],
  vector_root: ["v", "v", 495],
  # The second one where it is not a number.
  vector_min: ["vv", "v", 502], vector_max: ["vv", "v", 503],
  # All bits 1 where it is true, or all 0.
  vector_less: ["vv", "v", 329], vector_equal: ["vv", "v", 327],
  vector_and: ["vv", "v", 334], vector_and_not: ["vv", "v", 335],
  vector_or: ["vv", "v", 336], vector_xor: ["vv", "v", 337],
  # The bits at every place as a whole number. How far they move is known.
  add_whole: ["vv", "v", 462], subtract_whole: ["vv", "v", 465],
  shift_left_whole: ["vi", "v", 459], shift_right_whole: ["vi", "v", 461]
}
let RAW_FLOAT = {"+": 160, "-": 161, "*": 162, "/": 163}
let RAW_VECTOR = {"+": 496, "-": 497, "*": 498, "/": 499}
let RAW_FLOAT_COMPARE = {
  "==": 97, "!=": 98, "<": 99, ">": 100, "<=": 101, ">=": 102
}

# Reading and writing memory: the instruction, and the number of bytes as a
# power of 2. The names that end with _s are for numbers with a sign.
let RAW_LOADS = {
  load: [41, 3], load32: [53, 2], load16: [51, 1], load8: [49, 0],
  load32_s: [52, 2], load16_s: [50, 1], load8_s: [48, 0]
}
let RAW_STORES = {
  store: [55, 3], store32: [62, 2], store16: [61, 1], store8: [60, 0]
}

# In programs that are machine code (native.os): the functions that take
# the place of a host and of WebAssembly's instructions for memory. Those
# with a name like host_write are linux.write and so on.
let NATIVE = {
  mem_copy: "linux.copy", mem_fill: "linux.fill",
  memory_pages: "linux.pages", memory_grow: "linux.grow",
  choose_width: "linux.choose_width"
}
# Raw mode only, and only there: instructions of native.os.
let NATIVE_OPS = {
  real: 245, on_fault: 246, move_bytes: 247, fill_bytes: 248,
  ask_processor: 250, kept_registers: 251, save_registers: 239,
  start_thread: 238, take_and_add: 237, return_place: 235, switch_stack: 234,
  function_code: 233
}

# The runtime functions for expressions that cannot fail: the program need
# not note the line it is at before calling one of them.
let SAFE = {
  "core.b_print": true, "core.b_str": true, "core.b_type": true
}
