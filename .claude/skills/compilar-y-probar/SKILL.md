---
name: compilar-y-probar
description: Compila MiGuguel (perfil completo y básico) y ejecuta los tests DUnitX sin tocar el MiGuguel.exe que el usuario tenga en marcha. Úsala antes de dar por terminado un cambio en código Delphi o antes de un commit.
---

# Compilar y probar MiGuguel

Criterio de aceptación: compila **sin avisos ni pistas** (W/H) en los dos perfiles y **todos los tests pasan**.

## Pasos

1. **No toques el servidor del usuario.** Si `MiGuguel.exe` de la carpeta del proyecto está en marcha, compila a otra carpeta (el scratchpad de la sesión). Nunca lo pares sin pedir permiso.
2. **Compilación** (desde PowerShell, siempre con la ruta completa: `cmd /c` no ve el directorio de PowerShell):
   ```powershell
   & 'E:\claudecode\googleme\MiGuguel\construir.cmd' '<scratchpad>\build-completo'
   & 'E:\claudecode\googleme\MiGuguel\construir.cmd' '<scratchpad>\build-basico' basico
   ```
   Busca en la salida líneas con `Warning`, `Hint` o `Error`. Cualquiera de ellas es un fallo. El perfil básico define `SIN_REVISION SIN_CALIDAD SIN_EQUIPO SIN_COORDINACION SIN_IA SIN_DOCUMENTACION SIN_GUGULLM SIN_API`: el código de esos grupos tiene que ir dentro de su `{$IFNDEF}`.
3. **Tests:**
   ```powershell
   & 'E:\claudecode\googleme\MiGuguel\probar.cmd'
   ```
   Devuelve 0 si compila y pasan todos. El aviso final de «Unexpected Memory Leak» con unas pocas UnicodeString es conocido y no hace fallar la ejecución.
4. **Comprobación completa antes de un commit** (pruebas, los dos perfiles sin avisos, BOM, cableado de rutas y la doc MCP generada):
   ```powershell
   powershell -NoProfile -ExecutionPolicy Bypass -File tools\comprobar-todo.ps1
   ```

## Fallos habituales

- `W1072` (comparación de enumerado con entero): convierte con `Integer(...)`.
- «Identificador no declarado» en una unit nueva: falta en `MiGuguel.dpr` (con su `in 'src\...'`) o en `MiGuguel.dproj`; en los tests, en `tests\MiGuguel.Tests.dpr`.
- Textos con `Ã­` en la interfaz: el `.pas` no tiene BOM. Pasa `tools\comprobar-bom.ps1`.
- Un test nuevo que no se ejecuta: falta `TDUnitX.RegisterTestFixture(...)` en `initialization`.

---

Copyright: Antonio Alcazar Ruiz 2026
