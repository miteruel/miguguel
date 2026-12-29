# 5. Usos, firmas y lectura precisa

*«¿Quién usa esto?» es la pregunta más cara de la programación. Esta es la parte que la hace barata.*

![Usos, firmas y lectura precisa](imagenes/cap05.svg)

`search_code` encuentra **palabras**. Pero muchas veces no quieres palabras, quieres **respuestas a preguntas con forma de programador**:

- ¿Quién llama a esta rutina?
- ¿Qué rutinas devuelven un `Double`?
- ¿Cómo se usa esto, con un ejemplo real?
- ¿Ha cambiado esta firma alguna vez?
- Enséñame **solo esa rutina**, no el archivo de 3000 líneas.

Cinco herramientas, cinco preguntas. Todas sobre el proyecto de demostración **Tienda**, donde hay una rutina muy usada, `Redondear`, y un defecto escondido: una de sus llamadas le pasa **un argumento de menos**. ¿Cuál? Lo vas a ver tú mismo en tres minutos.

## `find_usages`: «¿quién usa esto?»

**El problema.** Vas a cambiar `Redondear`. Antes necesitas saber quién la llama, porque cada llamada es un sitio que puedes romper.

> **Sin:** Busco `Redondear` con el IDE. Salen cuatro archivos... y dos líneas en comentarios... y una cadena que dice «Redondear»...
>
> **Con:** `find_usages` ignora los comentarios y las cadenas.
>
> **Sin:** ...¿Y tú cómo sabes que una cadena es una cadena?
>
> **Con:** Porque MiGuguel no busca texto: busca **identificadores**. Los entiende.

**La herramienta.** `find_usages` dice dónde se usa un identificador: quién llama a una rutina, quién usa una clase o una constante. Ignora comentarios y cadenas, y etiqueta cada archivo según su tipo de uso: **código**, **test** o **formulario**, con un resumen por tipo.

```
> find_usages  name: Redondear

3 archivos usan «Redondear» (solo usos: las declaraciones no cuentan).
Por tipo: 3 código, 0 tests, 0 formularios.
[código] C:\Tienda\src\Producto.pas
  54: Result := Redondear(FPrecio * 1.21, 2);   (en TProducto.PrecioConIva)
  65: Result := Redondear(FPeso * 2.5, 2);   (en TProductoFisico.GastosDeEnvio)
[código] C:\Tienda\src\Descuentos.pas
  36: Result := Redondear(AProducto.PrecioConIva * AUnidades * (100 - PorcentajeDescuento(AUnidades)) / 100, 2);   (en ImporteConDescuento)
[código] C:\Tienda\src\Pedidos.pas
  98: Result := Redondear(Result);   (en TPedido.Total)
```

**¿Has visto ya el defecto?** Mira las llamadas una a una: `Redondear(FPrecio * 1.21, 2)`, `Redondear(FPeso * 2.5, 2)`, `Redondear(AProducto.PrecioConIva * ..., 2)`, y... `Redondear(Result)`. Tres con dos argumentos, una con uno. Es la línea 98 de `Pedidos.pas`. El compilador de Delphi te lo habría dicho al compilar; pero antes de compilar, `find_usages` te lo ha puesto delante en una pantalla.

**Cuándo sí.** Antes de cambiar o borrar cualquier identificador.

**Una cosa que debes saber.** «Las declaraciones no cuentan»: `Redondeo.pas`, que *declara* la rutina, no sale en la lista, aunque su nombre esté escrito allí dos veces. (Durante un tiempo sí salía, y había que restarlo de cabeza: este capítulo lo contaba como defecto hasta que dejó de serlo.) No todas las herramientas lo hacen igual: `impact`, en el capítulo 12, sigue contando el archivo que define la rutina.

**El nombre con su clase.** `find_usages` no conoce los tipos: busca nombres. Si le pides `Leer` en un proyecto donde una docena de clases tienen un método `Leer`, te los da todos mezclados. Por eso, si le pasas el nombre con la clase delante, `TBuzon.Leer`, busca `Leer` **solo en los archivos que nombran también `TBuzon`**. La respuesta lo dice, y cuenta cuántos archivos saldrían con el nombre solo.

