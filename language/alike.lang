# Letters that look the same and are not: the Latin a and the Cyrillic а, the
# character 力 and the katakana カ. To the computer they make different names.

import "messages"

# Each letter with the one after it, which it is taken for. These are the most
# common ones; fonts differ in what else they draw alike.
let TWINS = "\
аaсcԁdеeһhіiјjӏlоoрpԛqѕsԝwхxуyѵv\
АAВBСCЕEНHІIЈJКKМMОOРPԚQЅSТTԜWХXҮYӀI\
οoνv\
ΑAΒBΕEΖZΗHΙIΚKΜMΝNΟOΡPΤTΥYΧX\
ıiɑaɡg\
力カ口ロ二ニ八ハ工エ卜ト夕タ匕ヒ一ーへヘべベぺペ"

# {"а": "a", …}, once somebody asks.
found = nil

fn twins() {
  if found == nil {
    found = {}
    letters = chars(TWINS)
    for i in 1..len(letters) / 2 {
      found[letters[2 * i - 1]] = letters[2 * i]
    }
  }
  return found
}

# Whether a name has a letter that looks like another one.
fn has_twins(name) {
  for c in name {
    if code_point(c) >= 128 and has(twins(), c) {
      return true
    }
  }
  return false
}

# What a name looks like: names that look the same get the same answer.
fn looks(name) {
  if not has_twins(name) {
    return name
  }
  return join(map(name, c => get(twins(), c, c)))
}

# Another one of these names that looks like this one, or nil.
fn among(name, names) {
  own = looks(name)
  for other in names {
    if other != name and len(other) == len(name) and looks(other) == own {
      return other
    }
  }
  return nil
}

# Says which letter makes the difference between two names that look the same.
fn told(name, other) {
  i = first_other(name, other)
  return messages.say("'\{\}' here is another letter that only looks like '\{\}'",
    [name[i], other[i]])
}

# The same for a name that nobody has defined.
fn meant(name, other) {
  if len(name) != len(other) {
    return messages.say("did you mean '\{\}'?", [other])
  }
  i = first_other(name, other)
  return messages.say(
    "did you mean '\{\}'? '\{\}' here is another letter that only looks like '\{\}'",
    [other, name[i], other[i]])
}

fn first_other(name, other) {
  i = 1
  while name[i] == other[i] {
    i += 1
  }
  return i
}
