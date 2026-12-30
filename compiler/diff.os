# What is different between two versions of a file, in the form that `diff -u`
# and Git show it.

# With more pairs of lines than this, it would take too long to find out which
# ones belong together.
let MOST_PAIRS = 1000000
# How many lines are shown before and after what is different.
let AROUND = 2

# The differences as text, or "" when there are none.
fn unified(name, old, new) {
  lines = side_by_side(lines_of(old), lines_of(new))
  changed = filter(1..len(lines), i => lines[i].mark != " ")
  if len(changed) == 0 {
    return ""
  }
  out = ["--- " + name, "+++ " + name]
  k = 1
  while k <= len(changed) {
    # One piece has all changes that are near each other.
    from = max(1, changed[k] - AROUND)
    until = changed[k]
    while k <= len(changed) and changed[k] <= until + 2 * AROUND + 1 {
      until = changed[k]
      k += 1
    }
    until = min(len(lines), until + AROUND)
    before = lines[1..from - 1]
    piece = lines[from..until]
    push(out, "@@ -" + (count_of(before, "+") + 1) + "," + count_of(piece, "+") +
      " +" + (count_of(before, "-") + 1) + "," + count_of(piece, "-") + " @@")
    for line in piece {
      push(out, line.mark + line.text)
    }
  }
  return join(out, "\n")
}

# How many of the lines are in the version that does not have those with this
# mark.
fn count_of(lines, mark) {
  return len(filter(lines, line => line.mark != mark))
}

fn lines_of(text) {
  lines = split(text, "\n")
  if lines[-1] == "" {
    pop(lines)
  }
  return map(lines, line => {
    if ends_with(line, "\r") { line[1..-2] } else { line }
  })
}

# The lines of both versions in one list of {mark, text}: "-" for one that only
# the old version has, "+" for one that only the new version has, and " " for
# one that both have.
fn side_by_side(old, new) {
  # The same lines at the start and at the end need no search.
  first = 1
  while first <= len(old) and first <= len(new) and old[first] == new[first] {
    first += 1
  }
  a = len(old)
  b = len(new)
  while a >= first and b >= first and old[a] == new[b] {
    a -= 1
    b -= 1
  }
  out = map(old[1..first - 1], text => {mark: " ", text: text})
  out = out + changes(old[first..a], new[first..b])
  return out + map(old[a + 1..len(old)], text => {mark: " ", text: text})
}

fn changes(old, new) {
  n = len(old)
  m = len(new)
  out = []
  if n * m > MOST_PAIRS {
    return map(old, text => {mark: "-", text: text}) + map(new, text => {mark: "+", text: text})
  }
  # same[i][j] is how many lines the rest of both can have in common, from
  # line i of the old one and line j of the new one on.
  same = map(1..n + 1, i => [0] * (m + 1))
  i = n
  while i >= 1 {
    j = m
    while j >= 1 {
      if old[i] == new[j] {
        same[i][j] = same[i + 1][j + 1] + 1
      } else {
        same[i][j] = max(same[i + 1][j], same[i][j + 1])
      }
      j -= 1
    }
    i -= 1
  }
  i = 1
  j = 1
  while i <= n or j <= m {
    if i <= n and j <= m and old[i] == new[j] {
      push(out, {mark: " ", text: old[i]})
      i += 1
      j += 1
    } else if j <= m and (i > n or same[i][j + 1] > same[i + 1][j]) {
      push(out, {mark: "+", text: new[j]})
      j += 1
    } else {
      push(out, {mark: "-", text: old[i]})
      i += 1
    }
  }
  return out
}
