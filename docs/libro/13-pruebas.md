# 13. Pruebas: la red de seguridad

*Qué parte de tu código tiene a alguien mirando cuando lo cambias, y cómo averiguarlo sin ejecutar nada.*

![Pruebas: la red de seguridad](imagenes/cap13.svg)

En el capítulo anterior, `riesgo_cambio` dijo una frase que merece capítulo propio: *«ningún archivo de tests la usa: los cambios no tienen red de seguridad»*. Una red de seguridad es lo que hace que cambiar código deje de dar miedo. Y como toda red, **hay que comprobar que está tendida antes de saltar**.

> **Sin:** Mi código tiene tests.
>
> **Con:** ¿De todo?
>
> **Sin:** De lo importante.
>
> **Con:** ¿Y cuál es lo importante?
>
> **Sin:** ...Lo que tiene tests.

## Teoría exprés: qué es (y qué no es) la cobertura

Un **test** es un programa pequeño que llama a tu código con unos datos y comprueba que el resultado es el esperado. Si mañana alguien cambia el código y rompe ese resultado, el test falla, y te enteras **al momento**, no un martes en producción.

Sobre los tests hay una medida famosa: la **cobertura** (*coverage*), el porcentaje de tu código que los tests ejercitan. Pero hay dos clases de cobertura, y conviene no confundirlas:

- **De líneas:** cuántas líneas se ejecutan mientras corren los tests. Es la «de verdad», y se mide **ejecutando** los tests con una herramienta aparte.
- **De llamadas:** cuántas rutinas son *nombradas* desde algún test. Es una **aproximación** que se calcula **leyendo el código, sin ejecutar nada**: si ningún test escribe `Redondear(...)`, esa rutina no está cubierta.

MiGuguel mide la **segunda**. Es mucho más barata, siempre disponible y, aunque no es exacta, **detecta lo más importante: lo que nadie prueba**. Eso sí, tenla presente: una rutina *nombrada* en un test **no está necesariamente bien probada**, y una cobertura del 100 % con tests que no comprueban nada **no protege a nadie**.

> **Con:** Una cobertura del 90 % te dice qué fracción del código *toca* algún test. No te dice si los tests sirven.
>
> **Sin:** ¿Y entonces cómo sé si sirven?
>
> **Con:** Haces fallar el código a propósito y compruebas que el test se queja. Es lo único que lo demuestra.

(Guarda esa idea, que vuelve más abajo con un caso real.)

## `sin_prueba`: lo que nadie prueba

**El problema.** Vas a tocar una unidad y quieres saber si algún test la menciona, sin abrir la carpeta de tests y buscar a mano.

**La herramienta.** `sin_prueba` lista las **unidades con rutinas o clases que ningún test nombra**, con cuántos símbolos tiene cada una.

```
Unidades sin ningún test que nombre sus rutinas (una pista, no un veredicto):
- C:\Tienda\src\Datos.pas · 4 símbolos
- C:\Tienda\src\Descuentos.pas · 4 símbolos
- C:\Tienda\src\FormaPedido.pas · 3 símbolos
- C:\Tienda\legado\Formato.pas · 2 símbolos
- C:\Tienda\src\Formato.pas · 2 símbolos
- C:\Tienda\src\Muerto.pas · 2 símbolos
- C:\Tienda\src\Redondeo.pas · 2 símbolos
- C:\Tienda\src\Clientes.pas · 1 símbolos
```

De los once archivos `.pas` de la tienda, **ocho no tienen ningún test que los nombre**. Y mira cuáles: `Redondeo` y `Descuentos`, justo las que **más calculan**. Los únicos tests de la tienda prueban `Pedidos`.

**Cuándo sí.** Para decidir **dónde escribir tests primero**: cruza esta lista con `acoplamiento` (capítulo 9) y empieza por las unidades que **más se usan y menos se prueban**. `Redondeo` es el candidato perfecto: la usan cuatro archivos y nadie la prueba.

**Cuándo no.** La cabecera lo dice: *«una pista, no un veredicto»*. Una unidad puede estar probada **indirectamente** (a través de otra) o por pruebas de otro tipo (manuales, de integración). Que no salga nombrada no significa que esté a la intemperie, solo que **no hay ninguna prueba unitaria que la mencione**.

## `cobertura_tests`: ¿qué fracción del código?

**El problema.** Quieres un número, y su tendencia.

