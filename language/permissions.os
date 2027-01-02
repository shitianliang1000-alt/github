# What a program may touch. It can read and write files. When it says at the top
# which folders it uses, it can use only those, and only for that; and to look at
# the environment it has to say so:
#
#   needs files.read "./data"
#   needs files.write "./out"
#   needs env

import "languages"
import "messages"

# The permissions in each language, in the order of words.LANGUAGES, and what
# they are for.
let NAMES = {
  "files.read": [
    "files.read", "ファイル.読む", "文件.读取", "파일.읽기", "archivos.leer",
    "fichiers.lire", "arquivos.ler"
  ],
  "files.write": [
    "files.write", "ファイル.書く", "文件.写入", "파일.쓰기", "archivos.escribir",
    "fichiers.écrire", "arquivos.escrever"
  ],
  env: ["env", "環境変数", "环境变量", "환경변수", "env", "env", "env"]
}
let ABOUT = {
  "files.read": "read files", "files.write": "write files",
  env: "read environment variables"
}
# The permission each name stands for.
let KNOWN = {
  "file.read": "files.read", "ファイル.読み取り": "files.read",
  "file.write": "files.write", "ファイル.書き込み": "files.write"
}

for permission, names in NAMES {
  for name in names {
    KNOWN[name] = permission
  }
}

# The permission with a name in any language; nil if there is none.
fn known(name) {
  return get(KNOWN, name)
}

# The permission a function needs, given its English name; "" for none.
fn needed_by(english) {
  return languages.ABOUT[english].permission
}

fn described(permission) {
  return messages.say(ABOUT[permission])
}

# How a program in a language asks for a permission, without the folder:
# needs files.read, 必要 ファイル.読む.
fn line_for(permission, language) {
  return languages.spellings("needs", language)[1] + " " + name_of(permission, language)
}

# The same without the keyword: files.read, ファイル.読む.
fn name_of(permission, language) {
  return NAMES[permission][languages.place(language)]
}
