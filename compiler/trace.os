# What an error can tell about the calls that led to it, "in function: share
# (called at bill.os:12)": where the code of each function of a program is,
# and for the calls in the program's own functions, the line of each. Only
# ../runtime/trace.os reads this, and only when an error happens: nothing is
# noted while the program runs.
#
# An executable has this table after its code, and a module in its section
# "calls". It is a row of whole numbers, written as in WebAssembly:
#
#   how many functions there are
#   where the code of the first one starts
#   and for each function, in the order of their code:
#     how far it is from its start to that of the next one, or to the end
#     2 * how many words of 8 bytes it has on the stack; and 1 more for one of
#     the program's own functions, which has besides
#       how many bytes the rest of this takes
#       0 for the statements of a file or the value that a field starts with,
#       which errors do not name, 1 for a function without a name, or
#       2 + how many bytes its name has in UTF-8, and those
#       the number of its file
#       how many of its calls follow (only those that are on another line than
#       the one before), and for each
#         how far it is there from the one before, or from the start
#         how many lines it is after that one: 2n, or -2n - 1 when it is
#         before it

import "wasm"

# `code` has for each of these functions {start, words, calls}: where it is,
# how much of the stack it uses, and where its calls are. Each of those is
# {at, n}: how far from the start that is, and which one of fr.sites it is.
# `line_of` gives the number of a line for what the sites have.
fn table(c, code, end, line_of) {
  out = []
  wasm.u(out, len(code))
  if len(code) == 0 {
    return out
  }
  wasm.u(out, code[1].start)
  back = calling_back(c)
  for i, x in code {
    fr = c.funcs[i]
    next = end
    if i < len(code) {
      next = code[i + 1].start
    }
    wasm.u(out, next - x.start)
    if fr.module.runtime {
      wasm.u(out, 2 * x.words)
    } else {
      wasm.u(out, 2 * x.words + 1)
      own = about(c, fr, x.calls, back, line_of)
      wasm.u(out, len(own))
      wasm.append(out, own)
    }
  }
  return out
}

fn about(c, fr, calls, back, line_of) {
  out = []
  shown_name(out, fr)
  wasm.u(out, fr.module.file)
  found = []
  count = 0
  at = 0
  line = 0
  for x in calls {
    site = fr.sites[x.n]
    if not site.fr.module.runtime or back[place_in(c, site.fr)] {
      here = line_of(fr.module, site.line)
      if here != line {
        wasm.u(found, x.at - at)
        if here > line {
          wasm.u(found, 2 * (here - line))
        } else {
          wasm.u(found, 2 * (line - here) - 1)
        }
        count += 1
        at = x.at
        line = here
      }
    }
  }
  wasm.u(out, count)
  wasm.append(out, found)
  return out
}

fn shown_name(out, fr) {
  if fr.def == nil or fr.called == nil {
    wasm.u(out, 0)
  } else if fr.called == "" {
    wasm.u(out, 1)
  } else {
    name = wasm.utf8(fr.called)
    wasm.u(out, 2 + len(name))
    wasm.append(out, name)
  }
}

fn place_in(c, fr) {
  return fr.index - c.n_imports + 1
}

# For each function whether it may call one of the program's: those that call
# values, and those of the runtime that call such a function.
fn calling_back(c) {
  callers = map(c.funcs, fr => [])
  back = map(c.funcs, fr => fr.calls_values)
  for i, fr in c.funcs {
    if fr.module.runtime {
      for target in fr.calls {
        push(callers[place_in(c, target)], i)
      }
    }
  }
  found = []
  for i, fr in c.funcs {
    if back[i] or not fr.module.runtime {
      push(found, i)
    }
  }
  while len(found) > 0 {
    for i in callers[pop(found)] {
      if not back[i] {
        back[i] = true
        push(found, i)
      }
    }
  }
  return back
}
