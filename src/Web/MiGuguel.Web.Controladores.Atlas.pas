// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Atlas;

// Página /atlas del plugin opcional Atlas: lanza el linter (AtlasServer.exe --check) sobre un trabajo autorizado con una de las reglas
// que acertaron sobre MiGuguel y enseña los hallazgos como una tabla de archivo, línea, confianza y mensaje. Es la misma comprobación
// que la herramienta MCP atlas_revisar y exige lo mismo: plugin activo, ejecutable que existe y trabajo marcado en la tarjeta Atlas de
// /estado. Solo lee: no escribe nada en el proyecto. El navegador pide confirmar antes de lanzar. No guarda resultados en ninguna
// tabla: se ven en la respuesta a la revisión. Una sola revisión a la vez.

interface

uses
  Web.HTTPApp;

type
  TControladorAtlas = class sealed
  public
    /// <summary>GET /atlas: el formulario de revisión (o por qué no se puede usar todavía).</summary>
    class procedure Pagina(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>POST /atlas/revisar: trabajo, regla, unidad y proyecto. Devuelve la página con los hallazgos.</summary>
    class procedure Revisar(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>Contenido de GET /atlas, sin la plantilla de la página (las pruebas lo leen sin servidor).</summary>
    class function ContenidoPagina: string; static;
    /// <summary>Contenido de POST /atlas/revisar sin la plantilla, con el código HTTP que le toca en ACodigo.</summary>
    class function ContenidoRevisar(ARequest: TWebRequest; out ACodigo: Integer): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.RegularExpressions,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  System.IOUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Atlas,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Web.Parametros,
  MiGuguel.Web.Plantillas;

const
  /// <summary>Líneas de hallazgos que se enseñan como mucho en la página.</summary>
  MaxLineas = 500;

var
  /// <summary>1 mientras hay una revisión en marcha: dos a la vez se pisarían el índice de Atlas y saturarían el equipo.</summary>
  GEnCurso: Integer;

/// <summary>Lo que hace cada regla, para el selector.</summary>
function DescripcionRegla(const ARegla: string): string;
begin
  if ARegla = 'unused-uses' then
    Result := Tr('Usos sobrantes de la cláusula uses (los mismos que dice el compilador)')
  else if ARegla = 'load-without-encoding' then
    Result := Tr('Lecturas de archivos sin codificación')
  else if ARegla = 'ifthen-side-effect' then
    Result := Tr('IfThen con efectos: evalúa las dos ramas')
  else if ARegla = 'sql-write-without-where' then
    Result := Tr('Escrituras en SQL sin cláusula WHERE (a veces es intencionado)')
  else
    Result := ARegla;
end;

/// <summary>Los trabajos indexados que están marcados en la tarjeta Atlas de /estado.</summary>
/// <summary>La configuración cargada (la que fija TAplicacion al arrancar), o nil si todavía no hay.</summary>
function Config: TConfiguracion;
begin
  Result := TEntorno.Configuracion;
end;

function TrabajosAutorizados: TArray<TTrabajo>;
var
  LUso: string;
  LTrabajo: TTrabajo;
  LLista: TList<TTrabajo>;
begin
  LUso := TAtlas.Trabajos(Config.AtlasTrabajos);
  LLista := TList<TTrabajo>.Create;
  try
    for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
      if TAtlas.EnLista(LUso, LTrabajo.Nombre) then
        LLista.Add(LTrabajo);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Vacío si se puede lanzar Atlas; si no, el motivo en texto de persona.</summary>
function MotivoNoDisponible: string;
var
  LExe: string;
begin
  Result := '';
  if Config = nil then
    Exit(Tr('MiGuguel todavía no ha cargado su configuración.'));
  LExe := TAtlas.Exe(Config.AtlasExe);
  if not TAtlas.Activo(Config.AtlasActivo) then
    Result := Tr('El plugin Atlas está apagado.')
  else if (LExe = '') or not TFile.Exists(LExe) then
    Result := Tr('El ejecutable de Atlas no existe.');
end;

function OpcionesTrabajo(const ATrabajos: TArray<TTrabajo>; const ASeleccionado: string): string;
var
  LTrabajo: TTrabajo;
begin
  Result := '';
  for LTrabajo in ATrabajos do
    Result := Result + '<option value="' + TPlantillas.Escapar(LTrabajo.Nombre) + '"' +
      IfThen(SameText(LTrabajo.Nombre, ASeleccionado), ' selected', '') + '>' + TPlantillas.Escapar(LTrabajo.Nombre) + '</option>';
end;

function OpcionesRegla(const ASeleccionada: string): string;
var
  LRegla: string;
begin
  Result := '';
  for LRegla in TAtlas.ReglasFiables do
    Result := Result + '<option value="' + LRegla + '"' + IfThen(LRegla = ASeleccionada, ' selected', '') + '>' + LRegla + ' — ' +
      TPlantillas.Escapar(DescripcionRegla(LRegla)) + '</option>';
end;

function Formulario(const ATrabajos: TArray<TTrabajo>; const ATrabajo, ARegla, AUnidad, AProyecto: string): string;
begin
  Result := TPlantillas.AbrirFormulario('/atlas/revisar', 'ambito',
    Tr('Se ejecutará Atlas sobre el proyecto. Solo lee: no escribe nada. La primera vez construye su índice (unos 40 ' +
    's en MiGuguel); una unidad suelta tarda después unos 4 s y el proyecto entero unos 3 minutos. Mientras tanto la ' +
    'página espera.')) +
    '<label>' + Tr('Trabajo') + ' <select name="trabajo">' + OpcionesTrabajo(ATrabajos, ATrabajo) + '</select></label> ' +
    '<label>' + Tr('Regla') + ' <select name="regla">' + OpcionesRegla(ARegla) + '</select></label> ' +
    '<label>' + Tr('Unidad') + ' <input type="text" name="unidad" value="' + TPlantillas.Escapar(AUnidad) +
    '" placeholder="' + Tr('opcional: nombre o patrón con * y ?') + '" size="30"></label> ' +
    '<label>' + Tr('Proyecto') + ' <input type="text" name="proyecto" value="' + TPlantillas.Escapar(AProyecto) +
    '" placeholder="' + Tr('opcional: nombre o ruta relativa de un .dproj') + '" size="30"></label> ' +
    '<button type="submit">' + Tr('Revisar') + '</button></form>' +
    '<p class="meta">' + TrF('Mejor con una unidad: el proyecto entero tarda minutos. Se corta a los %d s (clave ' +
    'AtlasTiempoMaxSeg).', [Config.AtlasTiempoMaxSeg]) + '</p>';
end;

/// <summary>El texto de TAtlas.Revisar («archivo:línea [confianza] mensaje», una por línea) como tabla.</summary>
function TablaDeHallazgos(const ATexto: string): string;
var
  LLineas: TArray<string>;
  LLinea, LNotas, LFilas: string;
  LCoincidencia: TMatch;
  LResumen: string;
begin
  LResumen := '';
  LNotas := '';
  LFilas := '';
  LLineas := ATexto.Replace(#13, '').Split([#10]);
  for LLinea in LLineas do
  begin
    if Trim(LLinea) = '' then
      Continue;
    LCoincidencia := TRegEx.Match(LLinea, '^(.+):(\d+) \[([^\]]*)\] (.*)$');
    if LCoincidencia.Success then
      LFilas := LFilas + '<tr><td><code>' + TPlantillas.Escapar(LCoincidencia.Groups[1].Value) + '</code></td><td>' +
        LCoincidencia.Groups[2].Value + '</td><td>' + TPlantillas.Escapar(LCoincidencia.Groups[3].Value) + '</td><td>' +
        TPlantillas.Escapar(LCoincidencia.Groups[4].Value) + '</td></tr>'
    else if LResumen = '' then
      LResumen := LLinea
    else
      LNotas := LNotas + '<p class="meta">' + TPlantillas.Escapar(LLinea) + '</p>';
  end;
  Result := '<p class="resumen">' + TPlantillas.Escapar(LResumen) + '</p>';
  if LFilas <> '' then
    Result := Result + '<table><thead><tr><th>' + Tr('Archivo') + '</th><th>' + Tr('Línea') + '</th><th>' +
      Tr('Confianza') + '</th><th>' + Tr('Mensaje') + '</th></tr></thead><tbody>' +
      LFilas + '</tbody></table>';
  Result := Result + LNotas;
end;

procedure Responder(AResponse: TWebResponse; ACodigo: Integer; const ACuerpo: string);
begin
  AResponse.StatusCode := ACodigo;
  AResponse.ContentType := TipoHtml;
  AResponse.Content := TPlantillas.Renderizar('informe.html').Replace('<!--TITULO-->', Tr('Atlas: revisión del código'))
    .Replace('<!--CONTENIDO-->', ACuerpo);
end;

/// <summary>La página entera: encabezado, formulario (si se puede usar) y lo que haya que enseñar debajo.</summary>
function Cuerpo(const ATrabajo, ARegla, AUnidad, AProyecto, ADebajo: string): string;
var
  LMotivo: string;
  LTrabajos: TArray<TTrabajo>;
begin
  Result := '<p class="meta">' + Tr('Linter de Delphi (Atlas) con las reglas que acertaron sobre MiGuguel. Son ' +
    'pistas: lee cada una en su sitio antes de fiarte.') + ' <a href="/estado">' + Tr('Configuración del plugin') +
    '</a></p>';
  LMotivo := MotivoNoDisponible;
  if LMotivo <> '' then
    Exit(Result + '<p class="aviso">' + TPlantillas.Escapar(LMotivo) + ' ' + Tr('Actívalo y elige el ejecutable en la ' +
      'tarjeta «Plugin Atlas» de <a href="/estado">/estado</a>.') + '</p>');
  LTrabajos := TrabajosAutorizados;
  if Length(LTrabajos) = 0 then
    Exit(Result + '<p class="aviso">' + Tr('Ningún trabajo autorizado para Atlas. Marca al menos uno en la tarjeta ' +
      '«Plugin Atlas» de <a href="/estado">/estado</a>.') + '</p>');
  Result := Result + Formulario(LTrabajos, ATrabajo, ARegla, AUnidad, AProyecto) + ADebajo;
end;

class procedure TControladorAtlas.Pagina(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  Responder(AResponse, 200, ContenidoPagina);
end;

class function TControladorAtlas.ContenidoPagina: string;
begin
  Result := Cuerpo('', TAtlas.ReglasFiables[0], '', '', '');
end;

class procedure TControladorAtlas.Revisar(ARequest: TWebRequest; AResponse: TWebResponse);
var
  LCodigo: Integer;
  LContenido: string;
begin
  LContenido := ContenidoRevisar(ARequest, LCodigo);
  Responder(AResponse, LCodigo, LContenido);
end;

class function TControladorAtlas.ContenidoRevisar(ARequest: TWebRequest; out ACodigo: Integer): string;
var
  LNombre, LRegla, LUnidad, LPedido, LElegido, LRutaProyecto, LDebajo, LMotivo: string;
  LTrabajo: TTrabajo;
  LTrabajos: TArray<TTrabajo>;
  LCandidato: TTrabajo;
  LEncontrado: Boolean;
  LProyectos: TArray<string>;
  LResultado: TResultadoAtlas;
  LConfig: TConfiguracion;
begin
  LNombre := Trim(ParametroCuerpo(ARequest, 'trabajo'));
  LRegla := Trim(ParametroCuerpo(ARequest, 'regla'));
  LUnidad := Trim(ParametroCuerpo(ARequest, 'unidad'));
  LPedido := Trim(ParametroCuerpo(ARequest, 'proyecto'));
  LMotivo := MotivoNoDisponible;
  if LMotivo <> '' then
  begin
    ACodigo := 400;
    Exit(Cuerpo(LNombre, LRegla, LUnidad, LPedido, ''));
  end;
  if not TAtlas.EsReglaFiable(LRegla) then
  begin
    ACodigo := 400;
    Exit(Cuerpo(LNombre, TAtlas.ReglasFiables[0], LUnidad, LPedido,
      '<p class="aviso">' + Tr('Esa regla no está permitida.') + '</p>'));
  end;
  if (LUnidad <> '') and not TRegEx.IsMatch(LUnidad, '^[A-Za-z0-9_.*?]{1,120}$') then
  begin
    ACodigo := 400;
    Exit(Cuerpo(LNombre, LRegla, '', LPedido,
      '<p class="aviso">' + Tr('La unidad debe ser un nombre de unidad o un patrón con * y ? (letras, números, punto y ' +
      'guion bajo).') + '</p>'));
  end;
  // El trabajo se busca entre los autorizados: un nombre que no esté marcado en /estado no llega a lanzar nada.
  LTrabajos := TrabajosAutorizados;
  LEncontrado := False;
  for LCandidato in LTrabajos do
    if SameText(LCandidato.Nombre, LNombre) then
    begin
      LTrabajo := LCandidato;
      LEncontrado := True;
      Break;
    end;
  if not LEncontrado then
  begin
    ACodigo := 400;
    Exit(Cuerpo('', LRegla, LUnidad, LPedido, '<p class="aviso">' + Tr('Ese trabajo no está autorizado para Atlas.') +
      '</p>'));
  end;
  LProyectos := TAtlas.ProyectosDe(LTrabajo.RutaRaiz, LTrabajo.Exclusiones);
  if Length(LProyectos) = 0 then
  begin
    ACodigo := 200;
    Exit(Cuerpo(LTrabajo.Nombre, LRegla, LUnidad, LPedido,
      '<p class="aviso">' + TrF('No hay ningún .dproj en «%s» ni en sus subcarpetas (hasta %d niveles): Atlas ' +
      'necesita un proyecto de Delphi que analizar.', [TPlantillas.Escapar(LTrabajo.Nombre), TAtlas.MaxNivelesProyectos]) +
      '</p>'));
  end;
  // El proyecto sale siempre de la lista: el texto del cliente solo sirve para elegir uno de ella.
  // Otra variable para la salida: un parámetro out se vacía antes de la llamada y dejaría vacío también el pedido.
  if not TAtlas.ElegirProyecto(LProyectos, LPedido, LElegido) then
  begin
    ACodigo := 400;
    Exit(Cuerpo(LTrabajo.Nombre, LRegla, LUnidad, '',
      '<p class="aviso">' + TrF('El proyecto debe ser uno de los .dproj del trabajo (si dos se llaman igual, con su ' +
      'ruta relativa): %s.', [TPlantillas.Escapar(string.Join(', ', LProyectos))]) + '</p>'));
  end;
  LPedido := LElegido;
  LRutaProyecto := TPath.Combine(LTrabajo.RutaRaiz, LPedido);
  if TInterlocked.CompareExchange(GEnCurso, 1, 0) <> 0 then
  begin
    ACodigo := 200;
    Exit(Cuerpo(LTrabajo.Nombre, LRegla, LUnidad, LPedido,
      '<p class="aviso">' + Tr('Ya hay una revisión de Atlas en marcha. Espera a que termine.') + '</p>'));
  end;
  try
    LConfig := Config;
    // Atlas corre fuera del cerrojo de la base: tarda de segundos a minutos.
    LResultado := TAtlas.Revisar(TAtlas.Exe(LConfig.AtlasExe), LRutaProyecto, LRegla, LUnidad, LConfig.AtlasTiempoMaxSeg * 1000,
      MaxLineas);
  finally
    TInterlocked.Exchange(GEnCurso, 0);
  end;
  if LResultado.Correcto then
    LDebajo := '<h2>' + Tr('Resultado') + '</h2>' + TablaDeHallazgos(LResultado.Texto)
  else
    LDebajo := '<h2>' + Tr('Resultado') + '</h2><p class="aviso">' + TPlantillas.Escapar(LResultado.Texto) + '</p>';
  ACodigo := 200;
  Result := Cuerpo(LTrabajo.Nombre, LRegla, LUnidad, LPedido, LDebajo);
end;

end.
