# raw
# Shows the windows of a program that is machine code: it is a small web
# server for a browser on the same computer, which shows the page in page/.
# (A WebAssembly module leaves that to its host: host/serve.mjs.)
#
#   GET  /…/        the page
#   POST /…/        what somebody did; the answer is the windows after that
#   GET  /…/alive   stays open as long as the page does. When nobody has the
#                   page open any more, the program ends.
#
# Only this computer can reach the server, and it tells something only to who
# knows the address: the … are 32 digits that nobody can guess.

import "core"

# The numbers of the system's calls.
let READ = 0
let CLOSE = 3
let POLL = 7
let SOCKET = 41
let SEND = 44
let BIND = 49
let LISTEN = 50
let ADDRESS_OF = 51
let SET = 54
let FORK = 57
let EXECUTE = 59
let NEW_SESSION = 112
let CLOCK = 228
let EXIT = 231
let ACCEPT = 288
let RANDOM = 318
let INTERRUPTED = -4

# A connection has the number of its file or -1, the bytes that have come,
# the room for them and where it is, and whether it is the one that stays
# open. There are so many at most.
let CONNECTION = 40
let MANY = 64
let FIRST_ROOM = 16384
let MOST_ROOM = 268435456
# So long the page may be gone, in ms: it is also gone for a moment when
# somebody loads it again.
let AWAY = 2000

var LISTENER = 0
var CONNECTIONS = 0
var WAITING = 0
# Since when nobody has the page open, in ms, or 0.
var GONE = 0
# "127.0.0.1:…", and the first lines of the three requests.
var HERE = 0
var WANT_PAGE = 0
var WANT_ANSWER = 0
var WANT_ALIVE = 0
var ROOM = 0

# Shows the windows, if the program has any, until nobody looks at them.
fn rt_serve() {
  if windows.has_windows() == core.FALSE {
    return core.NIL
  }
  core.out_flush()
  ROOM = core.alloc(1024)
  LISTENER = system(SOCKET, 2, 524289, 0)
  # Only for this computer (127.0.0.1), and any port that is free.
  store(ROOM, 2 + shift_left(127, 32) + shift_left(1, 56))
  store(ROOM + 8, 0)
  if LISTENER < 0 or system(BIND, LISTENER, real(ROOM), 16) < 0 or system(LISTEN, LISTENER, MANY) < 0 {
    core.fail(said("window"), said("no window can be opened here: the system does not allow connections"), 0)
  }
  store(ROOM + 16, 16)
  system(ADDRESS_OF, LISTENER, real(ROOM), real(ROOM + 16))
  port = core.b_str(core.small(load8(ROOM + 2) * 256 + load8(ROOM + 3)))
  path = secret()
  HERE = both("127.0.0.1:", port)
  end = both(path, " HTTP/1.1")
  WANT_PAGE = both("GET ", end)
  WANT_ANSWER = both("POST ", end)
  WANT_ALIVE = both("GET ", both(path, "alive HTTP/1.1"))
  address = both(both("http://", HERE), path)
  core.out_to(2)
  core.out_text(core.say1(said("The window is here: \{}"), address))
  core.out_byte(10)
  core.out_to(1)
  open_page(address)
  CONNECTIONS = core.alloc(CONNECTION * MANY)
  WAITING = core.alloc(8 * MANY + 8)
  for i in 0..<MANY {
    store(CONNECTIONS + CONNECTION * i, -1)
  }
  while true {
    n = wait_for_page()
    if n == 0 {
      return core.NIL
    }
    if n > 0 {
      if load32(WAITING + 4) != 1 {
        let_in()
      }
      for i in 0..<MANY {
        c = CONNECTIONS + CONNECTION * i
        if load(c) >= 0 and load32(WAITING + 8 * i + 12) != 1 {
          hear(c)
        }
      }
    }
  }
}

fn both(a, b) {
  s = core.sb_new()
  core.sb_text(s, a)
  core.sb_text(s, b)
  return core.sb_done(s)
}

