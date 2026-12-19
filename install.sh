#!/bin/sh
# Install Kotoba on macOS or Linux:
#
#     curl -fsSL https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.sh | sh
#
# This downloads the ready-made kotoba for this computer from the latest
# release on GitHub, checks it against its SHA-256 checksum, puts it in
# ~/.kotoba/bin and adds that folder to PATH. Nothing else is needed: no
# Rust, no compiler.
#
# Settings, all optional, as environment variables (write them before sh,
# as in `curl … | KOTOBA_LANG=ja sh`):
#
#     KOTOBA_VERSION=v0.1.0     a given release instead of the latest
#     KOTOBA_INSTALL_DIR=DIR    where to put kotoba (default: ~/.kotoba/bin)
#     KOTOBA_NO_MODIFY_PATH=1   leave the startup files of the shell alone
#     KOTOBA_LANG=ja            the language of the messages: en ja zh ko es fr pt
#     KOTOBA_DOWNLOAD_BASE=URL  where the files are, for a mirror or a test
#
# To remove Kotoba, delete ~/.kotoba, and the line under "# Kotoba" in the
# startup file of your shell.
#
# Everything is in functions that run from the last line, so a download
# cut short runs nothing.

set -eu

repo=shitianliang1000-alt/github

# The messages, in every language Kotoba speaks. install.ps1 has a copy:
# after changing them, run  UPDATE_INSTALLER=1 cargo test --test install
# (French writes its apostrophe as ’, which is meant.)
# shellcheck disable=SC1112
text() {
  case $1.$lang in
    downloading.en) t='Downloading Kotoba for %s…' ;;
    downloading.ja) t='%s 用の Kotoba をダウンロードしています…' ;;
    downloading.zh) t='正在下载适用于 %s 的 Kotoba…' ;;
    downloading.ko) t='%s용 Kotoba를 내려받는 중입니다…' ;;
    downloading.es) t='Descargando Kotoba para %s…' ;;
    downloading.fr) t='Téléchargement de Kotoba pour %s…' ;;
    downloading.pt) t='Baixando o Kotoba para %s…' ;;

    no_build.en) t='There is no ready-made Kotoba for this computer (%s) yet.' ;;
    no_build.ja) t='このコンピューター（%s）向けの Kotoba は、まだ用意されていません。' ;;
    no_build.zh) t='还没有适用于这台电脑（%s）的 Kotoba。' ;;
    no_build.ko) t='이 컴퓨터(%s)용 Kotoba는 아직 준비되어 있지 않습니다.' ;;
    no_build.es) t='Todavía no hay un Kotoba listo para esta computadora (%s).' ;;
    no_build.fr) t='Il n’existe pas encore de Kotoba prêt pour cet ordinateur (%s).' ;;
    no_build.pt) t='Ainda não há um Kotoba pronto para este computador (%s).' ;;

    from_source.en) t='You can build it from source instead, with Rust:' ;;
    from_source.ja) t='Rust を使って、ソースから作ることもできます:' ;;
    from_source.zh) t='也可以用 Rust 从源代码构建：' ;;
    from_source.ko) t='Rust로 소스에서 빌드할 수도 있습니다:' ;;
    from_source.es) t='También puedes compilarlo desde el código fuente con Rust:' ;;
    from_source.fr) t='Vous pouvez aussi le compiler à partir des sources avec Rust :' ;;
    from_source.pt) t='Você também pode compilá-lo a partir do código-fonte com o Rust:' ;;

    use_powershell.en) t='On Windows, run this in PowerShell instead:' ;;
    use_powershell.ja) t='Windows では、代わりに PowerShell で次を実行してください:' ;;
    use_powershell.zh) t='在 Windows 上，请改为在 PowerShell 中运行：' ;;
    use_powershell.ko) t='Windows에서는 대신 PowerShell에서 다음을 실행하세요:' ;;
    use_powershell.es) t='En Windows, ejecuta esto en PowerShell:' ;;
    use_powershell.fr) t='Sous Windows, exécutez plutôt ceci dans PowerShell :' ;;
    use_powershell.pt) t='No Windows, execute isto no PowerShell:' ;;

    no_downloader.en) t='Downloading needs curl or wget.' ;;
    no_downloader.ja) t='ダウンロードには curl か wget が必要です。' ;;
    no_downloader.zh) t='下载需要 curl 或 wget。' ;;
    no_downloader.ko) t='내려받으려면 curl이나 wget이 필요합니다.' ;;
    no_downloader.es) t='Para descargar se necesita curl o wget.' ;;
    no_downloader.fr) t='Le téléchargement nécessite curl ou wget.' ;;
    no_downloader.pt) t='Para baixar, é preciso ter curl ou wget.' ;;

    download_failed.en) t='Could not download %s' ;;
    download_failed.ja) t='%s をダウンロードできませんでした' ;;
    download_failed.zh) t='无法下载 %s' ;;
    download_failed.ko) t='%s을(를) 내려받지 못했습니다' ;;
    download_failed.es) t='No se pudo descargar %s' ;;
    download_failed.fr) t='Impossible de télécharger %s' ;;
    download_failed.pt) t='Não foi possível baixar %s' ;;

    cannot_check.en) t='Could not check the download: sha256sum, shasum and openssl are all missing.' ;;
    cannot_check.ja) t='ダウンロードしたファイルを確かめられません（sha256sum、shasum、openssl のどれもありません）。' ;;
    cannot_check.zh) t='无法校验下载的文件：sha256sum、shasum 和 openssl 都不存在。' ;;
    cannot_check.ko) t='내려받은 파일을 확인할 수 없습니다. sha256sum, shasum, openssl이 모두 없습니다.' ;;
    cannot_check.es) t='No se puede comprobar la descarga: faltan sha256sum, shasum y openssl.' ;;
    cannot_check.fr) t='Impossible de vérifier le téléchargement : sha256sum, shasum et openssl sont tous absents.' ;;
    cannot_check.pt) t='Não é possível verificar o download: sha256sum, shasum e openssl estão todos ausentes.' ;;

    bad_checksum.en) t='The download does not match its checksum, so nothing was installed.' ;;
    bad_checksum.ja) t='ダウンロードしたファイルがチェックサムと合わないため、何もインストールしませんでした。' ;;
    bad_checksum.zh) t='下载的文件与校验和不符，因此没有安装任何内容。' ;;
    bad_checksum.ko) t='내려받은 파일이 체크섬과 맞지 않아 아무것도 설치하지 않았습니다.' ;;
    bad_checksum.es) t='La descarga no coincide con su suma de verificación, así que no se instaló nada.' ;;
    bad_checksum.fr) t='Le fichier téléchargé ne correspond pas à sa somme de contrôle : rien n’a été installé.' ;;
    bad_checksum.pt) t='O download não confere com a soma de verificação, por isso nada foi instalado.' ;;

    installed.en) t='Installed %s in %s' ;;
    installed.ja) t='%s を %s にインストールしました' ;;
    installed.zh) t='已将 %s 安装到 %s' ;;
    installed.ko) t='%s을(를) %s에 설치했습니다' ;;
    installed.es) t='Se instaló %s en %s' ;;
    installed.fr) t='%s est installé dans %s' ;;
    installed.pt) t='%s foi instalado em %s' ;;

    path_added_to_file.en) t='Added %s to PATH in %s.' ;;
    path_added_to_file.ja) t='%s を PATH に加えました（%s）。' ;;
    path_added_to_file.zh) t='已将 %s 加入 PATH（%s）。' ;;
    path_added_to_file.ko) t='%s을(를) PATH에 추가했습니다(%s).' ;;
    path_added_to_file.es) t='Se agregó %s al PATH en %s.' ;;
    path_added_to_file.fr) t='%s a été ajouté au PATH dans %s.' ;;
    path_added_to_file.pt) t='%s foi adicionado ao PATH em %s.' ;;

    path_added.en) t='Added %s to your PATH.' ;;
    path_added.ja) t='%s を PATH に加えました。' ;;
    path_added.zh) t='已将 %s 加入 PATH。' ;;
    path_added.ko) t='%s을(를) PATH에 추가했습니다.' ;;
    path_added.es) t='Se agregó %s a tu PATH.' ;;
    path_added.fr) t='%s a été ajouté à votre PATH.' ;;
    path_added.pt) t='%s foi adicionado ao seu PATH.' ;;

    new_terminal.en) t='Open a new terminal to use kotoba.' ;;
    new_terminal.ja) t='新しいターミナルを開くと kotoba が使えます。' ;;
    new_terminal.zh) t='打开新的终端即可使用 kotoba。' ;;
    new_terminal.ko) t='새 터미널을 열면 kotoba를 쓸 수 있습니다.' ;;
    new_terminal.es) t='Abre una terminal nueva para usar kotoba.' ;;
    new_terminal.fr) t='Ouvrez un nouveau terminal pour utiliser kotoba.' ;;
    new_terminal.pt) t='Abra um novo terminal para usar o kotoba.' ;;

    add_line.en) t='To use kotoba, add this line to the startup file of your shell:' ;;
    add_line.ja) t='kotoba を使うには、シェルの設定ファイルに次の行を加えてください:' ;;
    add_line.zh) t='要使用 kotoba，请把下面这一行加入 shell 的启动文件：' ;;
    add_line.ko) t='kotoba를 쓰려면 셸 시작 파일에 다음 줄을 추가하세요:' ;;
    add_line.es) t='Para usar kotoba, agrega esta línea al archivo de inicio de tu shell:' ;;
    add_line.fr) t='Pour utiliser kotoba, ajoutez cette ligne au fichier de démarrage de votre shell :' ;;
    add_line.pt) t='Para usar o kotoba, adicione esta linha ao arquivo de inicialização do seu shell:' ;;

    add_dir.en) t='To use kotoba, add %s to your PATH.' ;;
    add_dir.ja) t='kotoba を使うには、%s を PATH に加えてください。' ;;
    add_dir.zh) t='要使用 kotoba，请将 %s 加入 PATH。' ;;
    add_dir.ko) t='kotoba를 쓰려면 %s을(를) PATH에 추가하세요.' ;;
    add_dir.es) t='Para usar kotoba, agrega %s a tu PATH.' ;;
    add_dir.fr) t='Pour utiliser kotoba, ajoutez %s à votre PATH.' ;;
    add_dir.pt) t='Para usar o kotoba, adicione %s ao seu PATH.' ;;

    try.en) t='Try it:' ;;
    try.ja) t='試してみましょう:' ;;
    try.zh) t='试一试：' ;;
    try.ko) t='사용해 보세요:' ;;
    try.es) t='Pruébalo:' ;;
    try.fr) t='Essayez :' ;;
    try.pt) t='Experimente:' ;;

    *) t=$1 ;;
  esac
}

