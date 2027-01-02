; The installer for Windows. bootstrap/pack.mjs makes it, on Linux too, with
; NSIS (https://nsis.sourceforge.io):
;
;   makensis -DVERSION=0.1.1 -DOUT=FILE.exe -DFROM=FOLDER -DPAGE=FILE.html
;            -DICON=FILE.ico -DSIDE=FILE.bmp [-DSIGN=COMMAND] windows.nsi
;
; It puts Osumium where install.ps1 puts it, for the person who runs it, and so
; asks for no rights of an administrator: the command goes to
; %LOCALAPPDATA%\osumium\bin, which is added to PATH. "Osumium" in the Start menu
; opens the playground in the browser. "Installed apps" in the settings takes
; everything away again. With /S it does its work without a window, and with
; /LANG=1041 it speaks Japanese (the numbers are those that Windows uses).

Unicode true
Target amd64-unicode
ManifestDPIAware true
SetCompressor /SOLID lzma
SetCompressorDictSize 32

!include MUI2.nsh
!include FileFunc.nsh

!define ABOUT "https://github.com/shitianliang1000-alt/osumium"
!define ENTRY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Osumium"

Name "Osumium"
OutFile "${OUT}"
; The uninstaller is a program of its own, which Windows asks about too.
!ifdef SIGN
  !uninstfinalize '${SIGN} "%1"' = 0
!endif
InstallDir "$LOCALAPPDATA\osumium"
RequestExecutionLevel user
BrandingText "Osumium ${VERSION}"
ShowInstDetails nevershow
ShowUninstDetails nevershow

VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=0 "ProductName" "Osumium"
VIAddVersionKey /LANG=0 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=0 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=0 "FileDescription" "Osumium ${VERSION}"
VIAddVersionKey /LANG=0 "CompanyName" "The Osumium contributors"
VIAddVersionKey /LANG=0 "LegalCopyright" "The Osumium contributors, MIT or Apache-2.0"

; What is seen.
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${SIDE}"
!define MUI_WELCOMEPAGE_TITLE "Osumium ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "$(WELCOME)"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "$(DONE)"
; Seven lines have room between the title and the box to tick.
!define MUI_FINISHPAGE_TEXT "$(FINISHED)"
!define MUI_FINISHPAGE_TEXT_LARGE
!define MUI_FINISHPAGE_RUN
!define MUI_FINISHPAGE_RUN_TEXT "$(OPEN)"
!define MUI_FINISHPAGE_RUN_FUNCTION open
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

; It speaks the language of the computer; the first of these where it has none
; of them.
!insertmacro MUI_LANGUAGE "English"
!insertmacro MUI_LANGUAGE "Japanese"
!insertmacro MUI_LANGUAGE "SimpChinese"
!insertmacro MUI_LANGUAGE "Korean"
!insertmacro MUI_LANGUAGE "Spanish"
!insertmacro MUI_LANGUAGE "French"
!insertmacro MUI_LANGUAGE "PortugueseBR"

; The letters of Windows 10 and 11, as in its own windows. (Without this they
; are those of Windows XP.)
SetFont /LANG=${LANG_ENGLISH} "Segoe UI" 9
SetFont /LANG=${LANG_JAPANESE} "Yu Gothic UI" 9
SetFont /LANG=${LANG_SIMPCHINESE} "Microsoft YaHei UI" 9
SetFont /LANG=${LANG_KOREAN} "Malgun Gothic" 9
SetFont /LANG=${LANG_SPANISH} "Segoe UI" 9
SetFont /LANG=${LANG_FRENCH} "Segoe UI" 9
SetFont /LANG=${LANG_PORTUGUESEBR} "Segoe UI" 9

!define GAP "$\r$\n$\r$\n"
LangString WELCOME ${LANG_ENGLISH} "Osumium is a programming language that everyone can read: you write programs in your own words, with money and units in them.${GAP}This installs the osumium command and the playground, a page in your browser where programs run while you write them. It is for you alone, and needs no administrator."
LangString WELCOME ${LANG_JAPANESE} "Osumium は、だれでも読めるプログラミング言語です。お金や単位の入ったプログラムを、自分の言葉で書けます。${GAP}osumium コマンドと、書くそばから動くページ「プレイグラウンド」が入ります。使えるようになるのは、いまのユーザーだけです。管理者の権限は要りません。"
LangString WELCOME ${LANG_SIMPCHINESE} "Osumium 是人人都能读懂的编程语言：用自己的语言编写带有金额和单位的程序。${GAP}将安装 osumium 命令，以及在浏览器中边写边运行的试用页面。只为您本人安装，不需要管理员权限。"
LangString WELCOME ${LANG_KOREAN} "Osumium은 누구나 읽을 수 있는 프로그래밍 언어입니다. 금액과 단위가 들어간 프로그램을 자기 말로 쓸 수 있습니다.${GAP}osumium 명령과, 쓰는 대로 바로 실행되는 브라우저 페이지 ‘플레이그라운드’가 설치됩니다. 본인에게만 설치되며 관리자 권한은 필요 없습니다."
LangString WELCOME ${LANG_SPANISH} "Osumium es un lenguaje de programación que cualquiera puede leer: escribes programas con tus propias palabras, con dinero y unidades.${GAP}Se instalan el comando osumium y una página para tu navegador en la que los programas se ejecutan mientras los escribes. Es solo para ti y no hace falta ser administrador."
LangString WELCOME ${LANG_FRENCH} "Osumium est un langage de programmation que chacun peut lire : vous écrivez des programmes avec vos propres mots, avec de l’argent et des unités.${GAP}La commande osumium est installée, ainsi qu’une page pour votre navigateur où les programmes s’exécutent pendant que vous les écrivez. C’est pour vous seul, sans droits d’administrateur."
LangString WELCOME ${LANG_PORTUGUESEBR} "Osumium é uma linguagem de programação que todos conseguem ler: você escreve programas com as suas próprias palavras, com dinheiro e unidades.${GAP}São instalados o comando osumium e uma página para o seu navegador em que os programas rodam enquanto você os escreve. É só para você e não precisa de administrador."

LangString DONE ${LANG_ENGLISH} "Osumium ${VERSION} is installed"
LangString DONE ${LANG_JAPANESE} "Osumium ${VERSION} が入りました"
LangString DONE ${LANG_SIMPCHINESE} "Osumium ${VERSION} 已安装"
LangString DONE ${LANG_KOREAN} "Osumium ${VERSION} 설치 완료"
LangString DONE ${LANG_SPANISH} "Osumium ${VERSION} está instalado"
LangString DONE ${LANG_FRENCH} "Osumium ${VERSION} est installé"
LangString DONE ${LANG_PORTUGUESEBR} "O Osumium ${VERSION} está instalado"

LangString FINISHED ${LANG_ENGLISH} "“Osumium” in the Start menu opens the playground.${GAP}In a terminal that you open from now on, there is also the osumium command:${GAP}    osumium hello.os"
LangString FINISHED ${LANG_JAPANESE} "スタートメニューの「Osumium」で、プレイグラウンドが開きます。${GAP}これから開くターミナルでは、osumium コマンドも使えます。${GAP}    osumium hello.os"
LangString FINISHED ${LANG_SIMPCHINESE} "“开始”菜单中的“Osumium”会打开试用页面。${GAP}在之后新打开的终端中，还可以使用 osumium 命令：${GAP}    osumium hello.os"
LangString FINISHED ${LANG_KOREAN} "시작 메뉴의 ‘Osumium’을 누르면 플레이그라운드가 열립니다.${GAP}지금부터 여는 터미널에서는 osumium 명령도 쓸 수 있습니다.${GAP}    osumium hello.os"
LangString FINISHED ${LANG_SPANISH} "«Osumium», en el menú Inicio, abre la página en la que puedes escribir y ejecutar programas.${GAP}En las terminales que abras a partir de ahora tienes también el comando osumium:${GAP}    osumium hello.os"
LangString FINISHED ${LANG_FRENCH} "« Osumium », dans le menu Démarrer, ouvre la page où vous écrivez et exécutez des programmes.${GAP}Dans les terminaux que vous ouvrirez désormais, il y a aussi la commande osumium :${GAP}    osumium hello.os"
LangString FINISHED ${LANG_PORTUGUESEBR} "“Osumium”, no menu Iniciar, abre a página em que você escreve e executa programas.${GAP}Nos terminais que você abrir a partir de agora, há também o comando osumium:${GAP}    osumium hello.os"

LangString OPEN ${LANG_ENGLISH} "Open Osumium now"
LangString OPEN ${LANG_JAPANESE} "いますぐ Osumium を開く"
LangString OPEN ${LANG_SIMPCHINESE} "立即打开 Osumium"
LangString OPEN ${LANG_KOREAN} "지금 Osumium 열기"
LangString OPEN ${LANG_SPANISH} "Abrir Osumium ahora"
LangString OPEN ${LANG_FRENCH} "Ouvrir Osumium maintenant"
LangString OPEN ${LANG_PORTUGUESEBR} "Abrir o Osumium agora"

Function .onInit
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/LANG=" $1
  IfErrors +2
  StrCpy $LANGUAGE $1
FunctionEnd

Function open
  ExecShell "open" "$INSTDIR\lib\osumium\playground.html"
FunctionEnd

; Changes PATH, and tells the programs that are open.
!macro PATH WHAT
  InitPluginsDir
  File "/oname=$PLUGINSDIR\path.ps1" "path.ps1"
  nsExec::Exec 'powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "$PLUGINSDIR\path.ps1" ${WHAT} "$INSTDIR\bin"'
  Pop $0
  SendMessage ${HWND_BROADCAST} ${WM_SETTINGCHANGE} 0 "STR:Environment" /TIMEOUT=5000
!macroend

Section
  ; An osumium.exe that is running can be renamed, but not replaced.
  Delete "$INSTDIR\bin\osumium.exe.old"
  Rename "$INSTDIR\bin\osumium.exe" "$INSTDIR\bin\osumium.exe.old"
  RMDir /r "$INSTDIR\lib\osumium"
  SetOutPath "$INSTDIR\bin"
  File "${FROM}/bin/osumium.exe"
  SetOutPath "$INSTDIR\lib"
  File /r "${FROM}/lib/osumium"
  SetOutPath "$INSTDIR\lib\osumium"
  File "/oname=playground.html" "${PAGE}"
  File "/oname=osumium.ico" "${ICON}"
  Delete "$INSTDIR\bin\osumium.exe.old"
  SetOutPath "$INSTDIR"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Osumium.lnk" "$INSTDIR\lib\osumium\playground.html" "" "$INSTDIR\lib\osumium\osumium.ico"
  !insertmacro PATH add

  WriteRegStr HKCU "${ENTRY}" "DisplayName" "Osumium"
  WriteRegStr HKCU "${ENTRY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${ENTRY}" "DisplayIcon" "$INSTDIR\lib\osumium\osumium.ico"
  WriteRegStr HKCU "${ENTRY}" "Publisher" "The Osumium contributors"
  WriteRegStr HKCU "${ENTRY}" "URLInfoAbout" "${ABOUT}"
  WriteRegStr HKCU "${ENTRY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${ENTRY}" "UninstallString" '"$INSTDIR\uninstall.exe"'
  WriteRegStr HKCU "${ENTRY}" "QuietUninstallString" '"$INSTDIR\uninstall.exe" /S'
  WriteRegDWORD HKCU "${ENTRY}" "NoModify" 1
  WriteRegDWORD HKCU "${ENTRY}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $0 $1 $2
  WriteRegDWORD HKCU "${ENTRY}" "EstimatedSize" $0
SectionEnd

Section Uninstall
  !insertmacro PATH remove
  Delete "$SMPROGRAMS\Osumium.lnk"
  DeleteRegKey HKCU "${ENTRY}"
  RMDir /r "$INSTDIR\cache"
  ; The AI that `osumium write` has downloaded.
  RMDir /r "$INSTDIR\ai"
  RMDir /r "$INSTDIR\lib\osumium"
  RMDir "$INSTDIR\lib"
  Delete "$INSTDIR\bin\osumium.exe"
  Delete "$INSTDIR\bin\osumium.exe.old"
  RMDir "$INSTDIR\bin"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
SectionEnd
