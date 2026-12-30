# What the C compiler says when something is wrong: first the way gcc says
# it, in English, with the line of the program and a mark below it, and then
# what it means in the reader's language (hints.os).

import "hints"
import "../speak"
import "../../runtime/widths"

# The texts of gcc, and the name of the warning if it has one. %1, %2 … are
# filled in.
let TEXTS = {
  # The preprocessor.
  comment: ["unterminated comment"],
  quote: ["missing terminating %1 character"],
  stray: ["stray '%1' in program"],
  unterminated: ["unterminated #%1"],
  extra: ["extra tokens at end of preprocessor directive"],
  macro_name: ["macro names must be identifiers"],
  directive: ["invalid preprocessing directive #%1"],
  without_if: ["#%1 without #if"],
  after_else: ["#%1 after #else"],
  user_error: ["#%2 %1"],
  include_name: ["#include expects \"FILENAME\" or <FILENAME>"],
  no_file: ["%1: No such file or directory"],
  no_header: ["Osumium does not have the header '%1' yet"],
  nested_includes: ["#include nested depth 200 exceeds maximum of 200"],
  macro_params: ["expected parameter name, found something else"],
  macro_open: ["unterminated argument list invoking macro \"%1\""],
  macro_many: ["macro \"%1\" passed %2 arguments, but takes just %3"],
  macro_few: ["macro \"%1\" requires %2 arguments, but only %3 given"],
  macro_text: ["'#' is not followed by a macro parameter"],
  paste: ["pasting \"%1\" and \"%2\" does not give a valid preprocessing token"],
  no_condition: ["#%1 with no expression"],
  condition: ["missing binary operator or operand before token \"%1\""],
  zero_condition: ["division by zero in #if"],
  # Numbers and characters.
  octal: ["invalid digit \"%1\" in octal constant"],
  suffix: ["invalid suffix \"%1\" on integer constant"],
  suffix_point: ["invalid suffix \"%1\" on floating constant"],
  exponent: ["exponent has no digits"],
  hex_escape: ["\\x used with no following hex digits"],
  escape: ["unknown escape sequence: '\\%1'"],
  empty_character: ["empty character constant"],
  long_character: ["multi-character character constant", "multichar"],
  number_unsigned: ["integer constant is so large that it is unsigned"],
  number_large: ["integer constant is too large for its type"],
  # The grammar.
  expected: ["expected %1 %2"],
  expected_end: ["expected declaration or statement at end of input"],
  unknown_type: ["unknown type name '%1'"],
  unknown_type_like: ["unknown type name '%1'; did you mean '%2'?"],
  include_for: ["'%1' is defined in header '<%2>'; this is probably fixable by adding '#include <%2>'"],
  not_yet: ["%1 is not supported by Osumium yet"],
  else_alone: ["'else' without a previous 'if'"],
  two_types: ["two or more data types in declaration specifiers"],
  signed_unsigned: ["both 'signed' and 'unsigned' in declaration specifiers"],
  two_storage: ["multiple storage classes in declaration specifiers"],
  useless: ["useless type name in empty declaration"],
  declares_nothing: ["declaration does not declare anything"],
  implicit_int: ["type defaults to 'int' in declaration of '%1'", "implicit-int"],
  implicit_result: ["return type defaults to 'int'", "implicit-int"],
  # Structs, unions and enums.
  wrong_tag: ["'%1' defined as wrong kind of tag"],
  struct_again: ["redefinition of '%1'"],
  bits_type: ["bit-field '%1' has invalid type"],
  bits_many: ["width of '%1' exceeds its type"],
  bits_constant: ["bit-field '%1' width not an integer constant"],
  member_function: ["field '%1' declared as a function"],
  member_open: ["field '%1' has incomplete type"],
  member_twice: ["duplicate member '%1'"],
  enum_constant: ["enumerator value for '%1' is not an integer constant"],
  align_constant: ["requested alignment is not an integer constant"],
  # Declarations.
  array_of_functions: ["declaration of an array of functions"],
  array_of_voids: ["declaration of an array of voids"],
  array_of_open: ["array type has incomplete element type"],
  size_not_int: ["size of array '%1' has non-integer type"],
  size_negative: ["size of array '%1' is negative"],
  size_not_constant: ["variably modified '%1' at file scope"],
  function_returns: ["'%1' declared as function returning %2"],
  void_parameter: ["parameter has incomplete type"],
  void_variable: ["variable or field '%1' declared void"],
  function_value: ["function '%1' is initialized like a variable"],
  storage_unknown: ["storage size of '%1' isn't known"],
  storage_not_constant: ["storage size of '%1' isn't constant"],
  array_size_missing: ["array size missing in '%1'"],
  array_one: ["array '%1' assumed to have one element"],
  variable_initial: ["variable-sized object may not be initialized"],
  redefinition: ["redefinition of '%1'"],
  other_kind: ["'%1' redeclared as different kind of symbol"],
  conflicting: ["conflicting types for '%1'; have '%2'"],
  conflicting_builtin: ["conflicting types for built-in function '%1'; expected '%2'", "builtin-declaration-mismatch"],
  previous_declaration: ["previous declaration of '%1' with type '%2'"],
  previous_definition: ["previous definition of '%1' with type '%2'"],
  implicit_before: ["previous implicit declaration of '%1' with type '%2'"],
  no_parameter_name: ["ISO C does not support omitting parameter names in function definitions before C2X", "pedantic"],
  parameter_twice: ["redefinition of parameter '%1'"],
  parameter_open: ["parameter '%1' has incomplete type"],
  result_open: ["return type is an incomplete type"],
  assert_constant: ["expression in static assertion is not constant"],
  assert_failed: ["static assertion failed"],
  assert_failed_text: ["static assertion failed: \"%1\""],
  # Initial values.
  initializer_array: ["array initializer must be an initializer list or string literal"],
  invalid_initializer: ["invalid initializer"],
  wide_text: ["wide character array initialized from an incompatible string"],
  text_long: ["initializer-string for array of 'char' is too long"],
  empty_scalar: ["empty scalar initializer"],
  braces_scalar: ["braces around scalar initializer"],
  excess_scalar: ["excess elements in scalar initializer"],
  excess_array: ["excess elements in array initializer"],
  excess_struct: ["excess elements in struct initializer"],
  excess_union: ["excess elements in union initializer"],
  designator_array: ["array index in non-array initializer"],
  designator_large: ["array index in initializer exceeds array bounds"],
  designator_member: ["'%1' has no member named '%2'"],
  designator_struct: ["field name not in record or union initializer"],
  designator_constant: ["nonconstant array index in initializer"],
  not_constant: ["initializer element is not constant"],
  # Statements.
  label_unknown: ["label '%1' used but not defined"],
  label_twice: ["duplicate label '%1'"],
  label_first: ["previous definition of '%1' with type 'void'"],
  break_outside: ["break statement not within loop or switch"],
  continue_outside: ["continue statement not within a loop"],
  switch_type: ["switch quantity not an integer"],
  case_constant: ["case label does not reduce to an integer constant"],
  case_outside: ["case label not within a switch statement"],
  case_twice: ["duplicate case value"],
  case_first: ["previously used here"],
  default_outside: ["'default' label not within a switch statement"],
  default_twice: ["multiple default labels in one switch"],
  default_first: ["this is the first default label"],
  return_nothing: ["'return' with no value, in function returning non-void"],
  return_something: ["'return' with a value, in function returning void"],
  return_local: ["function returns address of local variable", "return-local-addr"],
  declared_here: ["declared here"],
  # Names.
  undeclared: ["'%1' undeclared (first use in this function)"],
  undeclared_like: ["'%1' undeclared (first use in this function); did you mean '%2'?"],
  undeclared_here: ["'%1' undeclared here (not in a function)"],
  only_once: ["each undeclared identifier is reported only once for each function it appears in"],
  implicit_function: ["implicit declaration of function '%1'", "implicit-function-declaration"],
  implicit_like: ["implicit declaration of function '%1'; did you mean '%2'?", "implicit-function-declaration"],
  no_function: ["undefined reference to '%1'"],
  no_main: ["undefined reference to 'main'"],
  # Expressions.
  operands: ["invalid operands to binary %1 (have '%2' and '%3')"],
  unary_type: ["wrong type argument to %1"],
  need_scalar: ["used struct type value where scalar is required"],
  need_number: ["aggregate value used where a number was expected"],
  void_value: ["void value not ignored as it ought to be"],
  open_struct: ["invalid use of undefined type '%1'"],
  pointer_open: ["invalid use of undefined type '%1'"],
  shift_negative: ["%1 shift count is negative", "shift-count-negative"],
  shift_large: ["%1 shift count >= width of type", "shift-count-overflow"],
  zero_division: ["division by zero", "div-by-zero"],
  integer_overflow: ["integer overflow in expression of type '%1' results in '%2'", "overflow"],
  overflow: ["overflow in conversion from '%1' to '%2' changes value from '%3' to '%4'", "overflow"],
  overflow_unsigned: ["unsigned conversion from '%1' to '%2' changes value from '%3' to '%4'", "overflow"],
  overflow_plain: ["conversion from '%1' to '%2' changes value from '%3' to '%4'", "overflow"],
  compare_pointers: ["comparison of distinct pointer types lacks a cast"],
  compare_int: ["comparison between pointer and integer"],
  choice_types: ["type mismatch in conditional expression"],
  choice_int: ["pointer/integer type mismatch in conditional expression"],
  choice_pointers: ["pointer type mismatch in conditional expression"],
  cast_struct: ["conversion to non-scalar type requested"],
  cast_pointer: ["cannot convert to a pointer type"],
  cast_from_pointer: ["pointer value used where a floating-point was expected"],
  address_of: ["lvalue required as unary '&' operand"],
  address_of_bits: ["cannot take address of bit-field '%1'"],
  address_of_register: ["address of register variable '%1' requested"],
  deref_type: ["invalid type argument of unary '*' (have '%1')"],
  deref_void: ["dereferencing 'void *' pointer"],
  subscript_of: ["subscripted value is neither array nor pointer nor vector"],
  subscript_type: ["array subscript is not an integer"],
  subscript_function: ["subscripted value is pointer to function"],
  member_of: ["request for member '%1' in something not a structure or union"],
  use_arrow: ["'%1' is a pointer; did you mean to use '->'?"],
  arrow_type: ["invalid type argument of '->' (have '%1')"],
  no_member: ["'%1' has no member named '%2'"],
  no_member_like: ["'%1' has no member named '%2'; did you mean '%3'?"],
  not_a_place: ["lvalue required as %1"],
  assign_array: ["assignment to expression with array type"],
  read_only: ["%1 of read-only %2 '%3'"],
  read_only_object: ["%1 of member '%2' in read-only object"],
  sizeof_open: ["invalid application of 'sizeof' to incomplete type '%1'"],
  sizeof_bits: ["'sizeof' applied to a bit-field"],
  generic_none: ["'_Generic' selector of type '%1' is not compatible with any association"],
  not_list: ["argument is not of type 'va_list'"],
  no_rest: ["'va_start' used in function with fixed arguments"],
  small_argument: ["'%1' is promoted to a larger type when passed through '...'"],
  # Conversions.
  discards_assign: ["assignment discards 'const' qualifier from pointer target type", "discarded-qualifiers"],
  discards_initial: ["initialization discards 'const' qualifier from pointer target type", "discarded-qualifiers"],
  discards_return: ["return discards 'const' qualifier from pointer target type", "discarded-qualifiers"],
  discards_argument: ["passing argument %1 of '%2' discards 'const' qualifier from pointer target type", "discarded-qualifiers"],
  pointers_assign: ["assignment to '%1' from incompatible pointer type '%2'", "incompatible-pointer-types"],
  pointers_initial: ["initialization of '%1' from incompatible pointer type '%2'", "incompatible-pointer-types"],
  pointers_return: ["returning '%2' from a function with incompatible return type '%1'", "incompatible-pointer-types"],
  pointers_argument: ["passing argument %1 of '%2' from incompatible pointer type", "incompatible-pointer-types"],
  from_int_assign: ["assignment to '%1' from '%2' makes pointer from integer without a cast", "int-conversion"],
  from_int_initial: ["initialization of '%1' from '%2' makes pointer from integer without a cast", "int-conversion"],
  from_int_return: ["returning '%2' from a function with return type '%1' makes pointer from integer without a cast", "int-conversion"],
  from_int_argument: ["passing argument %1 of '%2' makes pointer from integer without a cast", "int-conversion"],
  to_int_assign: ["assignment to '%1' from '%2' makes integer from pointer without a cast", "int-conversion"],
  to_int_initial: ["initialization of '%1' from '%2' makes integer from pointer without a cast", "int-conversion"],
  to_int_return: ["returning '%2' from a function with return type '%1' makes integer from pointer without a cast", "int-conversion"],
  to_int_argument: ["passing argument %1 of '%2' makes integer from pointer without a cast", "int-conversion"],
  no_fit_assign: ["incompatible types when assigning to type '%1' from type '%2'"],
  no_fit_initial: ["incompatible types when initializing type '%1' using type '%2'"],
  no_fit_return: ["incompatible types when returning type '%2' but '%1' was expected"],
  no_fit_argument: ["incompatible type for argument %1 of '%2'"],
  but_argument: ["expected '%1' but argument is of type '%2'"],
  # Calls.
  no_main: ["undefined reference to 'main'"],
  no_function: ["undefined reference to '%1'"],
  no_object: ["undefined reference to '%1'"],
  not_there: ["Osumium does not have the function '%1' yet"],
  args_few: ["too few arguments to function '%1'"],
  args_many: ["too many arguments to function '%1'"],
  not_function: ["called object '%1' is not a function or function pointer"],
  not_function_value: ["called object is not a function or function pointer"],
  format_wrong: ["format '%1' expects argument of type '%2', but argument %3 has type '%4'", "format="],
  format_width: ["field width specifier '%1' expects argument of type '%2', but argument %3 has type '%4'", "format="],
  format_few: ["format '%1' expects a matching '%2' argument", "format="],
  format_many: ["too many arguments for format", "format-extra-args"],
  format_unknown: ["unknown conversion type character '%1' in format", "format="],
  format_end: ["spurious trailing '%' in format", "format="]
}

