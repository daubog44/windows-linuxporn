@echo off
setlocal EnableDelayedExpansion
set LOG=X:\Windows\Temp\prep.log
echo %DATE% %TIME% prep.cmd start > %LOG%

(echo|set /p="0")>X:\Windows\Temp\d.txt
(echo|set /p="3")>X:\Windows\Temp\p.txt
copy /b X:\sources\oem\tpl_1.part+X:\Windows\Temp\d.txt+X:\sources\oem\tpl_2.part+X:\Windows\Temp\p.txt+X:\sources\oem\tpl_3.part X:\Windows\Temp\unattend.xml >nul
echo %DATE% %TIME% default 0/3 written >> %LOG%

rem v47: driver di archiviazione per WinPE [Intel VMD]. Senza, sui portatili Intel recenti nessun disco e' visibile.
rem Un errore qui non ferma il setup: senza quel controller il driver semplicemente non serve.
if exist X:\drivers (
  for /r X:\drivers %%F in (*.inf) do (
    drvload "%%F" >> %LOG% 2>&1
    echo drvload %%~nxF rc=!ERRORLEVEL! >> %LOG%
  )
  echo rescan > X:\Windows\Temp\rs.txt
  diskpart /s X:\Windows\Temp\rs.txt >> %LOG% 2>&1
  ping -n 4 127.0.0.1 >nul
)

echo list volume > X:\Windows\Temp\lv.txt
diskpart /s X:\Windows\Temp\lv.txt > X:\Windows\Temp\vols.txt

set WIN_VOL=
for /f "usebackq tokens=1,2,3,4" %%a in ("X:\Windows\Temp\vols.txt") do (
  if /i "%%a"=="Volume" if not "%%b"=="###" (
    if /i "%%c"=="WIN11" set WIN_VOL=%%b
    if /i "%%d"=="WIN11" set WIN_VOL=%%b
  )
)

echo list disk > X:\Windows\Temp\ld.txt
diskpart /s X:\Windows\Temp\ld.txt > X:\Windows\Temp\disks.txt

if defined WIN_VOL (
  echo %DATE% %TIME% found WIN11 volume %WIN_VOL% >> %LOG%
  (
    echo select volume %WIN_VOL%
    echo detail volume
  ) > X:\Windows\Temp\dv.txt
  diskpart /s X:\Windows\Temp\dv.txt > X:\Windows\Temp\dvo.txt
  set TDISK=
  for /f "usebackq tokens=1,2,3" %%a in ("X:\Windows\Temp\dvo.txt") do (
    if "%%a"=="*" if /i "%%b"=="Disk" set TDISK=%%c
  )
  if not defined TDISK set TDISK=0
  set TPART=3
  (
    echo select volume %WIN_VOL%
    echo format quick fs=ntfs label="WIN11"
    echo assign letter=W
  ) > X:\Windows\Temp\fmt.txt
  diskpart /s X:\Windows\Temp\fmt.txt >> %LOG% 2>&1
  echo %DATE% %TIME% formatted ok - existing WIN11 >> %LOG%
  goto :OFFLINE_OTHERS
)

set TDISK=
set MAX_GB=-1

for /f "usebackq tokens=1,2,3,4,5" %%a in ("X:\Windows\Temp\disks.txt") do (
  if /i "%%a"=="Disk" if not "%%b"=="###" call :CHECK_DISK %%b %%d %%e
)

if not defined TDISK (
  echo %DATE% %TIME% NESSUN TARGET >> %LOG%
  exit /b 0
)
echo %DATE% %TIME% target disk %TDISK% (size=%MAX_GB% GB) >> %LOG%

:OFFLINE_OTHERS
set OFFLIST=
for /f "usebackq tokens=1,2" %%a in ("X:\Windows\Temp\disks.txt") do (
  if /i "%%a"=="Disk" if not "%%b"=="###" if not "%%b"=="%TDISK%" call :OFF_DISK %%b
)
echo %DATE% %TIME% altri dischi offline:%OFFLIST% >> %LOG%

if not defined WIN_VOL (
  (
    echo select disk %TDISK%
    echo clean
    echo convert gpt
    echo create partition efi size=100
    echo format quick fs=fat32 label="System"
    echo create partition msr size=16
    echo create partition primary
    echo format quick fs=ntfs label="WIN11"
    echo assign letter=W
  ) > X:\Windows\Temp\part.txt
  diskpart /s X:\Windows\Temp\part.txt >> %LOG% 2>&1
  set TPART=3
  echo %DATE% %TIME% formatted ok >> %LOG%
)

(echo|set /p="%TDISK%")>X:\Windows\Temp\d.txt
(echo|set /p="%TPART%")>X:\Windows\Temp\p.txt
copy /b X:\sources\oem\tpl_1.part+X:\Windows\Temp\d.txt+X:\sources\oem\tpl_2.part+X:\Windows\Temp\p.txt+X:\sources\oem\tpl_3.part X:\Windows\Temp\unattend.xml >nul
echo %DATE% %TIME% unattend scritto (DiskID=%TDISK% PartitionID=%TPART%) >> %LOG%

if exist W:\ (
  copy /y %LOG% W:\prep.log >nul 2>&1
)
exit /b 0

:CHECK_DISK
set DN=%1
set SZ=%2
set UN=%3
if /i "%UN%"=="TB" set /a SZ=%SZ%*1024
if /i "%UN%"=="MB" set SZ=0
if /i "%UN%"=="KB" set SZ=0
if /i "%UN%"=="B" set SZ=0
(
  echo select disk %DN%
  echo detail disk
) > X:\Windows\Temp\dd_%DN%.txt
diskpart /s X:\Windows\Temp\dd_%DN%.txt > X:\Windows\Temp\ddo_%DN%.txt
set IS_BAD=0
for /f "usebackq tokens=1,2 delims=:" %%x in ("X:\Windows\Temp\ddo_%DN%.txt") do (
  if /i "%%x"=="Type   " if /i "%%y"==" USB" set IS_BAD=1
  if /i "%%x"=="Read-only  " if /i "%%y"==" Yes" set IS_BAD=1
)
if "%IS_BAD%"=="0" (
  if %SZ% GTR %MAX_GB% (
    set MAX_GB=%SZ%
    set TDISK=%DN%
  )
)
exit /b 0

:OFF_DISK
set OD=%1
if not exist X:\Windows\Temp\ddo_%OD%.txt (
  (
    echo select disk %OD%
    echo detail disk
  ) > X:\Windows\Temp\dd_%OD%.txt
  diskpart /s X:\Windows\Temp\dd_%OD%.txt > X:\Windows\Temp\ddo_%OD%.txt
)
set IS_BAD=0
if exist X:\Windows\Temp\ddo_%OD%.txt (
  for /f "usebackq tokens=1,2 delims=:" %%x in ("X:\Windows\Temp\ddo_%OD%.txt") do (
    if /i "%%x"=="Type   " if /i "%%y"==" USB" set IS_BAD=1
    if /i "%%x"=="Read-only  " if /i "%%y"==" Yes" set IS_BAD=1
  )
)
if "%IS_BAD%"=="0" (
  (
    echo select disk %OD%
    echo offline disk
  ) > X:\Windows\Temp\off_%OD%.txt
  diskpart /s X:\Windows\Temp\off_%OD%.txt >nul 2>&1
  set OFFLIST=%OFFLIST% %OD%
)
exit /b 0
