// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Estado;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// Página /estado: diagnóstico de un vistazo (aplicación, base de datos, vec0, Ollama y trabajos).
  /// Los datos son los reales del proceso y de la base. Ollama solo se consulta con SemanticaActiva=1.
  /// </summary>
  TControladorEstado = class sealed
  public
    class procedure Pagina(AResponse: TWebResponse); static;
    /// <summary>POST /ollama/modelo-chat (modelo): cambia el modelo de chat. Solo modelos ya descargados en Ollama.</summary>
    class procedure CambiarModeloChat(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /estado/ajuste: cambia en caliente el proveedor de chat, los resúmenes, las entidades o el trazado.</summary>
    class procedure Ajustar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /estado/modelos (driver, url, modelo): fragmento con los modelos que devuelve el driver de MakerAI.</summary>
    class procedure Modelos(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /estado/guardar: escribe en MiGuguel.ini los ajustes de proveedor, modelos, resúmenes, entidades y trazado.</summary>
    class procedure Guardar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>GET /estado/rafagas: fragmento con los descansos en curso y los que se han hecho. Lo refresca la tarjeta de ajustes.</summary>
    class procedure Rafagas(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /estado/configuracion: valida el formulario de MiGuguel.ini y escribe las claves que cambian.</summary>
    class procedure Configuracion(ARequest: TWebRequest; AResponse: TWebResponse); static;
  end;

implementation

uses
  MiGuguel.Web.Controladores.Bases,
  MiGuguel.Web.Parametros,
  MiGuguel.Semantica.MakerAi,
  MiGuguel.Aplicacion.AjustesIni,
  MiGuguel.Aplicacion.Bases,
  MiGuguel.Nucleo.ClavesIni,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.EstadoDeCambios,
{$IFNDEF SIN_PASTREE}
  MiGuguel.Nucleo.Pastree,
  MiGuguel.Nucleo.PastreeVivo,
{$ENDIF}
{$IFNDEF SIN_ATLAS}
  MiGuguel.Nucleo.Atlas,
{$ENDIF}
  System.IniFiles,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  System.JSON,
  System.Net.HttpClient,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Datos.Bloqueos,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Errores,
  MiGuguel.Datos.Esquema,
  MiGuguel.Datos.Estadisticas,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Indexador.Gestor,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Modulos,
  MiGuguel.Nucleo.Formato,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rafagas,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Nucleo.RegistroVuelo,
  MiGuguel.Web.Mcp.Flujo,
  MiGuguel.Web.Plantillas;

const
  TiempoEsperaOllamaMs = 2000;
  MarcadorEstado = '<!--ESTADO-->';

type
  /// <summary>Datos de la base leídos con el lock de la conexión compartida.</summary>
  TDatosBD = record
    Ruta: string;
    Tamano: Int64;
    VersionSqlite: string;
    VersionEsquema: string;
    Error: string;
    Trabajos: TArray<TArray<string>>;
    Archivos: string;
    Fragmentos: string;
    Vectores: TArray<TArray<string>>;
  end;

  /// <summary>Respuesta de Ollama a GET /api/tags. Activa = False significa que no se preguntó.</summary>
  TDatosOllama = record
    Activa: Boolean;
    Respondio: Boolean;
    Error: string;
    Nombres: TArray<string>;
  end;

function Escapar(const ATexto: string): string;
begin
  Result := TBuscador.EscaparHtml(ATexto);
end;

function Si(AValor: Boolean): string;
begin
  if AValor then
    Result := Tr('sí')
  else
    Result := Tr('no');
end;

/// <summary>Una fila de datos (dt/dd). AClase: '', 'ok' o 'aviso' para colorear el valor.</summary>
function Dato(const AEtiqueta, AValor, AClase: string): string;
begin
  Result := '<div class="dato"><dt>' + Escapar(AEtiqueta) + '</dt><dd' +
    IfThen(AClase <> '', ' class="' + AClase + '"', '') + '>' + Escapar(AValor) + '</dd></div>';
end;

function Tarjeta(const ATitulo, AContenido: string): string;
begin
  Result := '<article class="estado-tarjeta"><h2>' + Escapar(ATitulo) + '</h2>' + AContenido + '</article>';
end;

/// <summary>Una tarjeta con mucho contenido: va debajo de las demás y ocupa todo el ancho.</summary>
function TarjetaAncha(const ATitulo, AContenido: string): string;
begin
  Result := '<article class="estado-tarjeta estado-ancha"><h2>' + Escapar(ATitulo) + '</h2>' + AContenido + '</article>';
end;

/// <summary>Tabla con el estilo de la lista de trabajos. Cada celda lleva su cabecera en data-etiqueta.</summary>
function Tabla(const ACabeceras: array of string; const AFilas: TArray<TArray<string>>): string;
var
  LFila: TArray<string>;
  I, J: NativeInt;
begin
  if Length(AFilas) = 0 then
    Exit('<p class="resumen">' + Tr('Ninguno.') + '</p>');

  Result := '<table class="tabla"><thead><tr>';
  for I := 0 to High(ACabeceras) do
    Result := Result + '<th>' + Escapar(ACabeceras[I]) + '</th>';
  Result := Result + '</tr></thead><tbody>';
  for LFila in AFilas do
  begin
    Result := Result + '<tr>';
    for J := 0 to High(LFila) do
      Result := Result + '<td data-etiqueta="' + Escapar(ACabeceras[J]) + '">' + Escapar(LFila[J]) + '</td>';
    Result := Result + '</tr>';
  end;
  Result := Result + '</tbody></table>';
end;

var
  /// <summary>
  /// Última lectura de los recuentos de la base. COUNT(*) de fragmentos y vectores recorre toda la tabla (7 s en un
  /// índice grande), así que se reutiliza durante CacheBDMs: son cifras para mirar, no para decidir nada.
  /// </summary>
  GCacheBD: TDatosBD;
  GCacheBDInstante: UInt64;
  GCacheBDValida: Boolean;
  GCerrojoCacheBD: TCriticalSection;

const
  CacheBDMs = 30000;

function LeerBDSinCache: TDatosBD;
var
  LRecuentos: TRecuentosBd;
  LRutaWal: string;
begin
  Result := Default(TDatosBD);
  Result.Ruta := TAplicacion.RutaBaseDatos;
  Result.Tamano := 0;
  if TFile.Exists(Result.Ruta) then
    Result.Tamano := TFile.GetSize(Result.Ruta);
  LRutaWal := Result.Ruta + '-wal';
  if TFile.Exists(LRutaWal) then
    Result.Tamano := Result.Tamano + TFile.GetSize(LRutaWal);

  try
    LRecuentos := TRepositorioEstadisticas.RecuentosBd;
    Result.VersionSqlite := LRecuentos.VersionSqlite;
    Result.VersionEsquema := LRecuentos.VersionEsquema;
    Result.Trabajos := LRecuentos.Trabajos;
    Result.Archivos := LRecuentos.Archivos;
    Result.Fragmentos := LRecuentos.Fragmentos;
    Result.Vectores := LRecuentos.Vectores;
  except
    on E: Exception do
      Result.Error := E.Message;
  end;
end;

function LeerBD: TDatosBD;
var
  LAhora: UInt64;
  LRuta: string;
begin
  LAhora := TThread.GetTickCount64;
  GCerrojoCacheBD.Enter;
  try
    // Sin error y de la misma base: la cache vale mientras no pasen CacheBDMs.
    if GCacheBDValida and (LAhora - GCacheBDInstante < CacheBDMs) and (GCacheBD.Ruta = TAplicacion.RutaBaseDatos) then
    begin
      Result := GCacheBD;
      // El tamaño del fichero sí se lee siempre: es barato y es lo que se mira mientras indexa.
      LRuta := Result.Ruta;
      if TFile.Exists(LRuta) then
      begin
        Result.Tamano := TFile.GetSize(LRuta);
        if TFile.Exists(LRuta + '-wal') then
          Result.Tamano := Result.Tamano + TFile.GetSize(LRuta + '-wal');
      end;
      Exit;
    end;
  finally
    GCerrojoCacheBD.Leave;
  end;
  Result := LeerBDSinCache;
  if Result.Error = '' then
  begin
    GCerrojoCacheBD.Enter;
    try
      GCacheBD := Result;
      GCacheBDInstante := LAhora;
      GCacheBDValida := True;
    finally
      GCerrojoCacheBD.Leave;
    end;
  end;
end;

/// <summary>
/// Pregunta a Ollama qué modelos hay descargados. Solo se llama con SemanticaActiva=1 y fuera del lock.
/// Espera como máximo TiempoEsperaOllamaMs en la conexión y en la respuesta.
/// </summary>
function LeerOllama: TDatosOllama;
var
  LCliente: THTTPClient;
  LRespuesta: IHTTPResponse;
  LJson: TJSONValue;
  LModelos: TJSONArray;
  LEntrada: TJSONValue;
  I: Integer;
begin
  Result.Activa := TAplicacion.Configuracion.SemanticaActiva;
  Result.Respondio := False;
  Result.Error := '';
  SetLength(Result.Nombres, 0);
  if not Result.Activa then
    Exit;

  LCliente := THTTPClient.Create;
  try
    LCliente.ConnectionTimeout := TiempoEsperaOllamaMs;
    LCliente.ResponseTimeout := TiempoEsperaOllamaMs;
    try
      LRespuesta := LCliente.Get(TAplicacion.Configuracion.OllamaUrl + '/api/tags');
    except
      on E: Exception do
      begin
        Result.Error := E.Message;
        Exit;
      end;
    end;
  finally
    LCliente.Free;
  end;

  if LRespuesta.StatusCode <> 200 then
  begin
    Result.Error := TrF('respondió con código %d', [LRespuesta.StatusCode]);
    Exit;
  end;

  LJson := TJSONObject.ParseJSONValue(LRespuesta.ContentAsString);
  try
    if not (LJson is TJSONObject) then
    begin
      Result.Error := Tr('respuesta no válida');
      Exit;
    end;
    LModelos := TJSONObject(LJson).GetValue('models') as TJSONArray;
    if LModelos <> nil then
    begin
      SetLength(Result.Nombres, LModelos.Count);
      for I := 0 to LModelos.Count - 1 do
      begin
        LEntrada := TJSONObject(LModelos.Items[I]).GetValue('name');
        if LEntrada <> nil then
          Result.Nombres[I] := LEntrada.Value;
      end;
    end;
    Result.Respondio := True;
  finally
    LJson.Free;
  end;
end;

function TarjetaAplicacion(const AVersionSqlite: string): string;
var
  LCfg: string;
begin
  if TAplicacion.Configuracion.SemanticaActiva then
    LCfg := Tr('activa')
  else
    LCfg := Tr('desactivada');
  Result := Tarjeta(Tr('Aplicación'),
    '<dl class="datos">' +
    Dato(Tr('Puerto'), IntToStr(TAplicacion.Configuracion.Puerto), '') +
    Dato(Tr('Bandeja del sistema (MiGuguel.ini)'), Si(TAplicacion.Configuracion.Bandeja), '') +
    Dato(Tr('Búsqueda semántica (SemanticaActiva)'), LCfg, '') +
    Dato(Tr('Versión de SQLite'), AVersionSqlite, '') +
    '</dl>');
end;

function TarjetaBD(const ADatos: TDatosBD): string;
var
  LEsquema: string;
  LContenido: string;
begin
  LEsquema := ADatos.VersionEsquema;
  if LEsquema = IntToStr(VersionEsquemaActual) then
    LEsquema := TrF('%s (correcto)', [LEsquema])
  else
    LEsquema := TrF('%s (la aplicación espera %d)', [LEsquema, VersionEsquemaActual]);

  LContenido := '<dl class="datos">' +
    Dato(Tr('Ruta'), ADatos.Ruta, '') +
    Dato(Tr('Tamaño (fichero y WAL)'), TFormato.Tamano(ADatos.Tamano), '') +
    Dato(Tr('Versión del esquema'), LEsquema, '') +
    Dato(Tr('Archivos indexados'), ADatos.Archivos, '') +
    Dato(Tr('Fragmentos de código'), ADatos.Fragmentos, '') +
    '</dl>';

  if ADatos.Error <> '' then
    LContenido := LContenido + '<p class="aviso">' + TrF('No se pudo leer la base: %s', [Escapar(ADatos.Error)]) + '</p>'
  else
  begin
    LContenido := LContenido + '<h3>' + Tr('Trabajos por estado') + '</h3>' +
      Tabla([Tr('Estado'), Tr('Trabajos')], ADatos.Trabajos) +
      '<h3>' + Tr('Vectores por modelo') + '</h3>' +
      Tabla([Tr('Modelo'), Tr('Vectores'), Tr('Dimensión')], ADatos.Vectores);
  end;
  Result := Tarjeta(Tr('Base de datos'), LContenido);
end;

function TarjetaVec: string;
var
  LTexto: string;
begin
  if TFabricaConexiones.VecDisponible then
    LTexto := Tr('cargada')
  else
    LTexto := Tr('no cargada (la búsqueda semántica calcula en Pascal)');
  Result := Tarjeta(Tr('Extensión vec0 (sqlite-vec)'),
    '<dl class="datos">' + Dato('vec0.dll', LTexto, IfThen(TFabricaConexiones.VecDisponible, 'ok', '')) + '</dl>');
end;

/// <summary>Elige el modelo de chat entre los descargados en Ollama. El cambio no se guarda en MiGuguel.ini.</summary>
function SelectorModeloChat(const ADatos: TDatosOllama): string;
var
  LActual: string;
  I: Integer;
begin
  if not (ADatos.Activa and ADatos.Respondio) then
    Exit('');
  // El selector cambia el modelo de Ollama; con LM Studio el modelo lo elige el propio LM Studio.
  if TAplicacion.ProveedorChatNombre <> 'ollama' then
    Exit('<p class="meta">' + Tr('El chat usa MakerAI: el modelo se cambia en su proveedor (MakerAiModeloChat).') + '</p>');
  if Length(ADatos.Nombres) = 0 then
    Exit('<p class="meta">' + Tr('Ollama no tiene modelos descargados.') + '</p>');
  LActual := TAplicacion.ModeloChat;
  Result := '<form class="selector-modelo" hx-post="/ollama/modelo-chat" hx-target="#cambio-modelo" ' +
    'hx-swap="innerHTML"><label>' + Tr('Modelo de chat (sin reiniciar):') + ' <select name="modelo">';
  for I := 0 to Integer(Length(ADatos.Nombres)) - 1 do
    Result := Result + '<option value="' + Escapar(ADatos.Nombres[I]) + '"' +
      IfThen(ADatos.Nombres[I] = LActual, ' selected', '') + '>' + Escapar(ADatos.Nombres[I]) + '</option>';
  Result := Result + '</select></label> <button type="submit">' + Tr('Usar este modelo') + '</button></form>' +
    '<p id="cambio-modelo"></p>';
end;

function TarjetaOllama(const ADatos: TDatosOllama): string;
var
  LContenido: string;
  LModelo: string;
begin
  if not ADatos.Activa then
    Exit(Tarjeta('Ollama',
      '<p class="resumen">' + Tr('Desactivada (SemanticaActiva=0). No se hace ninguna petición a Ollama.') + '</p>'));

  LContenido := '<dl class="datos">' + Dato(Tr('Servidor'), TAplicacion.Configuracion.OllamaUrl, '');
  if not ADatos.Respondio then
    LContenido := LContenido + Dato(Tr('Respuesta'), TrF('error: %s', [ADatos.Error]), 'aviso') +
      Dato(Tr('Modelos'), Tr('no se pueden comprobar'), '')
  else
  begin
    LContenido := LContenido + Dato(Tr('Respuesta'), Tr('responde'), 'ok');
    LModelo := TAplicacion.Configuracion.OllamaModelo;
    if TFormato.ModeloDescargado(LModelo, ADatos.Nombres) then
      LContenido := LContenido + Dato(TrF('Modelo de embeddings (%s)', [LModelo]), Tr('descargado'), 'ok')
    else
      LContenido := LContenido + Dato(TrF('Modelo de embeddings (%s)', [LModelo]), Tr('no descargado'), 'aviso');
    LModelo := TAplicacion.ModeloChat;
    if TAplicacion.ProveedorChatNombre <> 'ollama' then
      LContenido := LContenido + Dato(TrF('Modelo de chat (%s)', [LModelo]), TrF('servido por MakerAI (%s)',
        [TAplicacion.DriverChat]), '')
    else if TFormato.ModeloDescargado(LModelo, ADatos.Nombres) then
      LContenido := LContenido + Dato(TrF('Modelo de chat (%s)', [LModelo]), Tr('descargado'), 'ok')
    else
      LContenido := LContenido + Dato(TrF('Modelo de chat (%s)', [LModelo]), Tr('no descargado'), 'aviso');
  end;
  Result := Tarjeta('Ollama', LContenido + '</dl>' + SelectorModeloChat(ADatos));
end;

/// <summary>
/// ¿El programa en marcha está al día con el disco? Lo mismo que la herramienta MCP estado_de_cambios: el ejecutable frente a los
/// fuentes y al último movimiento de git, y las claves del .ini que cambiaron tras el arranque. De las claves solo se dice el
/// nombre: su valor puede ser un secreto.
/// </summary>
function TarjetaAlDia: string;
var
  LRaiz, LRutaIni, LClaves, LContenido, LProblema: string;
  LDatos: TDatosCambios;
  LProblemas: TArray<string>;
  LCambio: TCambioIni;
  LAlDia: Boolean;
begin
  LRaiz := ExcludeTrailingPathDelimiter(TAplicacion.RutaBase);
  LRutaIni := TPath.Combine(LRaiz, TConfiguracion.NombreArchivoIni);
  LDatos := TEstadoDeCambios.Recoger(LRaiz, LRutaIni, 5);
  LProblemas := TEstadoDeCambios.Problemas(LDatos);
  LAlDia := Length(LProblemas) = 0;
  LClaves := '';
  for LCambio in LDatos.CambiosIni do
    LClaves := LClaves + IfThen(LClaves <> '', ', ', '') + LCambio.Clave;
  LContenido := '<dl class="datos">' +
    Dato(Tr('¿Está al día?'), IfThen(LAlDia, Tr('sí'), Tr('NO')), IfThen(LAlDia, 'ok', 'aviso')) +
    Dato(Tr('Arrancó el'), FormatDateTime('dd/mm/yyyy hh:nn:ss', LDatos.ProcesoInicio), '') +
    Dato(Tr('Ejecutable compilado el'), FormatDateTime('dd/mm/yyyy hh:nn:ss', LDatos.EjecutableFecha), '');
  if LDatos.Git.Valida then
    LContenido := LContenido + Dato(Tr('Último movimiento de HEAD'), LDatos.Git.Hash + ' · ' + LDatos.Git.Mensaje, '')
  else
    LContenido := LContenido + Dato(Tr('Último movimiento de HEAD'), Tr('no hay un repositorio git legible junto al programa'), '');
  LContenido := LContenido +
    Dato(Tr('Fuentes más nuevos que el ejecutable'), IntToStr(LDatos.FuentesTotal), IfThen(LDatos.FuentesTotal > 0, 'aviso', '')) +
    Dato(Tr('Claves del .ini distintas de las del arranque'), IfThen(LClaves = '', Tr('ninguna'), LClaves),
      IfThen(LClaves <> '', 'aviso', '')) + '</dl>';
  if not LAlDia then
  begin
    LContenido := LContenido + '<p class="resumen">' + Tr('Qué no está al día:') + '</p><ul>';
    for LProblema in LProblemas do
      LContenido := LContenido + '<li>' + Escapar(LProblema) + '</li>';
    LContenido := LContenido + '</ul>';
  end;
  Result := Tarjeta(Tr('¿Está al día este servidor?'), LContenido);
end;

{$IFNDEF SIN_PASTREE}
var
  /// <summary>Versión que dijo el ejecutable de pastree la última vez, para no lanzarlo en cada visita a /estado.</summary>
  GPastreeVersion: string;
  GPastreeVersionExe: string;
  GPastreeVersionInstante: UInt64;
  GCerrojoPastree: TCriticalSection;

const
  PastreeVersionMs = 300000;

function VersionDePastree(const AExe: string): string;
var
  LAhora: UInt64;
  LVersion: string;
begin
  LAhora := TThread.GetTickCount64;
  GCerrojoPastree.Enter;
  try
    if (GPastreeVersionExe = AExe) and (GPastreeVersionInstante <> 0) and (LAhora - GPastreeVersionInstante < PastreeVersionMs) then
      Exit(GPastreeVersion);
  finally
    GCerrojoPastree.Leave;
  end;
  // El ejecutable se lanza fuera del cerrojo (tarda unas décimas de segundo, o 10 como mucho si se cuelga).
  if not TPastree.Version(AExe, LVersion) then
    LVersion := '';
  GCerrojoPastree.Enter;
  try
    GPastreeVersion := LVersion;
    GPastreeVersionExe := AExe;
    GPastreeVersionInstante := LAhora;
  finally
    GCerrojoPastree.Leave;
  end;
  Result := LVersion;
end;
{$ENDIF}

/// <summary>El plugin opcional pastree: si está compilado en este programa, si está activo y con qué ejecutable, versión y trabajos.</summary>
function TarjetaPastree: string;
var
  LContenido: string;
{$IFNDEF SIN_PASTREE}
  LConfig: TConfiguracion;
  LExiste, LActivo: Boolean;
  LVersion, LExe, LOpciones, LCandidato, LTrabajosEnUso, LCasillas, LVistos, LNombre: string;
  LTrabajo: TTrabajo;
{$ENDIF}
begin
{$IFDEF SIN_PASTREE}
  LContenido := '<dl class="datos">' + Dato(Tr('Compilado en este programa'), Tr('no (perfil básico, SIN_PASTREE)'), '') + '</dl>' +
    '<p class="resumen">' + Tr('pastree es un plugin opcional: índice semántico de Delphi (referencias, renombrado e impacto por ' +
    'identidad de símbolo). Este programa se compiló sin él.') + '</p>';
{$ELSE}
  LConfig := TAplicacion.Configuracion;
  LExe := TPastree.Exe(LConfig.PastreeExe);
  LExiste := (LExe <> '') and TFile.Exists(LExe);
  LActivo := TPastree.Activo(LConfig.PastreeActivo);
  LVersion := '';
  if LActivo and LExiste then
    LVersion := VersionDePastree(LExe);
  LTrabajosEnUso := TPastree.Trabajos(LConfig.PastreeTrabajos);
  LCasillas := '';
  LVistos := '';
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
  begin
    LCasillas := LCasillas + '<label class="casilla"><input type="checkbox" name="trabajo" value="' + Escapar(LTrabajo.Nombre) + '"' +
      IfThen(TPastree.EnLista(LTrabajosEnUso, LTrabajo.Nombre), ' checked', '') + '> ' + Escapar(LTrabajo.Nombre) + '</label> ';
    LVistos := LVistos + ',' + LTrabajo.Nombre;
  end;
  // Un nombre autorizado que ya no es un trabajo indexado se enseña igual, para que no se pierda sin que se vea.
  for LNombre in LTrabajosEnUso.Split([',']) do
    if (Trim(LNombre) <> '') and not TPastree.EnLista(LVistos, LNombre) then
      LCasillas := LCasillas + '<label class="casilla"><input type="checkbox" name="trabajo" value="' + Escapar(Trim(LNombre)) +
        '" checked> ' + TrF('%s (no indexado)', [Escapar(Trim(LNombre))]) + '</label> ';
  LOpciones := '';
  for LCandidato in TPastree.Candidatos(ExcludeTrailingPathDelimiter(TAplicacion.RutaBase)) do
    LOpciones := LOpciones + '<option value="' + Escapar(LCandidato) + '">';
  LContenido := '<dl class="datos">' +
    Dato(Tr('Compilado en este programa'), Tr('sí'), 'ok') +
    // Selector sí/no: se aplica al momento (y se guarda en MiGuguel.ini); la respuesta recarga la página.
    '<div class="dato"><dt>' + Tr('Activo (PastreeActivo)') + '</dt><dd><form class="ajuste" hx-post="/estado/ajuste" ' +
    'hx-trigger="change" hx-target="#pastree-mensaje" hx-swap="innerHTML"><input type="hidden" name="clave" value="pastree">' +
    '<select name="valor" aria-label="' + Tr('Plugin pastree activo') + '"><option value="1"' + IfThen(LActivo, ' selected', '') +
    '>' + Tr('sí') + '</option><option value="0"' + IfThen(LActivo, '', ' selected') + '>' + Tr('no') +
    '</option></select></form></dd></div>' +
    // Ejecutable: se escribe o se elige de la lista (los pastree-mcp.exe que hay a la vista) y se aplica al cambiar.
    '<div class="dato"><dt>' + Tr('Ejecutable (PastreeExe)') + '</dt><dd' + IfThen(LActivo and not LExiste, ' class="aviso"', '') +
    '><form class="ajuste" hx-post="/estado/ajuste" hx-trigger="change" hx-target="#pastree-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="pastreeexe"><input type="text" name="valor" list="pastree-candidatos" ' +
    'value="' + Escapar(LExe) + '" placeholder="' + Tr('ruta de pastree-mcp.exe') + '" aria-label="' +
    Tr('Ejecutable de pastree') + '" size="30" ' +
    'style="width:100%">' + '<datalist id="pastree-candidatos">' + LOpciones + '</datalist></form>' +
    IfThen(LExiste or (LExe = ''), '', '<small>' + Tr('No existe ese archivo.') + '</small>') + '</dd></div>' +
    Dato(Tr('Versión'), IfThen(not LActivo, Tr('apagado'), IfThen(not LExiste, '—', IfThen(LVersion = '',
      Tr('no responde a --version'), LVersion))), IfThen(LActivo and LExiste and (LVersion = ''), 'aviso', '')) +
    // Trabajos autorizados: una casilla por trabajo indexado; se aplica al marcar y se guarda en MiGuguel.ini.
    '<div class="dato"><dt>' + Tr('Trabajos autorizados (PastreeTrabajos)') + '</dt><dd' +
    IfThen(LActivo and (LTrabajosEnUso = ''), ' class="aviso"', '') +
    '><form class="ajuste" hx-post="/estado/ajuste" hx-trigger="change" hx-target="#pastree-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="pastreetrabajos">' + LCasillas +
    IfThen(LTrabajosEnUso = '', '<small>' + Tr('ninguno: marca los que pastree puede analizar') + '</small>', '') +
    '</form></dd></div>' +
    Dato(Tr('Tiempo máximo por llamada'), IntToStr(LConfig.PastreeTiempoMaxSeg) + ' s', '') +
    Dato(Tr('Abierto entre llamadas (PastreeVivoMin)'), IfThen(LConfig.PastreeVivoMin = 0, Tr('no: un proceso por llamada'),
      TrF('%d min sin uso; abiertos ahora: %d de %d (unos 200 MB cada uno)', [LConfig.PastreeVivoMin, TPastreeVivo.Abiertos,
      TPastreeVivo.MaxProcesos])), '') +
    Dato(Tr('Herramientas MCP'), Tr('pastree_referencias, pastree_renombrar, pastree_impacto, pastree_consultar y find_usages ' +
      'con motor=pastree'), '') + '</dl>';
  LContenido := LContenido + '<p id="pastree-mensaje" class="meta"></p>' +
    '<p class="meta"><a href="/pastree">' + Tr('Página /pastree: referencias, llamadores, impacto y plan de renombrado') + '</a></p>';
  if not LActivo then
    LContenido := LContenido + '<p class="resumen">' + Tr('Apagado. Para usarlo: compila pastree-mcp aparte, pon en MiGuguel.ini ' +
      'PastreeExe=<ruta> y PastreeTrabajos=<trabajos>, y elige «sí» arriba; cada llamada pide además confirmar=1. Para ocultar sus ' +
      'herramientas, quita «pastree» de Modulos.') + '</p>';
{$ENDIF}
  Result := Tarjeta(Tr('Plugin pastree (opcional)'), LContenido);
end;

function TarjetaTrabajos: string;
var
  LActivos: Boolean;
begin
  LActivos := Assigned(TAplicacion.Gestor) and TAplicacion.Gestor.HayActivos;
  Result := Tarjeta(Tr('Trabajos'),
    '<dl class="datos">' + Dato(Tr('Hay trabajos activos'), Si(LActivos), IfThen(LActivos, 'aviso', '')) + '</dl>');
end;

function TarjetaRendimiento: string;
var
  LFormato: TFormatSettings;
  LUltimas: TArray<TConsultaLenta>;
  LFilas: TArray<TArray<string>>;
  LContenido: string;
  I: Integer;
begin
  LFormato := TFormatSettings.Create('es-ES');
  LUltimas := TMetricasBusqueda.UltimasLentas;
  SetLength(LFilas, Length(LUltimas));
  for I := 0 to Integer(Length(LUltimas)) - 1 do
    LFilas[I] := [FormatDateTime('dd/mm/yyyy hh:nn:ss', LUltimas[I].Momento, TFormatSettings.Invariant),
      LUltimas[I].Modo, LUltimas[I].Texto, IntToStr(LUltimas[I].Milisegundos)];
  LContenido := '<dl class="datos">' +
    Dato(Tr('Búsquedas registradas'), IntToStr(TMetricasBusqueda.Busquedas), '') +
    Dato(Tr('Tiempo medio'), FormatFloat('0.0', TMetricasBusqueda.TiempoMedioMs, LFormato) + ' ms', '') +
    Dato(TrF('Consultas lentas (umbral %d ms)', [TAplicacion.Configuracion.ConsultaLentaMs]),
      IntToStr(TMetricasBusqueda.Lentas), IfThen(TMetricasBusqueda.Lentas > 0, 'aviso', '')) +
    Dato(Tr('Archivo de registro'), TRegistro.Ruta, '') +
    '</dl>' +
    '<h3>' + Tr('Últimas consultas lentas') + '</h3>' +
    '<div style="overflow-x:auto">' + Tabla([Tr('Momento'), Tr('Modo'), Tr('Consulta'), Tr('Milisegundos')], LFilas) + '</div>';
  // por_que_lento cruza el registro; se sirve por /asistentes/seccion, que es del grupo calidad.
  if TModulos.Disponible('calidad', TAplicacion.Configuracion.Modulos) then
    LContenido := LContenido + '<style>.asistente-texto{white-space:pre-wrap;background:var(--superficie);border:1px solid var(--borde);' +
    'border-radius:var(--radio);padding:10px 12px;font-size:13px;overflow-x:auto;margin:6px 0}' +
    '.asistente-error{border-color:var(--peligro,#c0392b)}.asistente-aviso{color:var(--secundario);font-size:13px}</style>' +
      '<h3>' + Tr('¿Por qué fue lento?') + '</h3><p class="ayuda">' + Tr('Cruza el registro de los últimos 30 minutos: cada ' +
      'petición lenta de la API con los pasos, bloqueos de la base y consultas lentas que coincidieron.') +
      '</p><div id="por-que-lento">' +
      '<button hx-get="/asistentes/seccion?seccion=lento" hx-target="#por-que-lento" hx-swap="innerHTML">' + Tr('Analizar') +
      '</button></div>';
  Result := Tarjeta(Tr('Rendimiento'), LContenido);
end;

/// <summary>Tabla de grupos: cuáles están compilados en este binario y cuáles activos según Modulos.</summary>
function TarjetaModulos: string;
var
  LGrupo, LCompilado, LActivo, LFilas: string;
begin
  LFilas := '';
  for LGrupo in TModulos.Grupos do
  begin
    if TModulos.Compilado(LGrupo) then
      LCompilado := Tr('Sí')
    else
      LCompilado := Tr('No');
    if TModulos.Compilado(LGrupo) and TModulos.Activo(LGrupo, TAplicacion.Configuracion.Modulos) then
      LActivo := Tr('Sí')
    else
      LActivo := Tr('No');
    LFilas := LFilas + '<tr><td>' + LGrupo + '</td><td>' + LCompilado + '</td><td>' + LActivo + '</td></tr>';
  end;
  Result := Tarjeta(Tr('Módulos'), '<p class="resumen">' + TrF('Modulos = %s. Un grupo activo debe estar compilado.',
    [TAplicacion.Configuracion.Modulos]) + '</p>' +
    '<table><tr><th>' + Tr('Grupo') + '</th><th>' + Tr('Compilado') + '</th><th>' + Tr('Activo') + '</th></tr>' + LFilas +
    '</table>');
end;

/// <summary>Una fila de la tarjeta de salud: un punto de color, el nombre y el motivo.</summary>
function FilaSalud(const ANombre, AColor, AMotivo: string): string;
begin
  Result := '<tr><td><span style="color:' + AColor + '">●</span> ' + Escapar(ANombre) + '</td><td>' +
    Escapar(AMotivo) + '</td></tr>';
end;

/// <summary>Semáforos de un vistazo: base, IA, cerrojo, indexación y errores recientes.</summary>
function TarjetaSalud(const ADatosBD: TDatosBD; const ADatosOllama: TDatosOllama): string;
const
  Verde = '#15803d';
  Ambar = '#b45309';
  Rojo = '#b91c1c';
  Gris = '#6b7280';
var
  LBloqueos: TResumenBloqueos;
  LEstancado: string;
  LErrores: TArray<TErrorRegistrado>;
  LFilas: string;
  LCarga: Integer;
begin
  if ADatosBD.Error <> '' then
    LFilas := FilaSalud(Tr('Base de datos'), Rojo, ADatosBD.Error)
  else
    LFilas := FilaSalud(Tr('Base de datos'), Verde, TrF('abierta, esquema %s', [ADatosBD.VersionEsquema]));

  if not ADatosOllama.Activa then
    LFilas := LFilas + FilaSalud('Ollama', Gris, Tr('desactivada (SemanticaActiva=0)'))
  else if ADatosOllama.Respondio then
    LFilas := LFilas + FilaSalud('Ollama', Verde, Tr('responde'))
  else
    LFilas := LFilas + FilaSalud('Ollama', Rojo, ADatosOllama.Error);

  LBloqueos := TBloqueos.Resumen;
  if TBloqueos.Estancado(LEstancado) then
    LFilas := LFilas + FilaSalud(Tr('Cerrojo de la base'), Rojo, LEstancado)
  else if (LBloqueos.EnEsperaAhora > 0) or (LBloqueos.PoseedorEtiqueta <> '') then
    LFilas := LFilas + FilaSalud(Tr('Cerrojo de la base'), Ambar, TrF('ocupado por «%s»', [LBloqueos.PoseedorEtiqueta]))
  else
    LFilas := LFilas + FilaSalud(Tr('Cerrojo de la base'), Verde, Tr('libre'));

  LCarga := 0;
  if TAplicacion.Gestor <> nil then
    LCarga := TAplicacion.Gestor.Carga;
  if LCarga > 0 then
    LFilas := LFilas + FilaSalud(Tr('Indexación'), Ambar, TrF('%d trabajo(s) activos o en cola', [LCarga]))
  else
    LFilas := LFilas + FilaSalud(Tr('Indexación'), Verde, Tr('sin trabajos activos'));

  // Bajo el depurador del IDE cada petición tarda ~100 ms de más: el depurador se detiene en las excepciones internas
  // de Indy (cierres de conexión). Sin él, la misma petición tarda ~2 ms. Mejor decirlo que dejar creer que el programa es lento.
  if TAplicacion.BajoDepurador then
    LFilas := LFilas + FilaSalud(Tr('Rendimiento'), Ambar, Tr('ejecutándose bajo el depurador del IDE: cada petición tarda ' +
      'unos 100 ms de más. Para medir o usar de verdad, ejecuta sin depurar (Ejecutar sin depurar, Mayús+Ctrl+F9).'));

  // Registro de vuelo: si la sesión anterior acabó sin cerrar (cuelgue, corte), se dice aquí.
  if TRegistroVuelo.CierreAnterior <> '' then
    LFilas := LFilas + FilaSalud(Tr('Cierre anterior'), Ambar, TRegistroVuelo.CierreAnterior);

  LErrores := TErrores.Listar('', 0, 50);
  if Length(LErrores) = 0 then
    LFilas := LFilas + FilaSalud(Tr('Errores'), Verde, Tr('ninguno registrado'))
  else
    LFilas := LFilas + FilaSalud(Tr('Errores'), Ambar, TrF('%d registrado(s); ver /errores', [Length(LErrores)]));

  Result := Tarjeta(Tr('Salud'), '<table class="tabla salud"><tbody>' + LFilas + '</tbody></table>');
end;

class procedure TControladorEstado.CambiarModeloChat(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LModelo: string;
  LDatos: TDatosOllama;
begin
  AResponse.ContentType := TipoHtml;
  LModelo := Trim(ParametroCuerpo(ARequest, 'modelo'));
  LDatos := LeerOllama;
  if not LDatos.Activa then
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := '<p class="aviso">' + Tr('La búsqueda semántica está desactivada (SemanticaActiva=0).') + '</p>';
    Exit;
  end;
  if not LDatos.Respondio then
  begin
    AResponse.StatusCode := 503;
    AResponse.Content := '<p class="aviso">' + TrF('Ollama no responde (%s). El modelo no cambia.', [Escapar(LDatos.Error)]) +
      '</p>';
    Exit;
  end;
  if TAplicacion.ProveedorChatNombre <> 'ollama' then
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := '<p class="aviso">' + Tr('El chat usa MakerAI: el modelo se cambia en su proveedor (MakerAiModeloChat).') +
      '</p>';
    Exit;
  end;
  if (LModelo = '') or not TFormato.ModeloDescargado(LModelo, LDatos.Nombres) then
  begin
    AResponse.StatusCode := 400;
    AResponse.Content := '<p class="aviso">' + TrF('«%s» no está descargado en Ollama.', [Escapar(LModelo)]) + '</p>';
    Exit;
  end;
  TAplicacion.CambiarModeloChat(LModelo);
  AResponse.StatusCode := 200;
  AResponse.Content := '<p class="ok">' + TrF('Modelo de chat: %s. Vale hasta reiniciar MiGuguel; después vuelve el de ' +
    'MiGuguel.ini.', [Escapar(LModelo)]) + '</p>';
end;

const
  DriversMakerAi: array[0..8] of string = ('lmstudio', 'ollama', 'openai', 'claude', 'gemini', 'groq', 'mistral',
    'deepseek', 'generic');
  DriversLocales: array[0..1] of string = ('lmstudio', 'ollama');

function ConfirmacionNube: string;
begin
  Result := '<label><input type="checkbox" name="confirmar" value="1"> ' + Tr('Acepto que el texto de los archivos se envíe ' +
    'a un proveedor en la nube (solo para drivers que no son locales).') + '</label>';
end;

/// <summary>Estado en marcha de las cuatro opciones que se cambian desde aquí, con sus formularios.</summary>
/// <summary>
/// Campo del modelo. Con la lista del driver, un desplegable; si no se puede listar, el texto de siempre con el motivo.
/// Sin listar (al cargar la página) siempre es el texto, para no esperar a la red.
/// </summary>
function CampoModelo(const ADriver, AUrl, AActual: string; ALista: Boolean): string;
var
  LModelos: TArray<string>;
  LError, LOpciones: string;
  I: Integer;
  LEncontrado: Boolean;
begin
  if not ALista then
    Exit('<label>' + Tr('Modelo') + ' <input name="modelo" value="' + Escapar(AActual) + '"></label>');
  if not ListarModelosMakerAi(ADriver, AUrl, LModelos, LError) then
    Exit('<label>' + Tr('Modelo') + ' <input name="modelo" value="' + Escapar(AActual) + '"></label> ' +
      '<span class="meta">' + TrF('No se pudieron listar los modelos: %s', [Escapar(LError)]) + '</span>');
  LEncontrado := False;
  LOpciones := '';
  for I := 0 to Integer(Length(LModelos)) - 1 do
  begin
    if LModelos[I] = AActual then
      LEncontrado := True;
    // Los de embeddings no sirven para chat: fuera del desplegable, salvo que sea el que está configurado.
    if EsModeloDeEmbeddings(LModelos[I]) and (LModelos[I] <> AActual) then
      Continue;
    LOpciones := LOpciones + '<option value="' + Escapar(LModelos[I]) + '"' +
      IfThen(LModelos[I] = AActual, ' selected', '') + '>' + Escapar(LModelos[I]) + '</option>';
  end;
  if not LEncontrado and (AActual <> '') then
    LOpciones := '<option value="' + Escapar(AActual) + '" selected>' + TrF('%s (actual)', [Escapar(AActual)]) + '</option>' +
      LOpciones;
  Result := '<label>' + Tr('Modelo') + ' <select name="modelo">' + LOpciones + '</select></label>';
end;

/// <summary>
/// Escribe los ajustes en vigor en MiGuguel.ini (sección General). Antes copia el fichero a MiGuguel.ini.bak. Solo toca
/// las claves de proveedor, modelos, resúmenes, entidades y trazado; el resto del fichero no cambia.
/// </summary>
function Bit(AValor: Boolean): string;
begin
  if AValor then
    Result := '1'
  else
    Result := '0';
end;

/// <summary>Segundos de descanso para mostrar o guardar (1 como mínimo: así lo exige MiGuguel.ini).</summary>
function DescansoEnSegundos(AMilisegundos: Integer): Integer;
begin
  Result := AMilisegundos div 1000;
  if Result < 1 then
    Result := 1;
end;

/// <summary>Descansos en curso y total: es lo que refresca solo la tarjeta de ajustes.</summary>
function OpcionesRefresco: string;
const
  Valores: array[0..5] of string = ('auto', '3', '10', '30', '60', '0');
var
  LEtiquetas: TArray<string>;
  I: Integer;
begin
  LEtiquetas := [Tr('Automático: 3 s con actividad, 60 s sin actividad'), Tr('cada 3 s'), Tr('cada 10 s'), Tr('cada 30 s'),
    Tr('cada 60 s'), Tr('desactivado')];
  Result := '';
  for I := 0 to High(Valores) do
  begin
    Result := Result + '<option value="' + Valores[I] + '"';
    if I = 0 then
      Result := Result + ' selected';
    Result := Result + '>' + LEtiquetas[I] + '</option>';
  end;
end;

function IndicadorRafagas: string; forward;

function EsRefrescoValido(const ARefresco: string): Boolean;
begin
  Result := (ARefresco = 'auto') or (ARefresco = '0') or (ARefresco = '3') or (ARefresco = '10') or
    (ARefresco = '30') or (ARefresco = '60');
end;

/// <summary>
/// Indicador de ráfagas con su periodo de refresco. El elemento se reemplaza entero, así que cada respuesta trae el
/// siguiente periodo: 'auto' pasa a 3 s con actividad y 60 s sin ella; '0' no se vuelve a pedir.
/// </summary>
function IndicadorRefresco(const ARefresco: string): string;
var
  LSegundos: Integer;
  LAtributos: string;
begin
  LAtributos := '';
  if ARefresco <> '0' then
  begin
    if ARefresco = 'auto' then
    begin
      if TBases.HayTrabajosActivos or (Length(TRafagas.DescansosActivos) > 0) then
        LSegundos := 3
      else
        LSegundos := 60;
    end
    else
      LSegundos := StrToIntDef(ARefresco, 3);
    LAtributos := ' hx-get="/estado/rafagas?refresco=' + ARefresco + '" hx-trigger="every ' +
      IntToStr(LSegundos) + 's" hx-swap="outerHTML"';
  end;
  Result := '<p id="indicador-rafagas" class="meta"' + LAtributos + '>' + IndicadorRafagas + '</p>';
end;

function IndicadorRafagas: string;
var
  LActivos: TArray<TDescansoActivo>;
  LActivo: TDescansoActivo;
begin
  LActivos := TRafagas.DescansosActivos;
  if Length(LActivos) = 0 then
    Result := Tr('Ninguna fase está descansando ahora.')
  else
  begin
    Result := '<strong>' + Tr('Descansando') + '</strong>: ';
    for LActivo in LActivos do
      Result := Result + TrF('ráfaga %s, quedan %d s.', [Escapar(LActivo.Etiqueta), (LActivo.RestanteMs + 999) div 1000]) + ' ';
  end;
  Result := Result + ' ' + TrF('Descansos desde el arranque: %d.', [TRafagas.DescansosTotales]);
end;

function GuardarAjustesIni: string;
var
  LRuta: string;
  LProveedor: string;
  LClaves, LValores: TArray<string>;
begin
  LRuta := TAplicacion.RutaBase + TConfiguracion.NombreArchivoIni;
  if TFile.Exists(LRuta) then
    TFile.Copy(LRuta, LRuta + '.bak', True);
  LProveedor := TAplicacion.ProveedorChatNombre;
  LClaves := ['ProveedorChat', 'ResumenesActivos', 'EntidadesActivas', 'Trazado', 'ResumenesRafaga',
    'ResumenesDescansoSeg', 'EmbeddingsRafaga', 'EmbeddingsDescansoSeg'];
  LValores := [LProveedor,
    Bit(Assigned(TAplicacion.Gestor) and Assigned(TAplicacion.Gestor.ProveedorChat)),
    Bit(Assigned(TAplicacion.Gestor) and Assigned(TAplicacion.Gestor.ProveedorEntidades)),
    Bit(TBloqueos.Activo),
    IntToStr(TRafagas.ChatTamano), IntToStr(DescansoEnSegundos(TRafagas.ChatDescansoMs)),
    IntToStr(TRafagas.EmbeddingsTamano), IntToStr(DescansoEnSegundos(TRafagas.EmbeddingsDescansoMs))];
  if LProveedor = 'makerai' then
  begin
    LClaves := LClaves + ['MakerAiDriver', 'MakerAiUrl', 'MakerAiModeloChat'];
    LValores := LValores + [TAplicacion.DriverChat, TAplicacion.UrlChat, TAplicacion.ModeloChat];
  end
  else
  begin
    LClaves := LClaves + ['OllamaModeloChat'];
    LValores := LValores + [TAplicacion.ModeloChat];
  end;
  // Solo cambian estas claves: los comentarios y el resto del archivo quedan como estaban.
  TConfiguracion.GuardarClaves(LRuta, LClaves, LValores);
  TAjustesIni.SinAplicar := True;
  Result := TrF('Guardado en MiGuguel.ini (proveedor %s, modelo %s). Copia anterior: MiGuguel.ini.bak.',
    [LProveedor, TAplicacion.ModeloChat]);
end;

class procedure TControladorEstado.Rafagas(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LRefresco: string;
begin
  LRefresco := Trim(ParametroConsulta(ARequest, 'refresco'));
  if not EsRefrescoValido(LRefresco) then
    LRefresco := 'auto';
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := IndicadorRefresco(LRefresco);
end;

class procedure TControladorEstado.Guardar(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.ContentType := TipoHtml;
  try
    AResponse.StatusCode := 200;
    AResponse.Content := '<p class="ok">' + Escapar(GuardarAjustesIni) + '</p>';
  except
    on E: Exception do
    begin
      AResponse.StatusCode := 500;
      AResponse.Content := '<p class="aviso">' + TrF('No se pudo guardar MiGuguel.ini: %s', [Escapar(E.Message)]) + '</p>';
    end;
  end;
end;
class procedure TControladorEstado.Modelos(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := CampoModelo(Trim(ParametroConsulta(ARequest, 'driver')), Trim(ParametroConsulta(ARequest, 'url')),
    Trim(ParametroConsulta(ARequest, 'modelo')), True);
end;
/// <summary>Campo del formulario para una clave: el tipo define el control.</summary>
function CampoClave(const AClave: TClaveIni): string;
var
  LValor, LOpcion: string;
begin
  LValor := TAjustesIni.Valor(AClave);
  case AClave.Tipo of
    tcEntero:
      Result := '<input type="number" name="' + AClave.Nombre + '" value="' + Escapar(LValor) + '" min="' +
        IntToStr(AClave.Minimo) + '" max="' + IntToStr(AClave.Maximo) + '">';
    tcBooleano:
      Result := '<select name="' + AClave.Nombre + '"><option value="0"' + IfThen(LValor <> '1', ' selected', '') +
        '>' + Tr('0 (no)') + '</option><option value="1"' + IfThen(LValor = '1', ' selected', '') + '>' + Tr('1 (sí)') +
        '</option></select>';
    tcTexto:
      if AClave.Opciones <> '' then
      begin
        Result := '<select name="' + AClave.Nombre + '"><option value=""' + IfThen(LValor = '', ' selected', '') +
          '>' + Tr('(vacío)') + '</option>';
        for LOpcion in SplitString(AClave.Opciones, ';') do
          Result := Result + '<option value="' + Escapar(LOpcion) + '"' + IfThen(LOpcion = LValor, ' selected', '') +
            '>' + Escapar(LOpcion) + '</option>';
        Result := Result + '</select>';
      end
      else
        Result := '<input type="text" name="' + AClave.Nombre + '" value="' + Escapar(LValor) + '" size="40">';
    tcSecreto:
      // El token no se muestra: vacío significa «no cambiar».
      Result := '<input type="password" name="' + AClave.Nombre + '" value="" placeholder="' + Tr('(sin cambios)') + '" ' +
        'autocomplete="new-password" size="40">';
  end;
end;

/// <summary>Formulario con todas las claves de MiGuguel.ini, agrupadas. Solo escribe las que cambian.</summary>
function SeccionClaves: string;
var
  LClave: TClaveIni;
  LGrupo: string;
begin
  Result := '';
  if TAjustesIni.SinAplicar then
    Result := '<p class="aviso">' + Tr('Hay cambios guardados en MiGuguel.ini que se aplican al reiniciar MiGuguel.') + '</p>';
  Result := Result + '<form class="ajuste-claves" hx-post="/estado/configuracion" hx-target="#config-mensaje" hx-swap="innerHTML" ' +
    'hx-confirm="' + Tr('Se escribirán las claves cambiadas en MiGuguel.ini (antes, una copia en MiGuguel.ini.bak). Los cambios ' +
    'se aplican al reiniciar. ¿Continuar?') + '">' +
    '<p class="meta">' + Tr('Los valores son los del archivo (o el de por defecto si no está). Los cambios se aplican al ' +
    'reiniciar MiGuguel.') + '</p>';
  LGrupo := '';
  for LClave in TClavesIni.Todas do
  begin
    if LClave.Grupo <> LGrupo then
    begin
      if LGrupo <> '' then
        Result := Result + '</div>';
      LGrupo := LClave.Grupo;
      Result := Result + '<h3>' + Escapar(LGrupo) + '</h3><div class="grupo-claves">';
    end;
    Result := Result + '<div class="campo"><label><code>' + Escapar(LClave.Nombre) + '</code> ' + CampoClave(LClave) +
      '</label><p class="meta">' + Escapar(LClave.Ayuda) + '</p></div>';
  end;
  if LGrupo <> '' then
    Result := Result + '</div>';
  Result := Result + '<button type="submit">' + Tr('Guardar configuración') + '</button></form><div id="config-mensaje"></div>';
end;

/// <summary>Valida el formulario y escribe en MiGuguel.ini las claves que han cambiado. Lanza EArgumentException si algo no vale.</summary>
function GuardarClavesIni(ARequest: TWebRequest): string;
var
  LClaves: TArray<TClaveIni>;
  LValores, LCambiadas: TArray<string>;
  I: Integer;
begin
  LClaves := TClavesIni.Todas;
  SetLength(LValores, Length(LClaves));
  for I := 0 to Integer(High(LClaves)) do
    LValores[I] := ParametroCuerpo(ARequest, LClaves[I].Nombre);
  LCambiadas := TAjustesIni.Guardar(LClaves, LValores);
  if Length(LCambiadas) = 0 then
    Exit(Tr('No hay cambios: MiGuguel.ini queda como estaba.'));
  Result := TrF('Guardadas %d claves en MiGuguel.ini: %s. Reinicia MiGuguel para aplicarlas. Copia anterior: MiGuguel.ini.bak.',
    [Length(LCambiadas), string.Join(', ', LCambiadas)]);
end;

class procedure TControladorEstado.Configuracion(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.ContentType := TipoHtml;
  try
    AResponse.StatusCode := 200;
    AResponse.Content := '<p class="ok">' + Escapar(GuardarClavesIni(ARequest)) + '</p>';
  except
    on E: EArgumentException do
    begin
      AResponse.StatusCode := 400;
      AResponse.Content := '<p class="aviso">' + TrF('No se ha guardado nada. Corrige: %s', [Escapar(E.Message)]) + '</p>';
    end;
    on E: Exception do
    begin
      AResponse.StatusCode := 500;
      AResponse.Content := '<p class="aviso">' + TrF('No se pudo guardar MiGuguel.ini: %s', [Escapar(E.Message)]) + '</p>';
    end;
  end;
end;

function TarjetaAjustes: string;
var
  LResumenes, LEntidades, LTrazado: Boolean;
  LDriver, LOpciones: string;
  I: Integer;
begin
  LResumenes := Assigned(TAplicacion.Gestor) and Assigned(TAplicacion.Gestor.ProveedorChat);
  LEntidades := Assigned(TAplicacion.Gestor) and Assigned(TAplicacion.Gestor.ProveedorEntidades);
  LTrazado := TBloqueos.Activo;
  LDriver := TAplicacion.DriverChat;

  Result := '<div class="ajustes-interruptores">' +
    '<form class="ajuste" hx-post="/estado/ajuste" hx-target="#ajuste-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="resumenes"><input type="hidden" name="valor" value="' +
    IfThen(LResumenes, '0', '1') + '"><span>' + TrF('Resúmenes de unidades: <strong>%s</strong>', [IfThen(LResumenes,
    Tr('activados'), Tr('desactivados'))]) +
    '</span> <button type="submit">' + IfThen(LResumenes, Tr('Desactivar'), Tr('Activar')) + '</button></form>' +
    '<form class="ajuste" hx-post="/estado/ajuste" hx-target="#ajuste-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="entidades"><input type="hidden" name="valor" value="' +
    IfThen(LEntidades, '0', '1') + '"><span>' + TrF('Entidades de documentos: <strong>%s</strong>', [IfThen(LEntidades,
    Tr('activadas'), Tr('desactivadas'))]) +
    '</span> <button type="submit">' + IfThen(LEntidades, Tr('Desactivar'), Tr('Activar')) + '</button></form>' +
    '<form class="ajuste" hx-post="/estado/ajuste" hx-target="#ajuste-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="trazado"><input type="hidden" name="valor" value="' +
    IfThen(LTrazado, '0', '1') + '"><span>' + TrF('Trazado de bloqueos: <strong>%s</strong>', [IfThen(LTrazado,
    Tr('activado'), Tr('desactivado'))]) +
    '</span> <button type="submit">' + IfThen(LTrazado, Tr('Desactivar'), Tr('Activar')) + '</button></form></div>';

  LOpciones := '';
  for I := 0 to High(DriversMakerAi) do
    LOpciones := LOpciones + '<option value="' + DriversMakerAi[I] + '"' +
      IfThen(DriversMakerAi[I] = LDriver, ' selected', '') + '>' + DriversMakerAi[I] + '</option>';

  Result := Result + '<form class="ajuste" hx-post="/estado/ajuste" hx-target="#ajuste-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="proveedor">' +
    '<label>' + Tr('Proveedor de chat:') + ' <select name="proveedor">' +
    '<option value="ollama"' + IfThen(TAplicacion.ProveedorChatNombre = 'ollama', ' selected', '') + '>' + Tr('Ollama (nativo)') +
    '</option>' +
    '<option value="makerai"' + IfThen(TAplicacion.ProveedorChatNombre = 'makerai', ' selected', '') + '>MakerAI</option>' +
    '</select></label> <label>' + Tr('Driver MakerAI:') + ' <select name="driver" hx-get="/estado/modelos" hx-trigger="change" ' +
    'hx-target="#campo-modelo" hx-include="closest form">' + LOpciones + '</select></label> ' +
    '<label>' + Tr('URL (vacía: la del driver)') + ' <input name="url" value="' + Escapar(TAplicacion.Configuracion.MakerAiUrl) +
    '"></label> ' +
    '<span id="campo-modelo">' + CampoModelo(LDriver, TAplicacion.Configuracion.MakerAiUrl, TAplicacion.ModeloChat, False) + '</span> ' +
    '<button type="button" hx-get="/estado/modelos" hx-target="#campo-modelo" hx-include="closest form">' + Tr('Listar modelos') +
    '</button> ' +
    ConfirmacionNube + ' <button type="submit">' + Tr('Cambiar proveedor') + '</button></form>' +
    // Ráfagas: tantas llamadas seguidas y un descanso, para repartir la carga de Ollama y de la red. 0 = sin ráfagas.
    '<form class="ajuste" hx-post="/estado/ajuste" hx-target="#ajuste-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="rafagas">' +
    '<span>' + Tr('Ráfagas (0 = sin ráfagas):') + '</span> ' +
    '<label>' + Tr('Chat:') + ' <input type="number" name="chat" min="0" max="1000000" value="' + IntToStr(TRafagas.ChatTamano) +
    '"> ' + Tr('llamadas, descanso') + ' <input type="number" name="chatseg" min="1" max="3600" value="' +
    IntToStr(DescansoEnSegundos(TRafagas.ChatDescansoMs)) + '"> s</label> ' +
    '<label>' + Tr('Embeddings:') + ' <input type="number" name="emb" min="0" max="1000000" value="' +
    IntToStr(TRafagas.EmbeddingsTamano) +
    '"> ' + Tr('fragmentos, descanso') + ' <input type="number" name="embseg" min="1" max="3600" value="' +
    IntToStr(DescansoEnSegundos(TRafagas.EmbeddingsDescansoMs)) + '"> s</label> ' +
    '<button type="submit">' + Tr('Aplicar ráfagas') + '</button></form>' +
    '<label>' + Tr('Actualizar esta sección') + ' <select onchange="htmx.ajax(''GET'', ''/estado/rafagas?refresco='' + this.value, ' +
    '{target: ''#indicador-rafagas'', swap: ''outerHTML''})">' + OpcionesRefresco + '</select></label>' +
    '<p id="indicador-rafagas" class="meta" hx-get="/estado/rafagas?refresco=auto" hx-trigger="load" hx-swap="outerHTML"></p>' +
    '<p id="ajuste-mensaje" class="meta"></p>' +
    '<form class="ajuste" hx-post="/estado/guardar" hx-target="#ajuste-mensaje" hx-swap="innerHTML" ' +
    'hx-confirm="' + Tr('Se escribirán estos valores en MiGuguel.ini. Antes se guarda una copia (MiGuguel.ini.bak). ¿Continuar?') +
    '">' +
    '<button type="submit">' + Tr('Guardar en MiGuguel.ini') + '</button></form>' +
    '<p class="meta">' + Tr('Sin guardar, los cambios valen hasta reiniciar.') + '</p>';
end;

class procedure TControladorEstado.Ajustar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LClave, LValor, LProveedor, LDriver, LUrl, LModelo: string;
  LDriverLocal: Boolean;
  LI, LChat, LChatSeg, LEmb, LEmbSeg: Integer;
{$IFNDEF SIN_PASTREE}
  LRutaIni, LMotivo, LExistentes, LNombrePastree: string;
  LElegidos: TArray<string>;
  LTrabajoPastree: TTrabajo;
{$ENDIF}
{$IFNDEF SIN_ATLAS}
  LIniAtlas, LMotivoAtlas, LExistentesAtlas, LNombreAtlas, LClaveIni, LValorIni, LTextoAtlas: string;
  LElegidosAtlas: TArray<string>;
  LTrabajoAtlas: TTrabajo;
{$ENDIF}

  procedure Error(ACodigo: Integer; const AMensaje: string);
  begin
    AResponse.StatusCode := ACodigo;
    AResponse.ContentType := TipoHtml;
    AResponse.Content := '<p class="aviso">' + Escapar(AMensaje) + '</p>';
  end;

begin
  LClave := Trim(ParametroCuerpo(ARequest, 'clave'));
  LValor := Trim(ParametroCuerpo(ARequest, 'valor'));
  AResponse.ContentType := TipoHtml;

  if (LClave = 'resumenes') or (LClave = 'entidades') then
  begin
    if (LValor = '1') and not TAplicacion.Configuracion.SemanticaActiva then
    begin
      Error(400, Tr('Requiere SemanticaActiva=1 en MiGuguel.ini: sin búsqueda semántica no hay modelo de chat.'));
      Exit;
    end;
    if not Assigned(TAplicacion.Gestor) then
    begin
      Error(503, Tr('El gestor de trabajos aún no está listo.'));
      Exit;
    end;
    if LClave = 'resumenes' then
      if LValor = '1' then
        TAplicacion.Gestor.ProveedorChat := TAplicacion.ProveedorChat
      else
        TAplicacion.Gestor.ProveedorChat := nil
    else if LValor = '1' then
      TAplicacion.Gestor.ProveedorEntidades := TAplicacion.ProveedorChat
    else
      TAplicacion.Gestor.ProveedorEntidades := nil;
    AResponse.StatusCode := 200;
    AResponse.Content := '<p class="ok">' + Tr('Hecho. Las unidades nuevas o cambiadas se procesan según el ajuste.') + '</p>';
    Exit;
  end;

  if LClave = 'trazado' then
  begin
    TBloqueos.Activar(LValor = '1');
    AResponse.StatusCode := 200;
    AResponse.Content := '<p class="ok">' + IfThen(LValor = '1', Tr('Trazado de bloqueos activado.'),
      Tr('Trazado de bloqueos desactivado.')) + '</p>';
    Exit;
  end;

  if LClave = 'pastree' then
  begin
{$IFDEF SIN_PASTREE}
    Error(400, Tr('pastree no está en este perfil. Compila el perfil completo.'));
{$ELSE}
    if (LValor <> '0') and (LValor <> '1') then
    begin
      Error(400, Tr('El valor debe ser 0 o 1.'));
      Exit;
    end;
    // Se aplica ya y se guarda en MiGuguel.ini (copia en .bak) para que siga igual tras reiniciar.
    TPastree.FijarActivo(LValor = '1');
    // Cambia la descripción de sus herramientas en tools/list: se avisa a los clientes con flujo SSE abierto.
    TFlujoMcp.AvisarCambioHerramientas;
    LRutaIni := TAplicacion.RutaBase + TConfiguracion.NombreArchivoIni;
    if TFile.Exists(LRutaIni) then
      TFile.Copy(LRutaIni, LRutaIni + '.bak', True);
    TConfiguracion.GuardarClaves(LRutaIni, ['PastreeActivo'], [LValor]);
    AResponse.StatusCode := 200;
    AResponse.CustomHeaders.Values['HX-Refresh'] := 'true';
    AResponse.Content := '<p class="ok">' + IfThen(LValor = '1', Tr('pastree activado y guardado en MiGuguel.ini.'),
      Tr('pastree desactivado y guardado en MiGuguel.ini.')) + '</p>';
{$ENDIF}
    Exit;
  end;

  if LClave = 'pastreeexe' then
  begin
{$IFDEF SIN_PASTREE}
    Error(400, Tr('pastree no está en este perfil. Compila el perfil completo.'));
{$ELSE}
    if not TPastree.FijarExe(LValor, LMotivo) then
    begin
      Error(400, LMotivo);
      Exit;
    end;
    LRutaIni := TAplicacion.RutaBase + TConfiguracion.NombreArchivoIni;
    if TFile.Exists(LRutaIni) then
      TFile.Copy(LRutaIni, LRutaIni + '.bak', True);
    TConfiguracion.GuardarClaves(LRutaIni, ['PastreeExe'], [TPastree.Exe('')]);
    AResponse.StatusCode := 200;
    AResponse.CustomHeaders.Values['HX-Refresh'] := 'true';
    AResponse.Content := '<p class="ok">' + Tr('Ejecutable de pastree elegido y guardado en MiGuguel.ini.') + '</p>';
{$ENDIF}
    Exit;
  end;

  if LClave = 'pastreetrabajos' then
  begin
{$IFDEF SIN_PASTREE}
    Error(400, Tr('pastree no está en este perfil. Compila el perfil completo.'));
{$ELSE}
    // Solo se pueden autorizar trabajos indexados (o los que ya estaban autorizados: así se pueden quitar).
    LElegidos := [];
    LExistentes := '';
    for LTrabajoPastree in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      LExistentes := LExistentes + ',' + LTrabajoPastree.Nombre;
    LExistentes := LExistentes + ',' + TPastree.Trabajos(TAplicacion.Configuracion.PastreeTrabajos);
    for LNombrePastree in ParametrosCuerpo(ARequest, 'trabajo') do
    begin
      if (Trim(LNombrePastree) = '') or (Pos(',', LNombrePastree) > 0) or not TPastree.EnLista(LExistentes, LNombrePastree) then
      begin
        Error(400, TrF('Trabajo no válido para pastree: «%s».', [LNombrePastree]));
        Exit;
      end;
      LElegidos := LElegidos + [Trim(LNombrePastree)];
    end;
    TPastree.FijarTrabajos(LElegidos);
    LRutaIni := TAplicacion.RutaBase + TConfiguracion.NombreArchivoIni;
    if TFile.Exists(LRutaIni) then
      TFile.Copy(LRutaIni, LRutaIni + '.bak', True);
    TConfiguracion.GuardarClaves(LRutaIni, ['PastreeTrabajos'], [TPastree.Trabajos('')]);
    AResponse.StatusCode := 200;
    AResponse.CustomHeaders.Values['HX-Refresh'] := 'true';
    AResponse.Content := '<p class="ok">' + Tr('Trabajos autorizados para pastree guardados en MiGuguel.ini.') + '</p>';
{$ENDIF}
    Exit;
  end;

  if (LClave = 'atlas') or (LClave = 'atlasexe') or (LClave = 'atlastrabajos') then
  begin
{$IFDEF SIN_ATLAS}
    Error(400, Tr('Atlas no está en este perfil. Compila el perfil completo.'));
{$ELSE}
    LIniAtlas := TAplicacion.RutaBase + TConfiguracion.NombreArchivoIni;
    if LClave = 'atlas' then
    begin
      if (LValor <> '0') and (LValor <> '1') then
      begin
        Error(400, Tr('El valor debe ser 0 o 1.'));
        Exit;
      end;
      TAtlas.FijarActivo(LValor = '1');
      TFlujoMcp.AvisarCambioHerramientas;
      LClaveIni := 'AtlasActivo';
      LValorIni := LValor;
      LTextoAtlas := IfThen(LValor = '1', Tr('Atlas activado y guardado en MiGuguel.ini.'),
        Tr('Atlas desactivado y guardado en MiGuguel.ini.'));
    end
    else if LClave = 'atlasexe' then
    begin
      if not TAtlas.FijarExe(LValor, LMotivoAtlas) then
      begin
        Error(400, LMotivoAtlas);
        Exit;
      end;
      LClaveIni := 'AtlasExe';
      LValorIni := TAtlas.Exe('');
      LTextoAtlas := Tr('Ejecutable de Atlas elegido y guardado en MiGuguel.ini.');
    end
    else
    begin
      // Solo se pueden autorizar trabajos indexados (o los que ya estaban autorizados: así se pueden quitar).
      LElegidosAtlas := [];
      LExistentesAtlas := '';
      for LTrabajoAtlas in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
        LExistentesAtlas := LExistentesAtlas + ',' + LTrabajoAtlas.Nombre;
      LExistentesAtlas := LExistentesAtlas + ',' + TAtlas.Trabajos(TAplicacion.Configuracion.AtlasTrabajos);
      for LNombreAtlas in ParametrosCuerpo(ARequest, 'trabajo') do
      begin
        if (Trim(LNombreAtlas) = '') or (Pos(',', LNombreAtlas) > 0) or not TAtlas.EnLista(LExistentesAtlas, LNombreAtlas) then
        begin
          Error(400, TrF('Trabajo no válido para Atlas: «%s».', [LNombreAtlas]));
          Exit;
        end;
        LElegidosAtlas := LElegidosAtlas + [Trim(LNombreAtlas)];
      end;
      TAtlas.FijarTrabajos(LElegidosAtlas);
      LClaveIni := 'AtlasTrabajos';
      LValorIni := TAtlas.Trabajos('');
      LTextoAtlas := Tr('Trabajos autorizados para Atlas y guardado en MiGuguel.ini.');
    end;
    // Se aplica ya y se guarda en MiGuguel.ini (copia en .bak) para que siga igual tras reiniciar.
    if TFile.Exists(LIniAtlas) then
      TFile.Copy(LIniAtlas, LIniAtlas + '.bak', True);
    TConfiguracion.GuardarClaves(LIniAtlas, [LClaveIni], [LValorIni]);
    AResponse.StatusCode := 200;
    AResponse.CustomHeaders.Values['HX-Refresh'] := 'true';
    AResponse.Content := '<p class="ok">' + LTextoAtlas + '</p>';
{$ENDIF}
    Exit;
  end;

  if LClave = 'rafagas' then
  begin
    // Llamadas seguidas (0 = sin ráfagas) y segundos de descanso, para el chat y para los embeddings.
    LChat := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'chat')), -1);
    LChatSeg := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'chatseg')), -1);
    LEmb := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'emb')), -1);
    LEmbSeg := StrToIntDef(Trim(ParametroCuerpo(ARequest, 'embseg')), -1);
    if (LChat < 0) or (LChat > 1000000) or (LEmb < 0) or (LEmb > 1000000) then
    begin
      Error(400, Tr('Las llamadas por ráfaga deben ser un número entre 0 (sin ráfagas) y 1000000.'));
      Exit;
    end;
    if (LChatSeg < 1) or (LChatSeg > 3600) or (LEmbSeg < 1) or (LEmbSeg > 3600) then
    begin
      Error(400, Tr('Los segundos de descanso deben estar entre 1 y 3600.'));
      Exit;
    end;
    TRafagas.Configurar(LChat, LChatSeg * 1000, LEmb, LEmbSeg * 1000);
    AResponse.StatusCode := 200;
    AResponse.Content := '<p class="ok">' + TrF('Ráfagas aplicadas: se usan en las fases que empiecen ahora. Chat: %s. ' +
      'Embeddings: %s.', [IfThen(LChat > 0, TrF('%d llamadas y %d s de descanso', [LChat, LChatSeg]), Tr('sin ráfagas')),
      IfThen(LEmb > 0, TrF('%d fragmentos y %d s de descanso', [LEmb, LEmbSeg]), Tr('sin ráfagas'))]) + '</p>';
    Exit;
  end;

  if LClave = 'proveedor' then
  begin
    LProveedor := LowerCase(Trim(ParametroCuerpo(ARequest, 'proveedor')));
    LDriver := LowerCase(Trim(ParametroCuerpo(ARequest, 'driver')));
    LUrl := Trim(ParametroCuerpo(ARequest, 'url'));
    LModelo := Trim(ParametroCuerpo(ARequest, 'modelo'));
    if LProveedor = 'ollama' then
    begin
      TAplicacion.CambiarProveedorChat('ollama', '', '', LModelo);
      AResponse.StatusCode := 200;
      AResponse.Content := '<p class="ok">' + TrF('Chat con Ollama, modelo %s.', [Escapar(LModelo)]) + '</p>';
      Exit;
    end;
    if LProveedor <> 'makerai' then
    begin
      Error(400, Tr('Proveedor no válido: usa ollama o makerai.'));
      Exit;
    end;
    if not TModulos.Compilado('makerai') then
    begin
      Error(400, Tr('MakerAI no está en este perfil. Compila el perfil completo.'));
      Exit;
    end;
    if not TModulos.Activo('makerai', TAplicacion.Configuracion.Modulos) then
    begin
      Error(400, Tr('El grupo «makerai» no está en Modulos de MiGuguel.ini: añádelo y reinicia para usar MakerAI.'));
      Exit;
    end;
    if DriverMakerAi(LDriver) = '' then
    begin
      Error(400, Tr('Driver de MakerAI no válido.'));
      Exit;
    end;
    if LModelo = '' then
    begin
      Error(400, Tr('Falta el modelo.'));
      Exit;
    end;
    if not TAplicacion.Configuracion.SemanticaActiva then
    begin
      Error(400, Tr('Requiere SemanticaActiva=1 en MiGuguel.ini.'));
      Exit;
    end;
    LDriverLocal := False;
    for LI := 0 to High(DriversLocales) do
      if DriversLocales[LI] = LDriver then
        LDriverLocal := True;
    // Los drivers en la nube envían el texto fuera del equipo: hace falta confirmación explícita.
    if (not LDriverLocal) and (ParametroCuerpo(ARequest, 'confirmar') <> '1') then
    begin
      Error(400, Tr('Este driver envía el texto de los archivos a un proveedor en la nube. Marca la casilla para confirmarlo.'));
      Exit;
    end;
    TAplicacion.CambiarProveedorChat('makerai', LDriver, LUrl, LModelo);
    AResponse.StatusCode := 200;
    AResponse.Content := '<p class="ok">' + TrF('Chat con MakerAI (%s), modelo %s.', [Escapar(LDriver), Escapar(LModelo)]) +
      '</p>';
    Exit;
  end;

  Error(400, Tr('Ajuste desconocido.'));
