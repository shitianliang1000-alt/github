# raw
# The attributes of built-in objects: NAME(o) reads one and set_NAME(o, v)
# changes it. The compiler makes properties of them for the types.

import "../core"
import "arith"
import "calls"
import "dicts"
import "errors"
import "kinds"
import "lists"
import "ops"
import "texts"
import "trace"
import "types"

# ---------------------------------------------------------------- exceptions

fn e_args(e) {
  return load(errors.record_of(e) + 8)
}

fn set_e_args(e, v) {
  store(errors.record_of(e) + 8, lists.to_tuple(v))
}

fn or_none(v) {
  if v == 0 {
    return kinds.NONE
  }
  return v
}

fn e_traceback(e) {
  return or_none(load(errors.record_of(e) + 16))
}

fn set_e_traceback(e, v) {
  if v == kinds.NONE {
    store(errors.record_of(e) + 16, 0)
    return 0
  }
  if types.kind(v) != kinds.TRACEBACK {
    errors.type_error("__traceback__ must be a traceback or None")
  }
  store(errors.record_of(e) + 16, v)
}

fn e_with_traceback(e, v) {
  set_e_traceback(e, v)
  return e
}

fn e_cause(e) {
  return or_none(load(errors.record_of(e) + 24))
}

fn set_e_cause(e, v) {
  r = errors.record_of(e)
  if v != kinds.NONE and not errors.is_error(v) {
    errors.type_error("exception cause must be None or derive from BaseException")
  }
  store(r + 24, v)
  store32(r + 4, 1)
}

fn e_context(e) {
  return or_none(load(errors.record_of(e) + 32))
}

fn set_e_context(e, v) {
  if v != kinds.NONE and not errors.is_error(v) {
    errors.type_error("exception context must be None or derive from BaseException")
  }
  store(errors.record_of(e) + 32, v)
}

fn e_suppress(e) {
  return core.truth(load32(errors.record_of(e) + 4) == 1)
}

fn set_e_suppress(e, v) {
  n = 0
  if ops.truth(v) {
    n = 1
  }
  store32(errors.record_of(e) + 4, n)
}

fn e_notes(e) {
  v = load(errors.record_of(e) + 40)
  if v == 0 {
    types.fail_no_attribute(e, "__notes__")
  }
  return v
}

fn set_e_notes(e, v) {
  store(errors.record_of(e) + 40, v)
}

fn e_add_note(e, v) {
  if not texts.is_text(types.inside(v)) {
    errors.fail_for("note must be a str, not '", v, "'")
  }
  r = errors.record_of(e)
  if load(r + 40) == 0 {
    store(r + 40, core.list_new(2))
  }
  core.lpush(load(r + 40), v)
  return kinds.NONE
}

# What some kinds have more. Each kind has its own names for the four places.
fn e_first(e) {
  return load(errors.record_of(e) + 48)
}

fn set_e_first(e, v) {
  store(errors.record_of(e) + 48, v)
}

fn e_second(e) {
  return load(errors.record_of(e) + 56)
}

fn set_e_second(e, v) {
  store(errors.record_of(e) + 56, v)
}

fn e_third(e) {
  return load(errors.record_of(e) + 64)
}

fn set_e_third(e, v) {
  store(errors.record_of(e) + 64, v)
}

fn e_fourth(e) {
  return load(errors.record_of(e) + 72)
}

fn set_e_fourth(e, v) {
  store(errors.record_of(e) + 72, v)
}

# The i-th of the args, from 0.
fn arg(e, i) {
  args = e_args(e)
  if i < load32(args + 4) {
    return load(args + 8 + 8 * i)
  }
  return kinds.NONE
}

fn u_encoding(e) {
  return arg(e, 0)
}

fn u_object(e) {
  return arg(e, 1)
}

fn u_start(e) {
  return arg(e, 2)
}

fn u_end(e) {
  return arg(e, 3)
}