# say KEY [VALUE …]: print a message, with the values in place of %s.
say() {
  text "$1"
  shift
  # shellcheck disable=SC2059 # the format is one of the messages above
  printf "$t\n" "$@"
}

# fail KEY [VALUE …]: tell what went wrong, and stop.
fail() {
  say "$@" >&2
  exit 1
}

from_source() {
  say from_source >&2
  echo "    cargo install --git https://github.com/$repo kotoba" >&2
}

# The language of the messages: KOTOBA_LANG, or the one the terminal uses.
pick_language() {
  lang=${KOTOBA_LANG:-}
  if [ -z "$lang" ]; then
    locale=${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}
    # A terminal set to another encoding gets English, which it can show.
    case $locale in
      *.UTF-8* | *.utf8* | *.UTF8* | *.utf-8*) lang=$locale ;;
    esac
  fi
  case $lang in
    ja*) lang=ja ;;
    zh*) lang=zh ;;
    ko*) lang=ko ;;
    es*) lang=es ;;
    fr*) lang=fr ;;
    pt*) lang=pt ;;
    *) lang=en ;;
  esac
}

# The name of the build for this computer, such as aarch64-apple-darwin.
pick_target() {
  os=$(uname -s)
  machine=$(uname -m)
  case $machine in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=aarch64 ;;
    *) arch= ;;
  esac
  target=
  case $os in
    Linux)
      # Built with musl, so it runs on every Linux, whatever its C library.
      [ -z "$arch" ] || target=$arch-unknown-linux-musl
      ;;
    Darwin)
      # A shell under Rosetta says x86_64 on a Mac with Apple silicon,
      # where the native kotoba is the better one.
      if [ "$arch" = x86_64 ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || true)" = 1 ]; then
        arch=aarch64
      fi
      [ -z "$arch" ] || target=$arch-apple-darwin
      ;;
    MINGW* | MSYS* | CYGWIN* | Windows*)
      say use_powershell >&2
      echo "    irm https://raw.githubusercontent.com/$repo/main/install.ps1 | iex" >&2
      exit 1
      ;;
  esac
  if [ -z "$target" ]; then
    say no_build "$os $machine" >&2
    from_source
    exit 1
  fi
}