fn file_of(loc) {
  return shift_right(loc, 36)
}

fn line_of(loc) {
  return bit_and(shift_right(loc, 12), 16777215)
}

fn column_of(loc) {
  return bit_and(loc, 4095)
}

# Puts the items in for %1, %2 and so on.
fn filled(text, items) {
  parts = split(text, "%")
  out = parts[1]
  for i in 2..len(parts) {
    part = parts[i]
    n = 0
    if part != "" {
      n = index_of("123456789", part[1])
    }
    if n != nil and n > 0 and n <= len(items) {
      out += str(items[n]) + part[2..len(part)]
    } else {
      out += "%" + part
    }
  }
  return out
}

# Writes everything that is wrong, the way gcc does.
fn show(s) {
  out = []
  inside = nil
  hinted = {}
  # The place whose line was shown last: it is not shown twice.
  last = 0
  for i, x in s.problems {
    if x.loc < 4096 {
      continue
    }
    file = s.files[file_of(x.loc)]
    if file.system and x.kind == "warning" {
      continue
    }
    if x.kind != "note" and x.inside != inside {
      if x.inside == nil {
        push(out, file.path + ": At top level:")
      } else {
        push(out, file.path + ": In function '" + x.inside + "':")
      }
      inside = x.inside
    }
    line = ""
    n = line_of(x.loc)
    if n <= len(file.lines) {
      line = file.lines[n]
    }
    column = column_of(x.loc)
    entry = TEXTS[x.id]
    text = filled(entry[1], x.items)
    if x.id == "user_error" {
      text = "#" + x.kind + " " + x.items[1]
      if x.kind == "fatal error" {
        text = "#error " + x.items[1]
      }
    }
    kind = x.kind
    if x.id == "user_error" and kind == "fatal error" {
      kind = "error"
    }
    at = file.path + ":" + n + ":" + (width(line, column - 1) + 1) + ": "
    if x.id == "no_main" {
      push(out, file.path + ": error: " + text)
    } else {
      if len(entry) > 1 {
        text += " [-W" + entry[2] + "]"
      }
      push(out, at + kind + ": " + text)
      if x.loc != last or get(x, "put") != nil {
        show_line(out, file, n, line, column, x)
      }
      last = x.loc
    }
    if kind != "note" and not has(hinted, x.id) {
      h = hints.of(s.speak, x)
      if h != nil {
        push(out, "      = " + hints.WORD[s.speak] + filled(h, x.items))
        hinted[x.id] = true
      }
    }
    if x.kind == "fatal error" and x.id != "user_error" {
      push(out, "compilation terminated.")
    }
  }
  if len(out) > 0 {
    tell = s.tell
    tell(join(out, "\n"))
  }
  s.problems = []
}