fn u_reason(e) {
  return arg(e, 4)
}

fn g_message(e) {
  return arg(e, 0)
}

fn g_exceptions(e) {
  return lists.to_tuple(arg(e, 1))
}

# A group with other exceptions, but with the same steps and notes.
fn derived(e, list) {
  if load32(list + 4) == 0 {
    return kinds.NONE
  }
  made = calls.call1(types.get(e, "derive"), list)
  if not types.is_a(made, kinds.BASE_EXCEPTION_GROUP) {
    errors.type_error("derive must return an instance of BaseExceptionGroup")
  }
  from = errors.record_of(e)
  r = errors.record_of(made)
  store32(r + 4, load32(from + 4))
  store(r + 16, load(from + 16))
  store(r + 24, load(from + 24))
  store(r + 32, load(from + 32))
  if load(from + 40) != 0 {
    store(r + 40, lists.to_list(load(from + 40)))
  }
  return made
}

fn g_derive(e, list) {
  t = errors.tuple2(arg(e, 0), list)
  return calls.call_all(types.at(kinds.BASE_EXCEPTION_GROUP), t, 0)
}

# Whether a type, one of several types or a function takes e.
fn is_meant(e, how) {
  if types.is_type(how) or types.kind(how) == kinds.TUPLE {
    return errors.fits(e, how)
  }
  return ops.truth(calls.call1(how, e))
}

# (a group with the exceptions that are meant or None, one with the others)
fn g_split(e, how) {
  if is_meant(e, how) {
    return errors.tuple2(e, kinds.NONE)
  }
  yes = lists.new(4)
  no = lists.new(4)
  all = g_exceptions(e)
  for i in 0..<load32(all + 4) {
    x = load(all + 8 + 8 * i)
    if types.is_a(x, kinds.BASE_EXCEPTION_GROUP) {
      both = g_split(x, how)
      if load(both + 8) != kinds.NONE {
        core.lpush(yes, load(both + 8))
      }
      if load(both + 16) != kinds.NONE {
        core.lpush(no, load(both + 16))
      }
    } else if is_meant(x, how) {
      core.lpush(yes, x)
    } else {
      core.lpush(no, x)
    }
  }
  return errors.tuple2(derived(e, yes), derived(e, no))
}

fn g_subgroup(e, how) {
  return load(g_split(e, how) + 8)
}

# Where the mistake of a SyntaxError is: see errors.os.
fn place_part(e, i) {
  return load(load(errors.record_of(e) + 56) + 8 + 8 * i)
}

fn set_place_part(e, i, v) {
  store(load(errors.record_of(e) + 56) + 8 + 8 * i, v)
}

fn y_filename(e) {
  return place_part(e, 0)
}

fn set_y_filename(e, v) {
  set_place_part(e, 0, v)
}

fn y_lineno(e) {
  return place_part(e, 1)
}

fn set_y_lineno(e, v) {
  set_place_part(e, 1, v)
}

fn y_offset(e) {
  return place_part(e, 2)
}

fn set_y_offset(e, v) {
  set_place_part(e, 2, v)
}

fn y_text(e) {
  return place_part(e, 3)
}

fn set_y_text(e, v) {
  set_place_part(e, 3, v)
}

fn y_end_lineno(e) {
  return place_part(e, 4)
}

fn set_y_end_lineno(e, v) {
  set_place_part(e, 4, v)
}

fn y_end_offset(e) {
  return place_part(e, 5)
}

fn set_y_end_offset(e, v) {
  set_place_part(e, 5, v)
}

fn y_how(e) {
  return place_part(e, 6)
}

fn set_y_how(e, v) {
  set_place_part(e, 6, v)
}

# ---------------------------------------------------------------- numbers

fn n_real(v) {
  if types.kind(v) == kinds.COMPLEX {
    return core.pack(load(v + 8))
  }
  return arith.number(v)
}