# "/…/" with 32 digits by chance.
fn secret() {
  system(RANDOM, real(ROOM), 16, 0)
  b = core.sb_new()
  core.sb_char(b, 47)
  for i in 0..<32 {
    digit = bit_and(shift_right(load8(ROOM + shift_right(i, 1)), 4 * bit_and(i, 1)), 15)
    if digit > 9 {
      digit += 39
    }
    core.sb_char(b, 48 + digit)
  }
  core.sb_char(b, 47)
  return core.sb_done(b)
}

# Opens the page in a browser: page/open.sh knows which.
fn open_page(address) {
  words = core.alloc(40)
  mem_fill(words, 0, 40)
  store(words, core.c_text("sh"))
  store(words + 8, core.c_text("-c"))
  script = core.alloc_plain(load(WINDOW_OPENER) + 1)
  mem_copy(script, WINDOW_OPENER + 8, load(WINDOW_OPENER))
  store8(script + load(WINDOW_OPENER), 0)
  store(words + 16, script)
  store(words + 24, core.c_text(address))
  if system(FORK) == 0 {
    # Not one of those that Ctrl+C in this terminal stops.
    system(NEW_SESSION)
    around = linux.ARGUMENTS + 8 * load(linux.ARGUMENTS) + 16
    file = core.c_text("/bin/sh")
    system(EXECUTE, real(file), linux.addresses(words), real(around))
    system(EXIT, 127)
  }
}

fn now() {
  system(CLOCK, 1, real(ROOM))
  return 1000 * load(ROOM) + load(ROOM + 8) / 1000000
}

# Waits until somebody sends something: then it is noted in WAITING, for the
# LISTENER and for each connection. Returns 0 when nobody has the page open
# any more.
fn wait_for_page() {
  store32(WAITING, LISTENER)
  store32(WAITING + 4, 1)
  for i in 0..<MANY {
    # The system leaves out those that are below 0.
    store32(WAITING + 8 * i + 8, load(CONNECTIONS + CONNECTION * i))
    store32(WAITING + 8 * i + 12, 1)
  }
  time = -1
  if GONE != 0 {
    time = GONE + AWAY - now()
    if time < 0 {
      time = 0
    }
  }
  return system(POLL, real(WAITING), MANY + 1, time)
}

fn let_in() {
  file = system(ACCEPT, LISTENER, 0, 0, 524288)
  if file < 0 {
    return 0
  }
  # Who does not take what it asked for must not stop the program.
  store(ROOM, 10)
  store(ROOM + 8, 0)
  system(SET, file, 1, 21, real(ROOM), 16)
  for i in 0..<MANY {
    c = CONNECTIONS + CONNECTION * i
    if load(c) < 0 {
      store(c, file)
      store(c + 8, 0)
      store(c + 32, 0)
      if load(c + 16) == 0 {
        store(c + 16, FIRST_ROOM)
        store(c + 24, core.alloc_plain(FIRST_ROOM))
      }
      return 0
    }
  }
  system(CLOSE, file)
}

fn close(c) {
  system(CLOSE, load(c))
  store(c, -1)
  if load(c + 32) == 1 {
    store(c + 32, 0)
    for i in 0..<MANY {
      if load(CONNECTIONS + CONNECTION * i + 32) == 1 {
        return 0
      }
    }
    GONE = now()
  }
}

# Something has come from a connection, or it is closed.
fn hear(c) {
  have = load(c + 8)
  n = system(READ, load(c), real(load(c + 24) + have), load(c + 16) - have)
  if n == INTERRUPTED {
    return 0
  }
  if n <= 0 or load(c + 32) == 1 {
    if n <= 0 {
      close(c)
    }
    return 0
  }
  have += n
  store(c + 8, have)
  p = load(c + 24)
  head = 3
  while head < have and not (load8(p + head) == 10 and load8(p + head - 2) == 10) {
    head += 1
  }
  head += 1
  need = head
  if head <= have {
    need = head + size_of_body(p, head)
  }
  if need <= have {
    reply(c, p, head, need - head)
  } else if need > MOST_ROOM or head > have and have >= FIRST_ROOM {
    close(c)
  } else if need > load(c + 16) {
    store(c + 16, 2 * need)
    store(c + 24, core.alloc_plain(2 * need))
    mem_copy(load(c + 24), p, have)
  }
}

