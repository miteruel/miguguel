---
name: publicar-paquete
description: Genera la distribución de MiGuguel (zip portable, instalador si hay Inno Setup, paquete\ y la copia de descargas\) con distribuir.cmd, que compila en release, monta el paquete sin la configuración personal y lo prueba arrancado. Úsala cuando haya que entregar o instalar una versión en otra máquina.
---

# Publicar el paquete

El paquete es lo que se instala en las parejas (por ejemplo `equipo2`). Una pareja que no instala el paquete nuevo sigue con el código viejo, aunque este ordenador esté al día.

## Cuándo

- Después de cualquier cambio de código que una pareja vaya a usar (tareas, Docker, descargas, parser).
- Antes de pedirle a una pareja que actualice.
- No hace falta para cambios solo de documentación o de pruebas.

## Pasos

1. **Documentación MCP.** Si cambió alguna descripción de herramienta, `powershell -NoProfile -ExecutionPolicy Bypass -File tools\generar-herramientas-mcp.ps1` antes, para que el commit la incluya.
2. **Distribución.** `distribuir.cmd -Comprobar` (llámalo con su ruta completa desde PowerShell). Con `-Comprobar` pasa antes `tools\comprobar-todo.ps1` y no distribuye si falla; sin él tarda unos 3 minutos. Compila en release en `dist\compilado\`, sin tocar el `MiGuguel.exe` en marcha.
3. **Resultado.** Debe acabar en «DISTRIBUCIÓN x.y.z LISTA» y salir con 0. La prueba de arranque (todas las páginas del paquete, en un puerto libre) tiene que dar «con fallo: 0». Si avisa de que falta Inno Setup 6, el instalador `.exe` se omite y el zip sigue siendo válido (`winget install JRSoftware.InnoSetup` para tenerlo; eso lo decide el usuario).
4. **Entrega.** `salida-instalador\MiGuguel-<versión>.zip` (y el instalador, si salió) con su `.sha256.txt`. El panel ofrece el zip en `/descargas/paquete`.

Sin RAD Studio a mano: `distribuir.cmd -SinCompilar` empaqueta el `MiGuguel.exe` de la raíz (de depuración) y avisa si el código es más nuevo.

## Qué contiene

`paquete\`: `MiGuguel.exe` (release), `MiguguelPuente.exe` y `mg.exe`, comprimidos con UPX si está `upx.exe` (en el PATH o en `salida-instalador\`; el `.map` queda aparte, en `salida-instalador\`), `MiGuguel.ini.ejemplo` (también como `MiGuguel.ini`), `sqlite3.dll`, `vec0.dll` si existe y lo que diga `tools\paquete.lista` (`estaticos\`, `plantillas\`, `docs\` sin vídeos, la revista ni `docs\libro\salida\`, `README.md`, `instalar.ps1` y `desinstalar.ps1`). No incluye `datos\` ni tu `MiGuguel.ini`.

## Reglas

- **El paquete no tiene tu configuración.** No hay que tocar `MiGuguel.ini` para empaquetar.
- **Una pareja necesita el paquete nuevo y reiniciar.** Hay que decírselo al usuario; no se actualiza sola.
- **Versión.** Sale de `VersionAplicacion`. `-Version x.y.z` la cambia (avisa si no coincide). Si el paquete va a una entrega, deja constancia en el commit.
- **Los ZIP no van a git.** `descargas\`, `dist\`, `paquete\` y `salida-instalador\` son generados.
- `empaquetar.cmd`, `empaquetar.ps1` y `tools\crear-paquete.ps1` son atajos de `distribuir.cmd`.

---

Copyright: Antonio Alcazar Ruiz 2026