fn n_imag(v) {
  if types.kind(v) == kinds.COMPLEX {
    return core.pack(load(v + 16))
  }
  if core.is_float(v) {
    return core.pack(0)
  }
  return kinds.ZERO
}

fn n_numerator(v) {
  return arith.whole(v)
}

fn n_denominator(v) {
  return kinds.ONE
}

# ---------------------------------------------------------------- slices and ranges

fn first(v) {
  return load(v + 8)
}

fn second(v) {
  return load(v + 16)
}

fn third(v) {
  return load(v + 24)
}

fn s_indices(s, n) {
  size = ops.plain(ops.index(n))
  if size < 0 {
    errors.value_error("length should not be negative")
  }
  ops.cut(s, size)
  t = errors.tuple(3)
  a = ops.FROM
  step = ops.STEP
  low = 0
  high = size
  if step < 0 {
    low = -1
    high = size - 1
  }
  b = high
  if step < 0 {
    b = low
  }
  if load(s + 16) != kinds.NONE {
    b = ops.into_bounds(ops.slice_index(load(s + 16)), size, low, high)
  }
  store(t + 8, core.small(a))
  store(t + 16, core.small(b))
  store(t + 24, core.small(step))
  return t
}

fn r_start(r) {
  return core.small(load(r + 8))
}

fn r_stop(r) {
  return core.small(load(r + 16))
}

fn r_step(r) {
  return core.small(load(r + 24))
}

# ---------------------------------------------------------------- functions and methods

# property: fget, fset, fdel and __doc__; a bound method: __func__ and
# __self__; classmethod and staticmethod: __func__: these are `first` and
# the others.

fn p_doc(p) {
  return load(p + 32)
}

fn set_p_doc(p, v) {
  store(p + 32, v)
}

fn b_name(f) {
  return load(load(f + 8) + 40)
}

# The name and the text of a property, or of what @classmethod and
# @staticmethod give: those of its function.
fn d_name(d) {
  if types.kind(d) == kinds.PROPERTY {
    if load32(d + 4) == types.MEMBER {
      return load(d + 8)
    }
    if load32(d + 4) == types.FIELD {
      return load(d + 16)
    }
  }
  return types.get(load(d + 8), "__name__")
}

fn d_doc(d) {
  if types.kind(d) != kinds.PROPERTY {
    return types.get(load(d + 8), "__doc__")
  }
  if load32(d + 4) != 0 {
    return kinds.NONE
  }
  return load(d + 32)
}

fn b_qualname(f) {
  return load(load(f + 8) + 48)
}

fn b_doc(f) {
  return kinds.NONE
}

fn b_module(f) {
  return "builtins"
}

fn b_self(f) {
  return kinds.NONE
}

# ---------------------------------------------------------------- tracebacks, frames and code

fn t_next(t) {
  return or_none(load(t + 8))
}

fn t_lineno(t) {
  return core.small(trace.line_of(load(t + 16), load32(t + 4)))
}

fn t_frame(t) {
  return frame(load(t + 16), load32(t + 4))
}

# What a function that runs is known by: +4 the place in it, +8 the function,
# +16 where it is in the list of frames, or 0 when it is not there any more.
fn frame(info, place) {
  f = core.alloc(24)
  store32(f, kinds.FRAME)
  store32(f + 4, place)
  store(f + 8, info)
  store(f + 16, 0)
  return f
}

fn frame_at(p) {
  f = frame(load32(p), load32(p + 4))
  store(f + 16, p)
  return f
}

fn f_lineno(f) {
  return core.small(trace.line_of(load(f + 8), load32(f + 4)))
}

fn f_globals(f) {
  return load(trace.file_of(load(f + 8), load32(f + 4)) + 24)
}

fn f_locals(f) {
  return dicts.new()
}

fn f_back(f) {
  p = load(f + 16) - 8
  if p <= errors.FRAMES {
    return kinds.NONE
  }
  return frame_at(p)
}

