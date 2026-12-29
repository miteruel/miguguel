# 2. Un recorrido de diez minutos

*De «acabo de descargarlo» a «ya he encontrado algo» sin leer el manual.*

![Un recorrido de diez minutos](imagenes/cap02.svg)

En este capítulo vas a hacer cuatro cosas: arrancar MiGuguel, indexar una carpeta, buscar en ella y abrir un archivo. Para que veas lo mismo que yo, usaremos el proyecto de demostración **Tienda** (la carpeta `docs\libro\demo\Tienda`, donde los archivos llevan el sufijo `.demo`; el script `tools\generar-material-libro.ps1` los copia sin él). Si prefieres usar tu propio código, es exactamente igual.

## Antes de empezar

Necesitas:

- **Windows 10 u 11, de 64 bits.**
- Una **`sqlite3.dll` con FTS5**, versión 3.34 o superior, junto a `MiGuguel.exe`. La probada es la 3.54.1; la descargas de la web de SQLite (el zip `sqlite-dll-win-x64`). Si la DLL no sirve, MiGuguel te lo dice al arrancar («falta FTS5»): cambia la DLL y vuelve a arrancar.
- *Opcional*, para la búsqueda por significado: **Ollama** con el modelo `nomic-embed-text`. De momento, ignóralo: llegaremos en el capítulo 6.

> **Sin:** ¿Eso es todo? ¿No hay instalador de seis pasos con tres reinicios?
>
> **Con:** Hay una carpeta. La copias donde quieras.

## Minutos 1 a 3: arrancar

1. **Copia la carpeta de MiGuguel** donde quieras. Debe contener `MiGuguel.exe`, `MiGuguel.ini`, `sqlite3.dll` y las carpetas `plantillas` y `estaticos`.
2. **Haz doble clic en `MiGuguel.exe`.**
3. Aparece un icono en la bandeja del sistema, junto al reloj: **una lupa sonriente**. Si no lo ves, está en la flecha de «Mostrar iconos ocultos».
4. **Doble clic en el icono**, o clic derecho y *Abrir panel*. Se abre `http://127.0.0.1:8080` en tu navegador.

Esa dirección es tu propio ordenador (`127.0.0.1`): lo que ves no sale de él. Para pararlo, clic derecho en el icono y *Salir*.

Si prefieres la consola, pon `Bandeja=0` en `MiGuguel.ini`: en lugar del icono verás el mensaje `MiGuguel escuchando en http://127.0.0.1:8080` y se detiene pulsando Intro.

## Minutos 3 a 6: indexar

Indexar es **leer los archivos de una carpeta y guardar su contenido en el índice**. Cada carpeta que indexas es un **trabajo**.

1. En el panel, **Trabajos → Nuevo trabajo**.
2. Rellena el formulario:
   - **Nombre:** cómo lo verás en la lista. Aquí, `tienda`.
   - **Carpeta raíz:** la carpeta del código. Debe existir.
   - **Extensiones:** separadas por comas. Aquí `pas,dpr,dfm`. (Por defecto, solo `pas`.)
   - **Exclusiones:** nombres de carpetas o archivos que no quieres indexar (por ejemplo `__history` o `.git`). Si no sabes qué poner, déjalo.
   - **Tamaño máximo por archivo,** en MB.
   - **Generar embeddings tras indexar:** *desmárcala por ahora*. Es la búsqueda por significado, y hace el indexado bastante más lento.
3. **Guardar.** El trabajo aparece como **Inactivo**.
4. **Indexar.** La barra avanza cada segundo.

![Lista de trabajos](generado/paginas/trabajos.png)

Tienda tiene 13 archivos y tarda lo que tardas en parpadear. Un proyecto grande, como el de Sin y Con, tarda minutos, y la primera vez es la más lenta: **las siguientes solo leen lo que cambió.**

Mientras avanza, el trabajo pasa por estados. Los que debes conocer:

| Estado | Significa |
|---|---|
| **Inactivo** | Creado, sin indexar todavía. |
| **Ejecutando** | Leyendo archivos. |
| **Terminado** | Indexado completo. |
| **Pausado** | Detenido, por ti o porque un modelo falló (lo veremos). **Reanudar** sigue por donde iba. |
| **Interrumpido** | Estaba activo cuando el servidor se cerró sin control (un corte de luz, un cierre forzado). **Reindexar** y continúa. |
| **Error** | Algo falló; la columna «Último error» dice qué. |

Las carpetas no pueden solaparse: si una raíz está dentro de otra ya indexada, MiGuguel lo rechaza. (Si no, buscarías una cosa y te saldría dos veces.)

## Minutos 6 a 9: buscar

Abre **Buscar** en el menú, o escribe directamente en la portada. La búsqueda aparece mientras escribes.

Escribe `Redondear`. Esto es lo que devuelve (es la salida real de la herramienta equivalente, que veremos en el capítulo 4):