Se midió contra el compilador sobre el código del propio MiGuguel, con 27 símbolos elegidos por difíciles. Con el nombre solo, 12 de cada 100 archivos que da son de verdad. Con la clase delante, 90 de cada 100, sin perder ninguno.

**Cuando tiene que ser exacto.** Si el nombre es ambiguo y no te vale «casi», está `pastree_referencias`: resuelve cada uso por **identidad**, como haría el compilador, así que un homónimo no sale. Es un plugin (pastree, un analizador externo) que se instala y se autoriza aparte; sus hermanas `pastree_impacto` y `pastree_renombrar` hacen lo mismo con las consecuencias de un cambio y con el plan de un renombrado. En la web, `/pastree`. Allí hay dos consultas más, que miran cosas en las que un buscador de palabras no entra:

- **Formulario.** El árbol de componentes, con el método de cada evento, y arriba del todo **los eventos que apuntan a un método que ya no existe**. Es el error que Delphi te enseña al abrir el formulario, visto sin abrirlo. No comprueba si los parámetros del método son los que pide el evento.
- **Qué se recompila.** Las unidades que más arrastran cuando cambias su `interface`. Si compilar tarda, empieza por ahí.

Dónde falla: pastree toma por librería ajena todo lo que cuelgue de una carpeta del *Library Path* de Delphi. Si tu proyecto está dentro de una, dirá que una clase no tiene formulario aunque lo tenga, y se negará a planear un renombrado. Cuando pasa, la página te avisa y te dice dónde está esa lista.

Lo que se le puede escapar está claro: una llamada a través de una variable cuyo tipo se declara en otro archivo, cuando ese archivo no nombra la clase, o a través de una clase hija. Si eso te preocupa, pide el nombre solo y revisa a mano.

Cuenta también las llamadas del bloque principal de los programas (`.dpr`) y de los paquetes (`.dpk`). Hasta el 2026-11-30 no las veía, y una rutina que solo llamaba el programa parecía muerta (capítulo 18).

## `buscar_firma`: «¿qué rutinas tienen esta forma?»

**El problema.** No buscas un nombre, buscas una *forma*: «¿qué funciones devuelven un `Double`?», «¿qué rutinas reciben un `TDataSet`?», «¿dónde se usa `TArray<string>`?». Una búsqueda por texto te devolvería cada línea donde aparece la palabra, no las rutinas.

**La herramienta.** `buscar_firma` encuentra las rutinas cuya **firma contiene un texto**: parte del nombre, un tipo de parámetro o el tipo que devuelve. Sin distinguir mayúsculas. Con `tipo` puedes buscar otros símbolos (`clase`, `record`, `interfaz`, `property`, `const`...).

```
> buscar_firma  texto: Double

- C:\Tienda\legado\Formato.pas:6 · FormatoPrecio(AImporte: Double): string
- C:\Tienda\legado\Formato.pas:13 · FormatoPrecio(AImporte: Double): string
- C:\Tienda\src\Descuentos.pas:12 · ImporteConDescuento(AProducto: TProducto; AUnidades: Integer): Double
- C:\Tienda\src\Descuentos.pas:32 · ImporteConDescuento(AProducto: TProducto; AUnidades: Integer): Double
- C:\Tienda\src\Formato.pas:6 · FormatoPrecio(AImporte: Double): string
- C:\Tienda\src\Formato.pas:13 · FormatoPrecio(AImporte: Double): string
- C:\Tienda\src\Muerto.pas:8 · EnvioAntiguo(APeso: Double): Double
...
```

**Cuándo sí.** Para encontrar una rutina que *ya existe* antes de escribir otra igual («¿no habrá ya algo que formatee un precio?»), o para ver a qué rutinas afectaría cambiar un tipo.

**Una nota.** Cada rutina sale dos veces, la declaración y la definición (líneas 12 y 32 de `Descuentos.pas`). Es lo normal en Pascal. Y recuerda la historia del capítulo 3: si acabas de escribir la rutina y no sale, mira si el índice está al día.

## `ejemplos_de_uso`: «¿cómo se usa esto?»

