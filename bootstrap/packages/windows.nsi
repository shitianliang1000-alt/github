; The installer for Windows. bootstrap/pack.mjs makes it, on Linux too, with
; NSIS (https://nsis.sourceforge.io):
;
;   makensis -DVERSION=0.1.0 -DOUT=FILE.exe -DFROM=FOLDER -DPAGE=FILE.html
;            -DICON=FILE.ico -DSIDE=FILE.bmp windows.nsi
;
; It puts Lang where install.ps1 puts it, for the person who runs it, and so
; asks for no rights of an administrator: the command goes to
; %LOCALAPPDATA%\lang\bin, which is added to PATH. "Lang" in the Start menu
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

!define ABOUT "https://github.com/shitianliang1000-alt/github"
!define ENTRY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Lang"

Name "Lang"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\lang"
RequestExecutionLevel user
BrandingText "Lang ${VERSION}"
ShowInstDetails nevershow
ShowUninstDetails nevershow

VIProductVersion "${VERSION}.0"
VIAddVersionKey /LANG=0 "ProductName" "Lang"
VIAddVersionKey /LANG=0 "ProductVersion" "${VERSION}"
VIAddVersionKey /LANG=0 "FileVersion" "${VERSION}"
VIAddVersionKey /LANG=0 "FileDescription" "Lang ${VERSION}"
VIAddVersionKey /LANG=0 "CompanyName" "The Lang contributors"
VIAddVersionKey /LANG=0 "LegalCopyright" "The Lang contributors, MIT or Apache-2.0"

; What is seen.
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_WELCOMEFINISHPAGE_BITMAP "${SIDE}"
!define MUI_WELCOMEPAGE_TITLE "Lang ${VERSION}"
!define MUI_WELCOMEPAGE_TEXT "$(WELCOME)"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "Lang ${VERSION}"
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

!define GAP "$\r$\n$\r$\n"
LangString WELCOME ${LANG_ENGLISH} "Lang is a programming language that everyone can read: you write programs in your own words, with money and units in them.${GAP}This installs the lang command and the playground, a page in your browser where programs run while you write them. It is for you alone, and needs no administrator."
LangString WELCOME ${LANG_JAPANESE} "Lang は、だれでも読めるプログラミング言語です。お金や単位の入ったプログラムを、自分の言葉で書けます。${GAP}lang コマンドと、書くそばから動くページ「プレイグラウンド」が入ります。あなただけのために入り、管理者の権限は要りません。"
LangString WELCOME ${LANG_SIMPCHINESE} "Lang 是人人都能读懂的编程语言：用自己的语言编写带有金额和单位的程序。${GAP}将安装 lang 命令，以及在浏览器中边写边运行的在线试用页面。只为您本人安装，不需要管理员权限。"
LangString WELCOME ${LANG_KOREAN} "Lang은 누구나 읽을 수 있는 프로그래밍 언어입니다. 금액과 단위가 들어간 프로그램을 자기 말로 쓸 수 있습니다.${GAP}lang 명령과, 쓰는 대로 바로 실행되는 브라우저 페이지 ‘플레이그라운드’가 설치됩니다. 본인에게만 설치되며 관리자 권한은 필요 없습니다."
LangString WELCOME ${LANG_SPANISH} "Lang es un lenguaje de programación que cualquiera puede leer: escribes programas con tus propias palabras, con dinero y unidades.${GAP}Se instalan el comando lang y una página para tu navegador en la que los programas se ejecutan mientras los escribes. Es solo para ti y no hace falta ser administrador."
LangString WELCOME ${LANG_FRENCH} "Lang est un langage de programmation que chacun peut lire : vous écrivez des programmes avec vos propres mots, avec de l’argent et des unités.${GAP}La commande lang est installée, ainsi qu’une page pour votre navigateur où les programmes s’exécutent pendant que vous les écrivez. C’est pour vous seul, sans droits d’administrateur."
LangString WELCOME ${LANG_PORTUGUESEBR} "Lang é uma linguagem de programação que todos conseguem ler: você escreve programas com as suas próprias palavras, com dinheiro e unidades.${GAP}São instalados o comando lang e uma página para o seu navegador em que os programas rodam enquanto você os escreve. É só para você e não precisa de administrador."

LangString FINISHED ${LANG_ENGLISH} "Lang is installed.${GAP}“Lang” in the Start menu opens the playground.${GAP}In a terminal that you open from now on, there is also the lang command:${GAP}    lang hello.lang"
LangString FINISHED ${LANG_JAPANESE} "Lang が入りました。${GAP}スタートメニューの「Lang」で、プレイグラウンドが開きます。${GAP}これから開くターミナルでは、lang コマンドも使えます。${GAP}    lang hello.lang"
LangString FINISHED ${LANG_SIMPCHINESE} "Lang 已安装。${GAP}“开始”菜单中的“Lang”会打开在线试用页面。${GAP}在之后新打开的终端中，还可以使用 lang 命令：${GAP}    lang hello.lang"
LangString FINISHED ${LANG_KOREAN} "Lang이 설치되었습니다.${GAP}시작 메뉴의 ‘Lang’을 누르면 플레이그라운드가 열립니다.${GAP}지금부터 여는 터미널에서는 lang 명령도 쓸 수 있습니다.${GAP}    lang hello.lang"
LangString FINISHED ${LANG_SPANISH} "Lang está instalado.${GAP}«Lang», en el menú Inicio, abre la página en la que puedes escribir y ejecutar programas.${GAP}En las terminales que abras a partir de ahora tienes también el comando lang:${GAP}    lang hello.lang"
LangString FINISHED ${LANG_FRENCH} "Lang est installé.${GAP}« Lang », dans le menu Démarrer, ouvre la page où vous écrivez et exécutez des programmes.${GAP}Dans les terminaux que vous ouvrirez désormais, il y a aussi la commande lang :${GAP}    lang hello.lang"
LangString FINISHED ${LANG_PORTUGUESEBR} "O Lang está instalado.${GAP}“Lang”, no menu Iniciar, abre a página em que você escreve e executa programas.${GAP}Nos terminais que você abrir a partir de agora, há também o comando lang:${GAP}    lang hello.lang"

LangString OPEN ${LANG_ENGLISH} "Open Lang now"
LangString OPEN ${LANG_JAPANESE} "いますぐ Lang を開く"
LangString OPEN ${LANG_SIMPCHINESE} "立即打开 Lang"
LangString OPEN ${LANG_KOREAN} "지금 Lang 열기"
LangString OPEN ${LANG_SPANISH} "Abrir Lang ahora"
LangString OPEN ${LANG_FRENCH} "Ouvrir Lang maintenant"
LangString OPEN ${LANG_PORTUGUESEBR} "Abrir o Lang agora"

Function .onInit
  ${GetParameters} $0
  ClearErrors
  ${GetOptions} $0 "/LANG=" $1
  IfErrors +2
  StrCpy $LANGUAGE $1
FunctionEnd

Function open
  ExecShell "open" "$INSTDIR\lib\lang\playground.html"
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
  ; A lang.exe that is running can be renamed, but not replaced.
  Delete "$INSTDIR\bin\lang.exe.old"
  Rename "$INSTDIR\bin\lang.exe" "$INSTDIR\bin\lang.exe.old"
  RMDir /r "$INSTDIR\lib\lang"
  SetOutPath "$INSTDIR\bin"
  File "${FROM}/bin/lang.exe"
  SetOutPath "$INSTDIR\lib"
  File /r "${FROM}/lib/lang"
  SetOutPath "$INSTDIR\lib\lang"
  File "/oname=playground.html" "${PAGE}"
  File "/oname=lang.ico" "${ICON}"
  Delete "$INSTDIR\bin\lang.exe.old"
  SetOutPath "$INSTDIR"
  WriteUninstaller "$INSTDIR\uninstall.exe"
  CreateShortcut "$SMPROGRAMS\Lang.lnk" "$INSTDIR\lib\lang\playground.html" "" "$INSTDIR\lib\lang\lang.ico"
  !insertmacro PATH add

  WriteRegStr HKCU "${ENTRY}" "DisplayName" "Lang"
  WriteRegStr HKCU "${ENTRY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${ENTRY}" "DisplayIcon" "$INSTDIR\lib\lang\lang.ico"
  WriteRegStr HKCU "${ENTRY}" "Publisher" "The Lang contributors"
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
  Delete "$SMPROGRAMS\Lang.lnk"
  DeleteRegKey HKCU "${ENTRY}"
  RMDir /r "$INSTDIR\cache"
  RMDir /r "$INSTDIR\lib\lang"
  RMDir "$INSTDIR\lib"
  Delete "$INSTDIR\bin\lang.exe"
  Delete "$INSTDIR\bin\lang.exe.old"
  RMDir "$INSTDIR\bin"
  Delete "$INSTDIR\uninstall.exe"
  RMDir "$INSTDIR"
SectionEnd
