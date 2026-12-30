# raw
# What the numbers of errors that the system answers with mean, in the words
# of Linux.

fn text(n) {
  if n == 0 {
    return "Success"
  }
  if n == 1 {
    return "Operation not permitted"
  }
  if n == 2 {
    return "No such file or directory"
  }
  if n == 4 {
    return "Interrupted system call"
  }
  if n == 5 {
    return "Input/output error"
  }
  if n == 9 {
    return "Bad file descriptor"
  }
  if n == 11 {
    return "Resource temporarily unavailable"
  }
  if n == 12 {
    return "Cannot allocate memory"
  }
  if n == 13 {
    return "Permission denied"
  }
  if n == 14 {
    return "Bad address"
  }
  if n == 16 {
    return "Device or resource busy"
  }
  if n == 17 {
    return "File exists"
  }
  if n == 18 {
    return "Invalid cross-device link"
  }
  if n == 20 {
    return "Not a directory"
  }
  if n == 21 {
    return "Is a directory"
  }
  if n == 22 {
    return "Invalid argument"
  }
  if n == 24 {
    return "Too many open files"
  }
  if n == 25 {
    return "Inappropriate ioctl for device"
  }
  if n == 27 {
    return "File too large"
  }
  if n == 28 {
    return "No space left on device"
  }
  if n == 29 {
    return "Illegal seek"
  }
  if n == 30 {
    return "Read-only file system"
  }
  if n == 32 {
    return "Broken pipe"
  }
  if n == 33 {
    return "Numerical argument out of domain"
  }
  if n == 34 {
    return "Numerical result out of range"
  }
  if n == 36 {
    return "File name too long"
  }
  if n == 38 {
    return "Function not implemented"
  }
  if n == 39 {
    return "Directory not empty"
  }
  if n == 40 {
    return "Too many levels of symbolic links"
  }
  if n == 75 {
    return "Value too large for defined data type"
  }
  if n == 84 {
    return "Invalid or incomplete multibyte or wide character"
  }
  return 0
}