pick_tools() {
  if command -v curl >/dev/null 2>&1; then
    fetcher=curl
  elif command -v wget >/dev/null 2>&1; then
    fetcher=wget
  else
    fail no_downloader
  fi
  if command -v sha256sum >/dev/null 2>&1; then
    hasher=sha256sum
  elif command -v shasum >/dev/null 2>&1; then
    hasher=shasum
  elif command -v openssl >/dev/null 2>&1; then
    hasher=openssl
  else
    fail cannot_check
  fi
}

# fetch URL FILE
fetch() {
  case $fetcher in
    curl) curl -fsSL --retry 2 -o "$2" "$1" ;;
    wget) wget -q -O "$2" "$1" ;;
  esac
}

# sha256 FILE: its SHA-256, in hexadecimal.
sha256() {
  case $hasher in
    sha256sum) sha256sum "$1" ;;
    shasum) shasum -a 256 "$1" ;;
    openssl) openssl dgst -sha256 -r "$1" ;;
  esac | cut -d ' ' -f 1
}

# Put the folder of kotoba on PATH, in the startup file of the shell.
add_to_path() {
  case :${PATH:-}: in
    *:"$dir":*) return ;;
  esac
  # In a startup file the folder is written with $HOME when it is in it.
  shown=$dir
  case $dir in
    "$HOME"/*) shown=\$HOME${dir#"$HOME"} ;;
  esac
  line="export PATH=\"$shown:\$PATH\""
  if [ -n "${KOTOBA_NO_MODIFY_PATH:-}" ]; then
    say add_line
    echo "    $line"
    return
  fi
  case ${SHELL:-} in
    */zsh) rc=${ZDOTDIR:-$HOME}/.zshrc ;;
    */bash)
      if [ "$os" = Darwin ]; then
        # Terminals on macOS start login shells, which read the first of
        # .bash_profile, .bash_login and .profile. A new .bash_profile
        # would hide a .profile, so it is used only when it is there.
        rc=$HOME/.profile
        for f in "$HOME/.bash_login" "$HOME/.bash_profile"; do
          [ ! -e "$f" ] || rc=$f
        done
      else
        rc=$HOME/.bashrc
      fi
      ;;
    */fish)
      rc=${XDG_CONFIG_HOME:-$HOME/.config}/fish/config.fish
      line="set -gx PATH \"$shown\" \$PATH"
      ;;
    *) rc=$HOME/.profile ;;
  esac
  if ! grep -qsF "$shown" "$rc" && ! grep -qsF "$dir" "$rc"; then
    mkdir -p "$(dirname "$rc")"
    printf '\n# Kotoba\n%s\n' "$line" >>"$rc"
    say path_added_to_file "$dir" "$rc"
  fi
  say new_terminal
}

