# Blockly 13.5.1

Biblioteca de bloques de `/recetas`, servida en local. Licencia Apache 2.0 (`LICENSE`). Sale del paquete `blockly` 13.5.1 de npm,
sin cambios salvo la línea `sourceMappingURL` del final de `blockly_compressed.js`, que apuntaba a un archivo que no se incluye.

- `blockly_compressed.js`: el núcleo. No se incluyen los bloques ni los generadores de código: MiGuguel define los suyos.
- `msg/es.js` y `msg/en.js`: los textos de los menús.
- `media/`: iconos y cursores (sin sonidos).

Para actualizarla: `npm pack blockly@<versión>`, copiar esos mismos archivos y pasar `tools\probar-recetas.ps1`.
