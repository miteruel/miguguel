// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Encargos;

interface

uses
  Web.HTTPApp,
  MiGuguel.Nucleo.Tokens,
  MiGuguel.Busqueda.CambiosEncargo;

type
  /// <summary>
  /// Los encargos a los agentes, para una persona: /encargos (qué se pidió y qué cambió, con buscador), /encargo?id= (la
  /// petición, la respuesta, los archivos, los commits y lo observado), /encargo/cambios (las líneas de un archivo), POST /encargos/borrar y POST /encargos/evento, por
  /// donde tools\hook-encargo.ps1 manda la petición y el final. Ninguna herramienta MCP da estos textos a un agente.
  /// </summary>
  TControladorEncargos = class sealed
  public const
    MaxCuerpoEvento = 2 * 1024 * 1024;
  public
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Detalle(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// POST /encargo/decision (id, texto, autor, archivo...): guarda en el diario de decisiones el porqué de este encargo, una vez
    /// por archivo marcado. Es la persona quien pasa ese texto a un sitio que los agentes leen: nada va solo.
    /// </summary>
    class procedure GuardarDecision(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Las líneas que cambiaron en un archivo del encargo: por htmx, solo el trozo.</summary>
    class procedure Cambios(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// La respuesta del agente con su formato. Es texto ajeno: las imágenes quedan como enlaces, para que abrir la página no pida
    /// nada a internet, y los enlaces que no son http(s) quedan como texto.
    /// </summary>
    class function ConFormato(const ATexto: string): string; static;
    /// <summary>Las líneas en color, con su recuento y sin decir de dónde salen.</summary>
    class function TablaDeLineas(const ACambio: TCambioArchivo): string; static;
    /// <summary>«Tokens: 72,9 M de entrada (69,1 M de caché) y 690 k de salida · US$ 12,30», o vacío si no se sabe.</summary>
    class function ResumenTokens(const ATokens: TArray<TTokensModelo>): string; static;
    /// <summary>Que los tokens de este encargo van en AOtro.</summary>
    class function NotaContadoEn(AOtro: Integer): string; static;
    class procedure Borrar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    class procedure Evento(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  System.DateUtils,
  System.JSON,
  System.Math,
  System.NetEncoding,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Datos.Archivos,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.EncargoTokens,
  MiGuguel.Datos.FotosEncargo,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Busqueda.ConfianzaEncargo,
  MiGuguel.Busqueda.Contraste,
  MiGuguel.Busqueda.Encargos,
  MiGuguel.Aplicacion.Aplicacion,
{$IFNDEF SIN_GUGULLM}
  MiGuguel.Web.Controladores.Dialogos,
{$ENDIF}
  MiGuguel.Web.Controladores.Atencion,
  MiGuguel.Web.Markdown,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  MarcadorProyecto = '<!--PROYECTO-->';
  DiasPorDefecto = 30;
  MaxArchivosDecision = 20;
  /// <summary>Con más archivos cambiados no se marca ninguno: la decisión rara vez es de todos.</summary>
  MaxMarcadosDeEntrada = 5;
  EstiloTexto = ' style="white-space:pre-wrap;overflow-wrap:anywhere"';

function Esc(const ATexto: string): string;
begin
  Result := TPlantillas.Escapar(ATexto);
end;

function Url(const ATexto: string): string;
begin
  Result := TNetEncoding.URL.Encode(ATexto);
end;

function Autorizados: string;
begin
  Result := '';
  if TAplicacion.Configuracion <> nil then
    Result := TAplicacion.Configuracion.EncargosTrabajos;
end;

function DiasRetencion: Integer;
begin
  Result := 365;
  if TAplicacion.Configuracion <> nil then
    Result := TAplicacion.Configuracion.EncargosDias;
end;

function DiasFotos: Integer;
begin
  Result := 0;
  if TAplicacion.Configuracion <> nil then
    Result := TAplicacion.Configuracion.EncargosFotosDias;
end;

procedure Responder(AResponse: TWebResponse; const ACuerpo: string; AEstado: Integer = 200);
begin
  AResponse.StatusCode := AEstado;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('proyecto.html').Replace(MarcadorProyecto, ACuerpo);
end;

/// <summary>El texto en una línea y recortado, para la lista.</summary>
function EnCorto(const ATexto: string; AMaximo: Integer): string;
begin
  Result := Trim(ATexto.Replace(#13, ' ').Replace(#10, ' '));
  if Length(Result) > AMaximo then
    Result := Copy(Result, 1, AMaximo - 1) + '…';
end;

function NombreEstado(const AEstado: string): string;
begin
  if AEstado = TEncargos.Cerrado then
    Result := Tr('terminado')
  else if AEstado = TEncargos.Interrumpido then
    Result := Tr('interrumpido')
  else
    Result := Tr('sin terminar');
end;

function NombreCambio(const ACambio: string): string;
begin
  if ACambio = 'nuevo' then
    Result := Tr('nuevo')
  else if ACambio = 'borrado' then
    Result := Tr('borrado')
  else if ACambio = 'confirmado' then
    Result := Tr('sin cambios: solo entró en un commit')
  else
    Result := Tr('modificado');
end;

function AvisoCaptura: string;
begin
  if Autorizados = '' then
    Result := '<p class="aviso">' + TrF('La captura está apagada. Para encenderla, pon en Estado la clave %s con los ' +
      'trabajos que quieras, separados por comas.', ['<code>EncargosTrabajos</code>']) + '</p>'
  else
    Result := '<p>' + TrF('Se capturan los encargos de: %s. Se conservan %d días (%s).', ['<strong>' + Esc(Autorizados) +
      '</strong>', DiasRetencion, '<code>EncargosDias</code>']) + '</p>';
  if (Autorizados <> '') and (DiasFotos > 0) then
    Result := Result + '<p>' + TrF('También se guarda el contenido de los archivos de antes y de después, %d días (%s), en %s. ' +
      'Ahora ocupa %s MB.', [DiasFotos, '<code>EncargosFotosDias</code>', '<code>' + Esc(TFotosEncargo.Carpeta) + '</code>',
      FormatFloat('0.0', TFotosEncargo.Ocupa / 1024 / 1024)]) + '</p>'
  else if Autorizados <> '' then
    Result := Result + '<p class="meta">' + TrF('Para poder ver qué pasaría si se deshace un encargo, pon en Estado la clave %s con los ' +
      'días que quieras.', ['<code>EncargosFotosDias</code>']) + '</p>';
end;

class procedure TControladorEncargos.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LFiltro: TFiltroEncargos;
  LDias: Integer;
  LEncargos: TArray<TEncargo>;
  LEncargo: TEncargo;
  LCuerpo: string;
begin
  LFiltro := Default(TFiltroEncargos);
  LFiltro.Texto := Copy(Trim(ParametroConsulta(ARequest, 'q')), 1, 200);
  LFiltro.Trabajo := Copy(Trim(ParametroConsulta(ARequest, 'trabajo')), 1, 120);
  LFiltro.Sesion := Copy(Trim(ParametroConsulta(ARequest, 'sesion')), 1, 120);
  if not TryStrToInt(ParametroConsulta(ARequest, 'dias'), LDias) or (LDias < 1) or (LDias > 3650) then
    LDias := DiasPorDefecto;
  LFiltro.Desde := FormatDateTime('yyyy-mm-dd hh:nn:ss', IncDay(Now, -LDias));
  LFiltro.Limite := TEncargos.MaxListado;
  LEncargos := TEncargos.Listar(LFiltro);

  LCuerpo := '<h2>' + Tr('Encargos a los agentes') + '</h2><p class="resumen">' + Tr('Cada cosa que has pedido a un agente, ' +
    'lo que contestó y los archivos que cambiaron mientras trabajaba. Los archivos salen de comparar el repositorio antes y ' +
    'después, no de lo que cuenta el agente. Un cambio que hagas tú a mano durante el encargo también aparece.') + '</p>' +
    AvisoCaptura +
    '<form method="get" action="/encargos" class="ambito"><input type="search" name="q" value="' + Esc(LFiltro.Texto) +
    '" placeholder="' + Esc(Tr('Petición, respuesta, archivo o commit')) + '" aria-label="' + Esc(Tr('Buscar')) +
    '" maxlength="200"><input type="text" name="trabajo" value="' + Esc(LFiltro.Trabajo) + '" placeholder="' +
    Esc(Tr('Trabajo')) + '" aria-label="' + Esc(Tr('Trabajo')) + '" maxlength="120"><input type="number" name="dias" min="1" ' +
    'max="3650" value="' + IntToStr(LDias) + '" aria-label="' + Esc(Tr('Días')) + '" title="' + Esc(Tr('Días hacia atrás')) +
    '">' + IfThen(LFiltro.Sesion = '', '', '<input type="hidden" name="sesion" value="' + Esc(LFiltro.Sesion) + '">') +
    ' <button type="submit">' + Tr('Buscar') + '</button></form>';
  if LFiltro.Sesion <> '' then
    LCuerpo := LCuerpo + '<p>' + TrF('Solo la sesión %s.', ['<code>' + Esc(LFiltro.Sesion) + '</code>']) + ' <a href="/encargos">' +
      Tr('Ver todas') + '</a></p>';
  if Length(LEncargos) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('No hay encargos con esos filtros.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<p>' + TrF('%d encargo(s), el más reciente primero.', [Length(LEncargos)]) + '</p>' +
      '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' + Tr('Qué se pidió') +
      '</th><th>' + Tr('Trabajo') + '</th><th>' + Tr('Estado') + '</th><th>' + Tr('Archivos') + '</th><th>Commits</th><th>' +
      Tr('Acciones vistas') + '</th></tr></thead><tbody>';
    for LEncargo in LEncargos do
      LCuerpo := LCuerpo + '<tr><td>' + Esc(LEncargo.Inicio) + '</td><td><a href="/encargo?id=' + IntToStr(LEncargo.Id) + '">' +
        Esc(IfThen(LEncargo.Peticion = '', Tr('(sin texto)'), EnCorto(LEncargo.Peticion, 200))) + '</a></td><td>' +
        Esc(LEncargo.Trabajos).Replace(#10, '<br>') + '</td><td class="' + IfThen(LEncargo.Estado = TEncargos.Cerrado, 'ok',
        'aviso') + '">' + Esc(NombreEstado(LEncargo.Estado)) + '</td><td>' + IntToStr(LEncargo.TotalArchivos) + '</td><td>' +
        IntToStr(LEncargo.TotalCommits) + '</td><td>' + IntToStr(LEncargo.TotalAcciones) + IfThen(LEncargo.TotalFallos > 0,
        ' <span class="error">' + TrF('(%d fallaron)', [LEncargo.TotalFallos]) + '</span>', '') + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;
  Responder(AResponse, LCuerpo);
end;

function RutaCambios(AEncargoId: Integer; const ARuta: string): string;
begin
  Result := Esc('/encargo/cambios?id=' + IntToStr(AEncargoId) + '&ruta=' + Url(ARuta));
end;

function TablaArchivos(AEncargoId: Integer; const AArchivos: TArray<TArchivoEncargo>): string;
var
  LArchivo: TArchivoEncargo;
  LIndexado: TArchivoRuta;
  LRutas: TArray<string>;
  LEnlaces: TArray<TArchivoRuta>;
  LNombre: string;
begin
  if Length(AArchivos) = 0 then
    Exit('<p class="vacio">' + Tr('No cambió ningún archivo.') + '</p>');
  for LArchivo in AArchivos do
    LRutas := LRutas + [LArchivo.Ruta];
  LEnlaces := TRepositorioArchivos.PorRutas(LRutas);
  Result := '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Cambio') +
    '</th></tr></thead><tbody>';
  for LArchivo in AArchivos do
  begin
    LNombre := Esc(LArchivo.Ruta);
    for LIndexado in LEnlaces do
      if SameText(LIndexado.Ruta, LArchivo.Ruta) then
      begin
        LNombre := '<a href="/archivo/ver?id=' + IntToStr(LIndexado.Id) + '">' + LNombre + '</a>';
        Break;
      end;
    Result := Result + '<tr><td>' + LNombre + '</td><td>' + Esc(NombreCambio(LArchivo.Cambio)) + '</td></tr>' +
      '<tr class="fila-cambios"><td colspan="2"><details hx-get="' + RutaCambios(AEncargoId, LArchivo.Ruta) +
      '" hx-trigger="toggle once" hx-target="find .cambios-cuerpo"><summary>' + Tr('Ver las líneas que cambiaron') +
      '</summary><div class="cambios-cuerpo"><p class="meta"><a href="' + RutaCambios(AEncargoId, LArchivo.Ruta) + '">' +
      Tr('Abrir los cambios') + '</a></p></div></details></td></tr>';
  end;
  Result := Result + '</tbody></table></div>';
end;

/// <summary>De dónde salen las líneas que se enseñan, con lo que no se puede asegurar.</summary>
function OrigenCambio(const ACambio: TCambioArchivo): string;
begin
  case ACambio.Origen of
    ocGuardado:
      Result := Tr('De cómo estaba el archivo al empezar a cómo quedó al acabar, según lo que se guardó entonces.');
    ocSusCommits:
      Result := Tr('Lo que llevan los commits de este encargo. Si el archivo ya tenía cambios al empezar, también salen.');
    ocCommitPosterior:
      Result := Tr('El encargo lo dejó sin confirmar y entró después en este commit. Puede llevar también cambios de otros encargos.');
    ocSinConfirmar:
      Result := Tr('Sigue sin confirmar: es lo que hay ahora frente al último commit, también si se cambió después del encargo.');
  else
    Result := Tr('Git no tiene esas líneas: el cambio se deshizo, el commit ya no está o la carpeta no es un repositorio.');
  end;
end;

class function TControladorEncargos.TablaDeLineas(const ACambio: TCambioArchivo): string;
const
  Clases: array[TTipoLineaCambio] of string = ('', 'quitada', 'anadida', 'tramo', 'commit');
  Signos: array[TTipoLineaCambio] of string = ('', '−', '+', '', '');
var
  LLinea: TLineaCambio;
  LTexto: TStringBuilder;
  LQuitadas, LAnadidas: Integer;
begin
  Result := '';
  if ACambio.Binario then
    Exit('<p class="vacio">' + Tr('No es un archivo de texto: no hay líneas que enseñar.') + '</p>');
  if ACambio.Origen = ocNinguno then
    Exit;
  if (ACambio.Origen = ocGuardado) and (Length(ACambio.Lineas) = 0) then
    Exit('<p class="vacio">' + Tr('Ninguna línea cambia de texto: solo los fines de línea, o el archivo está vacío.') + '</p>');
  LQuitadas := 0;
  LAnadidas := 0;
  LTexto := TStringBuilder.Create;
  try
    for LLinea in ACambio.Lineas do
    begin
      case LLinea.Tipo of
        tcQuitada: Inc(LQuitadas);
        tcAnadida: Inc(LAnadidas);
      end;
      if LLinea.Tipo in [tcTramo, tcCommit] then
        LTexto.Append('<tr class="' + Clases[LLinea.Tipo] + '"><td colspan="4">' + Esc(LLinea.Texto) + '</td></tr>')
      else
        LTexto.Append('<tr class="' + Clases[LLinea.Tipo] + '"><td class="numero">' + IfThen(LLinea.Antes > 0,
          IntToStr(LLinea.Antes), '') + '</td><td class="numero">' + IfThen(LLinea.Despues > 0, IntToStr(LLinea.Despues), '') +
          '</td><td class="signo">' + Signos[LLinea.Tipo] + '</td><td class="texto-linea">' + Esc(LLinea.Texto) + '</td></tr>');
    end;
    // El recuento sería falso si se ha cortado.
    if ACambio.Recortado then
      Result := Result + '<p class="aviso">' + TrF('Son muchas: solo salen las primeras %d líneas.', [TCambiosEncargo.MaxLineas]) + '</p>'
    else
      Result := Result + '<p class="meta">' + TrF('Añadidas: %d · Quitadas: %d', [LAnadidas, LQuitadas]) + '</p>';
    Result := Result + '<div class="tabla-ancha"><table class="lineas-cambiadas"><tbody>' + LTexto.ToString + '</tbody></table></div>';
  finally
    LTexto.Free;
  end;
end;

/// <summary>El enlace a /encargo/deshacer, solo si se guardó cómo estaba algún archivo.</summary>
function EnlaceDeshacer(const AEncargo: TEncargo; const AArchivos: TArray<TArchivoEncargo>): string;
var
  LArchivo: TArchivoEncargo;
begin
  Result := '';
  if AEncargo.Fin <> '' then
    for LArchivo in AArchivos do
      if LArchivo.Antes <> '' then
        Exit('<p><a href="/encargo/deshacer?id=' + IntToStr(AEncargo.Id) + '">' + Tr('Qué pasaría si se deshace') + '</a></p>');
end;

function TablaCambios(const ACambio: TCambioArchivo): string;
begin
  Result := '<p class="meta">' + Esc(OrigenCambio(ACambio)) + '</p>' + TControladorEncargos.TablaDeLineas(ACambio);
end;

class procedure TControladorEncargos.Cambios(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LEncargo: TEncargo;
  LArchivo: TArchivoEncargo;
  LRuta, LCuerpo: string;
  LEstado: Integer;
begin
  LEstado := 404;
  LCuerpo := '<p class="vacio">' + Tr('Ese archivo no es de este encargo, o el encargo ya se borró.') + '</p>';
  LRuta := ParametroConsulta(ARequest, 'ruta');
  if TEncargos.Obtener(StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), LEncargo) then
    // La ruta de la petición solo elige entre las del encargo: a git se le da la que está anotada.
    for LArchivo in TEncargos.Archivos(LEncargo.Id) do
      if LArchivo.Ruta = LRuta then
      begin
        LEstado := 200;
        LCuerpo := TablaCambios(TCambiosEncargo.DeArchivo(LEncargo, LArchivo));
        Break;
      end;
  if ARequest.GetFieldByName('HX-Request') <> '' then
  begin
    AResponse.StatusCode := LEstado;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := LCuerpo;
  end
  else
    Responder(AResponse, IfThen(LEstado = 200, '<p><a href="/encargo?id=' + IntToStr(LEncargo.Id) + '">' +
      TrF('Encargo %d', [LEncargo.Id]) + '</a></p><h2>' + Esc(ExtractFileName(LRuta)) + '</h2>', '') + LCuerpo, LEstado);
end;

class function TControladorEncargos.ConFormato(const ATexto: string): string;
begin
  Result := TRegEx.Replace(ATexto, '!\[([^\]\r\n]*)\]\(', '[$1](');
  Result := TRegEx.Replace(Result, '\[([^\]\r\n]*)\]\((?!https?://)[^)\r\n]*\)', '$1');
  Result := MarkdownAHtml(Result);
end;

/// <summary>Los de PreciosTokens; vacío si no hay ninguno.</summary>
function Precios: TArray<TPrecioModelo>;
var
  LMal: string;
begin
  Result := nil;
  if TAplicacion.Configuracion <> nil then
    TTokens.LeerPrecios(TAplicacion.Configuracion.PreciosTokens, Result, LMal);
end;

function EnDolares(ADolares: Double): string;
var
  LFormato: TFormatSettings;
begin
  LFormato := TFormatSettings.Invariant;
  LFormato.DecimalSeparator := ',';
  Result := 'US$ ' + FormatFloat('0.00', ADolares, LFormato);
end;

/// <summary>Lo que suman los modelos con precio. ASinPrecio, los que no lo tienen.</summary>
function CosteTotal(const ATokens: TArray<TTokensModelo>; const APrecios: TArray<TPrecioModelo>; out ASinPrecio: TArray<string>): Double;
var
  LUno: TTokensModelo;
  LDolares: Double;
begin
  Result := 0;
  ASinPrecio := nil;
  for LUno in ATokens do
    if TTokens.Coste(LUno, APrecios, LDolares) then
      Result := Result + LDolares
    else
      ASinPrecio := ASinPrecio + [LUno.Modelo];
end;

class function TControladorEncargos.ResumenTokens(const ATokens: TArray<TTokensModelo>): string;
var
  LUno: TTokensModelo;
  LPrecios: TArray<TPrecioModelo>;
  LSinPrecio: TArray<string>;
  LEntrada, LCache, LSalida: Int64;
  LDolares: Double;
begin
  if Length(ATokens) = 0 then
    Exit('');
  LEntrada := 0;
  LCache := 0;
  LSalida := 0;
  for LUno in ATokens do
  begin
    Inc(LEntrada, LUno.EntradaTotal);
    Inc(LCache, LUno.Lectura);
    Inc(LSalida, LUno.Salida);
  end;
  Result := TrF('Tokens: %s de entrada (%s leídos de caché) y %s de salida', [TTokens.EnCorto(LEntrada), TTokens.EnCorto(LCache),
    TTokens.EnCorto(LSalida)]);
  LPrecios := Precios;
  if Length(LPrecios) = 0 then
    Exit;
  LDolares := CosteTotal(ATokens, LPrecios, LSinPrecio);
  if Length(LSinPrecio) < Length(ATokens) then
    Result := Result + ' · ' + TrF('unos %s', [EnDolares(LDolares)]);
  if Length(LSinPrecio) > 0 then
    Result := Result + ' · ' + TrF('sin precio: %s', [Esc(string.Join(', ', LSinPrecio))]);
end;

class function TControladorEncargos.NotaContadoEn(AOtro: Integer): string;
begin
  Result := TrF('Sus tokens van con los del %s: lo escribiste mientras el agente trabajaba, y Claude Code los cuenta juntos.',
    ['<a href="/encargo?id=' + IntToStr(AOtro) + '#tokens">' + TrF('encargo %d', [AOtro]) + '</a>']);
end;

/// <summary>Los tokens de un encargo terminado, por modelo.</summary>
function SeccionTokens(const AEncargo: TEncargo): string;
var
  LTokens: TArray<TTokensModelo>;
  LUno: TTokensModelo;
  LPrecios: TArray<TPrecioModelo>;
  LDolares: Double;
  LFila: string;
  LOtro: Integer;

  function Celda(ACantidad: Int64): string;
  begin
    Result := '<td>' + TTokens.EnCorto(ACantidad) + '</td>';
  end;

begin
  LTokens := TEncargoTokens.DeEncargo(AEncargo.Id);
  if (Length(LTokens) = 0) and (AEncargo.Fin = '') then
    Exit('');
  Result := '<h3 id="tokens">' + Tr('Qué gastó') + '</h3>';
  LOtro := 0;
  if Length(LTokens) = 0 then
    LOtro := TEncargoTokens.ContadoEn(AEncargo.Id);
  if LOtro > 0 then
    Exit(Result + '<p>' + TControladorEncargos.NotaContadoEn(LOtro) + '</p>');
  if Length(LTokens) = 0 then
    Exit(Result + '<p class="vacio">' + Tr('No se sabe cuántos tokens gastó. Los cuenta el hook de Claude Code al terminar; de ' +
      'otros agentes, y de los encargos anteriores a esto, no hay datos.') + '</p>');
  LPrecios := Precios;
  Result := Result + '<p>' + TControladorEncargos.ResumenTokens(LTokens) + '</p><div class="tabla-ancha"><table class="tabla">' +
    '<thead><tr><th>' + Tr('Modelo') + '</th><th>' + Tr('Entrada nueva') + '</th><th>' + Tr('Escritos en caché') + '</th><th>' +
    Tr('Leídos de caché') + '</th><th>' + Tr('Salida') + '</th>' + IfThen(Length(LPrecios) = 0, '', '<th>' + Tr('Coste estimado') +
    '</th>') + '</tr></thead><tbody>';
  for LUno in LTokens do
  begin
    LFila := '<tr><td><code>' + Esc(LUno.Modelo) + '</code></td>' + Celda(LUno.Entrada) + Celda(LUno.Escritura5m + LUno.Escritura1h) +
      Celda(LUno.Lectura) + Celda(LUno.Salida);
    if Length(LPrecios) > 0 then
      if TTokens.Coste(LUno, LPrecios, LDolares) then
        LFila := LFila + '<td>' + EnDolares(LDolares) + '</td>'
      else
        LFila := LFila + '<td>' + Tr('sin precio') + '</td>';
    Result := Result + LFila + '</tr>';
  end;
  Result := Result + '</tbody></table></div><p class="meta">';
  if Length(LPrecios) = 0 then
    Result := Result + TrF('Para ver un coste estimado, rellena la clave %s en Estado.', ['<code>PreciosTokens</code>'])
  else
    Result := Result + Tr('Es lo que costaría por API con los precios que pusiste. Con una suscripción no es lo que pagas.');
  Result := Result + ' ' + Tr('Incluye los subagentes. Puede faltar algo, como lo que gasta Claude Code al resumir una conversación ' +
    'larga.') + '</p>';
end;

/// <summary>Los recuentos del encargo en una línea, con enlace a cada parte de la página.</summary>
function Recuento(const AEncargo: TEncargo; const AAcciones: TArray<TAccionAgente>): string;

  function Dato(const ANombre: string; AValor: Integer; const AAncla, AClase: string): string;
  begin
    Result := '<a class="cuenta-encargo ' + IfThen(AValor > 0, AClase, '') + '" href="#' + AAncla + '">' + ANombre + ' <strong>' +
      IntToStr(AValor) + '</strong></a>';
  end;

var
  LAccion: TAccionAgente;
  LSinSaber: Integer;
begin
  LSinSaber := 0;
  for LAccion in AAcciones do
    if LAccion.Resultado = 'desconocido' then
      Inc(LSinSaber);
  Result := '<p class="recuento-encargo">';
  if AEncargo.Fin <> '' then
    Result := Result + Dato(Tr('Archivos'), AEncargo.TotalArchivos, 'cambios', '') +
      Dato('Commits', AEncargo.TotalCommits, 'cambios', '');
  Result := Result + Dato(Tr('Acciones vistas'), AEncargo.TotalAcciones, 'acciones', '') +
    Dato(Tr('Fallaron'), AEncargo.TotalFallos, 'acciones', 'mal') +
    Dato(Tr('Sin saber cómo acabaron'), LSinSaber, 'acciones', 'duda') + '</p>';
end;

/// <summary>«prueba: 3 (1 no acabaron bien)» por cada tipo que importa, o vacío. Lo lanzado en segundo plano va aparte.</summary>
function ResumenAcciones(const AAcciones: TArray<TAccionAgente>): string;
const
  Tipos: array[0..2] of string = ('compilacion', 'prueba', 'commit');
var
  LTipo: string;
  LAccion: TAccionAgente;
  LTotal, LFallos, LSinSaber: Integer;
begin
  Result := '';
  for LTipo in Tipos do
  begin
    LTotal := 0;
    LFallos := 0;
    LSinSaber := 0;
    for LAccion in AAcciones do
      if (LAccion.Tipo = LTipo) and (LAccion.Origen = TBitacora.Observado) then
      begin
        Inc(LTotal);
        if LAccion.Resultado = 'desconocido' then
          Inc(LSinSaber)
        else if LAccion.Resultado <> 'ok' then
          Inc(LFallos);
      end;
    if LTotal > 0 then
      Result := Result + IfThen(Result = '', '', ' · ') + LTipo + ': ' + IntToStr(LTotal) +
        IfThen(LFallos > 0, ' ' + TrF('(%d no acabaron bien)', [LFallos]), '') +
        IfThen(LSinSaber > 0, ' ' + TrF('(%d en segundo plano, sin saber cómo acabaron)', [LSinSaber]), '');
  end;
end;

/// <summary>«¿Me lo creo?»: la nota y sus motivos, o vacío si no hay nada que comprobar.</summary>
function MeLoCreo(const AEncargo: TEncargo): string;
const
  Clases: array[TNivelConfianza] of string = ('', 'ok', 'aviso', 'error');
  Signos: array[TSentidoPunto] of string = ('✓', '?', '!');
var
  LConfianza: TConfianza;
  LPunto: TPuntoConfianza;
begin
  LConfianza := TConfianzaEncargo.De(AEncargo);
  if LConfianza.Nivel = ncNada then
    Exit('');
  Result := '<section id="confianza"><p class="' + Clases[LConfianza.Nivel] + '"><strong>' + Tr('¿Me lo creo?') + '</strong> ' +
    Esc(TConfianzaEncargo.Frase(LConfianza.Nivel)) + '</p><ul class="puntos-confianza">';
  for LPunto in LConfianza.Puntos do
    Result := Result + '<li><span aria-hidden="true">' + Signos[LPunto.Sentido] + '</span> ' + Esc(LPunto.Texto) + '</li>';
  Result := Result + '</ul><p class="meta">' + Tr('No dice si el código está bien: solo si lo que se vio respalda el trabajo.') +
    '</p></section>';
end;

/// <summary>Lo comprobable que dijo el agente, con lo que se vio de eso. Vacío si no dijo nada que se pueda comprobar.</summary>
function DichoYVisto(const AEncargo: TEncargo): string;
var
  LUno: TContrasteDicho;
begin
  Result := '';
  for LUno in TContrasteEncargo.DeEncargo(AEncargo) do
    Result := Result + '<tr><td>' + Esc(TContrasteEncargo.Nombre(LUno.Dicho.Clase)) + '<br><small>«' + Esc(LUno.Dicho.Frase) +
      '»</small></td><td class="' + IfThen(LUno.Veredicto = vdVisto, 'ok', IfThen(LUno.Veredicto = vdFallo, 'error',
      IfThen(LUno.Avisa, 'aviso', ''))) + '">' + Esc(TContrasteEncargo.Explicar(LUno)) + '</td></tr>';
  if Result <> '' then
    Result := '<h3 id="contraste">' + Tr('Lo que dijo y lo que se vio') + '</h3><div class="tabla-ancha"><table class="tabla"><thead>' +
      '<tr><th>' + Tr('Dijo') + '</th><th>' + Tr('Se vio') + '</th></tr></thead><tbody>' + Result + '</tbody></table></div>';
end;

type
  /// <summary>Lo que se escribió en el formulario de decisión y no se pudo guardar, para no perderlo.</summary>
  TDecisionEscrita = record
    Error: string;
    Texto: string;
    Autor: string;
    Rutas: TArray<string>;
  end;

/// <summary>El porqué de partida: lo que pidió la persona y sus commits. Lo que dijo el agente no entra: es su versión.</summary>
function TextoDePartida(const AEncargo: TEncargo; const ACommits: TArray<TCommitEncargo>): string;
var
  LCommit: TCommitEncargo;
  LHecho: string;
begin
  LHecho := '';
  for LCommit in ACommits do
    LHecho := LHecho + #10'- ' + LCommit.Asunto;
  // Con el texto recortado para que quepan los commits y lo que se añada.
  Result := Tr('Motivo:') + ' ' + EnCorto(AEncargo.Peticion, 800) + IfThen(LHecho = '', '', #10#10 + Tr('Qué se hizo:') +
    Copy(LHecho, 1, 600)) + #10#10 + Tr('Alternativa descartada:') + ' ';
end;

/// <summary>Las decisiones que salieron de este encargo y el formulario para guardar otra. Vacío si no hay archivo al que anclarla.</summary>
function Decisiones(const AEncargo: TEncargo; const AArchivos: TArray<TArchivoEncargo>; const ACommits: TArray<TCommitEncargo>;
  const AEscrita: TDecisionEscrita): string;
var
  LDecision: TDecision;
  LArchivo: TArchivoEncargo;
  LAnterior, LMarca: string;
  LCambiados: Integer;
begin
  Result := '';
  if (TAplicacion.Configuracion <> nil) and not TModulos.Disponible('revision', TAplicacion.Configuracion.Modulos) then
    Exit;
  LAnterior := '';
  for LDecision in TDecisiones.DeEncargo(AEncargo.Id) do
  begin
    if LDecision.Texto <> LAnterior then
      Result := Result + IfThen(Result = '', '', '</article>') + '<article class="decision"><p' + EstiloTexto + '>' +
        Esc(LDecision.Texto) + '</p>';
    LAnterior := LDecision.Texto;
    Result := Result + '<p class="ruta"><a href="/decisiones?ruta=' + Url(LDecision.Ruta) + '">' + Esc(LDecision.Ruta) + '</a></p>';
  end;
  if Result <> '' then
    Result := '<h3 id="decisiones">' + Tr('Decisiones de este encargo') + '</h3>' + Result + '</article>';
  if (AEncargo.Fin = '') or (Length(AArchivos) = 0) then
    Exit;
  LCambiados := 0;
  for LArchivo in AArchivos do
    Inc(LCambiados, Ord(LArchivo.Cambio <> 'confirmado'));
  Result := Result + '<details id="decidir"' + IfThen(AEscrita.Error = '', '', ' open') + '><summary>' +
    Tr('Guardar como decisión') + '</summary>' + IfThen(AEscrita.Error = '', '', '<p class="aviso">' + Esc(AEscrita.Error) + '</p>') +
    '<p class="meta">' + Tr('Deja escrito por qué se hizo esto, anclado a los archivos, para cuando te lo preguntes. No caduca con ' +
    'el encargo.') + ' <strong>' + Tr('Los agentes leen las decisiones') + '</strong>: ' + Tr('repasa el texto y quita lo que no ' +
    'quieras que vean.') + '</p><form method="post" action="/encargo/decision" class="decision-nueva"><input type="hidden" name="id" ' +
    'value="' + IntToStr(AEncargo.Id) + '"><label>' + Tr('Por qué') + '<textarea name="texto" id="decidir-texto" rows="8" maxlength="' +
    IntToStr(TDecisiones.MaxTexto) + '" required>' + Esc(IfThen(AEscrita.Error = '', TextoDePartida(AEncargo, ACommits),
    AEscrita.Texto)) + '</textarea></label><label>' + Tr('Quién decide') + '<input type="text" name="autor" maxlength="' +
    IntToStr(TDecisiones.MaxAutor) + '" value="' + Esc(AEscrita.Autor) + '"></label><fieldset class="decision-archivos"><legend>' +
    TrF('Sobre qué archivos (hasta %d)', [MaxArchivosDecision]) + '</legend>';
  for LArchivo in AArchivos do
  begin
    if AEscrita.Error <> '' then
      LMarca := IfThen(MatchText(LArchivo.Ruta, AEscrita.Rutas), ' checked', '')
    else
      LMarca := IfThen((LCambiados <= MaxMarcadosDeEntrada) and (LArchivo.Cambio <> 'confirmado'), ' checked', '');
    Result := Result + '<label><input type="checkbox" name="archivo" value="' + Esc(LArchivo.Ruta) + '"' + LMarca + '> ' +
      Esc(LArchivo.Ruta) + '</label>';
  end;
  Result := Result + '</fieldset><button type="submit">' + Tr('Guardar decisión') + '</button></form></details>';
end;

procedure ResponderDetalle(AResponse: TWebResponse; AId: Integer; const AEscrita: TDecisionEscrita; AGuardada: Boolean); forward;

class procedure TControladorEncargos.Detalle(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  ResponderDetalle(AResponse, StrToIntDef(ParametroConsulta(ARequest, 'id'), 0), Default(TDecisionEscrita),
    ParametroConsulta(ARequest, 'decision') = '1');
end;

class procedure TControladorEncargos.GuardarDecision(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LEncargo: TEncargo;
  LEscrita: TDecisionEscrita;
  LArchivo: TArchivoEncargo;
  LYa: TDecision;
  LYaEstaban: TArray<TDecision>;
  LRuta: string;
  LRutas: TArray<string>;
  LRepetida: Boolean;
begin
  LEscrita := Default(TDecisionEscrita);
  LEscrita.Texto := Trim(ParametroCuerpo(ARequest, 'texto').Replace(#13, ''));
  LEscrita.Autor := Trim(ParametroCuerpo(ARequest, 'autor'));
  LEscrita.Rutas := ParametrosCuerpo(ARequest, 'archivo');
  if not TEncargos.Obtener(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0), LEncargo) then
  begin
    ResponderDetalle(AResponse, 0, LEscrita, False);
    Exit;
  end;
  // Las rutas de la petición solo eligen entre las del encargo.
  LRutas := nil;
  for LArchivo in TEncargos.Archivos(LEncargo.Id) do
    if MatchText(LArchivo.Ruta, LEscrita.Rutas) and not MatchText(LArchivo.Ruta, LRutas) then
      LRutas := LRutas + [LArchivo.Ruta];
  if LEscrita.Texto = '' then
    LEscrita.Error := Tr('La decisión está vacía.')
  else if Length(LEscrita.Texto) > TDecisiones.MaxTexto then
    LEscrita.Error := TrF('El texto es demasiado largo: caben %d caracteres.', [TDecisiones.MaxTexto])
  else if (LRutas = nil) or (Length(LRutas) > MaxArchivosDecision) then
    LEscrita.Error := TrF('Marca entre uno y %d archivos.', [MaxArchivosDecision])
  else if not TDecisiones.AutorPermitido(LEscrita.Autor, '') then
    LEscrita.Error := Tr('Ese nombre es el de una sesión de un agente: firma con el tuyo o déjalo vacío.');
  if LEscrita.Error <> '' then
  begin
    ResponderDetalle(AResponse, LEncargo.Id, LEscrita, False);
    Exit;
  end;
  LYaEstaban := TDecisiones.DeEncargo(LEncargo.Id);
  for LRuta in LRutas do
  begin
    // Un doble clic no la guarda dos veces.
    LRepetida := False;
    for LYa in LYaEstaban do
      LRepetida := LRepetida or (SameText(LYa.Ruta, LRuta) and (LYa.Texto = LEscrita.Texto));
    if not LRepetida then
      TDecisiones.Agregar(LRuta, LEscrita.Texto, LEscrita.Autor, LEncargo.Id);
  end;
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/encargo?id=' + IntToStr(LEncargo.Id) + '&decision=1#decisiones');
end;

procedure ResponderDetalle(AResponse: TWebResponse; AId: Integer; const AEscrita: TDecisionEscrita; AGuardada: Boolean);
var
  LEncargo: TEncargo;
  LArchivos: TArray<TArchivoEncargo>;
  LCuerpo, LResumen: string;
  LCommit: TCommitEncargo;
  LCommits: TArray<TCommitEncargo>;
  LFiltro: TFiltroBitacora;
  LAcciones: TArray<TAccionAgente>;
  I: Integer;
begin
  if not TEncargos.Obtener(AId, LEncargo) then
  begin
    Responder(AResponse, '<h2>' + Tr('Encargo') + '</h2><p class="vacio">' + Tr('Ese encargo no existe o ya se borró.') +
      '</p><p><a href="/encargos">' + Tr('Todos los encargos') + '</a></p>', 404);
    Exit;
  end;
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Sesion := LEncargo.Sesion;
  LFiltro.Desde := LEncargo.Inicio;
  LFiltro.Hasta := LEncargo.Fin;
  LAcciones := TBitacora.Listar(LFiltro);
  LCommits := TEncargos.Commits(LEncargo.Id);
  LArchivos := TEncargos.Archivos(LEncargo.Id);

  LCuerpo := '<p><a href="/encargos">' + Tr('Todos los encargos') + '</a> · <a href="/encargos?sesion=' + Url(LEncargo.Sesion) +
    '&amp;dias=3650">' + Tr('Los de esta sesión') + '</a></p><h2>' + TrF('Encargo %d', [LEncargo.Id]) + '</h2><p>' +
    Esc(LEncargo.Inicio) + IfThen(LEncargo.Fin = '', '', ' → ' + Esc(LEncargo.Fin)) + ' · ' + Esc(NombreEstado(LEncargo.Estado)) +
    ' · ' + Esc(LEncargo.Trabajos.Replace(#10, ', ')) + ' · ' + Esc(LEncargo.Cliente) + '</p>' + Recuento(LEncargo, LAcciones) +
    MeLoCreo(LEncargo) + TControladorAtencion.BotonRevisado(LEncargo.Id, LEncargo.Fin, LEncargo.Revisado);
  if AGuardada then
    LCuerpo := LCuerpo + '<p class="ok">' + Tr('Decisión guardada.') + '</p>';
  if LEncargo.Avisos <> '' then
    LCuerpo := LCuerpo + '<p class="aviso">' + Esc(LEncargo.Avisos).Replace(#10, '<br>') + '</p>';
  LCuerpo := LCuerpo + Decisiones(LEncargo, LArchivos, LCommits, AEscrita) + '<h3>' + Tr('Qué se pidió') + '</h3><pre' + EstiloTexto + '>' + Esc(LEncargo.Peticion) + '</pre>' +
    '<h3 id="cambios">' + Tr('Qué cambió') + '</h3>';
  if LEncargo.Fin = '' then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Se sabrá cuando el agente termine o le pidas otra cosa.') + '</p>'
  else
    LCuerpo := LCuerpo + EnlaceDeshacer(LEncargo, LArchivos) + TablaArchivos(LEncargo.Id, LArchivos);
  if Length(LCommits) > 0 then
  begin
    LCuerpo := LCuerpo + '<h3>Commits</h3><ul>';
    for LCommit in LCommits do
      LCuerpo := LCuerpo + '<li><code>' + Esc(Copy(LCommit.CommitGit, 1, 10)) + '</code> ' + Esc(LCommit.Asunto) + '</li>';
    LCuerpo := LCuerpo + '</ul>';
  end;
  LCuerpo := LCuerpo + SeccionTokens(LEncargo) + '<h3>' + Tr('Qué dijo el agente') + '</h3><p>' + Tr('Es su versión: compárala con lo que cambió y con ' +
    'las acciones de abajo.') + '</p>' + IfThen(LEncargo.Respuesta = '', '<p class="vacio">' + Tr('(sin respuesta)') + '</p>',
    '<div class="manual-texto respuesta-agente">' + TControladorEncargos.ConFormato(LEncargo.Respuesta) + '</div><details><summary>' +
    Tr('Ver el texto original') + '</summary><pre' + EstiloTexto + '>' + Esc(LEncargo.Respuesta) + '</pre></details>') + DichoYVisto(LEncargo) +
    '<h3 id="acciones">' + Tr('Qué se vio hacer') + '</h3>';
  LResumen := ResumenAcciones(LAcciones);
  if LResumen <> '' then
    LCuerpo := LCuerpo + '<p>' + Esc(LResumen) + '</p>';
  if Length(LAcciones) = 0 then
    LCuerpo := LCuerpo + '<p class="vacio">' + Tr('Ninguna edición ni comando.') + '</p>'
  else
  begin
    LCuerpo := LCuerpo + '<div class="tabla-ancha"><table class="tabla"><thead><tr><th>' + Tr('Fecha') + '</th><th>' +
      Tr('Tipo') + '</th><th>' + Tr('Resultado') + '</th><th>' + Tr('Qué') + '</th></tr></thead><tbody>';
    // De la primera a la última: se lee como pasó.
    for I := Integer(High(LAcciones)) downto 0 do
      LCuerpo := LCuerpo + '<tr><td>' + Esc(Copy(LAcciones[I].Fecha, 12, 8)) + '</td><td>' + Esc(LAcciones[I].Tipo) +
        '</td><td class="' + IfThen(LAcciones[I].Resultado = 'ok', 'ok', IfThen(LAcciones[I].Resultado = 'fallo', 'error',
        'aviso')) + '">' + Esc(LAcciones[I].Resultado) + '</td><td>' + Esc(LAcciones[I].Resumen) +
        IfThen(LAcciones[I].Detalle = '', '', '<details><summary>' + Tr('Detalle') + '</summary><pre' + EstiloTexto + '>' +
        Esc(LAcciones[I].Detalle) + '</pre></details>') + '</td></tr>';
    LCuerpo := LCuerpo + '</tbody></table></div>';
  end;
{$IFNDEF SIN_GUGULLM}
  LCuerpo := LCuerpo + TControladorDialogos.BotonArchivar(LEncargo.Id, LEncargo.Fin <> '');
{$ENDIF}
  LCuerpo := LCuerpo + '<form method="post" class="zona-peligro" action="/encargos/borrar" onsubmit="return confirm(''' +
    Esc(Tr('¿Borrar este encargo, con su petición, su respuesta y sus acciones? No se puede deshacer.')) +
    ''')"><input type="hidden" name="id" value="' + IntToStr(LEncargo.Id) + '"><button type="submit" class="peligro">' +
    Tr('Borrar este encargo') + '</button></form>';
  Responder(AResponse, LCuerpo, IfThen(AEscrita.Error = '', '200', '400').ToInteger);
end;

class procedure TControladorEncargos.Borrar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  if TEncargos.Borrar(StrToIntDef(ParametroCuerpo(ARequest, 'id'), 0)) then
    // Lo guardado de sus archivos se va con él.
    TAnalisisEncargos.LimpiarFotos(IfThen(DiasFotos > 0, DiasFotos, DiasRetencion));
  AResponse.StatusCode := 303;
  AResponse.SetCustomHeader('Location', '/encargos');
end;

class procedure TControladorEncargos.Evento(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LValor: TJSONValue;
  LRespuesta: TJSONObject;
  LMotivo: string;
  LId, LEstado: Integer;
begin
  LId := 0;
  LEstado := 200;
  LMotivo := '';
  if Length(ARequest.RawContent) > MaxCuerpoEvento then
  begin
    LEstado := 413;
    LMotivo := Tr('El evento es demasiado grande.');
  end
  else
  begin
    LValor := TJSONObject.ParseJSONValue(TEncoding.UTF8.GetString(ARequest.RawContent));
    try
      if LValor is TJSONObject then
        LId := TAnalisisEncargos.Evento(TJSONObject(LValor), Autorizados, DiasRetencion, LMotivo, DiasFotos)
      else
      begin
        LEstado := 400;
        LMotivo := Tr('El cuerpo no es un objeto JSON.');
      end;
    finally
      LValor.Free;
    end;
  end;
  LRespuesta := TJSONObject.Create;
  try
    LRespuesta.AddPair('ok', TJSONBool.Create(LId > 0));
    if LId > 0 then
      LRespuesta.AddPair('id', TJSONNumber.Create(LId))
    else
      LRespuesta.AddPair('motivo', LMotivo);
    AResponse.StatusCode := LEstado;
    AResponse.ContentType := 'application/json; charset=utf-8';
    AResponse.Content := LRespuesta.ToJSON;
  finally
    LRespuesta.Free;
  end;
end;

end.