# Of a frame or a generator.
fn f_code(f) {
  c = core.alloc(16)
  store(c, kinds.CODE)
  store(c + 8, load(f + 8))
  return c
}

fn c_name(c) {
  return load(load(c + 8) + 40)
}

fn c_qualname(c) {
  return load(load(c + 8) + 48)
}

fn c_firstlineno(c) {
  return core.small(load32(load(c + 8) + 96))
}

fn c_argcount(c) {
  return core.small(load32(load(c + 8) + 60))
}

fn c_kwonlyargcount(c) {
  return core.small(load32(load(c + 8) + 64))
}

fn c_posonlyargcount(c) {
  return core.small(load32(load(c + 8) + 72))
}

fn c_nlocals(c) {
  return core.small(load32(load(load(c + 8) + 104) + 4))
}

# The bits as Python has them: 3 for a function with variables of its own.
fn c_flags(c) {
  info = load(c + 8)
  flags = load32(info + 68)
  n = 3
  if bit_and(flags, calls.REST) != 0 {
    n += 4
  }
  if bit_and(flags, calls.OTHERS) != 0 {
    n += 8
  }
  if texts.contains(load(info + 48), "<locals>") {
    n += 16
  }
  if bit_and(flags, calls.COROUTINE) != 0 {
    if bit_and(flags, calls.GENERATOR) != 0 {
      n += 512
    } else {
      n += 128
    }
  } else if bit_and(flags, calls.GENERATOR) != 0 {
    n += 32
  }
  return core.small(n)
}

fn c_varnames(c) {
  return load(load(c + 8) + 104)
}

fn c_filename(c) {
  info = load(c + 8)
  if trace.is_made(info) {
    return load(trace.file_of(info, 0))
  }
  return load(trace.FILES + 32 * load32(info + 100))
}

# ---------------------------------------------------------------- generators, cells, views

fn g_running(g) {
  return core.truth(load(g + 16) == -2)
}

fn g_suspended(g) {
  return core.truth(load(g + 16) > 0)
}

fn g_frame(g) {
  if load(g + 16) == -1 {
    return kinds.NONE
  }
  return frame(load(g + 40), 0)
}

fn g_code(g) {
  c = core.alloc(16)
  store(c, kinds.CODE)
  store(c + 8, load(g + 40))
  return c
}

fn g_name(g) {
  return load(load(g + 40) + 40)
}

fn g_qualname(g) {
  return load(load(g + 40) + 48)
}

fn set_g_name(g, v) {
  set_name_of(g, v, 40, "__name__ must be set to a string object")
}

fn set_g_qualname(g, v) {
  set_name_of(g, v, 48, "__qualname__ must be set to a string object")
}

# A record of its own for this one: the others keep their names.
fn set_name_of(g, v, offset, problem) {
  if not texts.is_text(v) {
    errors.type_error(problem)
  }
  info = core.alloc(calls.INFO_SIZE + 32)
  n = calls.INFO_SIZE
  if bit_and(load32(load(g + 40) + 68), calls.MADE) != 0 {
    n += 32
  }
  mem_copy(info, load(g + 40), n)
  store(info + offset, v)
  store(g + 40, info)
}

fn g_yieldfrom(g) {
  if load(g + 16) == 0 {
    return kinds.NONE
  }
  return or_none(load(g + 56))
}

fn b_cell(v) {
  return core.cell_new(v)
}

fn no_type_params(o) {
  return errors.tuple(0)
}

fn cell_contents(c) {
  if load(c + 8) == kinds.MISSING {
    errors.value_error("cell is empty")
  }
  return load(c + 8)
}

fn v_nbytes(v) {
  return core.small(load32(load(v + 8) + 4))
}

fn v_readonly(v) {
  return core.truth(load32(load(v + 8)) == kinds.BYTES)
}

fn v_itemsize(v) {
  return kinds.ONE
}

fn v_format(v) {
  return "B"
}
