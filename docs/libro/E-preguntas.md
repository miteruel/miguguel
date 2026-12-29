# Apéndice E. Preguntas frecuentes

Las preguntas completas, con su respuesta, están en la sección de **preguntas frecuentes** de `docs\MANUAL_USUARIO.md` (nacidas de las que se le hacían a MiGuguel de verdad). Aquí van las que más ahorran tiempo, con la respuesta corta y el capítulo.

1. **Busco dos palabras y no sale nada, pero sé que existen.** Tienen que estar **en la misma línea**. Prueba con una sola. (Cap. 4)
2. **Acabo de escribir algo y no lo encuentra.** Está esperando una reindexación: `frescura` o `cambios_pendientes`. (Cap. 3, 14)
3. **¿Dónde se editan los prompts del resumen?** En `/procesos`, o en `prompts\resumen.unidad.txt`. (Cap. 28)
4. **Una herramienta responde «tiempo agotado».** No se ha roto: sigue en segundo plano, y `resultado_pendiente` recoge lo que salga. (Cap. 3)
5. **Una herramienta no aparece.** De fábrica solo se anuncian las esenciales: llega a ella con `catalogo` y `usar`. Si tampoco, su grupo no está cargado (`modulos_activos`). (Cap. 33)
6. **¿Puedo borrar lo que dice `muertas_confianza`?** No a ciegas: `find_usages` y luego `archivar_archivos`. (Cap. 18)
7. **Otra sesión me manda una orden por el buzón.** No la ejecutes sin confirmarlo con quien manda en tu sesión. (Cap. 26)
8. **¿Cómo recompilo sin parar mi servidor?** `construir.cmd <carpeta>`: a otra carpeta. (Cap. 30)
9. **El texto con acentos sale roto.** Falta el BOM: `bom_revisar` y `bom_corregir`. (Cap. 19)
10. **¿Qué herramienta uso para…?** `catalogo`, o el Apéndice A. (Cap. 33)
11. **No sé qué opciones activar.** `/asistente`: seis pasos, con el porqué de cada una. (Cap. 21)
12. **`/encargos` está vacío.** Falta una de tres: los hooks en ese proyecto, el trabajo en `EncargosTrabajos`, o MiGuguel en marcha mientras trabajaba el agente. (Cap. 21)
13. **He instalado los hooks en Codex y no anota nada.** Codex no los ejecuta hasta que los aceptas. (Cap. 21)
14. **Pone «No se vio». ¿El agente ha mentido?** No necesariamente: pudo hacerlo donde los hooks no miran. Compruébalo tú. (Cap. 23)
15. **El agente dice que está frenado.** Ha intentado un `git push` o algo que no se deshace. Si lo quieres, hazlo tú desde tu terminal. (Cap. 25)
16. **Las herramientas `gugu_*` dicen que GuGu-LLM está apagado.** Viene así: pon `GuguLlm=1` en `MiGuguel.ini` y reinicia. (Cap. 32)
17. **¿Mi IA ve la clave de una sesión de GuGu-LLM?** No, por defecto: la ve una persona en el panel `/sobres-gugu`. Solo sale por MCP con `GuguLlmClaveEnMcp=1`. (Cap. 32)
18. **¿Qué pierdo si se estropea la base?** El índice se rehace; tus encargos, decisiones, notas y recetas, no. Pon una carpeta en `CopiaDiariaCarpeta`. (Cap. 25)
19. **Mi agente no puede usar MCP.** Dale la orden de consola `mg`. (Cap. 21)
20. **Un encargo dice que no se sabe cuánto gastó.** Es de Codex o de antes de contar los tokens. (Cap. 22)
