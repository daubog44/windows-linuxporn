@echo off
setlocal EnableDelayedExpansion
rem CachyWin netinstall (WinPE). Il disco viene toccato SOLO dopo rete + firma del manifest verificate.
rem Niente findstr/curl/PowerShell in questo WinPE: solo cmd, find, diskpart, robocopy, netget.
wpeinit

set FOUND_WIN=
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
  if exist "%%D:\Windows\System32\winload.efi" set FOUND_WIN=%%D
)
if not defined FOUND_WIN goto :FRESH_INSTALL
echo  Windows gia' installato su !FOUND_WIN!:\Windows - riavvio dal disco interno...
ping -n 6 127.0.0.1 >nul
wpeutil reboot
exit /b 0

:FRESH_INSTALL
set NG=X:\sources\oem\cachywin-netget.exe
set PUB=X:\sources\oem\netinstall.pub
set NLOG=X:\Windows\Temp\netinstall.log
set MEDIA=
rem La CWNET di un tentativo interrotto contiene anche lei mirror.txt, forse troncato: non e' il supporto.
for %%D in (C D E F G H I J K L M N O P Q R S T U V W Y Z) do (
  if not defined MEDIA if exist "%%D:\sources\netinstall\mirror.txt" if not exist "%%D:\CWNET.marker" set MEDIA=%%D:
)
if not defined MEDIA (
  set MSG=supporto netinstall non trovato
  goto :FATAL
)
set MIR=%MEDIA%\sources\netinstall\mirror.txt
echo %DATE% %TIME% media=%MEDIA% > %NLOG%

:CHECK_NET
echo.
echo  CachyWin netinstall - verifica rete cablata e manifest firmato
"%NG%" check --mirrors "%MIR%" --pub "%PUB%"
if not errorlevel 1 goto :NET_OK
ipconfig | find "IPv4"
echo  Mirror non raggiungibile o manifest non valido. Nessun disco e' stato modificato.
echo  Collega il cavo di rete / avvia il mirror. Nuovo tentativo tra 15 secondi...
echo  [senza rete usa la ISO offline completa]
ping -n 16 127.0.0.1 >nul
goto :CHECK_NET

:NET_OK
echo %DATE% %TIME% manifest ok >> %NLOG%
call X:\sources\oem\prep.cmd
type X:\Windows\Temp\prep.log
if not exist W:\ (
  set MSG=nessun disco di destinazione utilizzabile
  goto :FATAL
)

rem Partizione temporanea CWNET in coda a WIN11: fa da supporto locale per Setup e la rimuove
rem V36-PostBootFinalize. Se esiste gia' [tentativo interrotto] i file verificati vengono riusati.
set NET=
for %%D in (C D E F G H I J K L M N O P Q R S T U V Y Z) do (
  if not defined NET if exist "%%D:\CWNET.marker" set NET=%%D:
)
if defined NET goto :HAVE_NET
(
  echo select volume W
  echo shrink desired=8192 minimum=7168
  echo create partition primary
  echo format quick fs=ntfs label="CWNET"
  echo assign letter=N
) > X:\Windows\Temp\cwnet.txt
diskpart /s X:\Windows\Temp\cwnet.txt >> %NLOG% 2>&1
if not exist N:\ (
  type %NLOG%
  set MSG=creazione partizione temporanea CWNET fallita
  goto :FATAL
)
set NET=N:
echo cachywin-netinstall> N:\CWNET.marker

:HAVE_NET
echo %DATE% %TIME% staging=%NET% >> %NLOG%
rem /A-:R obbligatorio: da CD i file sono in sola lettura e l'unattend non potrebbe riscrivere
rem FirstLogon.ps1 in Windows\Setup\Scripts [AutoSetup non partirebbe].
rem /IS /IT ricopia sempre tutto: dopo uno spegnimento brusco una copia precedente puo' essere corrotta.
robocopy %MEDIA%\sources %NET%\sources /E /XF boot.wim /A-:R /IS /IT /R:2 /W:2 /NFL /NDL /NJH /NP
if errorlevel 8 (
  set MSG=copia dei file di Setup fallita
  goto :FATAL
)
set TRY=0
:FETCH
set /a TRY+=1
"%NG%" fetch --mirrors "%MIR%" --pub "%PUB%" --dest %NET%\sources
if not errorlevel 1 goto :RUN_SETUP
echo %DATE% %TIME% fetch fallito, giro %TRY% >> %NLOG%
if %TRY% LSS 10 (
  ping -n 16 127.0.0.1 >nul
  goto :FETCH
)
set MSG=download non riuscito: riavvia per riprendere da dove si e' interrotto
goto :FATAL

:RUN_SETUP
echo %DATE% %TIME% download verificato, avvio Setup >> %NLOG%
copy /y %NLOG% %NET%\netinstall.log >nul
start /wait %NET%\sources\setup.exe /unattend:X:\Windows\Temp\unattend.xml
exit /b 0

:FATAL
echo.
echo  ERRORE netinstall: !MSG!
echo  Log: %NLOG%. Prompt aperto per diagnosi; "exit" riavvia.
cmd /k
exit /b 1