**La herramienta.** `cobertura_tests` dice **qué parte de las rutinas tiene alguna llamada desde los tests**, por cada indexación guardada. Es la cobertura de llamadas de la que hablábamos.

```
Rutinas llamadas desde algún test, por indexación (aproximación de cobertura):
- 2026-01-01 00:00: 16 de 46 (35%)
Es una aproximación: cuenta llamadas desde archivos de tests, no líneas ejecutadas.
```

**Un 35 %**: 16 de 46 rutinas. En un proyecto vivo, la gracia está en la **serie**: una línea por indexación, así que ves si el porcentaje **sube o baja** con el tiempo. Una cobertura que cae a cada commit es una señal de alarma, aunque el número absoluto sea decente.

## `pruebas_de_unidad`: qué tests tocan esta unidad

**El problema.** Vas a modificar `Pedidos` y quieres saber **qué pruebas ejecutar** (o leer) antes y después.

**La herramienta.** `pruebas_de_unidad` lista las **pruebas del índice que usan una unidad**.

```
Pruebas que usan «Pedidos»:
- C:\Tienda\tests\PruebasPedidos.pas
MiGuguel no guarda el resultado de las pruebas: para saber si pasan, ejecuta probar.cmd.
Unidades que la usan en total: 4
```

Y la segunda frase es una **advertencia de diseño importante**: *«MiGuguel no guarda el resultado de las pruebas»*. Sabe **qué pruebas hay** y **qué código nombran**, pero **no sabe si pasan**. Eso lo dice tu suite al ejecutarse. Es una frontera deliberada: MiGuguel *lee* tu código; no lo *ejecuta* (salvo que tú se lo pidas, como verás al final).

Su hermana **`pruebas_de`** va un paso más allá y es la que un agente debería llamar después de editar: dada una unidad o una rutina, dice qué pruebas la cubren y **cómo ejecutar solo esas**, en lugar de la suite entera.

## `esqueleto_tests`: no empieces con la hoja en blanco

**El problema.** Has descubierto que `Descuentos` no tiene tests. Escribirlos desde cero, con el fixture, los atributos y los nombres, es la parte más tediosa.

**La herramienta.** `esqueleto_tests` genera el **esqueleto de pruebas DUnitX** para las clases y rutinas de una unidad indexada: el fixture y un método `[Test]` por rutina, con su nombre.

```
> esqueleto_tests  unit: Descuentos

// Esqueleto para «Descuentos». Los nombres vienen de las rutinas indexadas, no de su comportamiento:
// escribe cada prueba antes de darla por buena. Añade DUnitX.TestFramework a la cláusula uses.

[TestFixture]
TTestsDescuentos = class
public
  [Test] procedure Test_PorcentajeDescuento;
  [Test] procedure Test_ImporteConDescuento;
end;
```

Observa el aviso de la propia cabecera: **los nombres vienen del código, no de su comportamiento**. La herramienta te da el andamio; **las pruebas, las escribes tú**. Un esqueleto con todo en verde no prueba nada: un test vacío siempre pasa.

**Cuándo sí.** Para arrancar los tests de una unidad que no tiene ninguno, sobre todo si es grande.

**Y un fallo que enseñó algo.** Probando esta herramienta con la demostración, el esqueleto salió con **cada prueba repetida**: `Test_PorcentajeDescuento` dos veces, `Test_ImporteConDescuento` otras dos. Era el mismo asunto de siempre: una rutina declarada en la `interface` y definida en la `implementation` aparece dos veces en el índice (ya te lo encontraste en `aridad_llamadas`). El esqueleto no habría compilado. Se arregló para agrupar las dos apariciones, y **se escribió un test que falla sin el arreglo** (¿ves por dónde va el siguiente apartado?).

## La prueba de que la prueba sirve

Hay una costumbre que en este proyecto se aplica siempre que se arregla un fallo, y que merece ser una regla general:

> **Un test nuevo debe fallar sin el arreglo.**

El procedimiento, que lleva dos minutos: escribes el test, **quitas el arreglo** (con `git stash` o copiando el archivo de antes), ejecutas la suite y compruebas que **el test falla**; luego **restauras el arreglo** y compruebas que pasa. Si el test pasa también sin el arreglo, **no estaba probando nada**: es un adorno.

Es exactamente lo que hizo Con en el diálogo de arriba, en versión programada: *«haces fallar el código a propósito y compruebas que el test se queja»*. En este proyecto se ha hecho así con los tests de `explicar_error`, de la pausa de trabajos que fallan, del tope de trozos de los embeddings y del esqueleto de arriba. En todos, **el test falló con el código anterior** y pasó con el nuevo. La suite del proyecto tiene hoy **2107 pruebas**, y el criterio de aceptación es siempre el mismo: **todas pasan, cero avisos del compilador, en los dos perfiles.**

