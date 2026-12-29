@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Compila la orden de consola (mg.exe). No necesita MakerAI ni sqlite3.dll.
rem
rem Uso:   consola\construir.cmd [carpeta de salida]   (por defecto, consola\)
rem Variable opcional: BDS = carpeta de RAD Studio (por defecto, la instalacion habitual de Delphi 13).

setlocal
if not defined BDS set "BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%BDS%\bin\rsvars.bat" (
  echo No se encuentra RAD Studio en "%BDS%". Define la variable BDS con su carpeta.
  exit /b 1
)
set "SALIDA=%~f1"
if "%~1"=="" set "SALIDA=%~dp0."
if not exist "%SALIDA%" mkdir "%SALIDA%"
call "%BDS%\bin\rsvars.bat"
cd /d "%~dp0"
if not exist ..\dcu\consola mkdir ..\dcu\consola
"%BDS%\bin\dcc64.exe" -B -Q -W -H -$O+ -NU..\dcu\consola -E"%SALIDA%" mg.dpr
exit /b %ERRORLEVEL%