```
4 archivos con coincidencias:
C:\Tienda\src\Redondeo.pas
  6: function Redondear(AValor: Double; ADecimales: Integer): Double;   (en Redondear)
  13: function Redondear(AValor: Double; ADecimales: Integer): Double;   (en Redondear)
C:\Tienda\src\Pedidos.pas
  3: // Un pedido y sus líneas. Tiene varios defectos de adrede: una rutina con mucha sangría, una llamada a Redondear con un
  98: Result := Redondear(Result);   (en TPedido.Total)
C:\Tienda\src\Producto.pas
  54: Result := Redondear(FPrecio * 1.21, 2);   (en TProducto.PrecioConIva)
  65: Result := Redondear(FPeso * 2.5, 2);   (en TProductoFisico.GastosDeEnvio)
C:\Tienda\src\Descuentos.pas
  36: Result := Redondear(AProducto.PrecioConIva * AUnidades * (100 - PorcentajeDescuento(AUnidades)) / 100, 2);   (en ImporteConDescuento)
```

Fíjate en el detalle de la derecha: **«(en TPedido.Total)»**. MiGuguel no solo te dice la línea, te dice *qué rutina la contiene*. Ese pequeño añadido ahorra abrir el archivo en la mitad de las ocasiones.

![Resultado de buscar Redondear](generado/paginas/buscar.png)

### Las pestañas

Arriba del resultado hay pestañas. Las tres primeras:

- **Contenido:** archivos que contienen tus palabras, con las líneas marcadas.
- **Archivos:** archivos cuyo *nombre* coincide.
- **Carpetas:** carpetas cuyo nombre coincide.

Más a la derecha hay otras. **Usos** enseña dónde se usa un identificador (es la versión web de `find_usages`, capítulo 5) y **Por ejemplo** busca código parecido a un trozo que pegues. Y **Semántica**, **Híbrida** y **Preguntar** son la búsqueda por significado: ignóralas hasta el capítulo 6.

### Cinco trucos de la sintaxis

| Escribes | Significa |
|---|---|
| `cliente vip` | Las dos palabras **en la misma línea**. |
| `"inherited Create"` | La frase exacta. |
| `-test` | Excluye los archivos que contienen `test`. |
| `clien*` | Empieza por `clien`. |
| `sym:Guardar` | Archivos que *definen* el símbolo `Guardar`. |

Hay muchos más filtros (`ext:`, `carpeta:`, `raiz:`, `tipo:`...) y el capítulo 4 los cuenta todos. Con estos cinco ya sales adelante.

## Minuto 9 a 10: abrir un archivo

Pulsa el nombre de un archivo en los resultados. MiGuguel lo abre en su propio visor, con la línea encontrada resaltada. Sin mover el ratón, ya sabes *dónde está* y *qué hay alrededor*.

Si quieres abrirlo en tu editor, hay un botón **Abrir en el Explorador** que lo selecciona en Windows. Y **Buscar aquí** repite la búsqueda dentro de la carpeta de ese resultado.

> **Sin:** Vale, funciona. Pero yo con `Ctrl+Shift+F` en el IDE hago lo mismo.
>
> **Con:** ¿Y cuántos archivos tiene tu IDE abiertos ahora mismo?
>
> **Sin:** Esto... eso depende.
>
> **Con:** Lo mío no depende. Y además lo puede preguntar mi IA. La tuya, no.

## Si algo no sale

Tres cosas que pasan al principio:

| Te pasa | Casi seguro |
|---|---|
| «No hay resultados» de un archivo que sí existe | Su extensión no está entre las extensiones del trabajo, está en las exclusiones, o pesa más que el tamaño máximo. |
| El trabajo se queda en **Error** | Mira «Último error». Un caso típico: la carpeta dejó de estar accesible a mitad del indexado (una unidad de red o un USB que se desconecta). |
| El panel no abre | ¿Está `MiGuguel.exe` en marcha? Mira el icono de la bandeja; y que el puerto 8080 no lo use otra cosa (`Puerto` en el `.ini`). |

## Lo que has hecho

En diez minutos has recorrido todo el ciclo: **arrancar → indexar → buscar → abrir**. Lo demás del libro son variaciones sobre esas cuatro palabras: indexar mejor, buscar mejor, preguntar mejor, cambiar con más seguridad.

## ¿Y ahora qué activo?

De fábrica, MiGuguel busca por palabras y no llama a ninguna IA. Todo lo demás (la búsqueda por significado, conectar un agente, registrar lo que hace) está apagado hasta que tú lo digas. En lugar de leerte la lista de claves del `.ini`, abre **Herramientas → Asistente de configuración** (`/asistente`): son seis pasos que explican qué hace cada cosa y por qué conviene o no, y no escribe nada hasta que lo confirmas en el último. El capítulo 21 lo recorre con calma.

No hace falta que lo hagas hoy. Lo que ya tienes funciona solo.

En el siguiente capítulo miramos dentro: *qué se guarda* cuando indexas y por qué importa. No es obligatorio, pero te ahorra sustos.