**El problema.** Quieres llamar a una rutina o escribir un test, y no sabes qué argumentos le pasan los demás. La documentación, si existe, miente; el código que la usa no.

**La herramienta.** `ejemplos_de_uso` lista dónde se llama a una rutina, y **pone primero las llamadas desde tests**, porque son los ejemplos más limpios: alguien se tomó la molestia de escribir un caso aislado.

```
> ejemplos_de_uso  name: Total

Llamadas a «Total» (primero las de tests, que muestran cómo se usa):
- C:\Tienda\tests\PruebasPedidos.pas:31 (test)
- C:\Tienda\tests\PruebasPedidos.pas:47 (test)
- C:\Tienda\Tienda.dpr:22
- C:\Tienda\src\Pedidos.pas:26
- C:\Tienda\src\Pedidos.pas:84
```

La línea 22 de `Tienda.dpr` es la del programa principal, `Writeln(FormatoPrecio(LPedido.Total))`: un ejemplo de uso tan bueno como los de los tests.

**Cuándo sí.** Para escribir un test a partir de un caso real, o para entender un contrato implícito de una rutina.

**Cuándo no.** Pásale el nombre **sin clase**: esta herramienta no filtra por la clase como `find_usages`. Si dos clases tienen un método con el mismo nombre, las llamadas **se mezclan**: la resolución es por nombre, no por tipo. (Lo mismo pasa con el diagrama de llamadas, que verás en el capítulo 10.) Y las líneas 26 y 84 de `Pedidos.pas` no son llamadas: son la declaración y la definición de `Total`.

## `rastro_rutina`: «¿ha cambiado esta firma?»

**El problema.** Una rutina tiene hoy dos parámetros. ¿Ha tenido siempre dos? ¿Cuándo se añadió el segundo? ¿Se actualizaron todas las llamadas?

**La herramienta.** `rastro_rutina` muestra cómo ha cambiado la **firma** de una rutina entre las indexaciones guardadas, con cuándo, y cuántas llamadas desde tests la usaban en cada momento. Es una máquina del tiempo pequeña.

```
> rastro_rutina  name: Redondear

«Redondear» es el nombre de 2 rutinas distintas; el rastro de cada una por separado:
## C:\Tienda\src\Redondeo.pas
- 2026-01-01 00:00: primera vez, firma: Redondear(AValor: Double; ADecimales: Integer): Double (llamadas desde tests: 0)
1 indexaciones; cambios de firma: 0.
## C:\Tienda\src\Redondeo.pas (la 2.ª con ese nombre en el archivo)
- 2026-01-01 00:00: primera vez, firma: Redondear(AValor: Double; ADecimales: Integer): Double (llamadas desde tests: 0)
1 indexaciones; cambios de firma: 0.
```

Cuando un nombre es de varias rutinas, la herramienta da el rastro de cada una por separado, para no mezclar sus historias. Aquí, eso sí, las «dos rutinas» son la misma: la declaración de la `interface` y la definición de la `implementation`, que el índice guarda como dos símbolos (es una de las limitaciones del apéndice F).

Sobre una demostración recién indexada no hay historia que contar; en un proyecto vivo, cada línea es una versión de la firma. Si alguna vez te preguntas «¿por qué esta llamada tiene tres argumentos y la rutina pide dos?», esta herramienta te dice **cuándo dejó de coincidir**.

## `leer_rutina` y `leer_archivo`: «enséñame solo lo que necesito»

Las dos herramientas de lectura, y las que más aprecian los agentes de IA, por una razón de peso.

**El problema.** Quieres ver el código de `TPedido.Total`, que son quince líneas, y la única forma que tienes es abrir `Pedidos.pas`, que tiene cien. En un proyecto real, el archivo tiene tres mil líneas. Para un humano es incómodo; para un agente de IA es **caro**, porque cada línea que lee ocupa su memoria de trabajo.

> **Sin:** Le he pedido a la IA que arregle una rutina y me ha leído el archivo entero.
>
> **Con:** La mía le pide la rutina.
>
> **Sin:** Y... ¿le sale más barato?
>
> **Con:** Le sale quince líneas en lugar de tres mil. Hazlas sumar.