# Whether the text, which has only small letters, is at p in the request.
fn is_text(p, text) {
  for i in 0..<core.tlen(text) {
    byte = load8(p + i)
    if byte >= 65 and byte <= 90 and load8(p) != 47 {
      byte += 32
    }
    if byte != core.tchar(text, i) {
      return false
    }
  }
  return true
}

fn is_line(p, text) {
  for i in 0..<core.tlen(text) {
    if load8(p + i) != core.tchar(text, i) {
      return false
    }
  }
  return load8(p + core.tlen(text)) == 13
}

# What the request says after this name and ":", or 0.
fn header(p, head, name) {
  n = core.tlen(name)
  i = 0
  while i + n + 4 < head {
    if load8(p + i) == 10 {
      i += 1
      if is_text(p + i, name) and load8(p + i + n) == 58 {
        i += n + 1
        while load8(p + i) == 32 {
          i += 1
        }
        return p + i
      }
    } else {
      i += 1
    }
  }
  return 0
}

fn size_of_body(p, head) {
  at = header(p, head, "content-length")
  n = 0
  if at != 0 {
    while load8(at) >= 48 and load8(at) <= 57 and n < MOST_ROOM {
      n = 10 * n + load8(at) - 48
      at += 1
    }
  }
  return n
}

# Answers the request at p: `head` bytes, and then `size` more.
fn reply(c, p, head, size) {
  host = header(p, head, "host")
  # Another page in the browser cannot ask under a name that leads here, and
  # no other page can send anything.
  from = header(p, head, "origin")
  known = host != 0 and is_line(host, HERE)
  if known and from != 0 {
    known = is_text(from, "http://") and is_line(from + 7, HERE)
  }
  if known and is_line(p, WANT_PAGE) {
    send(c, "text/html; charset=utf-8", WINDOW_PAGE + 8, load(WINDOW_PAGE))
    if GONE != 0 {
      GONE = now()
    }
  } else if known and is_line(p, WANT_ANSWER) {
    found = page.rt_answer(p + head, size)
    send(c, "application/json", found + 8, load(found))
    code = windows.ended()
    if code != core.NIL {
      host_exit(core.untag(code))
    }
  } else if known and is_line(p, WANT_ALIVE) {
    # It asks again after 300 ms when the connection breaks.
    send_text(c, "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-store\r\n\r\nretry: 300\n\n")
    store(c + 32, 1)
    GONE = 0
  } else {
    send_text(c, "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
    close(c)
  }
}

fn send(c, type, p, n) {
  send_text(c, "HTTP/1.1 200 OK\r\nConnection: close\r\nCache-Control: no-store\r\n")
  send_text(c, "X-Content-Type-Options: nosniff\r\nX-Frame-Options: DENY\r\nReferrer-Policy: no-referrer\r\nContent-Type: ")
  send_text(c, type)
  send_text(c, "\r\nContent-Length: ")
  send_text(c, core.b_str(core.small(n)))
  send_text(c, "\r\n\r\n")
  send_bytes(c, p, n)
  close(c)
}

# Only for texts with characters of one byte.
fn send_text(c, text) {
  n = core.tlen(text)
  for i in 0..<n {
    store8(ROOM + i, core.tchar(text, i))
  }
  send_bytes(c, ROOM, n)
}

fn send_bytes(c, p, n) {
  while n > 0 {
    # Without a signal (16384) when nobody is there any more.
    sent = system(SEND, load(c), real(p), n, 16384, 0, 0)
    if sent != INTERRUPTED {
      if sent <= 0 {
        return 0
      }
      p += sent
      n -= sent
    }
  }
}
