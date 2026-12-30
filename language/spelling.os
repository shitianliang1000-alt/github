# The name somebody most likely meant: "did you mean print?"

# How many letters have to be added, left out or changed to make b of a.
fn distance(a, b) {
  a = chars(a)
  b = chars(b)
  row = [0]
  for j, _ in b {
    push(row, j)
  }
  for i, c in a {
    # `corner` is what was before this row at the place to the left.
    corner = row[1]
    row[1] = i
    for j, d in b {
      changed = corner
      if c != d {
        changed += 1
      }
      corner = row[j + 1]
      row[j + 1] = min(changed, corner + 1, row[j] + 1)
    }
  }
  return row[-1]
}

# The closest of the candidates; nil when none is close. When several are, the
# one closest in length counts, then the first in the alphabet, so that the
# same mistake always gets the same answer.
fn closest(name, candidates) {
  return closest_with(name, candidates, (other, far) => true)
}

# The same for a name in a program: `own` are the names that the program has,
# and `words` those that Osumium knows. Somebody who writes list or tuple is not
# told that last or table was meant.
fn closest_name(name, words, own) {
  return closest_with(name, own + words, (other, far) => far == 1 or has_same_letters(name, other) or
    len(name) > 3 and other in own or other in words and is_slip(name, other, far))
}

fn closest_with(name, candidates, is_near) {
  size = len(name)
  most = 3
  if size <= 2 {
    most = 1
  } else if size <= 5 {
    most = 2
  }
  best = nil
  best_score = 0
  for other in candidates {
    apart = abs(len(other) - size)
    # One or two letters are close to any other: one has to be the same.
    if other != name and apart <= most and (size > 2 or shares_letter(name, other)) {
      far = distance(name, other)
      score = far * 1000 + apart
      if far <= most and not has_other_kanji(name, other) and is_near(other, far) {
        if best == nil or score < best_score or (score == best_score and other < best) {
          best = other
          best_score = score
        }
      }
    }
  }
  return best
}

# Whether a word that is `far` away from one of Osumium's is that one with a slip.
fn is_slip(name, other, far) {
  if any(chars(name), is_ideograph) {
    return has_same_kanji(name, other) or len(name) > 3
  }
  if lower(name[1]) != lower(other[1]) {
    return false
  }
  return len(name) > 5 and far == 2 or len(name) > 8 or len(other) > 2 and starts_with(name, other)
}

fn has_same_letters(a, b) {
  return join(sorted(chars(a))) == join(sorted(chars(b)))
}

# 件数 and 乱数 are two words, and not one with a slip; 合軽 is 合計, and 表じ
# is 表示.
fn has_other_kanji(a, b) {
  return len(a) <= 3 and a[1] != b[1] and is_ideograph(a[1]) and is_ideograph(b[1])
}

# 切捨て and 切り捨て: words with the same kanji.
fn has_same_kanji(a, b) {
  kanji = filter(chars(a), is_ideograph)
  return len(kanji) > 1 and join(kanji) == join(filter(chars(b), is_ideograph))
}

fn is_ideograph(c) {
  code = code_point(c)
  return code >= 13312 and code <= 40959
}

fn shares_letter(a, b) {
  for c in b {
    if c in a {
      return true
    }
  }
  return false
}
