# Characters that nobody sees.

# A text as it is shown in a question or a report about a program: characters
# that cannot be seen, or that move the cursor or turn the direction of the
# letters, could make it look like another one. They are shown as \u{1b}.
fn visible(text) {
  out = ""
  for ch in text {
    c = code_point(ch)
    if is_hidden(c) {
      out += "\\u\{" + hex_of(c) + "}"
    } else {
      out += ch
    }
  }
  return out
}

# The same ones as in host/node.mjs.
let HIDDEN = [
  [0, 31], [127, 159], [173, 173], [847, 847], [1564, 1564], [4447, 4448],
  [6068, 6069], [6155, 6159], [8203, 8207], [8232, 8238], [8288, 8303],
  [12644, 12644], [65024, 65039], [65279, 65279], [65440, 65440],
  [65520, 65531], [119155, 119162], [917504, 921599]
]

# Whether a character turns the direction of the letters after it. A program
# with one can look like another program ("Trojan Source").
fn turns(c) {
  return c >= 0x202a and c <= 0x202e or c >= 0x2066 and c <= 0x2069
}

fn is_hidden(c) {
  if c >= 32 and c < 127 {
    return false
  }
  return any(HIDDEN, r => c >= r[1] and c <= r[2])
}

fn hex_of(n) {
  out = ""
  while n > 0 or out == "" {
    d = n mod 16
    out = "0123456789abcdef"[d + 1] + out
    n = (n - d) / 16
  }
  return out
}
