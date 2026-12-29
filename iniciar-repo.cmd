@echo off
cd /d "%~dp0"
git init -q
git add -A
git commit -q -m "Version inicial publicada desde MiGuguel"
echo Repositorio creado en %cd%