**`leer_rutina`** devuelve el código de una rutina por su nombre, **sin abrir el archivo entero**. Si hay varias con el mismo nombre, enseña hasta tres.

```
> leer_rutina  nombre: TPedido.Total

--- C:\Tienda\src\Pedidos.pas:26 · Total: Double
26:     function Total: Double;
--- C:\Tienda\src\Pedidos.pas:84 · Total: Double
84: function TPedido.Total: Double;
85: var
86:   LLinea: TLineaPedido;
87: begin
88:   Result := 0;
89:   if FLineas.Count = 0 then
90:     raise EInvalidOpException.Create('Pedido sin líneas');
91:   for LLinea in FLineas do
92:     Result := Result + ImporteConDescuento(LLinea.Producto, LLinea.Unidades);
93:   { Antes se aplicaba el IVA aquí:
94:   Result := Result * 1.21;
95:   if Result > 1000 then
96:     Result := Result - 10;
97:   Result := Result + GastosDeEnvio; }
98:   Result := Redondear(Result);
99: end;
```

Tienes la declaración (una línea) y la implementación (de la 84 a la 99), con números de línea. Y de paso, en la línea 98, el `Redondear(Result)` con un argumento de menos: ahí está.

**`leer_archivo`** es la hermana para cuando sí necesitas un archivo, o un trozo grande. Devuelve el texto de un archivo **del índice**, con números de línea; por defecto 200 líneas desde donde le digas (`desde`, `hasta`), con un tope de **400 por lectura**. La ruta es relativa a la raíz del trabajo, y solo lee archivos que están en el índice: no es una puerta abierta a tu disco.

```
> leer_archivo  ruta: src\Redondeo.pas

src\Redondeo.pas (18 líneas)
1: unit Redondeo;
2: 
3: interface
...
13: function Redondear(AValor: Double; ADecimales: Integer): Double;
14: begin
15:   Result := RoundTo(AValor, -ADecimales);
16: end;
17: 
18: end.
```

**Cuándo sí.** `leer_rutina` casi siempre que sepas qué rutina quieres ver. `leer_archivo` cuando necesitas el contexto de un archivo, pero acotado: pide `desde` y `hasta`.

**El dato.** Los agentes leen archivos enteros mucho más a menudo que rutinas sueltas: cuando se midió, `leer_archivo` sumaba 382 llamadas y `leer_rutina`, siete. Cuando puedas, `leer_rutina` es más barata. Y si lo que quieres es saber *qué ofrece* una unidad, `leer_archivo` con `modo=interfaz` da solo la parte pública.

## Un ejemplo completo: encontrar el defecto en tres pasos

Para ver cómo encajan, el caso de `Redondear(Result)`, desde cero:

1. **`find_usages Redondear`** → lista de quién la llama. Cuatro llamadas; una con un argumento.
2. **`leer_rutina TPedido.Total`** → el código de la rutina de la línea 98, con contexto.
3. **`rastro_rutina Redondear`** → ¿cambió alguna vez la firma? Aquí no (el defecto estaba desde el principio); en un proyecto vivo te diría cuándo, y quién se olvidó de actualizar la llamada.

> **Con:** Y para que no se te escape *ninguno más*, está `aridad_llamadas`, que revisa **todas** las llamadas del proyecto contra su firma.
>
> **Sin:** ¿Y esa dónde la cuentas?
>
> **Con:** En la parte 5, en «Mantener limpio». Y tiene su propia historia: durante un tiempo no detectaba casi ninguna.

## Lo que has aprendido

- **`find_usages`** responde «¿quién usa esto?» entendiendo identificadores, no texto, y sin contar la declaración.
- **`buscar_firma`** busca por forma, no por nombre.
- **`ejemplos_de_uso`** pone los tests primero, porque son los mejores ejemplos.
- **`rastro_rutina`** es el historial de una firma.
- **`leer_rutina`** y **`leer_archivo`** te dan solo lo que necesitas, que ahorra tiempo (tuyo) y memoria (de la IA).

En el capítulo siguiente cambia el juego: ya no sabes cómo se llama lo que buscas.