end;
/// <summary>
/// Genera una tarjeta; si falla, la página sigue y esa tarjeta dice qué falló (y queda en el registro con su nombre).
/// Una tarjeta rota no tumba el estado entero, que es justo lo que hace falta para diagnosticar. Cada tarjeta se mide
/// aparte (estado.tarjeta.<nombre> en /perfil): así se sabe cuál hace lento el /estado.
/// </summary>
function TarjetaSegura(const ANombre: string; const AGenerar: TFunc<string>): string;
var
  LMedida: IMedida;
begin
  LMedida := TPerfil.Medir('estado.tarjeta.' + ANombre);
  try
    Result := AGenerar();
  except
    on E: Exception do
    begin
      TRegistro.Error('/estado: la tarjeta «' + ANombre + '» falló: ' + E.ClassName + ': ' + E.Message);
      Result := Tarjeta(ANombre, '<p class="aviso">' + TrF('No se pudo generar esta tarjeta: %s. Detalle en el registro.',
        [Escapar(E.ClassName + ': ' + E.Message)]) + '</p>');
    end;
  end;
end;

{$IFNDEF SIN_ATLAS}
var
  /// <summary>Versión que dijo el ejecutable de Atlas la última vez, para no lanzarlo en cada visita a /estado.</summary>
  GAtlasVersion: string;
  GAtlasVersionExe: string;
  GAtlasVersionInstante: UInt64;
  GCerrojoAtlas: TCriticalSection;

