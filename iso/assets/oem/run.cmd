@echo off
setlocal EnableDelayedExpansion
wpeinit

set FOUND_WIN=
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
  if exist "%%D:\Windows\System32\winload.efi" set FOUND_WIN=%%D
)

if defined FOUND_WIN goto :ALREADY_INSTALLED
goto :FRESH_INSTALL

:ALREADY_INSTALLED
echo ====================================================================
echo  Windows 11 gia' installato rilevato su !FOUND_WIN!:\Windows
echo  Anti-loop attivo: riavvio automatico dal disco interno...
echo ====================================================================
set WBM_ID=
set LAST_ID=
for /f "tokens=1,2" %%A in ('bcdedit /enum firmware 2^>nul') do (
  if /i "%%A"=="identifier" set LAST_ID=%%B
  if /i "%%A"=="description" call :CHECK_WBM "%%B"
)
if defined WBM_ID bcdedit /set {fwbootmgr} displayorder !WBM_ID! /addfirst >nul 2>&1
if defined WBM_ID bcdedit /set {fwbootmgr} bootsequence !WBM_ID! >nul 2>&1
ping -n 4 127.0.0.1 >nul
wpeutil reboot
exit /b 0

:CHECK_WBM
echo %~1 | findstr /i "Windows" >nul
if not errorlevel 1 if not defined WBM_ID set WBM_ID=!LAST_ID!
exit /b 0

:FRESH_INSTALL
call X:\sources\oem\prep.cmd
type X:\Windows\Temp\prep.log 2>nul
ping -n 3 127.0.0.1 >nul
start /wait X:\sources\setup.exe /unattend:X:\Windows\Temp\unattend.xml
exit /b 0
