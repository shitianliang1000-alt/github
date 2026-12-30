# The Osumium compiler by itself, for programs written in Osumium only: it turns
# one into a WebAssembly module, or into a program that Linux runs by itself.
# This is what makes the first compiler (../bootstrap/build.sh). The osumium
# command, which also runs programs and knows Python and C, is main.os.
#
#   osumium compiler/core.os program.os [program.wasm] [--runtime folder]
#   osumium compiler/core.os program.os program [--runtime folder]
#
# A module needs a host to run it: host/run.mjs runs it with Node.js. When
# the name of the output does not end in .wasm, it is an executable file for
# Linux on x86-64, which needs nothing else. The runtime folder (runtime/
# unless you say another) holds the parts of Osumium that every program needs.

needs files.read "/"
needs files.write "/"

import "gen"

fn usage() {
  print("usage: compiler/core.os program.os [program.wasm or program] [--runtime folder]")
  exit(2)
}

input = nil
output = nil
runtime = "runtime"
words = args()
i = 1
while i <= len(words) {
  w = words[i]
  if w == "--runtime" {
    if i == len(words) {
      usage()
    }
    runtime = words[i + 1]
    i += 2
  } else {
    if input == nil {
      input = w
    } else if output == nil {
      output = w
    } else {
      usage()
    }
    i += 1
  }
}
if input == nil {
  usage()
}
if output == nil {
  output = input
  if ends_with(output, ".os") {
    output = output[1..len(output) - len(".os")]
  }
  output = output + ".wasm"
}
program = gen.compile(input, runtime, not ends_with(output, ".wasm"), true, nil)
write_bytes(output, program.bytes)

