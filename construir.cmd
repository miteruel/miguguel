@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Compila MiGuguel.exe con dcc64 (Delphi 13, Win64, depuracion).
rem
rem Uso:   construir.cmd [carpeta_de_salida] [perfil]
rem   Sin argumento, deja MiGuguel.exe en esta carpeta. Si ya hay un MiGuguel.exe en marcha, no se puede
rem   sobrescribir: pasa otra carpeta (por ejemplo, construir.cmd salida) para compilar sin tocarlo.
rem   Perfil: vacio = completo (todos los grupos). basico (alias: minimo) = sin ningun grupo (simbolos SIN_REVISION,
rem   SIN_CALIDAD, SIN_EQUIPO, SIN_COORDINACION, SIN_IA, SIN_DOCUMENTACION y SIN_GUGULLM, SIN_PASTREE, SIN_ATLAS) y sin API JSON (SIN_API), para un
rem   binario mas pequeno. Cada perfil usa sus .dcu.
rem Variable opcional: BDS = carpeta de RAD Studio (por defecto, la instalacion habitual de Delphi 13).
rem Devuelve 0 si compila y 1 si no.

setlocal
if not defined BDS set "BDS=C:\Program Files (x86)\Embarcadero\Studio\37.0"
if not exist "%BDS%\bin\rsvars.bat" (
  echo No se encuentra RAD Studio en "%BDS%". Define la variable BDS con su carpeta.
  exit /b 1
)
call "%BDS%\bin\rsvars.bat"

cd /d "%~dp0"
set "SALIDA=%~1"
if "%SALIDA%"=="" set "SALIDA=."
set "PERFIL=%~2"
set "DEFINES=-DDEBUG"
set "DCU=dcu\Win64\Debug"
rem MakerAI 4.1 incluye uMakerAi.Version.inc (en Source\Core) desde unidades de otras carpetas: hace falta -I.
set "INCLUIR=-Ivendor\MakerAi-13\Source\Core"
rem MakerAI (driver de LM Studio) solo en el perfil completo: su código de terceros va con sus rutas.
set "VENDOR=;vendor\MakerAi-13\Source\Agents;vendor\MakerAi-13\Source\Chat;vendor\MakerAi-13\Source\Core;vendor\MakerAi-13\Source\Design;vendor\MakerAi-13\Source\Embeddings;vendor\MakerAi-13\Source\MCPClient;vendor\MakerAi-13\Source\MCPServer;vendor\MakerAi-13\Source\Memory;vendor\MakerAi-13\Source\RAG;vendor\MakerAi-13\Source\Tools;vendor\MakerAi-13\Source\Utils"
rem minimo es un alias de basico.
if /i "%PERFIL%"=="minimo" set "PERFIL=basico"
if /i "%PERFIL%"=="basico" (
  set "DEFINES=-DDEBUG -DSIN_REVISION -DSIN_CALIDAD -DSIN_EQUIPO -DSIN_COORDINACION -DSIN_IA -DSIN_DOCUMENTACION -DSIN_GUGULLM -DSIN_PASTREE -DSIN_ATLAS -DSIN_API -DSIN_MAKERAI"
  set "DCU=dcu\Win64\Debug-basico"
  rem (no uses %DEFINES% dentro del bloque: se expande al leerlo y descarta lo anterior)
  set "VENDOR="
  set "INCLUIR="
) else if not "%PERFIL%"=="" (
  echo Perfil desconocido "%PERFIL%". Usa basico o no pases perfil.
  exit /b 1
)
rem El perfil completo necesita MakerAI 4.1 en vendor\MakerAi-13: ver la seccion MakerAI del README.
if defined VENDOR if not exist "vendor\MakerAi-13\Source\Agents\uMakerAi.Agents.pas" (
  echo Falta MakerAI 4.1 en vendor\MakerAi-13: el perfil completo lo necesita. Ver la seccion MakerAI del README.
  echo Para compilar sin MakerAI: construir.cmd ^<carpeta^> basico
  exit /b 1
)
if not exist "%DCU%" mkdir "%DCU%"
if not exist "%SALIDA%" mkdir "%SALIDA%"

"%BDS%\bin\dcc64.exe" -B -Q -W -H -GD %DEFINES% -NU%DCU% -E"%SALIDA%" %INCLUIR% ^
  -Usrc\Nucleo;src\Datos;src\Web;src\Indexador;src\Parsers;src\Busqueda;src\Semantica;src\Adaptadores;src\Estructuras;src\Aplicacion%VENDOR% MiGuguel.dpr
if errorlevel 1 (
  echo La compilacion ha fallado.
  exit /b 1
)
echo Compilado en "%SALIDA%".
exit /b 0