function VersionDeAtlas(const AExe: string): string;
var
  LAhora: UInt64;
  LVersion: string;
begin
  LAhora := TThread.GetTickCount64;
  GCerrojoAtlas.Enter;
  try
    if (GAtlasVersionExe = AExe) and (GAtlasVersionInstante <> 0) and (LAhora - GAtlasVersionInstante < 300000) then
      Exit(GAtlasVersion);
  finally
    GCerrojoAtlas.Leave;
  end;
  // El ejecutable se lanza fuera del cerrojo (arranca y termina en unas décimas de segundo, o 10 s como mucho si se cuelga).
  if not TAtlas.Version(AExe, LVersion) then
    LVersion := '';
  GCerrojoAtlas.Enter;
  try
    GAtlasVersion := LVersion;
    GAtlasVersionExe := AExe;
    GAtlasVersionInstante := LAhora;
  finally
    GCerrojoAtlas.Leave;
  end;
  Result := LVersion;
end;
{$ENDIF}

/// <summary>El plugin opcional Atlas: si está compilado, si está activo y con qué ejecutable, versión y trabajos.</summary>
function TarjetaAtlas: string;
var
  LContenido: string;
{$IFNDEF SIN_ATLAS}
  LConfig: TConfiguracion;
  LExiste, LActivo: Boolean;
  LVersion, LExe, LOpciones, LCandidato, LTrabajosEnUso, LCasillas, LVistos, LNombre: string;
  LTrabajo: TTrabajo;
{$ENDIF}
begin
{$IFDEF SIN_ATLAS}
  LContenido := '<dl class="datos">' + Dato(Tr('Compilado en este programa'), Tr('no (perfil básico, SIN_ATLAS)'), '') + '</dl>' +
    '<p class="resumen">' + Tr('Atlas es un plugin opcional: linter de Delphi con reglas que acertaron sobre MiGuguel (usos ' +
    'sobrantes, lecturas sin codificación...). Este programa se compiló sin él.') + '</p>';
{$ELSE}
  LConfig := TAplicacion.Configuracion;
  LExe := TAtlas.Exe(LConfig.AtlasExe);
  LExiste := (LExe <> '') and TFile.Exists(LExe);
  LActivo := TAtlas.Activo(LConfig.AtlasActivo);
  LVersion := '';
  if LActivo and LExiste then
    LVersion := VersionDeAtlas(LExe);
  LTrabajosEnUso := TAtlas.Trabajos(LConfig.AtlasTrabajos);
  LCasillas := '';
  LVistos := '';
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
  begin
    LCasillas := LCasillas + '<label class="casilla"><input type="checkbox" name="trabajo" value="' + Escapar(LTrabajo.Nombre) + '"' +
      IfThen(TAtlas.EnLista(LTrabajosEnUso, LTrabajo.Nombre), ' checked', '') + '> ' + Escapar(LTrabajo.Nombre) + '</label> ';
    LVistos := LVistos + ',' + LTrabajo.Nombre;
  end;
  // Un nombre autorizado que ya no es un trabajo indexado se enseña igual, para que no se pierda sin que se vea.
  for LNombre in LTrabajosEnUso.Split([',']) do
    if (Trim(LNombre) <> '') and not TAtlas.EnLista(LVistos, LNombre) then
      LCasillas := LCasillas + '<label class="casilla"><input type="checkbox" name="trabajo" value="' + Escapar(Trim(LNombre)) +
        '" checked> ' + TrF('%s (no indexado)', [Escapar(Trim(LNombre))]) + '</label> ';
  LOpciones := '';
  for LCandidato in TAtlas.Candidatos(ExcludeTrailingPathDelimiter(TAplicacion.RutaBase)) do
    LOpciones := LOpciones + '<option value="' + Escapar(LCandidato) + '">';
  LContenido := '<dl class="datos">' +
    Dato(Tr('Compilado en este programa'), Tr('sí'), 'ok') +
    '<div class="dato"><dt>' + Tr('Activo (AtlasActivo)') + '</dt><dd><form class="ajuste" hx-post="/estado/ajuste" ' +
    'hx-trigger="change" hx-target="#atlas-mensaje" hx-swap="innerHTML"><input type="hidden" name="clave" value="atlas">' +
    '<select name="valor" aria-label="' + Tr('Plugin Atlas activo') + '"><option value="1"' + IfThen(LActivo, ' selected', '') +
    '>' + Tr('sí') + '</option><option value="0"' + IfThen(LActivo, '', ' selected') + '>' + Tr('no') +
    '</option></select></form></dd></div>' +
    '<div class="dato"><dt>' + Tr('Ejecutable (AtlasExe)') + '</dt><dd' + IfThen(LActivo and not LExiste, ' class="aviso"', '') +
    '><form class="ajuste" hx-post="/estado/ajuste" hx-trigger="change" hx-target="#atlas-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="atlasexe"><input type="text" name="valor" list="atlas-candidatos" ' +
    'value="' + Escapar(LExe) + '" placeholder="' + Tr('ruta de AtlasServer.exe') + '" aria-label="' + Tr('Ejecutable de Atlas') +
    '" size="30" ' +
    'style="width:100%">' + '<datalist id="atlas-candidatos">' + LOpciones + '</datalist></form>' +
    IfThen(LExiste or (LExe = ''), '', '<small>' + Tr('No existe ese archivo.') + '</small>') + '</dd></div>' +
    Dato(Tr('Versión'), IfThen(not LActivo, Tr('apagado'), IfThen(not LExiste, '—', IfThen(LVersion = '',
      Tr('no dice su versión'), LVersion))), IfThen(LActivo and LExiste and (LVersion = ''), 'aviso', '')) +
    '<div class="dato"><dt>' + Tr('Trabajos autorizados (AtlasTrabajos)') + '</dt><dd' +
    IfThen(LActivo and (LTrabajosEnUso = ''), ' class="aviso"', '') +
    '><form class="ajuste" hx-post="/estado/ajuste" hx-trigger="change" hx-target="#atlas-mensaje" hx-swap="innerHTML">' +
    '<input type="hidden" name="clave" value="atlastrabajos">' + LCasillas +
    IfThen(LTrabajosEnUso = '', '<small>' + Tr('ninguno: marca los que Atlas puede analizar') + '</small>', '') +
    '</form></dd></div>' +
    Dato(Tr('Tiempo máximo por llamada'), IntToStr(LConfig.AtlasTiempoMaxSeg) + ' s', '') +
    Dato(Tr('Herramientas MCP'), 'atlas_revisar', '') + '</dl>';
  LContenido := LContenido + '<p id="atlas-mensaje" class="meta"></p>';
  if not LActivo then
    LContenido := LContenido + '<p class="resumen">' + Tr('Apagado. Para usarlo: compila AtlasServer.exe aparte (repositorio ' +
      'Atlas IDE Expert, MIT), elige su ruta y los trabajos arriba y pon «sí»; cada llamada pide además confirmar=1. Para ocultar ' +
      'su herramienta, quita «atlas» de Modulos.') + '</p>';
{$ENDIF}
  Result := Tarjeta(Tr('Plugin Atlas (opcional)'), LContenido);