## `comprobar_proyecto`: la comprobación completa, por orden tuya

Hasta ahora, MiGuguel **lee**. Esta herramienta es la excepción controlada: **ejecuta**.

**El problema.** Antes de un commit hay que comprobar muchas cosas: que las pruebas pasan, que el proyecto compila sin avisos en sus dos perfiles, que no hay archivos sin BOM, que las rutas web están cableadas, que la documentación de herramientas está al día, que no hay ciclos. Hacerlas a mano, una a una, es el tipo de tarea que se acaba saltando.

**La herramienta.** `comprobar_proyecto` lanza la **comprobación completa** (esas comprobaciones, y alguna más) **en segundo plano** y devuelve un id; con `estado_comprobacion` sigues su avance (el paso en que va, las pruebas, los fallos, el final de la salida), y con `cancelar_comprobacion` la paras. No modifica ningún archivo.

Y es la herramienta con **más cerrojos** de todo MiGuguel, a propósito:

- **Solo funciona en los trabajos que tú hayas autorizado** en la clave `ComprobacionTrabajos` de `MiGuguel.ini`.
- **Sin `confirmar=1`, solo enseña lo que haría.** Una sesión de IA no puede lanzarla «sin querer».
- **Una a la vez**, con **tiempo máximo** y **enfriamiento** entre una y otra.

Es el equilibrio entre dos cosas que valen: que un agente pueda **comprobar su propio trabajo** y que **nunca ejecute nada sin que tú lo hayas permitido**. Por eso, en la demostración del libro, esta herramienta no se ejecuta: Tienda no compila y no está autorizada.

## Las fugas de memoria: `fugas_de`

Delphi no recoge la basura por ti: lo que creas, lo liberas. Una prueba puede pasar en verde y dejar por el camino un objeto sin liberar. **`fugas_de`** ejecuta una clase de pruebas, mira si el gestor de memoria se queja al cerrar y, si es así, la repite por mitades hasta señalar **qué método fuga**, con las clases que quedaron vivas. Lleva los mismos cerrojos que la anterior.

## Una cifra para el final

La primera vez que se contó, en octubre de 2026, **105 de las 147 herramientas** que había no aparecían por nombre en ningún test. Muchas tenían pruebas de su lógica, pero nadie las probaba **a través del servidor**, que es como las usa un agente, y al hacerlo salieron fallos escondidos en varias (`explicar_error`, `notas_de_codigo`, `antes_de_cambiar`). Hoy un script, `comprobar-mcp.ps1`, llama **a todas** contra un proyecto de ejemplo y comprueba cada respuesta en medio minuto. **Un hueco de cobertura es un sitio donde viven los fallos que aún no has visto.**

## Resumen para llevar

| Quieres saber… | Pregunta a… |
|---|---|
| Qué unidades no tiene nombradas ningún test | `sin_prueba` |
| Qué porcentaje de rutinas tocan los tests (y si sube) | `cobertura_tests` |
| Qué pruebas hay que mirar para una unidad | `pruebas_de_unidad` |
| Qué pruebas ejecutar tras tocar una rutina | `pruebas_de` |
| Qué prueba deja memoria sin liberar | `fugas_de` |
| Un andamio de tests para una unidad | `esqueleto_tests` |
| Todo (pruebas, compilación, BOM...) antes del commit | `comprobar_proyecto` |

### La misma puerta para los scripts: `ejecutar_script`

Diez scripts de `tools\` (montar este libro en PDF, regenerar la documentación de herramientas, la prueba de GuGu-LLM...) se lanzan con los mismos cerrojos: **`ejecutar_script`**. La lista es **cerrada**, y lo único que eliges es el nombre y, como mucho, una opción de las previstas: no admite rutas ni texto suelto, así que no hay forma de colar un comando. Sin `script`, lista los que hay y **qué escribe cada uno**; sin `confirmar=1`, solo enseña lo que haría. Al probarla se le pidió una opción como `a4 & calc`. La rechazó.

Y la regla de oro: **un test que nunca ha fallado no ha demostrado nada.** En el siguiente capítulo, el otro lado: ya has tocado, ya compila, y toca asegurarse de que **lo que has hecho está bien antes de dárselo a nadie**.
