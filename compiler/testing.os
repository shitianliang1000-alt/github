# osumium test: runs what is in the `test` blocks of programs.
#
# Each file is a program of its own, with permissions of its own. This command
# starts itself again for each of them, with --counted: that compiles the file
# and goes on as the program (runtime/tests.os). So the memory for one file
# is free again before the next one, and whatever goes wrong in one does not
# stop the others.

import "../language/check"
import "../language/languages"
import "../language/messages"
import "common"
import "problems"
import "scripts"

# Runs the tests in the programs that are named, or in all of them in this
# folder, and returns the number that the command ends with.
fn test_all(o) {
  start = milliseconds()
  passed = 0
  failed = 0
  nothing = true
  # The languages of what the programs say.
  spoken = {}
  for file in common.programs(o.files) {
    text = common.text_of(file)
    tests = false
    if scripts.kind(file, text) == nil {
      c = check.look_at(text, common.system_language(), common.asked(o))
      spoken[languages.NOW.reader] = true
      for p in c.problems {
        if c.mistake != nil {
          problems.show(p, file, text)
        }
      }
      if c.mistake != nil {
        nothing = false
        failed += 1
        continue
      }
      tests = any(c.tree, node => node.k == "test")
    }
    if tests {
      print(file)
      nothing = false
      told = start_again(["test", "--counted"] + common.handed_on(o) + [file])
      if told == nil {
        # It did not get as far as the tests, and has said why.
        failed += 1
      } else {
        passed += told[1]
        failed += told[2]
      }
    } else if file in o.files {
      print(file + ": " + messages.say("no tests"))
    }
  }
  common.speak_like(spoken, o)
  if nothing {
    print(messages.say("No tests found."))
    return 0
  }
  told = messages.say("\{\} passed, \{\} failed (\{\}s)",
    [passed, failed, in_seconds(milliseconds() - start)])
  print("")
  if failed > 0 {
    print(problems.bad(told))
    return 1
  }
  print(problems.good(told))
  return 0
}

# 1234 as 1.23.
fn in_seconds(milliseconds) {
  hundredths = str(floor(milliseconds / 10))
  while len(hundredths) < 3 {
    hundredths = "0" + hundredths
  }
  return hundredths[1..-3] + "." + hundredths[-2..-1]
}
