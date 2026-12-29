// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Consejos;

// Consejos «¿Sabías que…?» que aparecen al azar en la web. Cada uno lleva a la página que explica lo que dice.

interface

uses
  Web.HTTPApp;

type
  /// <summary>Fragmento HTML de un consejo al azar, distinto del que se estaba viendo (?desde=N).</summary>
  TControladorConsejos = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros;

type
  TConsejo = record
    Texto: string;
    Ruta: string;
    Boton: string;
  end;

function Consejo(const ATexto, ARuta, ABoton: string): TConsejo;
begin
  Result.Texto := ATexto;
  Result.Ruta := ARuta;
  Result.Boton := ABoton;
end;

/// <summary>Los consejos en el idioma de la petición: se arman en cada llamada porque Tr depende de él.</summary>
function Consejos: TArray<TConsejo>;
begin
  Result := [
    Consejo(Tr('En Buscar puedes combinar filtros de tipo, carpeta y tamaño sin escribir la consulta a mano.'),
      '/buscar', Tr('Ir a buscar')),
    Consejo(Tr('El navegador de carpetas muestra cuánto ocupa cada rama y permite quitarla del índice.'),
      '/explorar', Tr('Ir al navegador')),
    Consejo(Tr('La ficha de cada carpeta reúne comandos para copiar, requisitos y avisos de salud del proyecto.'),
      '/explorar', Tr('Ir a las carpetas')),
    Consejo(Tr('La comprobación completa puede lanzarse cada noche con ComprobacionNocturna. Su resultado ' +
      'sale aquí.'),
      '/comprobaciones', Tr('Ver comprobaciones')),
    Consejo(Tr('Si la indexación parece parada, Estado muestra el paso en curso y el tiempo que lleva.'),
      '/estado', Tr('Ir a estado')),
    Consejo(Tr('Las consultas por lotes aplican un mismo prompt a varios archivos, en segundo plano, y ' +
      'guardan cada respuesta.'),
      '/procesos', Tr('Ir a procesos')),
    Consejo(Tr('Lo archivado se puede devolver: nada se borra, y todo queda en _Archivados con su registro.'),
      '/archivados', Tr('Ver archivados')),
    Consejo(Tr('Las carpetas gemelas comparan por contenido idéntico, y ese criterio ya viene marcado por defecto.'),
      '/gemelas', Tr('Ir a gemelas')),
    Consejo(Tr('El grafo de dependencias marca los ciclos entre unidades.'),
      '/dependencias', Tr('Ver dependencias')),
    Consejo(Tr('Los errores de la web guardan su clase, su mensaje y, si el mapa lo resuelve, el símbolo ' +
      'donde ocurrieron.'),
      '/errores', Tr('Ver errores')),
    Consejo(Tr('Herramientas agrupa las páginas por para qué sirven. Ayuda de rutas lista todas las ' +
      'páginas y la API con su descripción.'),
      '/ayuda', Tr('Ver ayuda de rutas')),
    Consejo(Tr('El manual de usuario y el de IA avanzado están en la propia web, con las claves de ' +
      'MiGuguel.ini explicadas.'),
      '/manual', Tr('Ir al manual')),
    Consejo(Tr('El perfil muestra cuánto tardó cada paso de la última sesión y marca las llamadas ' +
      'anormalmente lentas.'),
      '/perfil', Tr('Ver el perfil')),
    Consejo(Tr('Las ramas quitadas del índice se pueden volver a incluir desde su página, y después hay ' +
      'que reindexar.'),
      '/ramas', Tr('Ir a ramas')),
    Consejo(Tr('La vista de capas ordena las unidades de la base a la cima y avisa de las dependencias ' +
      'que suben de nivel.'),
      '/capas', Tr('Ver capas')),
    Consejo(Tr('Los duplicados comparan vectores de fragmentos; tienen un tope de comparaciones para no ' +
      'bloquear la base.'),
      '/duplicados', Tr('Ver duplicados')),
    Consejo(Tr('Zombis reúne rutinas sin usos aparentes. Desde ahí se pueden archivar, siempre con confirmación.'),
      '/zombis', Tr('Ver zombis')),
    Consejo(Tr('Las decisiones registradas quedan ligadas a su archivo, para no repetir discusiones ya cerradas.'),
      '/decisiones', Tr('Ver decisiones')),
    Consejo(Tr('El mapa de calor muestra las carpetas con más cambios en los últimos días.'),
      '/calor', Tr('Ver el calor')),
    Consejo(Tr('La evolución compara el índice a lo largo del tiempo, con una foto de cada indexación.'),
      '/evolucion', Tr('Ver evolucion')),
    Consejo(Tr('Los comentarios que citan código ya borrado engañan a quien los lee. Documentación los ' +
      'lista por trabajo, en «Comentarios huérfanos».'),
      '/documentacion', Tr('Ir a documentación')),
    Consejo(Tr('Código compartido busca carpetas con el mismo contenido en varios trabajos: candidatas a ' +
      'una librería común.'),
      '/compartido', Tr('Ver compartido')),
    Consejo(Tr('Un trabajo de parcelas encuentra carpetas duplicadas por nombre, tamaño y contenido, sin ' +
      'leer el código.'),
      '/parcelas', Tr('Ir a parcelas')),
    Consejo(Tr('Tablas permite revisar y exportar las tablas de la base de datos del índice.'),
      '/tablas', Tr('Ir a tablas')),
    Consejo(Tr('Árbol de clases muestra la herencia. Con desde y hasta puedes filtrar las clases por su ' +
      'número de hijos.'),
      '/arbol-clases', Tr('Ver el árbol de clases')),
    Consejo(Tr('Relaciones muestra qué clases nombra cada una en su código, sin contar la herencia.'),
      '/relaciones', Tr('Ver relaciones entre clases')),
    Consejo(Tr('Repetidos busca tipos con el mismo nombre en varias unidades. Con la casilla de mismo ' +
      'código, solo los que además son copias.'),
      '/repetidos', Tr('Ver tipos repetidos')),
    Consejo(Tr('En las llamadas entre rutinas, los enlaces en rojo vuelven a una rutina ya vista y no ' +
      'suman valor al nodo.'),
      '/llamadas', Tr('Ver llamadas entre rutinas')),
    Consejo(Tr('Hallazgos reúne las pistas de los detectores, cada una con su cita, para revisarlas y marcarlas.'),
      '/hallazgos', Tr('Ver hallazgos')),
    Consejo(Tr('Muertas lista rutinas sin usos aparentes. Son candidatas: revísalas antes de borrar, ' +
      'porque algunas se llaman desde fuera del índice.'),
      '/muertas', Tr('Ver rutinas sin usos')),
    Consejo(Tr('Reglas comprueba incumplimientos de CLAUDE.md que se pueden ver desde el índice.'),
      '/reglas', Tr('Ver reglas')),
    Consejo(Tr('La ruta de lectura propone un orden para leer un trabajo de código, de lo básico a lo complejo.'),
      '/ruta', Tr('Ver la ruta de lectura')),
    Consejo(Tr('Salud resume los archivos ignorados, los errores y la cobertura de vectores del índice de ' +
      'un vistazo.'),
      '/salud', Tr('Ver salud del índice')),
    Consejo(Tr('Cochange lista los archivos que suelen cambiar juntos: si tocas uno, mira también esos.'),
      '/cochange', Tr('Ver archivos que cambian juntos')),
    Consejo(Tr('Cambios muestra qué añadió, cambió o quitó la última indexación.'),
      '/cambios', Tr('Ver los cambios')),
    Consejo(Tr('Repos indica el estado de los repositorios git de las carpetas indexadas.'),
      '/repos', Tr('Ver repositorios')),
    Consejo(Tr('El boletín resume qué ha cambiado en los ultraresúmenes en los últimos días, y se ' +
      'descarga en Markdown.'),
      '/boletin', Tr('Ver el boletín')),
    Consejo(Tr('Parejas permite emparejar con otros MiGuguel de la red local y ver su estado.'),
      '/parejas', Tr('Ver parejas')),
    Consejo(Tr('Uso MCP muestra qué herramientas usa cada cliente, y cuáles no se han usado nunca.'),
      '/uso-mcp', Tr('Ver uso del MCP')),
    Consejo(Tr('Análisis cuenta líneas, rutinas largas y clases grandes del código.'),
      '/analisis', Tr('Ver análisis')),
    Consejo(Tr('Pendientes reúne los comentarios TODO, FIXME, HACK, XXX y BUG del código.'),
      '/pendientes', Tr('Ver pendientes')),
    Consejo(Tr('Resumen es el ultraresumen: un resumen de cada carpeta y del trabajo entero.'),
      '/resumen', Tr('Ver el resumen'))
  ];
