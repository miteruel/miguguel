---
name: anadir-migracion
description: Hace un cambio de esquema en la base SQLite de MiGuguel como versión nueva (sentencias, bloque de migración, subida de VersionEsquemaActual y test de migración). Úsala cada vez que haya que añadir una tabla, columna, índice, trigger o restricción.
---

# Añadir una migración de esquema

Cada cambio de esquema es una versión nueva. Nunca se edita una versión ya publicada: un usuario con la base en esa versión no la volvería a aplicar.

## Pasos

1. **Mira la versión actual.** Busca `VersionEsquemaActual` en `src\Datos\MiGuguel.Datos.Esquema.pas` (ahora vale 34). La versión nueva es esa más uno.
2. **Sentencias.** En `src\Datos\MiGuguel.Datos.Esquema.pas`:
   - Declara `function SentenciasEsquemaVn: TArray<string>;` en la parte `interface`, con un comentario `/// <summary>` que diga qué cambia.
   - Implementa la función en la parte `implementation`. Cada elemento del array es una sentencia SQL completa.
   - Sube `VersionEsquemaActual` al número nuevo.
3. **Bloque de migración.** En `src\Datos\MiGuguel.Datos.Migraciones.pas`, dentro del procedimiento que aplica las versiones, añade al final:
   ```pascal
   if LVersion < n then
     for LSentencia in SentenciasEsquemaVn do
       AConexion.ExecSQL(LSentencia);
   ```
   Sigue el mismo formato que los bloques anteriores.
4. **Test de migración.** Añade un test DUnitX en `tests\` (busca un ejemplo con `Grep "MigracionDesde"`; `MiGuguel.Tests.Cierre.pas` tiene `MigracionDesdeV1AnadeLasColumnasDeEmbeddings`). El test crea una base en la versión anterior, aplica `TMigraciones.Aplicar` y comprueba la tabla, columna o índice nuevo. Usa una base SQLite temporal. Si el fixture es nuevo, regístralo con `TDUnitX.RegisterTestFixture` y en `tests\MiGuguel.Tests.dpr`.
5. **Copia diaria.** Una tabla nueva va en `TCopiaDeDatos.Copiadas` (lo que no se rehace reindexando) o en `Excluidas` (`src\Datos\MiGuguel.Datos.CopiaDatos.pas`). Si falta, falla `CadaTablaDelEsquemaSeCopiaOSeExcluyeAProposito`.
6. **Verificación.** Usa la skill `compilar-y-probar`. La compilación tiene que estar limpia en los dos perfiles.

## Reglas de SQLite que hay que respetar

- **CHECK no cambiable con ALTER.** La columna `trabajos.estado` tiene un CHECK con los estados permitidos, y SQLite no permite cambiarlo con ALTER. Por eso el estado de embeddings es la columna `fase`, no un estado nuevo. Si necesitas otro valor en un CHECK existente, hay que reconstruir la tabla.
- **Cambiar una clave primaria = reconstruir la tabla.** Crea la tabla nueva con el esquema deseado, copia los datos, borra la antigua y renómbrala. Mira la v4 de `embeddings` como ejemplo.
- **Triggers FTS.** `trg_archivos_borrado` y `trg_carpetas_borrado` limpian `lineas_fts` y `nombres_fts`, que no admiten claves foráneas. No los quites ni los cambies sin reponer esa limpieza.
- **Tablas `vec_*` sin triggers.** Si la migración añade borrados que afecten a vectores, hay que mantener las tablas `vec_*` con `TVectoresVec`.
## Qué no hacer

- No edites `SentenciasEsquemaVn` de una versión ya publicada (la que está por debajo de `VersionEsquemaActual`).
- No dejes `VersionEsquemaActual` sin subir cuando añades un bloque: la base de un usuario quedaría sin aplicarlo.

---

Copyright: Antonio Alcazar Ruiz 2026
