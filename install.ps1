# Install Kotoba on Windows. In PowerShell:
#
#     irm https://raw.githubusercontent.com/shitianliang1000-alt/github/main/install.ps1 | iex
#
# This downloads the ready-made kotoba.exe for this computer from the
# latest release on GitHub, checks it against its SHA-256 checksum, puts it
# in %LOCALAPPDATA%\kotoba\bin and adds that folder to your PATH. Nothing
# else is needed: no Rust, no Visual Studio.
#
# Settings, all optional, as environment variables ($env:NAME = 'value'
# before the line above):
#
#     KOTOBA_VERSION=v0.1.0     a given release instead of the latest
#     KOTOBA_INSTALL_DIR=DIR    where to put kotoba.exe
#     KOTOBA_NO_MODIFY_PATH=1   leave PATH alone
#     KOTOBA_LANG=ja            the language of the messages: en ja zh ko es fr pt
#     KOTOBA_DOWNLOAD_BASE=URL  where the files are, for a mirror or a test
#
# To remove Kotoba, delete that folder, and take it out of PATH in
# "Edit environment variables for your account".
#
# This file is plain ASCII, so that every PowerShell reads it the same way:
# the messages in other languages are written with \u escapes. Everything
# runs inside a function, so that the settings of the PowerShell it runs in
# stay as they were, and a download cut short runs nothing.

