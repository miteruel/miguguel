@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Genera la distribucion completa de MiGuguel con un solo comando (ver tools\distribuir.ps1).
rem
rem Uso:   distribuir.cmd [-Version x.y.z] [-Comprobar] [-SinCompilar] [-SinPrueba] [-SinInstalador] [-ExigirInstalador]
rem                       [-MakerAI <carpeta Source de MakerAI>]
rem   Compila en release (dist\compilado\, sin tocar el MiGuguel.exe en marcha), monta paquete\ con la configuracion
rem   de ejemplo (nunca tu MiGuguel.ini ni datos\), arranca el paquete en un puerto libre y prueba cada pagina, y deja en
rem   salida-instalador\ MiGuguel-<version>.zip, MiGuguel-instalador-<version>.exe (si esta Inno Setup 6) y sus SHA-256.
rem   El zip se copia tambien a descargas\ para /descargas/paquete.
rem Devuelve 0 si todo sale bien y 1 si falla algo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\distribuir.ps1" %*
exit /b %errorlevel%
