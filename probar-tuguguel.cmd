@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Compila y ejecuta las pruebas de TuGuguel (nivel 1: planificación, cierre, copia y generación de archivos).
rem No usa base de datos, red ni MakerAI: solo TuGuguel y sus dependencias propias.
rem
rem Uso:   probar-tuguguel.cmd
rem Variable opcional: BDS = carpeta de RAD Studio (por defecto, la instalacion habitual de Delphi 13).
rem Devuelve 0 si compila y todos los tests pasan, y distinto de 0 en otro caso.

setlocal
if not defined BDS set "BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%BDS%\bin\rsvars.bat" (
  echo No se encuentra RAD Studio en "%BDS%". Define la variable BDS con su carpeta.
  exit /b 1
)
call "%BDS%\bin\rsvars.bat"

cd /d "%~dp0tests\tuguguel"
if not exist ..\..\dcu\tuguguel-tests mkdir ..\..\dcu\tuguguel-tests

"%BDS%\bin\dcc64.exe" -B -Q -W -H -DDEBUG -NU..\..\dcu\tuguguel-tests -E. ^
  -U..\..\src\Nucleo ^
  MiGuguel.TuGuguel.Tests.dpr
if errorlevel 1 (
  echo La compilacion de las pruebas de TuGuguel ha fallado.
  exit /b 1
)

.\MiGuguel.TuGuguel.Tests.exe
exit /b %ERRORLEVEL%
