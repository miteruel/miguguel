---
name: anadir-clave-config
description: Añade una clave nueva a MiGuguel.ini en la tabla de claves (MiGuguel.Nucleo.ClavesIni), con su tipo, rango, valor por defecto, su validación, su documentación (manual) y su prueba. Úsala cuando una función nueva necesite un ajuste que el usuario pueda cambiar desde Estado.
---

# Añadir una clave de configuración

Desde que existe el editor de Estado, la fuente de verdad de las claves es la tabla `TClavesIni.Todas` de `src\Nucleo\MiGuguel.Nucleo.ClavesIni.pas`. El formulario de la tarjeta «Configuración de MiGuguel.ini» (`src\Web\MiGuguel.Web.Controladores.Estado.pas`) se genera desde esa tabla: una clave que está en la tabla aparece sola en la página, con su control, su ayuda y su validación.

Las claves que el código lee con `LIni.ReadString` / `LeerEntero` en `MiGuguel.Nucleo.Configuracion.pas` son las del arranque. Una clave nueva que el código lea tiene que estar en **las dos** cosas: la lectura en `Configuracion.pas` y la entrada en la tabla. Si no está en la tabla, el usuario no la puede cambiar desde Estado; si no está en `Configuracion.pas`, la tabla la escribe pero nadie la usa.

## Pasos

1. **Lectura en `Configuracion.pas`.** Dentro del `try` de `Cargar`:
   - Entero con rango: `FNombre := LeerEntero(LIni, 'Nombre', minimo, maximo, NombreDefecto);`. `LeerEntero` lanza `EConfiguracionInvalida` si sale del rango.
   - Booleano: `FNombre := LIni.ReadBool(Seccion, 'Nombre', False);`.
   - Texto: `FNombre := Trim(LIni.ReadString(Seccion, 'Nombre', ''));`, y la validación que haga falta con `EConfiguracionInvalida.Create('...')` en español.
   - Campo, propiedad y valor por defecto como en el resto de la unidad (`public const NombreDefecto`, `private FNombre`, `property Nombre read FNombre` con su `/// <summary>`).
   - El valor por defecto de `Configuracion.pas` y el de la tabla tienen que ser el mismo.
2. **Entrada en `TClavesIni.Todas`** (`MiGuguel.Nucleo.ClavesIni.pas`), en el grupo que corresponda (`Servidor`, `Indice`, `Semantica`, `Resumenes`, `Rafagas`, `Coordinacion`, `Tareas`, `Seguridad`, `Mcp`, `Comprobaciones`, `Diagnostico`). Usa la función adecuada:
   - `Entero(nombre, grupo, defecto, minimo, maximo, ayuda)`
   - `Booleano(nombre, grupo, defecto, ayuda)`
   - `Texto(nombre, grupo, defecto, opciones, ayuda)`: `opciones` vacío para texto libre; «a;b;c» para elegir.
   - `Secreto(nombre, grupo, ayuda)`: solo para tokens o claves; se muestra como contraseña y vacío significa «no cambiar».
   La ayuda va en una frase, en español y sin tecnicismos innecesarios.
3. **Validación especial.** Si la clave necesita una regla que `Valido` no cubre (como el formato de `ComprobacionNocturna`), añade la regla en `TClavesIni.Valido` con su motivo en español, y una prueba.
4. **No cambies el `.ini` del usuario.** `MiGuguel.ini` de la raíz no se edita para probar. El valor por defecto tiene que funcionar sin tocarlo.
5. **Documentación.** Añade la clave a la tabla de `docs\MANUAL_USUARIO.md`, sección «3. Configuración (`MiGuguel.ini`)» (clave, valor por defecto, descripción).
6. **Pruebas.**
   - `tests\MiGuguel.Tests.ClavesIni.pas`: la prueba `TodasLasClavesTienenValorPorDefectoValido` ya recorre la tabla; añade una prueba de rango o de opciones si la clave tiene una regla propia.
   - `tests\MiGuguel.Tests.Configuracion.pas` (fixture `TTestsConfiguracion`): lectura con valor por defecto cuando el `.ini` no tiene la clave, y valor fuera de rango con `EConfiguracionInvalida`. Usa `EscribirIni` para el fichero temporal.
7. **Verificación.** Usa la skill `compilar-y-probar`. Después, con el servidor reiniciado, comprueba en `/estado` que la clave aparece en su grupo.

## Reglas

- **Valor por defecto seguro.** Las claves que activan funciones costosas o que llaman a red (`SemanticaActiva`, `ResumenesActivos`, `EntidadesActivas`) van en `0` por defecto. No actives `SemanticaActiva` por defecto.
- **Idioma.** Nombre de la clave, mensajes y documentación en español, sin acentos en el nombre de la clave.
- **Rutas.** Si la clave es una ruta, resuélvela con `ResolverRuta` respecto a la carpeta del `.ini`.
- **Sin saltos de línea.** `Valido` ya los rechaza, porque romperían el `.ini`. No lo saltes en una regla nueva.
- **Documentación y prueba van en el mismo cambio** que la clave. Una clave sin documentar no se da por terminada.

---

Copyright: Antonio Alcazar Ruiz 2026
