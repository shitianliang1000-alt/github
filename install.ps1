# Install Osumium on Windows. In PowerShell:
#
#     irm https://raw.githubusercontent.com/shitianliang1000-alt/osumium/main/install.ps1 | iex
#
# This downloads the ready-made osumium.exe for this computer from the
# latest release on GitHub, checks it against its SHA-256 checksum, puts it
# in %LOCALAPPDATA%\osumium and adds the folder bin in there to your PATH.
# Nothing else is needed. (osumium.exe is a Node.js that runs the module in
# lib\osumium.)
#
# Settings, all optional, as environment variables ($env:NAME = 'value'
# before the line above):
#
#     OSUMIUM_VERSION=v0.1.0       a given release instead of the latest
#     OSUMIUM_INSTALL_DIR=DIR      where to put osumium.exe. What it needs goes into
#                                  lib\osumium beside that folder
#     OSUMIUM_NO_MODIFY_PATH=1     leave PATH alone
#     OSUMIUM_MESSAGES=ja          the language of the messages: en ja zh ko es fr pt
#     OSUMIUM_DOWNLOAD_BASE=URL    where the files are, for a mirror or a test
#
# To remove Osumium, delete %LOCALAPPDATA%\osumium, and take its bin out of PATH
# in "Edit environment variables for your account".
#
# This file is plain ASCII, so that every PowerShell reads it the same way:
# the messages in other languages are written with \u escapes. Everything
# runs inside a function, so that the settings of the PowerShell it runs in
# stay as they were, and a download cut short runs nothing.

