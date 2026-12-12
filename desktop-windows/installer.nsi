Unicode true
!include "MUI2.nsh"

!define APPNAME "MOZIKA 8"
!define VERSION "1.0.5"
!define EXENAME "MOZIKA 8.exe"
!define PUBLISHER "MOZIKA 8"
!define REGKEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\MOZIKA8"

Name "${APPNAME} ${VERSION}"
OutFile "C:\Users\setup\Documents\Default Project\release\MOZIKA8-Setup-1.0.5.exe"
InstallDir "$LOCALAPPDATA\Programs\MOZIKA 8"
InstallDirRegKey HKCU "Software\MOZIKA 8" "InstallDir"
RequestExecutionLevel user
SetCompressor /SOLID lzma
SetCompressorDictSize 32

!define MUI_ABORTWARNING
!define MUI_ICON "C:\Users\setup\Documents\Default Project\mozika8\desktop-windows\Mozika8.Desktop\Assets\app.ico"
!define MUI_UNICON "C:\Users\setup\Documents\Default Project\mozika8\desktop-windows\Mozika8.Desktop\Assets\app.ico"
!define MUI_FINISHPAGE_RUN "$INSTDIR\${EXENAME}"
!define MUI_FINISHPAGE_RUN_TEXT "Launch MOZIKA 8"
!define MUI_WELCOMEPAGE_TITLE "${APPNAME}"
!define MUI_WELCOMEPAGE_TEXT "This will install ${APPNAME} ${VERSION} - the native Windows music and audio library.$\r$\n$\r$\nMOZIKA 8 installs for the current user, runs fully offline, and keeps your audio files on this PC."

!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH

!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES

!insertmacro MUI_LANGUAGE "English"

Section "MOZIKA 8" SecMain
  SetOutPath "$INSTDIR"
  File /r "C:\Users\setup\Documents\Default Project\release\windows\*.*"

  WriteUninstaller "$INSTDIR\Uninstall.exe"

  CreateShortcut "$DESKTOP\MOZIKA 8.lnk" "$INSTDIR\${EXENAME}" "" "$INSTDIR\${EXENAME}" 0
  CreateDirectory "$SMPROGRAMS\MOZIKA 8"
  CreateShortcut "$SMPROGRAMS\MOZIKA 8\MOZIKA 8.lnk" "$INSTDIR\${EXENAME}" "" "$INSTDIR\${EXENAME}" 0
  CreateShortcut "$SMPROGRAMS\MOZIKA 8\Uninstall MOZIKA 8.lnk" "$INSTDIR\Uninstall.exe"

  WriteRegStr HKCU "Software\MOZIKA 8" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${REGKEY}" "DisplayName" "${APPNAME}"
  WriteRegStr HKCU "${REGKEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${REGKEY}" "Publisher" "${PUBLISHER}"
  WriteRegStr HKCU "${REGKEY}" "DisplayIcon" "$INSTDIR\${EXENAME}"
  WriteRegStr HKCU "${REGKEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${REGKEY}" "UninstallString" "$\"$INSTDIR\Uninstall.exe$\""
  WriteRegDWORD HKCU "${REGKEY}" "NoModify" 1
  WriteRegDWORD HKCU "${REGKEY}" "NoRepair" 1
SectionEnd

Section "Uninstall"
  Delete "$DESKTOP\MOZIKA 8.lnk"
  Delete "$SMPROGRAMS\MOZIKA 8\MOZIKA 8.lnk"
  Delete "$SMPROGRAMS\MOZIKA 8\Uninstall MOZIKA 8.lnk"
  RMDir "$SMPROGRAMS\MOZIKA 8"
  RMDir /r "$INSTDIR"
  DeleteRegKey HKCU "${REGKEY}"
  DeleteRegKey HKCU "Software\MOZIKA 8"
SectionEnd

