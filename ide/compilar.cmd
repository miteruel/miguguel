@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Compila la extension de Delphi (MiGuguelIDE370.bpl) para el IDE de 32 y de 64 bits. No la instala.
rem
rem Uso:   ide\compilar.cmd [carpeta_de_salida]
rem   Sin argumento, la deja en ide\salida\Win32 y ide\salida\Win64. Con Delphi abierto y la extension instalada no se
rem   puede sobrescribir: quitala antes o pasa otra carpeta.
rem Variable opcional: BDS = carpeta de RAD Studio (por defecto, la instalacion habitual de Delphi 13).
rem Devuelve 0 si compilan las dos y 1 si no.
setlocal
if not defined BDS set "BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%BDS%\bin\rsvars.bat" (
  echo No se encuentra RAD Studio en "%BDS%". Define la variable BDS con su carpeta.
  exit /b 1
)
call "%BDS%\bin\rsvars.bat"
set "SALIDA=%~f1"
if "%~1"=="" set "SALIDA=%~dp0salida"
cd /d "%~dp0"
call :una 32 Win32 || exit /b 1
call :una 64 Win64 || exit /b 1
echo Compilada en "%SALIDA%". Para instalarla: Component, Install Packages, Add.
exit /b 0

:una
if not exist "%SALIDA%\%2\dcu" mkdir "%SALIDA%\%2\dcu"
"%BDS%\bin\dcc%1.exe" -B -Q -W -H -NSSystem;System.Win;Winapi;Vcl -U"%BDS%\lib\%2\release" -NU"%SALIDA%\%2\dcu" -LE"%SALIDA%\%2" -LN"%SALIDA%\%2" MiGuguelIDE.dpk
if errorlevel 1 (
  echo La compilacion para %2 ha fallado.
  exit /b 1
)
exit /b 0