end;

class procedure TControladorConsejos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LDesde, LIndice: Integer;
  LConsejos: TArray<TConsejo>;
  LConsejo: TConsejo;
begin
  LDesde := StrToIntDef(ParametroConsulta(ARequest, 'desde'), -1);
  LConsejos := Consejos;
  LIndice := Random(Integer(Length(LConsejos)));
  // Nunca el mismo consejo dos veces seguidas.
  if (LIndice = LDesde) and (Length(LConsejos) > 1) then
    LIndice := (LIndice + 1) mod Integer(Length(LConsejos));
  LConsejo := LConsejos[LIndice];

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := '<div id="consejo" class="consejo" style="position:fixed;right:16px;bottom:64px;z-index:50;' +
    'max-width:320px;background:Canvas;color:CanvasText;border:1px solid #888;border-radius:8px;padding:12px;' +
    'box-shadow:0 2px 8px rgba(0,0,0,.25)">' +
    '<strong>' + Tr('¿Sabías que…?') + '</strong><p style="margin:6px 0">' + TBuscador.EscaparHtml(LConsejo.Texto) + '</p>' +
    '<a href="' + LConsejo.Ruta + '">' + TBuscador.EscaparHtml(LConsejo.Boton) + '</a> · ' +
    '<button type="button" hx-get="/consejo?desde=' + IntToStr(LIndice) +
    '" hx-target="#consejo" hx-swap="outerHTML">' + Tr('Próximo') + '</button> ' +
    '<button type="button" onclick="this.closest(''.consejo'').remove()">' + Tr('Cerrar') + '</button></div>';
end;

initialization
  Randomize;

end.