# The line of the program with a mark under it. `x.also` is a place after it
# that is marked as well.
fn show_line(out, file, n, line, column, x) {
  push(out, numbered(n, line))
  start = width(line, column - 1)
  end = column + x.size - 1
  if end > len(line) {
    end = len(line)
  }
  size = width(line, end) - start
  mark = repeated(" ", start) + "^"
  if size > 1 {
    mark += repeated("~", size - 1)
  }
  also = get(x, "also")
  other = 0
  if also != nil and file_of(also.loc) == file_of(x.loc) {
    other = line_of(also.loc)
  }
  if other == n {
    mark = under(mark, line, also)
  }
  push(out, "      | " + mark)
  if get(x, "put") != nil {
    push(out, "      | " + repeated(" ", start) + x.put)
  }
  if other > n and other <= len(file.lines) {
    if other > n + 2 {
      push(out, "......")
    } else if other == n + 2 {
      push(out, numbered(n + 1, file.lines[n + 1]))
    }
    push(out, numbered(other, file.lines[other]))
    mark = under("", file.lines[other], also)
    push(out, "      | " + mark + repeated(" ", start + 1 - len(mark)))
  }
}

fn numbered(n, line) {
  number = str(n)
  return repeated(" ", 5 - len(number)) + number + " | " + without_tabs(line)
}

# The marks, with ~ under a place that comes after them.
fn under(mark, line, place) {
  start = width(line, column_of(place.loc) - 1)
  return mark + repeated(" ", start - len(mark)) + repeated("~", place.size)
}

fn repeated(text, n) {
  out = ""
  if n > 0 {
    repeat n {
      out += text
    }
  }
  return out
}

fn without_tabs(line) {
  out = ""
  at = 0
  for ch in line {
    if ch == "\t" {
      n = 8 - at mod 8
      out += repeated(" ", n)
      at += n
    } else if ch != "\r" {
      out += ch
      at += widths.of_letter(code_point(ch))
    }
  }
  return out
}

# How many places the first n characters take.
fn width(line, n) {
  at = 0
  i = 1
  while i <= n and i <= len(line) {
    if line[i] == "\t" {
      at += 8 - at mod 8
    } else {
      at += widths.of_letter(code_point(line[i]))
    }
    i += 1
  }
  if n > len(line) {
    at += n - len(line)
  }
  return at
}