end;

/// <summary>
/// El plugin opcional MakerAI (proveedores de chat de terceros): si está compilado, si su grupo está en Modulos y qué proveedor
/// de chat se usa ahora. El proveedor se cambia en «Ajustes en marcha».
/// </summary>
function TarjetaMakerAi: string;
var
  LCompilado, LActivo: Boolean;
  LContenido, LProveedor: string;
begin
  LCompilado := TModulos.Compilado('makerai');
  if not LCompilado then
  begin
    LContenido := '<dl class="datos">' + Dato(Tr('Compilado en este programa'), Tr('no (perfil básico, SIN_MAKERAI)'), '') +
      '</dl>' +
      '<p class="resumen">' + Tr('MakerAI es un plugin opcional: chat con LM Studio y otras API compatibles con OpenAI. Este ' +
      'programa se compiló sin él; el chat va por Ollama. Para tenerlo, compila el perfil completo (necesita vendor\MakerAi-13).') +
      '</p>';
    Exit(Tarjeta(Tr('Plugin MakerAI (opcional)'), LContenido));
  end;
  LActivo := TModulos.Activo('makerai', TAplicacion.Configuracion.Modulos);
  LProveedor := TAplicacion.ProveedorChatNombre;
  LContenido := '<dl class="datos">' +
    Dato(Tr('Compilado en este programa'), Tr('sí'), 'ok') +
    Dato(Tr('En Modulos (grupo «makerai»)'), Si(LActivo), IfThen(LActivo, 'ok', 'aviso')) +
    Dato(Tr('Proveedor de chat en uso'), LProveedor, '') +
    Dato(Tr('ProveedorChat en MiGuguel.ini'), IfThen(TAplicacion.Configuracion.ProveedorChat = '', 'ollama',
      TAplicacion.Configuracion.ProveedorChat), '');
  if LProveedor = 'makerai' then
    LContenido := LContenido + Dato('Driver', TAplicacion.DriverChat, '') +
      Dato('URL', IfThen(TAplicacion.UrlChat = '', Tr('(la del driver)'), TAplicacion.UrlChat), '') +
      Dato(Tr('Modelo'), TAplicacion.ModeloChat, '');
  LContenido := LContenido + '</dl>';
  if not LActivo then
    LContenido := LContenido + '<p class="resumen">' + Tr('El grupo «makerai» no está en Modulos: el chat va por Ollama. ' +
      'Añádelo y reinicia para poder elegir MakerAI en «Ajustes en marcha».') + '</p>'
  else
    LContenido := LContenido + '<p class="resumen">' + Tr('El proveedor y el modelo se cambian en «Ajustes en marcha».') + '</p>';
  Result := Tarjeta(Tr('Plugin MakerAI (opcional)'), LContenido);
