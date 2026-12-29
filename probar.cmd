@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Compila y ejecuta los tests (DUnitX) con dcc64.
rem
rem Uso:   probar.cmd
rem Necesita sqlite3.dll en la raiz del proyecto. Si hay vec0.dll en la raiz, se copia junto al ejecutable
rem de tests: algunos tests de sqlite-vec fallan sin ella.
rem Variable opcional: BDS = carpeta de RAD Studio (por defecto, la instalacion habitual de Delphi 13).
rem Devuelve 0 si compila y todos los tests pasan, y distinto de 0 en otro caso.

setlocal
if not defined BDS set "BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%BDS%\bin\rsvars.bat" (
  echo No se encuentra RAD Studio en "%BDS%". Define la variable BDS con su carpeta.
  exit /b 1
)
call "%BDS%\bin\rsvars.bat"

cd /d "%~dp0tests"
rem Los tests compilan con MakerAI 4.1 en vendor\MakerAi-13: ver la seccion MakerAI del README.
if not exist "..\vendor\MakerAi-13\Source\Agents\uMakerAi.Agents.pas" (
  echo Falta MakerAI 4.1 en vendor\MakerAi-13: los tests lo necesitan. Ver la seccion MakerAI del README.
  exit /b 1
)
if not exist ..\dcu\tests\Win64\Debug mkdir ..\dcu\tests\Win64\Debug
if exist "%~dp0vec0.dll" if not exist vec0.dll copy "%~dp0vec0.dll" vec0.dll >nul

"%BDS%\bin\dcc64.exe" -B -Q -W -H -DDEBUG -NU..\dcu\tests\Win64\Debug -E. -I..\vendor\MakerAi-13\Source\Core ^
  -U..\src\Nucleo;..\src\Datos;..\src\Indexador;..\src\Parsers;..\src\Web;..\src\Busqueda;..\src\Semantica;..\src\Adaptadores;..\src\Estructuras;..\src\Aplicacion;..\vendor\MakerAi-13\Source\Agents;..\vendor\MakerAi-13\Source\Chat;..\vendor\MakerAi-13\Source\Core;..\vendor\MakerAi-13\Source\Design;..\vendor\MakerAi-13\Source\Embeddings;..\vendor\MakerAi-13\Source\MCPClient;..\vendor\MakerAi-13\Source\MCPServer;..\vendor\MakerAi-13\Source\Memory;..\vendor\MakerAi-13\Source\RAG;..\vendor\MakerAi-13\Source\Tools;..\vendor\MakerAi-13\Source\Utils ^
  MiGuguel.Tests.dpr
if errorlevel 1 (
  echo La compilacion de los tests ha fallado.
  exit /b 1
)

.\MiGuguel.Tests.exe
exit /b %ERRORLEVEL%
