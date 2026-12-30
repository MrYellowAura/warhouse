; Installs for the current user only, so nobody needs to be an administrator.
Unicode true
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "x64.nsh"

Name "War House"
OutFile "${OUT}"
RequestExecutionLevel user
InstallDir "$LOCALAPPDATA\Programs\War House"
InstallDirRegKey HKCU "Software\War House" "InstallDir"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "War House"
VIAddVersionKey "FileDescription" "War House Setup"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "War House"

!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\WarHouse"
!define MUI_ICON "${ICON}"
!define MUI_UNICON "${ICON}"
!define MUI_FINISHPAGE_RUN "$INSTDIR\WarHouse.exe"
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

Function .onInit
  ${IfNot} ${RunningX64}
    MessageBox MB_ICONSTOP "War House needs a 64-bit version of Windows."
    Abort
  ${EndIf}
FunctionEnd

Section
  SetOutPath "$INSTDIR"
  ; Assets of an older version.
  RMDir /r "$INSTDIR\data"
  File /r "${APP}\*"
  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortcut "$SMPROGRAMS\War House.lnk" "$INSTDIR\WarHouse.exe"
  CreateShortcut "$DESKTOP\War House.lnk" "$INSTDIR\WarHouse.exe"
  WriteRegStr HKCU "Software\War House" "InstallDir" "$INSTDIR"
  WriteRegStr HKCU "${KEY}" "DisplayName" "War House"
  WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\WarHouse.exe"
  WriteRegStr HKCU "${KEY}" "Publisher" "War House"
  WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegDWORD HKCU "${KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
SectionEnd

; Settings and saved games stay in the user's profile.
Section "Uninstall"
  Delete "$INSTDIR\WarHouse.exe"
  Delete "$INSTDIR\flutter_windows.dll"
  Delete "$INSTDIR\warhouse_native.dll"
  Delete "$INSTDIR\LICENSES.txt"
  RMDir /r "$INSTDIR\data"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\War House.lnk"
  Delete "$DESKTOP\War House.lnk"
  DeleteRegKey HKCU "${KEY}"
  DeleteRegKey HKCU "Software\War House"
SectionEnd