main() {
  pick_language
  pick_target
  pick_tools

  version=${KOTOBA_VERSION:-latest}
  if [ -n "${KOTOBA_DOWNLOAD_BASE:-}" ]; then
    base=$KOTOBA_DOWNLOAD_BASE
  elif [ "$version" = latest ]; then
    base=https://github.com/$repo/releases/latest/download
  else
    base=https://github.com/$repo/releases/download/$version
  fi
  dir=${KOTOBA_INSTALL_DIR:-$HOME/.kotoba/bin}
  name=kotoba-$target

  tmp=$(mktemp -d 2>/dev/null || mktemp -d -t kotoba)
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 1' HUP INT TERM

  say downloading "$target"
  for file in "$name.tar.gz" "$name.tar.gz.sha256"; do
    if ! fetch "$base/$file" "$tmp/$file"; then
      say download_failed "$base/$file" >&2
      from_source
      exit 1
    fi
  done
  want=$(cut -d ' ' -f 1 <"$tmp/$name.tar.gz.sha256" | tr -d '\r\n' | tr 'A-F' 'a-f')
  got=$(sha256 "$tmp/$name.tar.gz")
  [ -n "$want" ] && [ "$want" = "$got" ] || fail bad_checksum

  tar -xzf "$tmp/$name.tar.gz" -C "$tmp"
  mkdir -p "$dir"
  # Copy, then rename, so that a kotoba already running is never half written.
  cp "$tmp/$name/kotoba" "$dir/kotoba.new"
  chmod 755 "$dir/kotoba.new"
  mv -f "$dir/kotoba.new" "$dir/kotoba"
  installed=$("$dir/kotoba" --version 2>/dev/null || echo kotoba)
  say installed "$installed" "$dir"
  add_to_path
  echo
  say try
  echo '    kotoba eval "1500 W * 3 h -> kWh"'
}

main "$@"
