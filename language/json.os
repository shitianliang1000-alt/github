# Writing JSON, for the programs that ask.

let SHORT = {"\"": "\\\"", "\\": "\\\\", "\n": "\\n", "\r": "\\r", "\t": "\\t"}

# A text as JSON writes it; nil is null.
fn quoted(text) {
  if text == nil {
    return "null"
  }
  out = ["\""]
  for c in text {
    if has(SHORT, c) {
      push(out, SHORT[c])
    } else if code_point(c) < 32 {
      push(out, "\\u00" + hex_digits(code_point(c)))
    } else {
      push(out, c)
    }
  }
  push(out, "\"")
  return join(out)
}

fn hex_digits(n) {
  digits = "0123456789abcdef"
  return digits[floor(n / 16) + 1] + digits[n mod 16 + 1]
}

# Any value of texts, numbers, lists and maps.
fn written(value) {
  if value == nil {
    return "null"
  }
  kind = type(value)
  if kind == "string" {
    return quoted(value)
  }
  if kind == "list" {
    return listed(map(value, one => written(one)))
  }
  if kind == "map" {
    return object(map(value, (one, key) => written(one)))
  }
  return str(value)
}

# [a,b,c] of values that are JSON already.
fn listed(values) {
  return "[" + join(values, ",") + "]"
}

# {"a":1} of a map whose values are JSON already.
fn object(fields) {
  return "\{" + join(map(keys(fields), k => "\"" + k + "\":" + str(fields[k])), ",") + "\}"
}
