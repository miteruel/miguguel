@echo off
@rem Copyright: Antonio Alcazar Ruiz 2026
rem Atajo de distribuir.cmd, que es el comando unico para generar la distribucion (ver tools\distribuir.ps1).
rem Se conserva para quien lo tenga en la mano; pasa los mismos parametros.
call "%~dp0distribuir.cmd" %*
exit /b %errorlevel%