end;

class procedure TControladorEstado.Pagina(AResponse: TWebResponse);
var
  LBD: TDatosBD;
  LOllama: TDatosOllama;
  LCuerpo: string;
begin
  // La base se lee con el lock dentro de LeerBD; Ollama se consulta fuera del lock.
  LBD := LeerBD;
  LOllama := LeerOllama;

  LCuerpo := '<p>' + Tr('¿No sabes qué activar? El <a href="/asistente">asistente de configuración</a> te lo explica por pasos.') +
    '</p><section class="estado-cuadricula">' +
    TarjetaSegura('Salud', function: string begin Result := TarjetaSalud(LBD, LOllama); end) +
    TarjetaSegura('Al día', function: string begin Result := TarjetaAlDia; end) +
    TarjetaSegura('Aplicación', function: string begin Result := TarjetaAplicacion(LBD.VersionSqlite); end) +
    TarjetaSegura('Base de datos', function: string begin Result := TarjetaBD(LBD); end) +
    TarjetaSegura('Vectores', function: string begin Result := TarjetaVec; end) +
    TarjetaSegura('Ollama', function: string begin Result := TarjetaOllama(LOllama); end) +
    TarjetaSegura('Trabajos', function: string begin Result := TarjetaTrabajos; end) +
    TarjetaSegura('Rendimiento', function: string begin Result := TarjetaRendimiento; end) +
    TarjetaSegura('Módulos', function: string begin Result := TarjetaModulos; end) +
    TarjetaSegura('Plugin pastree', function: string begin Result := TarjetaPastree; end) +
    TarjetaSegura('Plugin Atlas', function: string begin Result := TarjetaAtlas; end) +
    TarjetaSegura('Plugin MakerAI', function: string begin Result := TarjetaMakerAi; end) +
    '</section>' +
    TarjetaSegura('Ajustes en marcha',
      function: string begin Result := TarjetaAncha(Tr('Ajustes en marcha'), TarjetaAjustes); end) +
    TarjetaSegura('Configuración de MiGuguel.ini',
      function: string begin Result := TarjetaAncha(Tr('Configuración de MiGuguel.ini'), SeccionClaves); end) +
    '<p class="resumen">' + TrF('Generado el %s.', [FormatDateTime('dd/mm/yyyy hh:nn:ss', Now)]) + '</p>';

  AResponse.StatusCode := 200;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('estado.html').Replace(MarcadorEstado,
    TControladorBases.Selector + LCuerpo);
end;

initialization
  GCerrojoCacheBD := TCriticalSection.Create;
{$IFNDEF SIN_PASTREE}
  GCerrojoPastree := TCriticalSection.Create;
{$ENDIF}
{$IFNDEF SIN_ATLAS}
  GCerrojoAtlas := TCriticalSection.Create;
{$ENDIF}

finalization
  GCerrojoCacheBD.Free;
{$IFNDEF SIN_PASTREE}
  GCerrojoPastree.Free;
{$ENDIF}
{$IFNDEF SIN_ATLAS}
  GCerrojoAtlas.Free;
{$ENDIF}

end.
