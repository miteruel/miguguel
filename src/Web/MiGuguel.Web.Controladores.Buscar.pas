// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Buscar;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página de búsqueda y sus acciones. La página completa se sirve con el layout; para htmx
  /// (cabecera HX-Request) solo se devuelve el bloque de resultados.
  /// </summary>
  TControladorBuscar = class sealed
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure SugerirCarpetas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure AbrirArchivo(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure AbrirCarpeta(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure EditarArchivo(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.Diagnostics,
  System.Generics.Collections,
  System.JSON,
  System.NetEncoding,
  System.StrUtils,
  System.SysUtils,
  Winapi.ShellAPI,
  Winapi.Windows,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Clics,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Ejemplo,
  MiGuguel.Busqueda.FiltrosExtra,
  MiGuguel.Busqueda.Fusion,
  MiGuguel.Busqueda.Orden,
  MiGuguel.Busqueda.Sugerencias,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.ColaIde,
  MiGuguel.Nucleo.Editor,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Ultraresumen,
  MiGuguel.Semantica.Conversaciones,
  MiGuguel.Semantica.Interfaces,
  MiGuguel.Semantica.Ollama,
  MiGuguel.Semantica.Preguntas,
  MiGuguel.Web.Controladores.Paneles,
  MiGuguel.Web.Markdown,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas,
  MiGuguel.Web.ResaltadoPascal;

const
  ModoContenido = 'contenido';
  ModoArchivos = 'archivos';
  ModoCarpetas = 'carpetas';
  ModoSemantica = 'semantica';
  ModoHibrido = 'hibrida';
  ModoPreguntar = 'preguntar';
  ModoUsos = 'usos';
  ModoEjemplo = 'ejemplo';
  ModoIntencion = 'intencion';
  // Caracteres del ejemplo que se envían al modelo de embeddings.
  MaxEjemplo = 3000;
  MaxResultadosSemanticos = 50;
  // Fragmentos que se piden a la búsqueda semántica para fusionarlos con los de palabras clave.
  CandidatosSemanticos = 200;
  // Sugerencias máximas en «¿Quisiste decir…?».
  MaxSugerencias = 3;

/// <summary>URL de ARuta con los parámetros de la búsqueda; los vacíos se omiten.</summary>
function UrlConRuta(const ARuta, AQ, AModo, ARaiz, ACarpeta: string; APagina: Integer): string;
var
  LParametros: TStringBuilder;

  procedure Agregar(const ANombre, AValor: string);
  begin
    if AValor = '' then
      Exit;
    if LParametros.Length > 0 then
      LParametros.Append('&');
    LParametros.Append(ANombre).Append('=').Append(TNetEncoding.URL.Encode(AValor));
  end;

begin
  LParametros := TStringBuilder.Create;
  try
    Agregar('q', AQ);
    Agregar('modo', AModo);
    Agregar('raiz', ARaiz);
    Agregar('carpeta', ACarpeta);
    if APagina > 1 then
      Agregar('pagina', IntToStr(APagina));
    if LParametros.Length = 0 then
      Result := ARuta
    else
      Result := ARuta + '?' + LParametros.ToString;
  finally
    LParametros.Free;
  end;
end;

/// <summary>URL de la búsqueda con sus parámetros; los vacíos se omiten.</summary>
/// <summary>AOrden: el valor de «orden» (ya validado) o vacío. La relevancia, que es el defecto, no se escribe.</summary>
function UrlBusqueda(const AQ, AModo, ARaiz, ACarpeta: string; APagina: Integer; const AOrden: string = ''): string;
begin
  Result := UrlConRuta('/buscar', AQ, AModo, ARaiz, ACarpeta, APagina);
  if (AOrden <> '') and (AOrden <> 'relevancia') then
    Result := Result + IfThen(Pos('?', Result) > 0, '&', '?') + 'orden=' + AOrden;
end;

/// <summary>Enlace de descarga de los resultados como Markdown: mismos parámetros que la búsqueda.</summary>
function EnlaceExportar(const AQ, AModo, ARaiz, ACarpeta: string): string;
var
  LUrl: string;
begin
  LUrl := UrlConRuta('/exportar', AQ, AModo, ARaiz, ACarpeta, 1);
  Result := '<p class="exportar"><a class="accion" href="' + TBuscador.EscaparHtml(LUrl) +
    '" download>' + Tr('Exportar Markdown') + '</a></p>';
end;

/// <summary>Modo a mostrar: el pedido, o el que corresponde a una consulta solo de nombre.</summary>
function ModoEfectivo(const AModo: string; const AConsulta: TConsulta): string;
begin
  if (AModo = ModoContenido) or (AModo = ModoArchivos) or (AModo = ModoCarpetas) or (AModo = ModoSemantica) or
    (AModo = ModoHibrido) or (AModo = ModoPreguntar) or (AModo = ModoUsos) or (AModo = ModoEjemplo) or
    (AModo = ModoIntencion) then
    Exit(AModo);
  if AConsulta.SoloNombre then
  begin
    if (AConsulta.Archivo <> '') or AConsulta.TieneFiltroArchivo then
      Exit(ModoArchivos);
    Exit(ModoCarpetas);
  end;
  Result := ModoContenido;
end;

/// <summary>Migas de la ruta: cada carpeta enlaza a buscar dentro de ella.</summary>
function Boton(const AAccion, ARuta, AEtiqueta: string): string;
begin
  Result := '<button class="accion" hx-post="' + TBuscador.EscaparHtml(ARuta) + '" hx-swap="none">' +
    TBuscador.EscaparHtml(AEtiqueta) + '</button>';
end;

/// <summary>AEtiqueta va tal cual (HTML); vacía, «Buscar aquí».</summary>
function EnlaceBuscarAqui(const AQ, AModo, ARaiz, ACarpeta: string; const AEtiqueta: string = '';
  const AOrden: string = ''): string;
var
  LUrl: string;
begin
  LUrl := UrlBusqueda(AQ, AModo, ARaiz, ACarpeta, 1, AOrden);
  Result := '<a class="accion" href="' + TBuscador.EscaparHtml(LUrl) + '" hx-get="' +
    TBuscador.EscaparHtml(LUrl) + '" hx-target="#resultados" hx-push-url="true">' +
    IfThen(AEtiqueta = '', Tr('Buscar aquí'), AEtiqueta) + '</a>';
end;

function Migas(const ARuta, AQ, AModo, ARaiz: string; const AOrden: string = ''): string;
var
  LPartes: TArray<string>;
  LAcumulada, LParte: string;
  I: Integer;
begin
  Result := '';
  LPartes := ARuta.Split(['\']);
  LAcumulada := '';
  for I := 0 to Integer(Length(LPartes)) - 1 do
  begin
    LParte := LPartes[I];
    if LParte = '' then
      Continue;
    // Prefijo de la ruta hasta esta carpeta: al pulsarla se busca dentro de ella.
    if LAcumulada = '' then
      LAcumulada := LParte
    else
      LAcumulada := LAcumulada + '\' + LParte;
    if Result <> '' then
      Result := Result + '<span class="separador">\</span>';
    if I = Integer(Length(LPartes)) - 1 then
      Result := Result + TBuscador.EscaparHtml(LParte)
    else
      Result := Result + EnlaceBuscarAqui(AQ, AModo, ARaiz, LAcumulada, TBuscador.EscaparHtml(LParte), AOrden);
  end;
end;
/// <summary>
/// Lista de líneas encontradas. Cuando cambia la rutina que las contiene, se pone una cabecera «en TCliente.Guardar»,
/// así se ve de un vistazo dónde está cada coincidencia sin abrir el archivo.
/// </summary>
function LineasHtml(const ALineas: TArray<TLineaEncontrada>; const ATerminos: TArray<TTermino>;
  APascal: Boolean): string;
var
  LLinea: TLineaEncontrada;
  LUltimoContexto: string;
  LCadenas: TArray<string>;
  LTermino: TTermino;
  I: Integer;
begin
  // Los términos como cadenas, para el resaltador de Pascal.
  SetLength(LCadenas, Length(ATerminos));
  I := 0;
  for LTermino in ATerminos do
  begin
    LCadenas[I] := LTermino.Texto;
    Inc(I);
  end;
  Result := '<ol class="lineas">';
  LUltimoContexto := '';
  for LLinea in ALineas do
  begin
    if (LLinea.Contexto <> '') and (LLinea.Contexto <> LUltimoContexto) then
      Result := Result + '<li class="contexto">' + TrF('en %s', [TBuscador.EscaparHtml(LLinea.Contexto)]) + '</li>';
    LUltimoContexto := LLinea.Contexto;
    // Archivos .pas: sintaxis Pascal con los términos marcados; el resto, texto plano con términos.
    if APascal then
      Result := Result + '<li><span class="num">' + IntToStr(LLinea.Numero) + '</span> ' +
        ResaltarLineaConTerminos(LLinea.Texto, LCadenas) + '</li>'
    else
      Result := Result + '<li><span class="num">' + IntToStr(LLinea.Numero) + '</span> ' +
        TBuscador.ResaltarHtml(LLinea.Texto, ATerminos) + '</li>';
  end;
  Result := Result + '</ol>';
end;

/// <summary>Prefijo «en TCliente.Guardar · » para la línea de datos de un fragmento, o vacío si no tiene rutina.</summary>
function SimboloHtml(const ASimbolo: string): string;
begin
  if ASimbolo = '' then
    Result := ''
  else
    Result := '<strong>' + TrF('en %s', [TBuscador.EscaparHtml(ASimbolo)]) + '</strong> · ';
end;

/// <summary>Resumen de la unidad escrito por el modelo, o nada si no hay.</summary>
function ResumenHtml(const AResumen: string): string;
begin
  if AResumen = '' then
    Result := ''
  else
    Result := '<p class="resumen-unidad">' + TBuscador.EscaparHtml(AResumen) + '</p>';
end;

/// <summary>Enlace al visor del archivo, en la línea indicada si la hay (0 = sin línea, al principio del archivo).</summary>
function EnlaceVer(AId: Integer; ALinea: Integer): string;
var
  LUrl: string;
begin
  LUrl := '/archivo/ver?id=' + IntToStr(AId);
  if ALinea > 0 then
    LUrl := LUrl + '&amp;linea=' + IntToStr(ALinea) + '#L' + IntToStr(ALinea);
  Result := '<a class="accion" href="' + LUrl + '">' + Tr('Ver') + '</a>';
end;

/// <summary>
/// Una consulta de solo sym: y/o tipo: (sin texto): la lista de símbolos que cumplen los dos a la vez, cada uno con su tipo,
/// su firma y un enlace a su línea en el visor.
/// </summary>
function FilasSimbolos(const AConsulta: TConsulta; APagina: Integer; out ATotal: Integer): string;
var
  LSimbolos: TArray<TSimboloEncontrado>;
  LSimbolo: TSimboloEncontrado;
  LSalida: TStringBuilder;
begin
  LSimbolos := TBuscador.Simbolos(AConsulta, APagina, TamanoPagina, ATotal);
  if Length(LSimbolos) = 0 then
    Exit('');
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<ol class="pendientes-lista">');
    for LSimbolo in LSimbolos do
    begin
      LSalida.Append('<li class="pendiente"><div class="pendiente-cabecera"><span class="pendiente-archivo">')
        .Append(TBuscador.EscaparHtml(LSimbolo.Tipo)).Append(' <strong>').Append(TBuscador.EscaparHtml(LSimbolo.Nombre))
        .Append('</strong></span><span class="pendiente-linea"><a href="/archivo/ver?id=').Append(LSimbolo.ArchivoId)
        .Append('&amp;linea=').Append(LSimbolo.Linea).Append('#L').Append(LSimbolo.Linea).Append('">')
        .Append(TBuscador.EscaparHtml(ExtractFileName(LSimbolo.Ruta))).Append(':').Append(LSimbolo.Linea)
        .Append('</a></span></div>');
      if (LSimbolo.Firma <> '') and not SameText(LSimbolo.Firma, LSimbolo.Nombre) then
        LSalida.Append('<pre>').Append(TBuscador.EscaparHtml(LSimbolo.Firma)).Append('</pre>');
      LSalida.Append('<p class="pendiente-meta">').Append(TBuscador.EscaparHtml(LSimbolo.Ruta)).Append('</p></li>');
    end;
    LSalida.Append('</ol>');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Enlace al grafo de dependencias de la unidad de un archivo .pas (el nombre del archivo sin extensión).</summary>
function EnlaceDependencias(const AArchivo: TArchivoEncontrado): string;
begin
  if not SameText(AArchivo.Extension, 'pas') then
    Exit('');
  if not TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    Exit('');
  Result := '<a class="accion" href="/dependencias?unidad=' +
    TNetEncoding.URL.Encode(ChangeFileExt(AArchivo.Nombre, '')) + '">' + Tr('Dependencias') + '</a>';
end;

/// <summary>Número de la primera línea encontrada del archivo, o 0 si no tiene líneas.</summary>
function PrimeraLinea(const AArchivo: TArchivoEncontrado): Integer;
begin
  if Length(AArchivo.Lineas) > 0 then
    Result := AArchivo.Lineas[0].Numero
  else
    Result := 0;
end;

/// <summary>
/// Botón para abrir el archivo en el editor configurado (EditorComando) o, sin él, un archivo de Delphi en el Delphi
/// instalado; nada si no hay con qué abrirlo.
/// </summary>
function BotonEditar(const AArchivo: TArchivoEncontrado; ALinea: Integer): string;
var
  LPlantilla: string;
begin
  LPlantilla := TEditorExterno.Plantilla(TAplicacion.Configuracion.EditorComando, AArchivo.Ruta);
  if LPlantilla = '' then
    Exit('');
  Result := Boton('editar', '/archivo/editar?id=' + IntToStr(AArchivo.Id) + IfThen(ALinea > 0, '&linea=' + IntToStr(ALinea), ''),
    IfThen(TEditorExterno.AbreDelphi(LPlantilla), Tr('Abrir en Delphi'), Tr('Abrir en el IDE')));
end;

/// <summary>Botón que carga el panel de notas del archivo dentro de su tarjeta.</summary>
function BotonNotas(const AArchivo: TArchivoEncontrado): string;
begin
  Result := '<button class="accion" type="button" hx-get="/notas/archivo?id=' + IntToStr(AArchivo.Id) + '" hx-target="#notas-' +
    IntToStr(AArchivo.Id) + '" hx-swap="innerHTML">' + Tr('Notas') + IfThen(AArchivo.NumNotas > 0, ' (' + IntToStr(AArchivo.NumNotas) + ')', '') +
    '</button>';
end;

function ContenedorNotas(const AArchivo: TArchivoEncontrado): string;
begin
  Result := '<div id="notas-' + IntToStr(AArchivo.Id) + '" class="notas"></div>';
end;

function ResultadoContenido(const AArchivo: TArchivoEncontrado; const ATerminos: TArray<TTermino>;
  const AQ, AModo, ARaiz, ACarpeta: string; AVerActivo: Boolean; const AOrden: string = ''): string;
var
  LUrl, LEnlace: string;
begin
  Result := '<article class="resultado"><h3>' + TBuscador.ResaltarHtml(AArchivo.Nombre, ATerminos) + '</h3>' +
    '<div class="migas">' + Migas(AArchivo.Ruta, AQ, AModo, ARaiz, AOrden) + '</div>' + ResumenHtml(AArchivo.Resumen);
  if Length(AArchivo.Lineas) > 0 then
  begin
    Result := Result + LineasHtml(AArchivo.Lineas, ATerminos, SameText(AArchivo.Extension, 'pas'));
  end;
  // Ver todas las coincidencias de este archivo, o volver a la vista resumida.
  if AVerActivo then
  begin
    LUrl := UrlBusqueda(AQ, AModo, ARaiz, ACarpeta, 1, AOrden);
    LEnlace := Tr('Mostrar menos');
  end
  else if AArchivo.TotalLineas > Integer(Length(AArchivo.Lineas)) then
  begin
    LUrl := UrlBusqueda(AQ, AModo, ARaiz, ACarpeta, 1, AOrden);
    LUrl := LUrl + IfThen(Pos('?', LUrl) > 0, '&', '?') + 'ver=' + IntToStr(AArchivo.Id);
    LEnlace := TrF('Ver las %d coincidencias', [AArchivo.TotalLineas]);
  end
  else
    LUrl := '';
  if LUrl <> '' then
    Result := Result + '<p class="ver-mas"><a href="' + TBuscador.EscaparHtml(LUrl) + '" hx-get="' +
      TBuscador.EscaparHtml(LUrl) + '" hx-target="#resultados" hx-push-url="true">' + LEnlace + '</a></p>';
  Result := Result + '<div class="acciones">' + Boton('abrir', '/archivo/abrir?id=' + IntToStr(AArchivo.Id),
    Tr('Abrir en el Explorador')) + EnlaceVer(AArchivo.Id, PrimeraLinea(AArchivo)) + EnlaceDependencias(AArchivo) +
    EnlaceBuscarAqui(AQ, AModo, ARaiz, ExtractFileDir(AArchivo.Ruta), '', AOrden) +
    BotonEditar(AArchivo, PrimeraLinea(AArchivo)) + BotonNotas(AArchivo) + '</div>' + ContenedorNotas(AArchivo) +
    '</article>';
end;

function ResultadoArchivo(const AArchivo: TArchivoEncontrado; const ATerminos: TArray<TTermino>;
  const AQ, AModo, ARaiz: string; const AOrden: string = ''): string;
begin
  Result := '<article class="resultado"><h3>' + TBuscador.ResaltarHtml(AArchivo.Nombre, ATerminos) + '</h3>' +
    '<div class="migas">' + Migas(AArchivo.Ruta, AQ, AModo, ARaiz, AOrden) + '</div>' + ResumenHtml(AArchivo.Resumen) +
    '<div class="meta">' + TBuscador.EscaparHtml(AArchivo.Raiz) + ' · ' +
    IntToStr((AArchivo.Tamano + 1023) div 1024) + ' KB · ' + TBuscador.EscaparHtml(AArchivo.FechaModificacion) + '</div>' +
    '<div class="acciones">' + Boton('abrir', '/archivo/abrir?id=' + IntToStr(AArchivo.Id), Tr('Abrir en el Explorador')) +
    EnlaceVer(AArchivo.Id, 0) + EnlaceDependencias(AArchivo) +
    EnlaceBuscarAqui(AQ, AModo, ARaiz, ExtractFileDir(AArchivo.Ruta), '', AOrden) + BotonEditar(AArchivo, 0) +
    BotonNotas(AArchivo) + '</div>' + ContenedorNotas(AArchivo) + '</article>';
end;

/// <summary>Ultraresumen de la carpeta, bajo sus datos. Vacío si no tiene.</summary>
function ResumenCarpetaHtml(AIdCarpeta: Integer): string;
var
  LTexto: string;
begin
  LTexto := TGeneradorUltraresumen.Texto(AIdCarpeta);
  if LTexto = '' then
    Result := ''
  else
    Result := '<p class="ultraresumen-nodo">' + TBuscador.EscaparHtml(LTexto) + '</p>';
end;

function ResultadoCarpeta(const ACarpeta: TCarpetaEncontrada; const ATerminos: TArray<TTermino>;
  const AQ, AModo, ARaiz: string): string;
begin
  Result := '<article class="resultado"><h3>' + TBuscador.ResaltarHtml(ACarpeta.Nombre, ATerminos) + '</h3>' +
    '<div class="migas">' + Migas(ACarpeta.Ruta, AQ, AModo, ARaiz) + '</div>' +
    '<div class="meta">' + TBuscador.EscaparHtml(ACarpeta.Raiz) + ' · ' +
    TrF('%d archivos indexados', [ACarpeta.NumArchivos]) + '</div>' + ResumenCarpetaHtml(ACarpeta.Id) +
    '<div class="acciones">' + EnlaceBuscarAqui(AQ, AModo, ARaiz, ACarpeta.Ruta) +
    Boton('abrir', '/carpeta/abrir?id=' + IntToStr(ACarpeta.Id), Tr('Abrir en el Explorador')) + '</div></article>';
end;

function ResultadoSemantico(const AResultado: TResultadoSemantico; const AQ, ARaiz: string): string;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Create('es-ES');
  Result := '<article class="resultado"><h3>' + TBuscador.EscaparHtml(ExtractFileName(AResultado.Ruta)) + '</h3>' +
    '<div class="migas">' + Migas(AResultado.Ruta, AQ, ModoSemantica, ARaiz) + '</div>' +
    '<div class="meta">' + SimboloHtml(AResultado.Simbolo) + TrF('Similitud %s · líneas %d–%d',
    [FormatFloat('0.00', AResultado.Similitud, LFormato), AResultado.LineaInicio, AResultado.LineaFin]) + '</div>' +
    '<pre class="fragmento" style="white-space:pre-wrap">' + TBuscador.EscaparHtml(AResultado.Texto) + '</pre>' +
    '<div class="acciones">' + Boton('abrir', '/archivo/abrir?id=' + IntToStr(AResultado.ArchivoId),
    Tr('Abrir en el Explorador')) + '</div></article>';
end;

/// <summary>
/// Resultados de la búsqueda semántica. Sin SemanticaActiva o con Ollama caído, se explica en lugar de fallar.
/// Los filtros de raíz y carpeta se aplican; los operadores de la consulta se tratan como texto libre.
/// </summary>
function FilasSemanticas(const AQ, ARaiz, ACarpeta: string; APagina: Integer; out ATotal: Integer): string;
var
  LBuscador: IBuscadorSemantico;
  LResultados: TArray<TResultadoSemantico>;
  LResultado: TResultadoSemantico;
  LAmbito: TAmbitoBusqueda;
  LSalida: TStringBuilder;
begin
  ATotal := 0;
  if not TAplicacion.Configuracion.SemanticaActiva then
    Exit('<p class="vacio">' + Tr('La búsqueda semántica está desactivada. Pon <code>SemanticaActiva=1</code> ' +
      'en MiGuguel.ini y reinicia el servidor.') + '</p>');

  LAmbito.Raiz := ARaiz;
  LAmbito.Dentro := ACarpeta;
  LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
  try
    LResultados := LBuscador.Buscar(AQ, LAmbito, (APagina - 1) * TamanoPagina, TamanoPagina, ATotal);
  except
    on E: EProveedorOllama do
      Exit('<p class="vacio">' + TrF('No se pudo consultar a Ollama: %s', [TBuscador.EscaparHtml(E.Message)]) + '</p>');
  end;

  if ATotal = 0 then
    Exit('<p class="vacio">' + Tr('No hay fragmentos parecidos. ¿Has indexado algún trabajo con la semántica activa?') +
      '</p>');

  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<p class="resumen">' + TrF('%d fragmentos parecidos, por similitud', [ATotal]) + '</p>');
    for LResultado in LResultados do
      LSalida.Append(ResultadoSemantico(LResultado, AQ, ARaiz));
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Pestaña de un modo sin recuento (semántica e híbrida: contarlas exigiría calcular todos los vectores).</summary>
function PestanaFija(const AModoTab, ARotulo, AQ, AModo, ARaiz, ACarpeta: string; APlano: Boolean): string;
var
  LUrl: string;
begin
  LUrl := UrlBusqueda(AQ, AModoTab, ARaiz, ACarpeta, 1);
  if AModo = AModoTab then
    Result := '<a class="activa" href="' + TBuscador.EscaparHtml(LUrl) + '">'
  else if APlano then
    // Enlace normal: la página entera se vuelve a cargar y el formulario se regenera para el modo nuevo.
    Result := '<a href="' + TBuscador.EscaparHtml(LUrl) + '">'
  else
    Result := '<a href="' + TBuscador.EscaparHtml(LUrl) + '" hx-get="' + TBuscador.EscaparHtml(LUrl) +
      '" hx-target="#resultados" hx-push-url="true">';
  Result := Result + ARotulo + '</a>';
end;

/// <summary>La pestaña «Por intención» usa buscar_por_intencion, del grupo ia: solo si ese grupo está disponible.</summary>
function IntencionDisponible: Boolean;
begin
  Result := (TAplicacion.Configuracion <> nil) and TModulos.Disponible('ia', TAplicacion.Configuracion.Modulos);
end;

/// <summary>
/// Resultados de buscar_por_intencion (la herramienta MCP, sin copiar su lógica): palabras y, con SemanticaActiva=1,
/// significado. Con raíz, solo en el trabajo de esa raíz.
/// </summary>
function FilasIntencion(const AQ, ARaiz: string): string;
var
  LArgumentos: TJSONObject;
  LTrabajo: TTrabajo;
  LTexto: string;
  LError: Boolean;
begin
  if Trim(AQ) = '' then
    Exit('<p class="vacio">' + Tr('Escribe una pregunta, por ejemplo «dónde se valida el NIF».') + '</p>');
  LArgumentos := TJSONObject.Create;
  try
    LArgumentos.AddPair('query', Trim(AQ));
    LArgumentos.AddPair('limit', TJSONNumber.Create(20));
    if ARaiz <> '' then
      for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
        if SameText(IncludeTrailingPathDelimiter(LTrabajo.RutaRaiz), IncludeTrailingPathDelimiter(ARaiz)) then
        begin
          LArgumentos.AddPair('root', LTrabajo.Nombre);
          Break;
        end;
    LTexto := TControladorPaneles.TextoDe('buscar_por_intencion', LArgumentos, LError);
  finally
    LArgumentos.Free;
  end;
  Result := '<p class="aviso-filtro">' + Tr('Por intención: combina las palabras de la pregunta y, con SemanticaActiva=1, ' +
    'su significado. Cada resultado dice qué criterio lo trajo.') + '</p><pre style="white-space:pre-wrap">' +
    TBuscador.EscaparHtml(LTexto) + '</pre>';
end;

/// <summary>Pestañas con su recuento, y el enlace de cada una conserva la búsqueda.</summary>
function Pestanas(const AQ, AModo, ARaiz, ACarpeta: string; const ARecuentos: TRecuentos;
  const AOrden: string = ''): string;

  function Pestana(const ANombre, ARotulo: string; ACantidad: Integer): string;
  var
    LUrl: string;
  begin
    // El orden solo sirve a contenido y archivos: en las demás pestañas no se arrastra.
    LUrl := UrlBusqueda(AQ, ANombre, ARaiz, ACarpeta, 1,
      IfThen((ANombre = ModoContenido) or (ANombre = ModoArchivos), AOrden, ''));
    if ANombre = AModo then
      Result := '<a class="activa" href="' + TBuscador.EscaparHtml(LUrl) + '">'
    else if (AModo = ModoPreguntar) or (AModo = ModoEjemplo) then
      // Saliendo de «Preguntar» o de «Por ejemplo» el formulario debe cambiar (deja de ser solo Intro): se recarga la página.
      Result := '<a href="' + TBuscador.EscaparHtml(LUrl) + '">'
    else
      Result := '<a href="' + TBuscador.EscaparHtml(LUrl) + '" hx-get="' + TBuscador.EscaparHtml(LUrl) +
        '" hx-target="#resultados" hx-push-url="true">';
    Result := Result + ARotulo + ' <span class="cuenta">(' + IntToStr(ACantidad) + ')</span></a>';
  end;

var
  LPlano: Boolean;
begin
  LPlano := (AModo = ModoPreguntar) or (AModo = ModoEjemplo);
  Result := '<nav class="pestanas">' +
    Pestana(ModoContenido, Tr('Contenido'), ARecuentos.Contenido) +
    Pestana(ModoArchivos, Tr('Archivos'), ARecuentos.Archivos) +
    Pestana(ModoCarpetas, Tr('Carpetas'), ARecuentos.Carpetas) +
    PestanaFija(ModoUsos, Tr('Usos'), AQ, AModo, ARaiz, ACarpeta, LPlano) +
    // «Por ejemplo» cambia el campo de búsqueda por un cuadro de texto: siempre es un enlace normal.
    PestanaFija(ModoEjemplo, Tr('Por ejemplo'), AQ, AModo, ARaiz, ACarpeta, True) +
    PestanaFija(ModoSemantica, Tr('Semántica'), AQ, AModo, ARaiz, ACarpeta, LPlano) +
    PestanaFija(ModoHibrido, Tr('Híbrida'), AQ, AModo, ARaiz, ACarpeta, LPlano) +
    IfThen(IntencionDisponible, PestanaFija(ModoIntencion, Tr('Por intención'), AQ, AModo, ARaiz, ACarpeta, LPlano), '') +
    // «Preguntar» siempre es un enlace normal: su formulario no se actualiza con las respuestas parciales de htmx.
    PestanaFija(ModoPreguntar, Tr('Preguntar'), AQ, AModo, ARaiz, ACarpeta, True) + '</nav>';
end;

function Paginacion(const AQ, AModo, ARaiz, ACarpeta: string; APagina, ATotal: Integer;
  const AOrden: string = ''): string;
var
  LPaginas: Integer;
  LAnterior, LSiguiente: string;

  function Enlace(APaginaDestino: Integer; const ATexto: string): string;
  var
    LUrl: string;
  begin
    LUrl := UrlBusqueda(AQ, AModo, ARaiz, ACarpeta, APaginaDestino, AOrden);
    Result := '<a class="accion" href="' + TBuscador.EscaparHtml(LUrl) + '" hx-get="' + TBuscador.EscaparHtml(LUrl) +
      '" hx-target="#resultados" hx-push-url="true">' + ATexto + '</a>';
  end;

begin
  LPaginas := (ATotal + TamanoPagina - 1) div TamanoPagina;
  if LPaginas <= 1 then
    Exit('');
  LAnterior := '';
  LSiguiente := '';
  if APagina > 1 then
    LAnterior := Enlace(APagina - 1, Tr('Anterior'));
  if APagina < LPaginas then
    LSiguiente := Enlace(APagina + 1, Tr('Siguiente'));
  Result := '<div class="paginas">' + LAnterior + '<span>' + TrF('Página %d de %d', [APagina, LPaginas]) + '</span>' +
    LSiguiente + '</div>';
end;

function EtiquetaOrden(AOrden: TOrdenResultados): string;
begin
  case AOrden of
    orNombre: Result := Tr('Nombre');
    orFecha: Result := Tr('Fecha (más reciente)');
    orTamano: Result := Tr('Tamaño (más grande)');
  else
    Result := Tr('Relevancia');
  end;
end;

/// <summary>
/// Selector «Ordenar por» junto al resumen. Es un formulario GET que htmx envía al cambiar la opción y que conserva
/// la búsqueda (q, modo, raiz y carpeta); la página vuelve a la primera. Sin JavaScript, el botón de la etiqueta noscript.
/// </summary>
function SelectorOrden(const AQ, AModo, ARaiz, ACarpeta: string; AOrden: TOrdenResultados): string;
var
  LOrden: TOrdenResultados;
  LOpciones: string;
begin
  LOpciones := '';
  for LOrden := Low(TOrdenResultados) to High(TOrdenResultados) do
  begin
    LOpciones := LOpciones + '<option value="' + TextoDeOrden(LOrden) + '"';
    if LOrden = AOrden then
      LOpciones := LOpciones + ' selected';
    LOpciones := LOpciones + '>' + EtiquetaOrden(LOrden) + '</option>';
  end;
  Result := '<form class="orden" action="/buscar" method="get" hx-get="/buscar" hx-target="#resultados" ' +
    'hx-push-url="true" hx-trigger="change">' +
    '<input type="hidden" name="q" value="' + TBuscador.EscaparHtml(AQ) + '">' +
    '<input type="hidden" name="modo" value="' + TBuscador.EscaparHtml(AModo) + '">' +
    '<input type="hidden" name="raiz" value="' + TBuscador.EscaparHtml(ARaiz) + '">' +
    '<input type="hidden" name="carpeta" value="' + TBuscador.EscaparHtml(ACarpeta) + '">' +
    '<label>' + Tr('Ordenar por') + ' <select name="orden">' + LOpciones + '</select></label>' +
    '<noscript><button type="submit">' + Tr('Ordenar') + '</button></noscript></form>';
end;

/// <summary>Un resultado híbrido: las líneas por palabras clave (si las hay) y el fragmento semántico (si lo hay).</summary>
function ResultadoHibrido(const AArchivo: TArchivoEncontrado; ATieneFragmento: Boolean;
  const AFragmento: TResultadoSemantico; const ATerminos: TArray<TTermino>; const AQ, ARaiz: string): string;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Create('es-ES');
  Result := '<article class="resultado"><h3>' + TBuscador.ResaltarHtml(AArchivo.Nombre, ATerminos) + '</h3>' +
    '<div class="migas">' + Migas(AArchivo.Ruta, AQ, ModoHibrido, ARaiz) + '</div>';
  if Length(AArchivo.Lineas) > 0 then
  begin
    Result := Result + LineasHtml(AArchivo.Lineas, ATerminos, SameText(AArchivo.Extension, 'pas'));
  end;
  if ATieneFragmento then
    Result := Result + '<div class="meta">' + SimboloHtml(AFragmento.Simbolo) +
      TrF('Fragmento parecido · similitud %s · líneas %d–%d', [FormatFloat('0.00', AFragmento.Similitud, LFormato),
      AFragmento.LineaInicio, AFragmento.LineaFin]) + '</div>' +
      '<pre class="fragmento" style="white-space:pre-wrap">' + TBuscador.EscaparHtml(AFragmento.Texto) + '</pre>';
  Result := Result + '<div class="acciones">' + Boton('abrir', '/archivo/abrir?id=' + IntToStr(AArchivo.Id),
    Tr('Abrir en el Explorador')) + '</div></article>';
end;

/// <summary>
/// Resultados híbridos: fusiona el ranking por palabras clave con el semántico (RRF) y pagina el resultado.
/// Si la semántica no está disponible, muestra solo palabras clave y lo indica.
/// </summary>
function FilasHibridas(const AQ, ARaiz, ACarpeta: string; AConsulta: TConsulta; APagina: Integer): string;
var
  LIdsPalabras, LIdsSemanticos, LFusion, LPaginaIds: TArray<Integer>;
  LFragmentos: TDictionary<Integer, TResultadoSemantico>;
  LBuscador: IBuscadorSemantico;
  LResultadosSemanticos: TArray<TResultadoSemantico>;
  LResultado: TResultadoSemantico;
  LArchivos: TArray<TArchivoEncontrado>;
  LArchivo: TArchivoEncontrado;
  LAmbito: TAmbitoBusqueda;
  LFragmento: TResultadoSemantico;
  LAviso: string;
  LTieneFragmento: Boolean;
  LTotalSemanticos: Integer;
  LInicio, LCuenta, I: Integer;
  LSalida: TStringBuilder;
begin
  LIdsPalabras := TBuscador.IdsContenido(AConsulta);

  LFragmentos := TDictionary<Integer, TResultadoSemantico>.Create;
  try
    LIdsSemanticos := nil;
    if not TAplicacion.Configuracion.SemanticaActiva then
      LAviso := Tr('Búsqueda semántica desactivada: resultados solo por palabras clave.')
    else
    begin
      LAmbito.Raiz := ARaiz;
      LAmbito.Dentro := ACarpeta;
      LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
      try
        LResultadosSemanticos := LBuscador.Buscar(AQ, LAmbito, 0, CandidatosSemanticos, LTotalSemanticos);
        // Un solo fragmento por archivo: el más parecido, que es el primero que aparece.
        for LResultado in LResultadosSemanticos do
          if not LFragmentos.ContainsKey(LResultado.ArchivoId) then
          begin
            LFragmentos.Add(LResultado.ArchivoId, LResultado);
            LIdsSemanticos := LIdsSemanticos + [LResultado.ArchivoId];
          end;
      except
        on E: EProveedorOllama do
          LAviso := TrF('Semántica no disponible (%s): resultados solo por palabras clave.', [E.Message]);
      end;
    end;

    LFusion := FusionarRankings([LIdsPalabras, LIdsSemanticos]);
    LSalida := TStringBuilder.Create;
    try
      if LAviso <> '' then
        LSalida.Append('<p class="resumen">' + TBuscador.EscaparHtml(LAviso) + '</p>');
      if Length(LFusion) = 0 then
      begin
        LSalida.Append('<p class="vacio">' + TrF('No hay resultados para «%s».', [TBuscador.EscaparHtml(AQ)]) + '</p>');
        Exit(LSalida.ToString);
      end;

      LInicio := (APagina - 1) * TamanoPagina;
      if LInicio >= Integer(Length(LFusion)) then
        LInicio := 0;
      LCuenta := Integer(Length(LFusion)) - LInicio;
      if LCuenta > TamanoPagina then
        LCuenta := TamanoPagina;
      LPaginaIds := Copy(LFusion, LInicio, LCuenta);

      LArchivos := TBuscador.ArchivosConLineas(LPaginaIds, AConsulta);
      LSalida.Append('<p class="resumen">' + TrF('Fusión de palabras clave y semántica, %d archivos',
        [Integer(Length(LFusion))]) + '</p>');
      for I := 0 to Integer(Length(LArchivos)) - 1 do
      begin
        LArchivo := LArchivos[I];
        LTieneFragmento := LFragmentos.TryGetValue(LArchivo.Id, LFragmento);
        LSalida.Append(ResultadoHibrido(LArchivo, LTieneFragmento, LFragmento, AConsulta.TerminosLibres, AQ, ARaiz));
      end;
      LSalida.Append(Paginacion(AQ, ModoHibrido, ARaiz, ACarpeta, APagina, Integer(Length(LFusion))));
      Result := LSalida.ToString;
    finally
      LSalida.Free;
    end;
  finally
    LFragmentos.Free;
  end;
end;

/// <summary>Una fuente de la respuesta: el fragmento que se le dio al modelo, con su número, su rutina y su archivo.</summary>
function ResultadoFuente(ANumero: Integer; const AFuente: TResultadoSemantico): string;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Create('es-ES');
  Result := '<article class="resultado fuente" id="fuente-' + IntToStr(ANumero) + '"><h3>[' + IntToStr(ANumero) + '] ' +
    TBuscador.EscaparHtml(ExtractFileName(AFuente.Ruta)) + '</h3>' +
    '<div class="migas">' + TBuscador.EscaparHtml(AFuente.Ruta) + '</div>' +
    '<div class="meta">' + SimboloHtml(AFuente.Simbolo) + TrF('líneas %d–%d · similitud %s', [AFuente.LineaInicio,
    AFuente.LineaFin, FormatFloat('0.00', AFuente.Similitud, LFormato)]) + '</div>' +
    '<details><summary>' + Tr('Ver fragmento') + '</summary><pre class="fragmento">' + TBuscador.EscaparHtml(AFuente.Texto) +
    '</pre></details>' +
    '<div class="acciones">' + Boton('abrir', '/archivo/abrir?id=' + IntToStr(AFuente.ArchivoId),
    Tr('Abrir en el Explorador')) + '</div></article>';
end;

/// <summary>Las preguntas y respuestas anteriores de la conversación, en pequeño, con sus fuentes plegadas.</summary>
function TurnosPreviosHtml(const AHistorial: TArray<TTurnoPregunta>): string;
var
  LTurno: TTurnoPregunta;
  LFuente: string;
begin
  Result := '';
  for LTurno in AHistorial do
  begin
    Result := Result + '<section class="turno"><h3 class="pregunta-previa">' + TBuscador.EscaparHtml(LTurno.Pregunta) +
      '</h3>' + MarkdownAHtml(LTurno.Respuesta);
    if Length(LTurno.Fuentes) > 0 then
    begin
      Result := Result + '<details><summary>' + TrF('Fuentes (%d)', [Integer(Length(LTurno.Fuentes))]) + '</summary><ul>';
      for LFuente in LTurno.Fuentes do
        Result := Result + '<li>' + TBuscador.EscaparHtml(LFuente) + '</li>';
      Result := Result + '</ul></details>';
    end;
    Result := Result + '</section>';
  end;
end;

/// <summary>
/// «Preguntar al código»: la respuesta del modelo y, debajo, las fuentes en las que se basa. El modelo solo se
/// consulta con AEjecutar (al enviar el formulario), no al abrir la pestaña. Si Ollama falla, se explica en la página.
/// </summary>
function FilasPreguntar(const AQ, ARaiz, ACarpeta, ACid: string; AEjecutar: Boolean): string;
var
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LRespuesta: TRespuestaPregunta;
  LHistorial: TArray<TTurnoPregunta>;
  LTurno: TTurnoPregunta;
  LSalida: TStringBuilder;
  I: Integer;
begin
  if not TAplicacion.Configuracion.SemanticaActiva then
    Exit('<p class="vacio">' + Tr('«Preguntar» necesita la búsqueda semántica. Pon <code>SemanticaActiva=1</code> ' +
      'en MiGuguel.ini y reinicia el servidor.') + '</p>');
  if not AEjecutar then
    Exit('<p class="vacio">' + TrF('Escribe una pregunta y pulsa Intro. El modelo <code>%s</code> responderá con los ' +
      'fragmentos más parecidos de tu código, y verás en cuáles se basa.', [TBuscador.EscaparHtml(TAplicacion.ModeloChat)]) +
      '</p>');

  LAmbito.Raiz := ARaiz;
  LAmbito.Dentro := ACarpeta;
  LHistorial := TAplicacion.Conversaciones.Historial(ACid);
  LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
  try
    LRespuesta := TPreguntador.PreguntarConCarpetas(LBuscador, TAplicacion.ProveedorChat, TAplicacion.Proveedor, AQ,
      LAmbito, LHistorial);
  except
    on E: EProveedorOllama do
      Exit('<p class="vacio">' + TrF('No se pudo consultar a Ollama: %s', [TBuscador.EscaparHtml(E.Message)]) + '</p>');
  end;

  if Length(LRespuesta.Fuentes) = 0 then
    Exit('<p class="vacio">' + Tr('No encontré fragmentos relacionados con la pregunta. ¿Has indexado algún trabajo ' +
      'con «Generar embeddings» activado?') + '</p>');

  LSalida := TStringBuilder.Create;
  try
    if Length(LHistorial) > 0 then
      LSalida.Append('<p class="nueva-conversacion"><a href="/buscar?modo=preguntar">' + Tr('Nueva conversación') +
        '</a> · ' + TrF('%d pregunta(s) anteriores en esta conversación', [Integer(Length(LHistorial))]) + '</p>')
        .Append(TurnosPreviosHtml(LHistorial));
    LSalida.Append('<section class="respuesta"><h2>').Append(IfThen(Length(LHistorial) > 0, TBuscador.EscaparHtml(AQ),
      Tr('Respuesta'))).Append('</h2>').Append(MarkdownAHtml(LRespuesta.Texto));
    LSalida.Append('<p class="meta">').Append(TrF('Modelo %s · basada en %d fragmentos. Es un resumen automático: ' +
      'comprueba las fuentes.', [TBuscador.EscaparHtml(TAplicacion.ModeloChat), Integer(Length(LRespuesta.Fuentes))]))
      .Append('</p></section>');
    LSalida.Append('<h2 class="fuentes-titulo">' + Tr('Fuentes') + '</h2>');
    for I := 0 to Integer(Length(LRespuesta.Fuentes)) - 1 do
      LSalida.Append(ResultadoFuente(I + 1, LRespuesta.Fuentes[I]));
    Result := LSalida.ToString;

    // La pregunta pasa a formar parte de la conversación para las siguientes.
    LTurno.Pregunta := AQ;
    LTurno.Respuesta := LRespuesta.Texto;
    SetLength(LTurno.Fuentes, Length(LRespuesta.Fuentes));
    for I := 0 to Integer(Length(LRespuesta.Fuentes)) - 1 do
      LTurno.Fuentes[I] := LRespuesta.Fuentes[I].Ruta + ':' + IntToStr(LRespuesta.Fuentes[I].LineaInicio) + '-' +
        IntToStr(LRespuesta.Fuentes[I].LineaFin);
    TAplicacion.Conversaciones.Agregar(ACid, LTurno);
  finally
    LSalida.Free;
  end;
end;

/// <summary>Posición de APos (1..) como palabra completa: no pegada a otra palabra y no precedida de '-' (excluida).</summary>
function EsInicioDeTermino(const AQ: string; APos, ALongitud: Integer): Boolean;
var
  LAntes, LDespues: Char;
begin
  LAntes := ' ';
  if APos > 1 then
    LAntes := AQ[APos - 1];
  LDespues := ' ';
  if APos + ALongitud <= Length(AQ) then
    LDespues := AQ[APos + ALongitud];
  Result := (LAntes <> '-') and not CharInSet(LAntes, ['A'..'Z', 'a'..'z', '0'..'9', '_']) and
    not CharInSet(LDespues, ['A'..'Z', 'a'..'z', '0'..'9', '_']);
end;

/// <summary>
/// La consulta con su primer término libre cambiado por ANuevo. Solo cambia la palabra completa que aparece en el texto
/// original (sin distinguir mayúsculas), así que los operadores y los filtros se conservan tal cual.
/// </summary>
function SustituirTermino(const AQ, ATermino, ANuevo: string): string;
var
  LMinusculas, LBuscado: string;
  LPos: Integer;
begin
  LMinusculas := LowerCase(AQ);
  LBuscado := LowerCase(ATermino);
  LPos := PosEx(LBuscado, LMinusculas, 1);
  while (LPos > 0) and not EsInicioDeTermino(AQ, LPos, Length(LBuscado)) do
    LPos := PosEx(LBuscado, LMinusculas, LPos + 1);
  if LPos = 0 then
    Exit(ANuevo);
  Result := Copy(AQ, 1, LPos - 1) + ANuevo + Copy(AQ, LPos + Length(LBuscado), MaxInt);
end;

/// <summary>
/// «¿Quisiste decir…?» para una búsqueda de contenido o archivos sin resultados. Hasta MaxSugerencias enlaces a la misma
/// búsqueda con el primer término libre sustituido por un nombre parecido del índice.
/// </summary>
function SugerenciaHtml(const AQ, AModo, ARaiz, ACarpeta: string; const AConsulta: TConsulta): string;
var
  LTerminos: TArray<TTermino>;
  LTermino: string;
  LSugerencias: TArray<string>;
  LSalida: TStringBuilder;
  I, LUltimo: Integer;
begin
  Result := '';
  LTerminos := AConsulta.TerminosLibres;
  if Length(LTerminos) = 0 then
    Exit;
  LTermino := LTerminos[0].Texto;
  LSugerencias := MejoresSugerencias(LTermino, TBuscador.CandidatosSugerencia(LTermino), MaxSugerencias);
  if Length(LSugerencias) = 0 then
    Exit;

  LSalida := TStringBuilder.Create;
  try
    // La lista de enlaces («a, b o c») va dentro de la frase traducida.
    LUltimo := Integer(Length(LSugerencias)) - 1;
    for I := 0 to LUltimo do
    begin
      if I > 0 then
        if I = LUltimo then
          LSalida.Append(' ' + Tr('o') + ' ')
        else
          LSalida.Append(', ');
      LSalida.Append(EnlaceBuscarAqui(SustituirTermino(AQ, LTermino, LSugerencias[I]), AModo, ARaiz, ACarpeta,
        TBuscador.EscaparHtml(LSugerencias[I])));
    end;
    Result := '<p class="sugerencia">' + TrF('¿Quisiste decir %s?', [LSalida.ToString]) + '</p>';
  finally
    LSalida.Free;
  end;
end;

function Chip(const ATexto, AQuitarUrl: string): string;
begin
  Result := '<span class="chip">' + TBuscador.EscaparHtml(ATexto) + ' <a href="' +
    TBuscador.EscaparHtml(AQuitarUrl) + '" hx-get="' + TBuscador.EscaparHtml(AQuitarUrl) +
    '" hx-target="#resultados" hx-push-url="true" title="' + Tr('Quitar') + '">✕</a></span>';
end;

/// <summary>Valor del último filtro AClave: de la consulta, tal como se escribió (7d, 2024-01-01...), o vacío.</summary>
function ValorDeFiltro(const AQ, AClave: string): string;
var
  LTermino: string;
begin
  Result := '';
  for LTermino in AQ.Split([' ']) do
    if SameText(Copy(LTermino, 1, Length(AClave) + 1), AClave + ':') then
      Result := Copy(LTermino, Length(AClave) + 2, MaxInt);
end;

/// <summary>
/// Los campos Desde y Hasta del formulario fijan la fecha exacta de la consulta. Un campo vacío no quita nada: para
/// quitar un filtro activo se usa su chip. No se aplica a Preguntar ni a Por ejemplo.
/// </summary>
function AplicarFechasFormulario(ARequest: TWebRequest; const AQ, AModoPedido: string): string;
begin
  Result := AQ;
  if (AModoPedido = ModoPreguntar) or (AModoPedido = ModoEjemplo) then
    Exit;
  Result := PonerFiltroFecha(Result, 'desde', ParametroConsulta(ARequest, 'desde'));
  Result := PonerFiltroFecha(Result, 'hasta', ParametroConsulta(ARequest, 'hasta'));
end;

function FormularioBusqueda(const AQ, AModo, ARaiz, ACarpeta, ACid: string): string;
var
  LRaices: TArray<TTrabajo>;
  LTrabajo: TTrabajo;
  LOpciones, LDisparador, LMarcador, LBoton, LIr, LCampo, LFechas: string;
begin
  LRaices := TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion);
  LOpciones := '<option value="">' + Tr('Todas las raíces') + '</option>';
  for LTrabajo in LRaices do
  begin
    // Los trabajos ocultos no se ofrecen como ámbito de búsqueda.
    if not LTrabajo.Visible then
      Continue;
    LOpciones := LOpciones + '<option value="' + TBuscador.EscaparHtml(LTrabajo.Nombre) + '"';
    if SameText(LTrabajo.Nombre, ARaiz) then
      LOpciones := LOpciones + ' selected';
    LOpciones := LOpciones + '>' + TBuscador.EscaparHtml(LTrabajo.Nombre) + '</option>';
  end;

  // Buscar responde mientras escribes. Preguntar no: cada respuesta del modelo tarda, así que solo se envía con
  // Intro o el botón, y el campo oculto «go» marca que hay que consultar al modelo.
  if AModo = ModoPreguntar then
  begin
    LDisparador := 'submit';
    LMarcador := Tr('Pregunta algo sobre tu código, por ejemplo: ¿cómo se calcula el IVA de una factura?');
    LBoton := Tr('Preguntar');
    // El id de la conversación viaja en cada pregunta: así el servidor recuerda las anteriores.
    LIr := '<input type="hidden" name="go" value="1"><input type="hidden" name="cid" value="' +
      TBuscador.EscaparHtml(ACid) + '">';
  end
  else if AModo = ModoEjemplo then
  begin
    LDisparador := 'submit';
    LMarcador := Tr('Pega aquí un trozo de código (una rutina, un bloque...) y se buscan los parecidos');
    LBoton := Tr('Buscar parecidos');
    LIr := '<input type="hidden" name="go" value="1">';
  end
  else
  begin
    LDisparador := 'submit, change, keyup changed delay:300ms';
    LMarcador := Tr('Buscar en el código: palabras, &quot;frase&quot;, -excluir, OR, archivo:..., ext:pas');
    LBoton := Tr('Buscar');
    LIr := '';
  end;

  LFechas := '';
  if (AModo <> ModoPreguntar) and (AModo <> ModoEjemplo) then
    LFechas := '<label class="campo-fecha">' + Tr('Desde') + ' <input type="date" name="desde" value="' +
      FechaExactaEnConsulta(AQ, 'desde') + '"></label>' +
      '<label class="campo-fecha">' + Tr('Hasta') + ' <input type="date" name="hasta" value="' +
      FechaExactaEnConsulta(AQ, 'hasta') + '"></label>';

  if AModo = ModoEjemplo then
    LCampo := '<textarea name="q" rows="7" spellcheck="false" placeholder="' + LMarcador + '" autofocus>' +
      TBuscador.EscaparHtml(AQ) + '</textarea>'
  else
    LCampo := '<input type="search" name="q" value="' + TBuscador.EscaparHtml(AQ) +
      '" placeholder="' + LMarcador + '" autocomplete="off" autofocus>';

  Result := '<form id="buscador" class="buscador" action="/buscar" method="get" hx-get="/buscar" ' +
    'hx-target="#resultados" hx-push-url="true" hx-trigger="' + LDisparador + '">' +
    '<div class="caja">' + LCampo +
    '<button type="submit">' + LBoton + '</button><span class="indicador">' + Tr('Pensando…') + '</span></div>' + LIr +
    '<div class="ambito">' +
    '<select name="raiz" aria-label="' + Tr('Raíz') + '">' + LOpciones + '</select>' +
    '<input name="carpeta" list="sugerencias" value="' + TBuscador.EscaparHtml(ACarpeta) +
    '" placeholder="' + Tr('Dentro de la carpeta') + '" autocomplete="off" hx-get="/carpetas/sugerir" ' +
    'hx-trigger="keyup changed delay:300ms" hx-target="#sugerencias" hx-swap="innerHTML">' +
    '<datalist id="sugerencias"></datalist>' +
    LFechas +
    '<input type="hidden" name="modo" value="' + TBuscador.EscaparHtml(AModo) + '">' +
    '</div></form>';
end;

/// <summary>
/// «Buscar por ejemplo»: con un trozo de código pegado, muestra fragmentos parecidos por significado (si la semántica
/// está activa) y archivos que contienen los mismos identificadores distintivos. Se calcula al enviar el formulario.
/// </summary>
function FilasEjemplo(const AEjemplo, ARaiz, ACarpeta: string; AConsulta: TConsulta;
  const AIdentificadores: TArray<string>; APagina, AVer: Integer; out ATotal: Integer): string;
var
  LSalida: TStringBuilder;
  LBuscador: IBuscadorSemantico;
  LResultados: TArray<TResultadoSemantico>;
  LResultado: TResultadoSemantico;
  LAmbito: TAmbitoBusqueda;
  LArchivos: TArray<TArchivoEncontrado>;
  LArchivo: TArchivoEncontrado;
  LIdentificador: string;
  LTotalSemantico: Integer;
begin
  ATotal := 0;
  if Length(AIdentificadores) = 0 then
    Exit('<p class="vacio">' + Tr('Pega un trozo de código con algún identificador (nombres de rutinas, clases, ' +
      'variables...) y pulsa «Buscar parecidos».') + '</p>');

  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('<p class="resumen">' + Tr('Identificadores del ejemplo usados en la búsqueda:') + ' ');
    for LIdentificador in AIdentificadores do
      LSalida.Append('<code>').Append(TBuscador.EscaparHtml(LIdentificador)).Append('</code> ');
    LSalida.Append('</p>');

    // Parecidos por significado: solo en la primera página y con la semántica activa.
    if APagina = 1 then
    begin
      if not TAplicacion.Configuracion.SemanticaActiva then
        LSalida.Append('<p class="meta">' + Tr('Con <code>SemanticaActiva=1</code> también se mostrarían los ' +
          'fragmentos parecidos por significado.') + '</p>')
      else
      begin
        LAmbito.Raiz := ARaiz;
        LAmbito.Dentro := ACarpeta;
        LBuscador := TBuscadorSemantico.Create(TAplicacion.Proveedor);
        try
          LResultados := LBuscador.Buscar(Copy(AEjemplo, 1, MaxEjemplo), LAmbito, 0, 8, LTotalSemantico);
          if Length(LResultados) > 0 then
          begin
            LSalida.Append('<h2>' + Tr('Fragmentos parecidos por significado') + '</h2>');
            for LResultado in LResultados do
              LSalida.Append(ResultadoSemantico(LResultado, AEjemplo, ARaiz));
          end;
        except
          on E: EProveedorOllama do
            LSalida.Append('<p class="meta">' + TrF('No se pudo consultar a Ollama: %s', [TBuscador.EscaparHtml(E.Message)]) +
              '</p>');
        end;
      end;
    end;

    LSalida.Append('<h2>' + Tr('Archivos con los mismos identificadores') + '</h2>');
    LArchivos := TBuscador.Contenido(AConsulta, APagina, ATotal, AVer);
    if Length(LArchivos) = 0 then
      LSalida.Append('<p class="vacio">' + Tr('Ningún archivo contiene esos identificadores.') + '</p>');
    for LArchivo in LArchivos do
      LSalida.Append(ResultadoContenido(LArchivo, AConsulta.TerminosLibres, AEjemplo, ModoEjemplo, ARaiz, ACarpeta,
        LArchivo.Id = AVer));
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Archivos que ya se abrieron con esta consulta, arriba de los resultados.</summary>
function AbiertosAntesHtml(const AQ: string): string;
var
  LSugeridos: TArray<TSugerenciaClic>;
  LSugerencia: TSugerenciaClic;
begin
  LSugeridos := TClics.Sugeridos(AQ, 5);
  if Length(LSugeridos) = 0 then
    Exit('');
  Result := '<section class="abiertos-antes"><h2 class="meta">' + Tr('Abriste antes con esta búsqueda') + '</h2><ul>';
  for LSugerencia in LSugeridos do
    Result := Result + '<li><a href="/archivo/ver?id=' + IntToStr(LSugerencia.ArchivoId) + '">' +
      TBuscador.EscaparHtml(LSugerencia.Nombre) + '</a> <span class="meta">' +
      TBuscador.EscaparHtml(LSugerencia.Ruta) + ' · ' + TrF('%d veces', [LSugerencia.Veces]) + '</span></li>';
  Result := Result + '</ul></section>';
end;

class procedure TControladorBuscar.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LQ, LModoPedido, LRaiz, LCarpeta, LModo, LResumen, LFragmento, LCuerpo: string;
  LPagina, LTotal, LVer: Integer;
  LConsulta: TConsulta;
  LTerminos: TArray<TTermino>;
  LRecuentos: TRecuentos;
  LArchivos: TArray<TArchivoEncontrado>;
  LCarpetas: TArray<TCarpetaEncontrada>;
  LReloj: TStopwatch;
  LSegundos: Double;
  LFormatoDecimal: TFormatSettings;
  LFilas: TStringBuilder;
  LArchivo: TArchivoEncontrado;
  LCarpetaItem: TCarpetaEncontrada;
  LVacio: Boolean;
  LEsHtmx: Boolean;
  LCid: string;
  LAviso: string;
  LIdentificadoresEjemplo: TArray<string>;
  LOrden: TOrdenResultados;
  // Orden que se arrastra en los enlaces (vacío si el modo no admite orden o es la relevancia).
  LOrdenUrl, LSelector: string;
begin
  LReloj := TStopwatch.StartNew;
  LQ := Trim(ParametroConsulta(ARequest, 'q'));
  LModoPedido := ParametroConsulta(ARequest, 'modo');
  LQ := AplicarFechasFormulario(ARequest, LQ, LModoPedido);
  LRaiz := Trim(ParametroConsulta(ARequest, 'raiz'));
  LCarpeta := Trim(ParametroConsulta(ARequest, 'carpeta'));
  LPagina := StrToIntDef(ParametroConsulta(ARequest, 'pagina'), 1);
  LVer := StrToIntDef(ParametroConsulta(ARequest, 'ver'), 0);
  // Id de la conversación de «Preguntar»: si no llega uno válido, se abre una conversación nueva.
  LCid := Trim(ParametroConsulta(ARequest, 'cid'));
  if not TAlmacenConversaciones.IdValido(LCid) then
    LCid := TAlmacenConversaciones.NuevoId;
  if LPagina < 1 then
    LPagina := 1;

  LConsulta := TParserConsulta.Analizar(LQ);
  LConsulta.AplicarAmbito(LRaiz, LCarpeta);
  LModo := ModoEfectivo(LModoPedido, LConsulta);
  // «orden» solo se aplica a contenido y archivos; cualquier otro valor da la relevancia.
  LOrden := OrdenDeTexto(ParametroConsulta(ARequest, 'orden'));
  LOrdenUrl := '';
  if (LModo = ModoContenido) or (LModo = ModoArchivos) then
    LOrdenUrl := TextoDeOrden(LOrden);
  LTerminos := LConsulta.TerminosLibres;
  LVacio := (LQ = '') and (LRaiz = '') and (LCarpeta = '');
  // «Por ejemplo»: lo que se busca no es el texto pegado sino sus identificadores más distintivos.
  LIdentificadoresEjemplo := nil;
  if LModo = ModoEjemplo then
  begin
    LIdentificadoresEjemplo := TEjemplo.Identificadores(LQ, 8);
    LConsulta := TParserConsulta.Analizar(TEjemplo.ConsultaPalabras(LIdentificadoresEjemplo));
    LConsulta.AplicarAmbito(LRaiz, LCarpeta);
    LTerminos := LConsulta.TerminosLibres;
  end;

  LFilas := TStringBuilder.Create;
  try
    if LVacio and (LModo = ModoPreguntar) then
      LFilas.Append(FilasPreguntar('', '', '', '', False))
    else if LVacio and (LModo = ModoEjemplo) then
      LFilas.Append(FilasEjemplo('', '', '', LConsulta, nil, 1, 0, LTotal))
    else if LVacio then
      // data-aviso: busquedas.js reconoce este aviso por la marca, no por su texto (que cambia con el idioma).
      LFilas.Append('<p class="vacio" data-aviso="sin-consulta">' + Tr('Escribe algo para buscar. Por ejemplo: ' +
        '<code>cliente</code>, <code>"inherited Create" -test ext:pas</code>, <code>archivo:uCliente*</code> o, para un ' +
        'símbolo de un tipo concreto, <code>sym:TCliente* tipo:clase</code> (tipos: clase, record, interfaz, function, ' +
        'procedure, property, const, type...). Filtros de fecha y tamaño: <code>desde:7d</code>, <code>hasta:2023-12</code>, ' +
        '<code>tam:&gt;100k</code>.') + '</p>')
    else
    begin
      LRecuentos := TBuscador.Recuentos(LConsulta);
      LFilas.Append(Pestanas(LQ, LModo, LRaiz, LCarpeta, LRecuentos, LOrdenUrl));
      LFilas.Append('<div class="ambito-activo">');
      if LRaiz <> '' then
        LFilas.Append(Chip(TrF('Raíz: %s', [LRaiz]), UrlBusqueda(LQ, LModo, '', LCarpeta, 1, LOrdenUrl)));
      if LCarpeta <> '' then
        LFilas.Append(Chip(TrF('Dentro de: %s', [LCarpeta]), UrlBusqueda(LQ, LModo, LRaiz, '', 1, LOrdenUrl)));
      if ValorDeFiltro(LQ, 'desde') <> '' then
        LFilas.Append(Chip(TrF('Desde: %s', [ValorDeFiltro(LQ, 'desde')]),
          UrlBusqueda(QuitarFiltroFecha(LQ, 'desde', False), LModo, LRaiz, LCarpeta, 1, LOrdenUrl)));
      if ValorDeFiltro(LQ, 'hasta') <> '' then
        LFilas.Append(Chip(TrF('Hasta: %s', [ValorDeFiltro(LQ, 'hasta')]),
          UrlBusqueda(QuitarFiltroFecha(LQ, 'hasta', False), LModo, LRaiz, LCarpeta, 1, LOrdenUrl)));
      LFilas.Append('</div>');
      for LAviso in LConsulta.Avisos do
        LFilas.Append('<p class="aviso-filtro">' + TBuscador.EscaparHtml(LAviso) + '</p>');

      LTotal := 0;
      if LModo = ModoSemantica then
      begin
        LFilas.Append(FilasSemanticas(LQ, LRaiz, LCarpeta, LPagina, LTotal));
        if LTotal > 0 then
          LFilas.Append(EnlaceExportar(LQ, LModo, LRaiz, LCarpeta));
        LFilas.Append(Paginacion(LQ, LModo, LRaiz, LCarpeta, LPagina, LTotal));
      end
      else if LModo = ModoHibrido then
        LFilas.Append(FilasHibridas(LQ, LRaiz, LCarpeta, LConsulta, LPagina))
      else if LModo = ModoPreguntar then
        LFilas.Append(FilasPreguntar(LQ, LRaiz, LCarpeta, LCid, ParametroConsulta(ARequest, 'go') = '1'))
      else if LModo = ModoIntencion then
        LFilas.Append(FilasIntencion(LQ, LRaiz))
      else
      begin
      if (LModo = ModoContenido) and TBuscador.SoloSimbolos(LConsulta) then
        // Solo sym: y/o tipo:: no hay texto que buscar; se listan los símbolos («sym:TCliente* tipo:clase»).
        LFilas.Append(FilasSimbolos(LConsulta, LPagina, LTotal))
      else if LModo = ModoContenido then
      begin
        LArchivos := TBuscador.Contenido(LConsulta, LPagina, LTotal, LVer, LOrden);
        if TBuscador.RespaldoOrUltimo then
          LFilas.Append('<p><em>' + Tr('Ninguna línea tiene todas las palabras: se muestran los archivos con cualquiera ' +
            'de ellas.') + '</em></p>');
        for LArchivo in LArchivos do
          LFilas.Append(ResultadoContenido(LArchivo, LTerminos, LQ, LModo, LRaiz, LCarpeta, LArchivo.Id = LVer,
            LOrdenUrl));
      end
      else if LModo = ModoEjemplo then
      begin
        LFilas.Append(FilasEjemplo(LQ, LRaiz, LCarpeta, LConsulta, LIdentificadoresEjemplo, LPagina, LVer, LTotal));
        LFilas.Append(Paginacion(LQ, LModo, LRaiz, LCarpeta, LPagina, LTotal));
      end
      else if LModo = ModoUsos then
      begin
        // El primer término libre es el identificador cuyos usos se buscan.
        if Length(LTerminos) > 0 then
          LArchivos := TBuscador.Usos(LTerminos[0].Texto, LConsulta, LPagina, LTotal, LVer)
        else
          LArchivos := nil;
        for LArchivo in LArchivos do
          LFilas.Append(ResultadoContenido(LArchivo, LTerminos, LQ, LModo, LRaiz, LCarpeta, LArchivo.Id = LVer));
      end
      else if LModo = ModoArchivos then
      begin
        LArchivos := TBuscador.Archivos(LConsulta, LPagina, LTotal, LOrden);
        for LArchivo in LArchivos do
          LFilas.Append(ResultadoArchivo(LArchivo, LTerminos, LQ, LModo, LRaiz, LOrdenUrl));
      end
      else
      begin
        LCarpetas := TBuscador.Carpetas(LConsulta, LPagina, LTotal);
    for LCarpetaItem in LCarpetas do
          LFilas.Append(ResultadoCarpeta(LCarpetaItem, LTerminos, LQ, LModo, LRaiz));
      end;

      LSegundos := LReloj.Elapsed.TotalSeconds;
      LFormatoDecimal := TFormatSettings.Create('es-ES');
      LResumen := TrF('Aproximadamente %d resultados (%s s)', [LTotal, FormatFloat('0.00', LSegundos, LFormatoDecimal)]);
      if LTotal = 0 then
        LFilas.Append('<p class="vacio">' + TrF('No hay resultados para «%s».', [TBuscador.EscaparHtml(LQ)]) +
          IfThen(LModo = ModoUsos, ' ' + Tr('Los usos solo existen en archivos indexados con esta versión: reindexa el ' +
          'trabajo.'), '') + '</p>')
      else
      begin
        // Selector de orden junto al resumen: solo con más de un resultado y en contenido o archivos.
        LSelector := '';
        if (LTotal > 1) and (LOrdenUrl <> '') then
          LSelector := SelectorOrden(LQ, LModo, LRaiz, LCarpeta, LOrden);
        if LSelector = '' then
          LFilas.Append('<p class="resumen">' + LResumen + '</p>')
        else
          LFilas.Append('<div class="barra-resumen"><p class="resumen">' + LResumen + '</p>' + LSelector + '</div>');
      end;
      // /exportar no admite los modos «usos» ni «por ejemplo».
      if (LTotal > 0) and (LModo <> ModoUsos) and (LModo <> ModoEjemplo) and
        not ((LModo = ModoContenido) and TBuscador.SoloSimbolos(LConsulta)) then
        LFilas.Append(EnlaceExportar(LQ, LModo, LRaiz, LCarpeta));
      LFilas.Append(Paginacion(LQ, LModo, LRaiz, LCarpeta, LPagina, LTotal, LOrdenUrl));
      // Sin resultados en contenido o archivos, sugerir nombres parecidos. Las carpetas no lo muestran.
      if (LTotal = 0) and LConsulta.TieneTextoLibre and ((LModo = ModoContenido) or (LModo = ModoArchivos)) then
        LFilas.Append(SugerenciaHtml(LQ, LModo, LRaiz, LCarpeta, LConsulta));
      end;
    end;
    LFragmento := LFilas.ToString;
    // Rendimiento: solo búsquedas reales. «Preguntar» no se mide: su duración la fija el modelo de chat.
    if (not LVacio) and (LModo <> ModoPreguntar) then
    begin
      // La híbrida fusiona sus dos listas en otra función y no devuelve el total: se registra como no medido.
      if LModo = ModoHibrido then
        TMetricasBusqueda.Registrar(LModo, LQ, LReloj.ElapsedMilliseconds, TAplicacion.Configuracion.ConsultaLentaMs, -1)
      else
        TMetricasBusqueda.Registrar(LModo, LQ, LReloj.ElapsedMilliseconds, TAplicacion.Configuracion.ConsultaLentaMs, LTotal);
    end;
  finally
    LFilas.Free;
  end;

  // Solo en la primera página de la búsqueda de contenido: lo que ya se abrió con esta consulta.
  if (LQ <> '') and (LPagina = 1) and (LModo = ModoContenido) then
    LFragmento := AbiertosAntesHtml(LQ) + LFragmento;

  LEsHtmx := ARequest.GetFieldByName('HX-Request') = 'true';
  if LEsHtmx then
    LCuerpo := '<div id="resultados">' + LFragmento + '</div>'
  else
    LCuerpo := FormularioBusqueda(LQ, LModo, LRaiz, LCarpeta, LCid) + '<div id="resultados">' + LFragmento + '</div>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  if LEsHtmx then
    AResponse.Content := LCuerpo
  else
    AResponse.Content := TPlantillas.Renderizar('buscar.html').Replace('<!--BUSQUEDA-->', LCuerpo);
end;

class procedure TControladorBuscar.SugerirCarpetas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRutas: TArray<string>;
  LRuta: string;
  LSalida: TStringBuilder;
begin
  LRutas := TBuscador.SugerirCarpetas(ParametroConsulta(ARequest, 'carpeta'));
  LSalida := TStringBuilder.Create;
  try
    for LRuta in LRutas do
      LSalida.Append('<option value="' + TBuscador.EscaparHtml(LRuta) + '"></option>');
    AResponse.StatusCode := 200;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Abre el Explorador con el archivo seleccionado. La ruta sale de la base, nunca del cliente.</summary>
class procedure TControladorBuscar.AbrirArchivo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta: string;
begin
  LRuta := TBuscador.RutaArchivo(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0));
  if LRuta = '' then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Archivo no encontrado en el índice');
    Exit;
  end;
  ShellExecute(0, 'open', 'explorer.exe', PChar('/select,"' + LRuta + '"'), nil, SW_SHOWNORMAL);
  AResponse.StatusCode := 204;
end;

class procedure TControladorBuscar.EditarArchivo(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta, LTextoLinea, LPlantilla: string;
  LLinea: Integer;
begin
  // La ruta sale de la base de datos. La línea es opcional y se valida (1..9999999): nunca llega a la plantilla sin ser entero.
  LRuta := TBuscador.RutaArchivo(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0));
  LTextoLinea := ParametroConsulta(ARequest, 'linea');
  LLinea := 1;
  AResponse.ContentType := 'text/plain; charset=utf-8';
  if (LTextoLinea <> '') and not TEditorExterno.LineaValida(LTextoLinea, LLinea) then
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := Tr('Línea no válida: un número de 1 a 9999999');
  end
  else if LRuta = '' then
  begin
    AResponse.StatusCode := 404;
    AResponse.Content := Tr('Archivo no encontrado en el índice');
  end
  // Con la extensión en marcha y sin otro editor elegido, se abre en ese Delphi y en la línea; si no lo recoge, como siempre.
  else if TAplicacion.Configuracion.ExtensionIde and (TAplicacion.Configuracion.EditorComando = '') and
    TColaIde.Abrir(LRuta, LLinea) then
    AResponse.StatusCode := 204
  else
  begin
    LPlantilla := TEditorExterno.Plantilla(TAplicacion.Configuracion.EditorComando, LRuta);
    if LPlantilla = '' then
    begin
      AResponse.StatusCode := 400;
      AResponse.Content := Tr('No hay editor configurado: define EditorComando en MiGuguel.ini');
    end
    else if TEditorExterno.Abrir(LPlantilla, LRuta, LLinea) then
      AResponse.StatusCode := 204
    else
    begin
      AResponse.StatusCode := 500;
      AResponse.Content := Tr('No se pudo ejecutar el editor configurado');
    end;
  end;
end;

class procedure TControladorBuscar.AbrirCarpeta(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRuta: string;
begin
  LRuta := TBuscador.RutaCarpeta(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0));
  if LRuta = '' then
  begin
    AResponse.StatusCode := 404;
    AResponse.ContentType := 'text/plain; charset=utf-8';
    AResponse.Content := Tr('Carpeta no encontrada en el índice');
    Exit;
  end;
  ShellExecute(0, 'open', 'explorer.exe', PChar('"' + LRuta + '"'), nil, SW_SHOWNORMAL);
  AResponse.StatusCode := 204;
end;

end.