function Install-Osumium {
    $ErrorActionPreference = 'Stop'
    # The progress bar makes downloads very slow in Windows PowerShell.
    $ProgressPreference = 'SilentlyContinue'
    $repo = 'shitianliang1000-alt/osumium'

    # BEGIN MESSAGES: made from install.sh by  node tests/install.mjs --write
    $text = @{
        'downloading.en' = 'Downloading Osumium for {0}\u2026'
        'downloading.ja' = '{0} \u7528\u306e Osumium \u3092\u30c0\u30a6\u30f3\u30ed\u30fc\u30c9\u3057\u3066\u3044\u307e\u3059\u2026'
        'downloading.zh' = '\u6b63\u5728\u4e0b\u8f7d\u9002\u7528\u4e8e {0} \u7684 Osumium\u2026'
        'downloading.ko' = '{0}\uc6a9 Osumium\uc744 \ub0b4\ub824\ubc1b\ub294 \uc911\uc785\ub2c8\ub2e4\u2026'
        'downloading.es' = 'Descargando Osumium para {0}\u2026'
        'downloading.fr' = 'T\u00e9l\u00e9chargement d\u2019Osumium pour {0}\u2026'
        'downloading.pt' = 'Baixando o Osumium para {0}\u2026'
        'no_build.en' = 'There is no ready-made Osumium for this computer ({0}) yet.'
        'no_build.ja' = '\u3053\u306e\u30b3\u30f3\u30d4\u30e5\u30fc\u30bf\u30fc\uff08{0}\uff09\u5411\u3051\u306e Osumium \u306f\u3001\u307e\u3060\u7528\u610f\u3055\u308c\u3066\u3044\u307e\u305b\u3093\u3002'
        'no_build.zh' = '\u8fd8\u6ca1\u6709\u9002\u7528\u4e8e\u8fd9\u53f0\u7535\u8111\uff08{0}\uff09\u7684 Osumium\u3002'
        'no_build.ko' = '\uc774 \ucef4\ud4e8\ud130({0})\uc6a9 Osumium\uc740 \uc544\uc9c1 \uc900\ube44\ub418\uc5b4 \uc788\uc9c0 \uc54a\uc2b5\ub2c8\ub2e4.'
        'no_build.es' = 'Todav\u00eda no hay un Osumium listo para esta computadora ({0}).'
        'no_build.fr' = 'Il n\u2019existe pas encore d\u2019Osumium pr\u00eat pour cet ordinateur ({0}).'
        'no_build.pt' = 'Ainda n\u00e3o h\u00e1 um Osumium pronto para este computador ({0}).'
        'needs_node.en' = 'Osumium runs on it with Node.js 22 or newer. Install that first, then run this again: {0}'
        'needs_node.ja' = 'Node.js 22 \u4ee5\u964d\u304c\u3042\u308c\u3070\u4f7f\u3048\u307e\u3059\u3002\u5148\u306b\u5165\u308c\u3066\u304b\u3089\u3001\u3082\u3046\u4e00\u5ea6\u5b9f\u884c\u3057\u3066\u304f\u3060\u3055\u3044: {0}'
        'needs_node.zh' = '\u6709 Node.js 22 \u6216\u66f4\u9ad8\u7248\u672c\u5c31\u80fd\u4f7f\u7528 Osumium\u3002\u8bf7\u5148\u5b89\u88c5\u5b83\uff0c\u7136\u540e\u518d\u8fd0\u884c\u4e00\u6b21\uff1a{0}'
        'needs_node.ko' = 'Node.js 22 \uc774\uc0c1\uc774 \uc788\uc73c\uba74 \uc4f8 \uc218 \uc788\uc2b5\ub2c8\ub2e4. \uba3c\uc800 \uc124\uce58\ud55c \ub2e4\uc74c \ub2e4\uc2dc \uc2e4\ud589\ud558\uc138\uc694: {0}'
        'needs_node.es' = 'Osumium funciona en ella con Node.js 22 o posterior. Inst\u00e1lalo primero y vuelve a ejecutar esto: {0}'
        'needs_node.fr' = 'Osumium y fonctionne avec Node.js 22 ou plus r\u00e9cent. Installez-le d\u2019abord, puis relancez ceci : {0}'
        'needs_node.pt' = 'O Osumium funciona nele com o Node.js 22 ou mais recente. Instale-o primeiro e execute isto de novo: {0}'
        'use_powershell.en' = 'On Windows, run this in PowerShell instead:'
        'use_powershell.ja' = 'Windows \u3067\u306f\u3001\u4ee3\u308f\u308a\u306b PowerShell \u3067\u6b21\u3092\u5b9f\u884c\u3057\u3066\u304f\u3060\u3055\u3044:'
        'use_powershell.zh' = '\u5728 Windows \u4e0a\uff0c\u8bf7\u6539\u4e3a\u5728 PowerShell \u4e2d\u8fd0\u884c\uff1a'
        'use_powershell.ko' = 'Windows\uc5d0\uc11c\ub294 \ub300\uc2e0 PowerShell\uc5d0\uc11c \ub2e4\uc74c\uc744 \uc2e4\ud589\ud558\uc138\uc694:'
        'use_powershell.es' = 'En Windows, ejecuta esto en PowerShell:'
        'use_powershell.fr' = 'Sous Windows, ex\u00e9cutez plut\u00f4t ceci dans PowerShell :'
        'use_powershell.pt' = 'No Windows, execute isto no PowerShell:'
        'no_downloader.en' = 'Downloading needs curl or wget.'
        'no_downloader.ja' = '\u30c0\u30a6\u30f3\u30ed\u30fc\u30c9\u306b\u306f curl \u304b wget \u304c\u5fc5\u8981\u3067\u3059\u3002'
        'no_downloader.zh' = '\u4e0b\u8f7d\u9700\u8981 curl \u6216 wget\u3002'
        'no_downloader.ko' = '\ub0b4\ub824\ubc1b\uc73c\ub824\uba74 curl\uc774\ub098 wget\uc774 \ud544\uc694\ud569\ub2c8\ub2e4.'
        'no_downloader.es' = 'Para descargar se necesita curl o wget.'
        'no_downloader.fr' = 'Le t\u00e9l\u00e9chargement n\u00e9cessite curl ou wget.'
        'no_downloader.pt' = 'Para baixar, \u00e9 preciso ter curl ou wget.'
        'download_failed.en' = 'Could not download {0}'
        'download_failed.ja' = '{0} \u3092\u30c0\u30a6\u30f3\u30ed\u30fc\u30c9\u3067\u304d\u307e\u305b\u3093\u3067\u3057\u305f'
        'download_failed.zh' = '\u65e0\u6cd5\u4e0b\u8f7d {0}'
        'download_failed.ko' = '{0}\uc744(\ub97c) \ub0b4\ub824\ubc1b\uc9c0 \ubabb\ud588\uc2b5\ub2c8\ub2e4'
        'download_failed.es' = 'No se pudo descargar {0}'
        'download_failed.fr' = 'Impossible de t\u00e9l\u00e9charger {0}'
        'download_failed.pt' = 'N\u00e3o foi poss\u00edvel baixar {0}'
        'cannot_check.en' = 'Could not check the download: sha256sum, shasum and openssl are all missing.'
        'cannot_check.ja' = '\u30c0\u30a6\u30f3\u30ed\u30fc\u30c9\u3057\u305f\u30d5\u30a1\u30a4\u30eb\u3092\u78ba\u304b\u3081\u3089\u308c\u307e\u305b\u3093\uff08sha256sum\u3001shasum\u3001openssl \u306e\u3069\u308c\u3082\u3042\u308a\u307e\u305b\u3093\uff09\u3002'
        'cannot_check.zh' = '\u65e0\u6cd5\u6821\u9a8c\u4e0b\u8f7d\u7684\u6587\u4ef6\uff1asha256sum\u3001shasum \u548c openssl \u90fd\u4e0d\u5b58\u5728\u3002'
        'cannot_check.ko' = '\ub0b4\ub824\ubc1b\uc740 \ud30c\uc77c\uc744 \ud655\uc778\ud560 \uc218 \uc5c6\uc2b5\ub2c8\ub2e4. sha256sum, shasum, openssl\uc774 \ubaa8\ub450 \uc5c6\uc2b5\ub2c8\ub2e4.'
        'cannot_check.es' = 'No se puede comprobar la descarga: faltan sha256sum, shasum y openssl.'
        'cannot_check.fr' = 'Impossible de v\u00e9rifier le t\u00e9l\u00e9chargement : sha256sum, shasum et openssl sont tous absents.'
        'cannot_check.pt' = 'N\u00e3o \u00e9 poss\u00edvel verificar o download: sha256sum, shasum e openssl est\u00e3o todos ausentes.'
        'bad_checksum.en' = 'The download does not match its checksum, so nothing was installed.'
        'bad_checksum.ja' = '\u30c0\u30a6\u30f3\u30ed\u30fc\u30c9\u3057\u305f\u30d5\u30a1\u30a4\u30eb\u304c\u30c1\u30a7\u30c3\u30af\u30b5\u30e0\u3068\u5408\u308f\u306a\u3044\u305f\u3081\u3001\u4f55\u3082\u30a4\u30f3\u30b9\u30c8\u30fc\u30eb\u3057\u307e\u305b\u3093\u3067\u3057\u305f\u3002'
        'bad_checksum.zh' = '\u4e0b\u8f7d\u7684\u6587\u4ef6\u4e0e\u6821\u9a8c\u548c\u4e0d\u7b26\uff0c\u56e0\u6b64\u6ca1\u6709\u5b89\u88c5\u4efb\u4f55\u5185\u5bb9\u3002'
        'bad_checksum.ko' = '\ub0b4\ub824\ubc1b\uc740 \ud30c\uc77c\uc774 \uccb4\ud06c\uc12c\uacfc \ub9de\uc9c0 \uc54a\uc544 \uc544\ubb34\uac83\ub3c4 \uc124\uce58\ud558\uc9c0 \uc54a\uc558\uc2b5\ub2c8\ub2e4.'
        'bad_checksum.es' = 'La descarga no coincide con su suma de verificaci\u00f3n, as\u00ed que no se instal\u00f3 nada.'
        'bad_checksum.fr' = 'Le fichier t\u00e9l\u00e9charg\u00e9 ne correspond pas \u00e0 sa somme de contr\u00f4le : rien n\u2019a \u00e9t\u00e9 install\u00e9.'
        'bad_checksum.pt' = 'O download n\u00e3o confere com a soma de verifica\u00e7\u00e3o, por isso nada foi instalado.'
        'in_the_way.en' = 'There is something else in {0}, so nothing was installed.'
        'in_the_way.ja' = '{0} \u306b\u5225\u306e\u3082\u306e\u304c\u3042\u308b\u305f\u3081\u3001\u4f55\u3082\u30a4\u30f3\u30b9\u30c8\u30fc\u30eb\u3057\u307e\u305b\u3093\u3067\u3057\u305f\u3002'
        'in_the_way.zh' = '{0} \u4e2d\u5df2\u6709\u5176\u4ed6\u5185\u5bb9\uff0c\u56e0\u6b64\u6ca1\u6709\u5b89\u88c5\u4efb\u4f55\u5185\u5bb9\u3002'
        'in_the_way.ko' = '{0}\uc5d0 \ub2e4\ub978 \uac83\uc774 \uc788\uc5b4 \uc544\ubb34\uac83\ub3c4 \uc124\uce58\ud558\uc9c0 \uc54a\uc558\uc2b5\ub2c8\ub2e4.'
        'in_the_way.es' = 'Hay otra cosa en {0}, as\u00ed que no se instal\u00f3 nada.'
        'in_the_way.fr' = 'Il y a autre chose dans {0} : rien n\u2019a \u00e9t\u00e9 install\u00e9.'
        'in_the_way.pt' = 'H\u00e1 outra coisa em {0}, por isso nada foi instalado.'
        'installed.en' = 'Installed {0} in {1}'
        'installed.ja' = '{0} \u3092 {1} \u306b\u30a4\u30f3\u30b9\u30c8\u30fc\u30eb\u3057\u307e\u3057\u305f'
        'installed.zh' = '\u5df2\u5c06 {0} \u5b89\u88c5\u5230 {1}'
        'installed.ko' = '{0}\uc744(\ub97c) {1}\uc5d0 \uc124\uce58\ud588\uc2b5\ub2c8\ub2e4'
        'installed.es' = 'Se instal\u00f3 {0} en {1}'
        'installed.fr' = '{0} est install\u00e9 dans {1}'
        'installed.pt' = '{0} foi instalado em {1}'
        'path_added_to_file.en' = 'Added {0} to PATH in {1}.'
        'path_added_to_file.ja' = '{0} \u3092 PATH \u306b\u52a0\u3048\u307e\u3057\u305f\uff08{1}\uff09\u3002'
        'path_added_to_file.zh' = '\u5df2\u5c06 {0} \u52a0\u5165 PATH\uff08{1}\uff09\u3002'
        'path_added_to_file.ko' = '{0}\uc744(\ub97c) PATH\uc5d0 \ucd94\uac00\ud588\uc2b5\ub2c8\ub2e4({1}).'
        'path_added_to_file.es' = 'Se agreg\u00f3 {0} al PATH en {1}.'
        'path_added_to_file.fr' = '{0} a \u00e9t\u00e9 ajout\u00e9 au PATH dans {1}.'
        'path_added_to_file.pt' = '{0} foi adicionado ao PATH em {1}.'
        'path_added.en' = 'Added {0} to your PATH.'
        'path_added.ja' = '{0} \u3092 PATH \u306b\u52a0\u3048\u307e\u3057\u305f\u3002'
        'path_added.zh' = '\u5df2\u5c06 {0} \u52a0\u5165 PATH\u3002'
        'path_added.ko' = '{0}\uc744(\ub97c) PATH\uc5d0 \ucd94\uac00\ud588\uc2b5\ub2c8\ub2e4.'
        'path_added.es' = 'Se agreg\u00f3 {0} a tu PATH.'
        'path_added.fr' = '{0} a \u00e9t\u00e9 ajout\u00e9 \u00e0 votre PATH.'
        'path_added.pt' = '{0} foi adicionado ao seu PATH.'
        'new_terminal.en' = 'Open a new terminal to use osumium.'
        'new_terminal.ja' = '\u65b0\u3057\u3044\u30bf\u30fc\u30df\u30ca\u30eb\u3092\u958b\u304f\u3068 osumium \u304c\u4f7f\u3048\u307e\u3059\u3002'
        'new_terminal.zh' = '\u6253\u5f00\u65b0\u7684\u7ec8\u7aef\u5373\u53ef\u4f7f\u7528 osumium\u3002'
        'new_terminal.ko' = '\uc0c8 \ud130\ubbf8\ub110\uc744 \uc5f4\uba74 osumium\uc744 \uc4f8 \uc218 \uc788\uc2b5\ub2c8\ub2e4.'
        'new_terminal.es' = 'Abre una terminal nueva para usar osumium.'
        'new_terminal.fr' = 'Ouvrez un nouveau terminal pour utiliser osumium.'
        'new_terminal.pt' = 'Abra um novo terminal para usar o osumium.'
        'add_line.en' = 'To use osumium, add this line to the startup file of your shell:'
        'add_line.ja' = 'osumium \u3092\u4f7f\u3046\u306b\u306f\u3001\u30b7\u30a7\u30eb\u306e\u8a2d\u5b9a\u30d5\u30a1\u30a4\u30eb\u306b\u6b21\u306e\u884c\u3092\u52a0\u3048\u3066\u304f\u3060\u3055\u3044:'
        'add_line.zh' = '\u8981\u4f7f\u7528 osumium\uff0c\u8bf7\u628a\u4e0b\u9762\u8fd9\u4e00\u884c\u52a0\u5165 shell \u7684\u542f\u52a8\u6587\u4ef6\uff1a'
        'add_line.ko' = 'osumium\uc744 \uc4f0\ub824\uba74 \uc178 \uc2dc\uc791 \ud30c\uc77c\uc5d0 \ub2e4\uc74c \uc904\uc744 \ucd94\uac00\ud558\uc138\uc694:'
        'add_line.es' = 'Para usar osumium, agrega esta l\u00ednea al archivo de inicio de tu shell:'
        'add_line.fr' = 'Pour utiliser osumium, ajoutez cette ligne au fichier de d\u00e9marrage de votre shell :'
        'add_line.pt' = 'Para usar o osumium, adicione esta linha ao arquivo de inicializa\u00e7\u00e3o do seu shell:'
        'add_dir.en' = 'To use osumium, add {0} to your PATH.'
        'add_dir.ja' = 'osumium \u3092\u4f7f\u3046\u306b\u306f\u3001{0} \u3092 PATH \u306b\u52a0\u3048\u3066\u304f\u3060\u3055\u3044\u3002'
        'add_dir.zh' = '\u8981\u4f7f\u7528 osumium\uff0c\u8bf7\u5c06 {0} \u52a0\u5165 PATH\u3002'
        'add_dir.ko' = 'osumium\uc744 \uc4f0\ub824\uba74 {0}\uc744(\ub97c) PATH\uc5d0 \ucd94\uac00\ud558\uc138\uc694.'
        'add_dir.es' = 'Para usar osumium, agrega {0} a tu PATH.'
        'add_dir.fr' = 'Pour utiliser osumium, ajoutez {0} \u00e0 votre PATH.'
        'add_dir.pt' = 'Para usar o osumium, adicione {0} ao seu PATH.'
        'try.en' = 'Try it:'
        'try.ja' = '\u8a66\u3057\u3066\u307f\u307e\u3057\u3087\u3046:'
        'try.zh' = '\u8bd5\u4e00\u8bd5\uff1a'
        'try.ko' = '\uc0ac\uc6a9\ud574 \ubcf4\uc138\uc694:'
        'try.es' = 'Pru\u00e9balo:'
        'try.fr' = 'Essayez :'
        'try.pt' = 'Experimente:'
    }
    # END MESSAGES

    $lang = "$env:OSUMIUM_MESSAGES"
    if (-not $lang) { $lang = [Globalization.CultureInfo]::CurrentUICulture.Name }
    $lang = $lang.ToLowerInvariant()
    if ($lang.Length -gt 2) { $lang = $lang.Substring(0, 2) }
    if (-not $text.ContainsKey("try.$lang")) { $lang = 'en' }

    function Say([string]$key, [object[]]$values = @()) {
        Write-Host ([regex]::Unescape($text["$key.$lang"]) -f $values)
    }

    $arch = ''
    try { $arch = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() } catch { }
    if (-not $arch) {
        $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    }
    if ($arch -in 'X64', 'AMD64') {
        $target = 'windows-x64'
    } elseif ($arch -eq 'Arm64') {
        $target = 'windows-arm64'
    } else {
        Say 'no_build' @("Windows $arch")
        return $false
    }

    $version = if ($env:OSUMIUM_VERSION) { $env:OSUMIUM_VERSION } else { 'latest' }
    $base = $env:OSUMIUM_DOWNLOAD_BASE
    if (-not $base) {
        if ($version -eq 'latest') {
            $base = "https://github.com/$repo/releases/latest/download"
        } else {
            $base = "https://github.com/$repo/releases/download/$version"
        }
    }
    $dir = $env:OSUMIUM_INSTALL_DIR
    if (-not $dir) { $dir = Join-Path (Join-Path $env:LOCALAPPDATA 'osumium') 'bin' }
    $dir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($dir)
    $name = "osumium-$target"
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('osumium-' + [Guid]::NewGuid())
    New-Item -ItemType Directory -Path $tmp | Out-Null
    try {
        Say 'downloading' @($target)
        # Windows PowerShell may not offer TLS 1.2 by itself, and GitHub needs it.
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
        foreach ($file in "$name.zip", "$name.zip.sha256") {
            try {
                Invoke-WebRequest -Uri "$base/$file" -OutFile (Join-Path $tmp $file) -UseBasicParsing
            } catch {
                Say 'download_failed' @("$base/$file")
                return $false
            }
        }
        $zip = Join-Path $tmp "$name.zip"
        $want = ("$(Get-Content -Raw (Join-Path $tmp "$name.zip.sha256"))".Trim() -split '\s+')[0]
        $got = (Get-FileHash -Algorithm SHA256 -Path $zip).Hash
        if (-not $want -or $want -ne $got) {
            Say 'bad_checksum'
            return $false
        }

        Expand-Archive -Path $zip -DestinationPath $tmp -Force
        $new = Join-Path $tmp $name
        $lib = Join-Path (Split-Path -Parent $dir) 'lib'
        $files = Join-Path $lib 'osumium'
        if ((Test-Path $files) -and -not (Test-Path (Join-Path $files 'runtime'))) {
            Say 'in_the_way' @($files)
            return $false
        }
        New-Item -ItemType Directory -Force -Path $dir, $lib | Out-Null
        # An osumium.exe that is running can be renamed, but not replaced.
        $exe = Join-Path $dir 'osumium.exe'
        Remove-Item -Force -Path "$exe.old" -ErrorAction SilentlyContinue
        if (Test-Path $exe) { Move-Item -Force -Path $exe -Destination "$exe.old" }
        if (Test-Path $files) { Remove-Item -Recurse -Force -Path $files }
        Copy-Item -Recurse -Path (Join-Path (Join-Path $new 'lib') 'osumium') -Destination $files
        Copy-Item -Path (Join-Path (Join-Path $new 'bin') 'osumium.exe') -Destination $exe
        Remove-Item -Force -Path "$exe.old" -ErrorAction SilentlyContinue
        $installed = "$(& $exe --version)"
        Say 'installed' @($installed, $dir)

        if ($env:OSUMIUM_NO_MODIFY_PATH) {
            Say 'add_dir' @($dir)
        } else {
            $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
            $parts = @("$userPath" -split ';' | Where-Object { $_ })
            if ($parts -notcontains $dir) {
                [Environment]::SetEnvironmentVariable('Path', (@($parts) + $dir) -join ';', 'User')
                Say 'path_added' @($dir)
                Say 'new_terminal'
            }
            # This window can use osumium at once too.
            if (@("$env:Path" -split ';') -notcontains $dir) { $env:Path = "$env:Path;$dir" }
        }
        Write-Host ''
        Say 'try'
        Write-Host '    osumium eval "1500 W * 3 h -> kWh"'
        return $true
    } finally {
        Remove-Item -Recurse -Force -Path $tmp -ErrorAction SilentlyContinue
    }
}

try {
    $installedOsumium = (Install-Osumium | Select-Object -Last 1) -eq $true
} finally {
    Remove-Item -Path Function:Install-Osumium -ErrorAction SilentlyContinue
}
# Run as a file (not through iex), tell the caller when it did not work.
if (-not $installedOsumium -and $PSCommandPath) { exit 1 }