function Install-Kotoba {
    $ErrorActionPreference = 'Stop'
    # The progress bar makes downloads very slow in Windows PowerShell.
    $ProgressPreference = 'SilentlyContinue'
    $repo = 'shitianliang1000-alt/github'

    # BEGIN MESSAGES: made from install.sh by  UPDATE_INSTALLER=1 cargo test --test install
    $text = @{
        'downloading.en' = 'Downloading Kotoba for {0}\u2026'
        'downloading.ja' = '{0} \u7528\u306e Kotoba \u3092\u30c0\u30a6\u30f3\u30ed\u30fc\u30c9\u3057\u3066\u3044\u307e\u3059\u2026'
        'downloading.zh' = '\u6b63\u5728\u4e0b\u8f7d\u9002\u7528\u4e8e {0} \u7684 Kotoba\u2026'
        'downloading.ko' = '{0}\uc6a9 Kotoba\ub97c \ub0b4\ub824\ubc1b\ub294 \uc911\uc785\ub2c8\ub2e4\u2026'
        'downloading.es' = 'Descargando Kotoba para {0}\u2026'
        'downloading.fr' = 'T\u00e9l\u00e9chargement de Kotoba pour {0}\u2026'
        'downloading.pt' = 'Baixando o Kotoba para {0}\u2026'
        'no_build.en' = 'There is no ready-made Kotoba for this computer ({0}) yet.'
        'no_build.ja' = '\u3053\u306e\u30b3\u30f3\u30d4\u30e5\u30fc\u30bf\u30fc\uff08{0}\uff09\u5411\u3051\u306e Kotoba \u306f\u3001\u307e\u3060\u7528\u610f\u3055\u308c\u3066\u3044\u307e\u305b\u3093\u3002'
        'no_build.zh' = '\u8fd8\u6ca1\u6709\u9002\u7528\u4e8e\u8fd9\u53f0\u7535\u8111\uff08{0}\uff09\u7684 Kotoba\u3002'
        'no_build.ko' = '\uc774 \ucef4\ud4e8\ud130({0})\uc6a9 Kotoba\ub294 \uc544\uc9c1 \uc900\ube44\ub418\uc5b4 \uc788\uc9c0 \uc54a\uc2b5\ub2c8\ub2e4.'
        'no_build.es' = 'Todav\u00eda no hay un Kotoba listo para esta computadora ({0}).'
        'no_build.fr' = 'Il n\u2019existe pas encore de Kotoba pr\u00eat pour cet ordinateur ({0}).'
        'no_build.pt' = 'Ainda n\u00e3o h\u00e1 um Kotoba pronto para este computador ({0}).'
        'from_source.en' = 'You can build it from source instead, with Rust:'
        'from_source.ja' = 'Rust \u3092\u4f7f\u3063\u3066\u3001\u30bd\u30fc\u30b9\u304b\u3089\u4f5c\u308b\u3053\u3068\u3082\u3067\u304d\u307e\u3059:'
        'from_source.zh' = '\u4e5f\u53ef\u4ee5\u7528 Rust \u4ece\u6e90\u4ee3\u7801\u6784\u5efa\uff1a'
        'from_source.ko' = 'Rust\ub85c \uc18c\uc2a4\uc5d0\uc11c \ube4c\ub4dc\ud560 \uc218\ub3c4 \uc788\uc2b5\ub2c8\ub2e4:'
        'from_source.es' = 'Tambi\u00e9n puedes compilarlo desde el c\u00f3digo fuente con Rust:'
        'from_source.fr' = 'Vous pouvez aussi le compiler \u00e0 partir des sources avec Rust :'
        'from_source.pt' = 'Voc\u00ea tamb\u00e9m pode compil\u00e1-lo a partir do c\u00f3digo-fonte com o Rust:'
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
        'new_terminal.en' = 'Open a new terminal to use kotoba.'
        'new_terminal.ja' = '\u65b0\u3057\u3044\u30bf\u30fc\u30df\u30ca\u30eb\u3092\u958b\u304f\u3068 kotoba \u304c\u4f7f\u3048\u307e\u3059\u3002'
        'new_terminal.zh' = '\u6253\u5f00\u65b0\u7684\u7ec8\u7aef\u5373\u53ef\u4f7f\u7528 kotoba\u3002'
        'new_terminal.ko' = '\uc0c8 \ud130\ubbf8\ub110\uc744 \uc5f4\uba74 kotoba\ub97c \uc4f8 \uc218 \uc788\uc2b5\ub2c8\ub2e4.'
        'new_terminal.es' = 'Abre una terminal nueva para usar kotoba.'
        'new_terminal.fr' = 'Ouvrez un nouveau terminal pour utiliser kotoba.'
        'new_terminal.pt' = 'Abra um novo terminal para usar o kotoba.'
        'add_line.en' = 'To use kotoba, add this line to the startup file of your shell:'
        'add_line.ja' = 'kotoba \u3092\u4f7f\u3046\u306b\u306f\u3001\u30b7\u30a7\u30eb\u306e\u8a2d\u5b9a\u30d5\u30a1\u30a4\u30eb\u306b\u6b21\u306e\u884c\u3092\u52a0\u3048\u3066\u304f\u3060\u3055\u3044:'
        'add_line.zh' = '\u8981\u4f7f\u7528 kotoba\uff0c\u8bf7\u628a\u4e0b\u9762\u8fd9\u4e00\u884c\u52a0\u5165 shell \u7684\u542f\u52a8\u6587\u4ef6\uff1a'
        'add_line.ko' = 'kotoba\ub97c \uc4f0\ub824\uba74 \uc178 \uc2dc\uc791 \ud30c\uc77c\uc5d0 \ub2e4\uc74c \uc904\uc744 \ucd94\uac00\ud558\uc138\uc694:'
        'add_line.es' = 'Para usar kotoba, agrega esta l\u00ednea al archivo de inicio de tu shell:'
        'add_line.fr' = 'Pour utiliser kotoba, ajoutez cette ligne au fichier de d\u00e9marrage de votre shell :'
        'add_line.pt' = 'Para usar o kotoba, adicione esta linha ao arquivo de inicializa\u00e7\u00e3o do seu shell:'
        'add_dir.en' = 'To use kotoba, add {0} to your PATH.'
        'add_dir.ja' = 'kotoba \u3092\u4f7f\u3046\u306b\u306f\u3001{0} \u3092 PATH \u306b\u52a0\u3048\u3066\u304f\u3060\u3055\u3044\u3002'
        'add_dir.zh' = '\u8981\u4f7f\u7528 kotoba\uff0c\u8bf7\u5c06 {0} \u52a0\u5165 PATH\u3002'
        'add_dir.ko' = 'kotoba\ub97c \uc4f0\ub824\uba74 {0}\uc744(\ub97c) PATH\uc5d0 \ucd94\uac00\ud558\uc138\uc694.'
        'add_dir.es' = 'Para usar kotoba, agrega {0} a tu PATH.'
        'add_dir.fr' = 'Pour utiliser kotoba, ajoutez {0} \u00e0 votre PATH.'
        'add_dir.pt' = 'Para usar o kotoba, adicione {0} ao seu PATH.'
        'try.en' = 'Try it:'
        'try.ja' = '\u8a66\u3057\u3066\u307f\u307e\u3057\u3087\u3046:'
        'try.zh' = '\u8bd5\u4e00\u8bd5\uff1a'
        'try.ko' = '\uc0ac\uc6a9\ud574 \ubcf4\uc138\uc694:'
        'try.es' = 'Pru\u00e9balo:'
        'try.fr' = 'Essayez :'
        'try.pt' = 'Experimente:'
    }
    # END MESSAGES

    $lang = "$env:KOTOBA_LANG"
    if (-not $lang) { $lang = [Globalization.CultureInfo]::CurrentUICulture.Name }
    $lang = $lang.ToLowerInvariant()
    if ($lang.Length -gt 2) { $lang = $lang.Substring(0, 2) }
    if (-not $text.ContainsKey("try.$lang")) { $lang = 'en' }

    function Say([string]$key, [object[]]$values = @()) {
        Write-Host ([regex]::Unescape($text["$key.$lang"]) -f $values)
    }
    function FromSource {
        Say 'from_source'
        Write-Host "    cargo install --git https://github.com/$repo kotoba"
    }

    $arch = ''
    try { $arch = [Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString() } catch { }
    if (-not $arch) {
        $arch = if ($env:PROCESSOR_ARCHITEW6432) { $env:PROCESSOR_ARCHITEW6432 } else { $env:PROCESSOR_ARCHITECTURE }
    }
    if ($arch -in 'X64', 'AMD64') {
        $target = 'x86_64-pc-windows-msvc'
    } elseif ($arch -eq 'Arm64') {
        $target = 'aarch64-pc-windows-msvc'
    } else {
        Say 'no_build' @("Windows $arch")
        FromSource
        return $false
    }

    $version = if ($env:KOTOBA_VERSION) { $env:KOTOBA_VERSION } else { 'latest' }
    $base = $env:KOTOBA_DOWNLOAD_BASE
    if (-not $base) {
        if ($version -eq 'latest') {
            $base = "https://github.com/$repo/releases/latest/download"
        } else {
            $base = "https://github.com/$repo/releases/download/$version"
        }
    }
    $dir = $env:KOTOBA_INSTALL_DIR
    if (-not $dir) { $dir = Join-Path (Join-Path $env:LOCALAPPDATA 'kotoba') 'bin' }
    $name = "kotoba-$target"
    $tmp = Join-Path ([IO.Path]::GetTempPath()) ('kotoba-' + [Guid]::NewGuid())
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
                FromSource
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
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        $exe = Join-Path $dir 'kotoba.exe'
        Copy-Item -Path (Join-Path (Join-Path $tmp $name) 'kotoba.exe') -Destination $exe -Force
        $installed = "$(& $exe --version)"
        Say 'installed' @($installed, $dir)

        if ($env:KOTOBA_NO_MODIFY_PATH) {
            Say 'add_dir' @($dir)
        } else {
            $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
            $parts = @("$userPath" -split ';' | Where-Object { $_ })
            if ($parts -notcontains $dir) {
                [Environment]::SetEnvironmentVariable('Path', (@($parts) + $dir) -join ';', 'User')
                Say 'path_added' @($dir)
                Say 'new_terminal'
            }
            # This window can use kotoba at once too.
            if (@("$env:Path" -split ';') -notcontains $dir) { $env:Path = "$env:Path;$dir" }
        }
        Write-Host ''
        Say 'try'
        Write-Host '    kotoba eval "1500 W * 3 h -> kWh"'
        return $true
    } finally {
        Remove-Item -Recurse -Force -Path $tmp -ErrorAction SilentlyContinue
    }
}

try {
    $installedKotoba = (Install-Kotoba | Select-Object -Last 1) -eq $true
} finally {
    Remove-Item -Path Function:Install-Kotoba -ErrorAction SilentlyContinue
}
# Run as a file (not through iex), tell the caller when it did not work.
if (-not $installedKotoba -and $PSCommandPath) { exit 1 }
