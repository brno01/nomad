@echo off
rem Cerberus: reinstala (pastas ocultas tambem: attrib -s -h antes do move; o move nao ve ocultas)
rem Reinstala o Windows LTSC no DataTraveler mantendo C:\Jogos, C:\Drivers e os dados (antigos em \Windows.old).
setlocal enabledelayedexpansion
set W=%~d0
set L=%W%\reinstalar.txt
echo inicio %date% %time% > %L%
if not exist %W%\Jogos\nul (echo sem Jogos >> %L% & goto erro)
if exist %W%\Windows.old\nul (echo Windows.old ja existe >> %L% & goto erro)
if not exist %W%\features\primeiro-boot\primeiro-boot.ps1 (echo sem features >> %L% & goto erro)
(echo list volume) > X:\lv.txt
diskpart /s X:\lv.txt > X:\vols.txt
set NE=0
for /f "tokens=1-5" %%a in (X:\vols.txt) do (
  if "%%c"=="WINEFI" (set VE=%%b& set /a NE+=1)
  if "%%d"=="WINEFI" (set VE=%%b& set /a NE+=1)
)
echo WINEFI=!VE! (!NE!) >> %L%
if not "!NE!"=="1" goto erro
if not exist S:\EFI\Microsoft\Boot\BCD (
  (echo select volume !VE!& echo assign letter=S) > X:\dp.txt
  diskpart /s X:\dp.txt >> %L%
)
if not exist S:\EFI\Microsoft\Boot\BCD goto erro
set IMG=
for %%i in (C D E F G H I J K L M N O P Q R T U V Y Z) do if /i not "%%i:"=="%W%" if exist %%i:\sources\install.wim set IMG=%%i:\sources\install.wim
echo IMG=!IMG! >> %L%
if "!IMG!"=="" goto erro
mkdir %W%\Windows.old
for %%d in (Windows "Program Files" "Program Files (x86)" ProgramData Users PerfLogs inetpub Recovery) do (
  if exist "%W%\%%~d" (attrib -s -h "%W%\%%~d" & move "%W%\%%~d" "%W%\Windows.old\%%~d" >> %L% 2>&1 & echo movido %%~d >> %L%)
)
if exist %W%\Windows\nul (echo Windows antigo nao saiu >> %L% & goto erro)
for %%f in (pagefile.sys swapfile.sys hiberfil.sys DumpStack.log DumpStack.log.tmp) do if exist %W%\%%f (attrib -s -h -r %W%\%%f & del /f /q %W%\%%f)
dism /Apply-Image /ImageFile:!IMG! /Index:1 /ApplyDir:%W%\ >> %L% 2>&1
if errorlevel 1 (echo apply falhou >> %L% & goto erro)
copy /y S:\EFI\Microsoft\Boot\BCD %W%\features\primeiro-boot\BCD-antes-reinstalar >> %L%
attrib -s -h -r S:\EFI\Microsoft\Boot\BCD
del /f /q S:\EFI\Microsoft\Boot\BCD
bcdboot %W%\Windows /s S: /f UEFI /l pt-BR >> %L% 2>&1
bcdedit /store S:\EFI\Microsoft\Boot\BCD /set {bootmgr} description "Windows LTSC (DataTraveler Max)" >> %L%
dism /Image:%W%\ /Apply-Unattend:%W%\features\primeiro-boot\san_policy.xml >> %L% 2>&1
mkdir %W%\Windows\Panther 2>nul
copy /y %W%\features\primeiro-boot\unattend-oobe.xml %W%\Windows\Panther\unattend.xml >> %L%
mkdir %W%\Windows\Setup\Scripts 2>nul
copy /y %W%\features\primeiro-boot\SetupComplete.cmd %W%\Windows\Setup\Scripts\SetupComplete.cmd >> %L%
reg load HKLM\CERBSYS %W%\Windows\System32\config\SYSTEM >> %L% || goto erro
reg add HKLM\CERBSYS\ControlSet001\Control /v PortableOperatingSystem /t REG_DWORD /d 1 /f >> %L%
reg add HKLM\CERBSYS\ControlSet001\Control /v BootDriverFlags /t REG_DWORD /d 0x14 /f >> %L%
reg add HKLM\CERBSYS\ControlSet001\Control\Power /v HibernateEnabled /t REG_DWORD /d 0 /f >> %L%
reg add "HKLM\CERBSYS\ControlSet001\Control\Session Manager\Power" /v HiberbootEnabled /t REG_DWORD /d 0 /f >> %L%
reg unload HKLM\CERBSYS >> %L%
echo FIM-OK %date% %time% >> %L%
wpeutil shutdown
goto :eof
:erro
echo ERRO - parou aqui >> %L%
type %L%
