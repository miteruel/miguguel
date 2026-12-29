// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Mcp.Atlas;

// Grupo opcional «atlas»: una herramienta MCP que pasa el linter de Atlas (AtlasServer.exe --check, un ejecutable aparte que MiGuguel no
// trae) por las reglas que acertaron sobre MiGuguel: usos sobrantes (unused-uses), lecturas de archivos sin codificación, IfThen con
// efectos y SQL que escribe sin WHERE. Apagada hasta que la persona que usa MiGuguel activa el plugin (AtlasActivo, AtlasExe y el trabajo
// en AtlasTrabajos, o la tarjeta de /estado); cada llamada pide además confirmar=1. Solo lee: no escribe nada en el proyecto. El grupo
// se excluye al compilar con SIN_ATLAS.

interface

uses
  System.JSON;

procedure RegistrarHerramientasAtlas(ALista: TJSONArray);
function DespacharAtlas(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Atlas,
  MiGuguel.Nucleo.Configuracion,
  MiGuguel.Nucleo.Entorno,
  MiGuguel.Web.Mcp.Comun;

const
  MaxLineasPorDefecto = 200;

/// <summary>Lo que se añade a la descripción mientras el plugin está apagado (como en MiGuguel.Web.Mcp.Pastree).</summary>
function NotaApagado: string;
begin
  Result := '';
  if (TEntorno.Configuracion <> nil) and not TAtlas.Activo(TEntorno.Configuracion.AtlasActivo) then
    Result := ' ' + Tr('AHORA ESTÁ APAGADO: no la llames hasta que la persona que usa MiGuguel lo encienda en /estado.');
end;

/// <summary>
/// Comprueba todo lo necesario antes de lanzar Atlas y deja en ATrabajo y AProyecto lo que se va a analizar. Devuelve nil si se puede
/// seguir, o el resultado que hay que responder: un error, o la vista previa si falta confirmar=1.
/// </summary>
function Preparar(AArgumentos: TJSONObject; out ATrabajo: TTrabajo; out AProyecto: string; out AConfig: TConfiguracion): TJSONObject;
var
  LProyectos: TArray<string>;
  LPedido, LUnidad: string;
begin
  AProyecto := '';
  AConfig := TEntorno.Configuracion;
  if AConfig = nil then
    Exit(ResultadoTexto(Tr('MiGuguel todavía no ha cargado su configuración.'), True));
  if not TAtlas.Activo(AConfig.AtlasActivo) then
    Exit(ResultadoTexto(Tr('El plugin Atlas está apagado. La persona que usa MiGuguel lo activa en el selector ' +
        'de la tarjeta Atlas de /estado, o en MiGuguel.ini con AtlasActivo=1, AtlasExe=<ruta de AtlasServer.exe> ' +
        'y AtlasTrabajos=<trabajos>. Atlas no viene con MiGuguel: se compila aparte desde su repositorio (ver ' +
        'docs\MANUAL_IA_AVANZADO.md).'), True));
  if (TAtlas.Exe(AConfig.AtlasExe) = '') or not TFile.Exists(TAtlas.Exe(AConfig.AtlasExe)) then
    Exit(ResultadoTexto(Tr('El ejecutable de Atlas no existe: elígelo en la tarjeta Atlas de /estado o pon ' +
        'AtlasExe en MiGuguel.ini.'), True));
  Result := TrabajoDeArgumento(AArgumentos, ATrabajo);
  if Result <> nil then
    Exit;
  if not TAtlas.TrabajoAutorizado(AConfig.AtlasTrabajos, ATrabajo.Nombre) then
    Exit(ResultadoTexto(TrF('Atlas no está autorizado para «%s». La persona que usa MiGuguel marca el trabajo en ' +
        'la tarjeta Atlas de /estado, o pone su nombre en AtlasTrabajos de MiGuguel.ini.', [ATrabajo.Nombre]), True));
  LProyectos := TAtlas.ProyectosDe(ATrabajo.RutaRaiz, ATrabajo.Exclusiones);
  if Length(LProyectos) = 0 then
    Exit(ResultadoTexto(TrF('No hay ningún .dproj en «%s» ni en sus subcarpetas (hasta %d niveles): Atlas necesita ' +
        'un proyecto de Delphi que analizar.', [ATrabajo.Nombre, TAtlas.MaxNivelesProyectos]),
      True));
  // El proyecto sale siempre de la lista: el argumento solo sirve para elegir uno de ella.
  if not TAtlas.ElegirProyecto(LProyectos, ArgumentoTexto(AArgumentos, 'proyecto'), LPedido) then
    Exit(ResultadoTexto(TrF('proyecto debe ser uno de los .dproj del trabajo (si dos se llaman igual, con su ruta ' +
      'relativa): %s.', [string.Join(', ', LProyectos)]),
      True));
  AProyecto := TPath.Combine(ATrabajo.RutaRaiz, LPedido);
  if ArgumentoTexto(AArgumentos, 'confirmar') <> '1' then
  begin
    LUnidad := Trim(ArgumentoTexto(AArgumentos, 'unidad'));
    if LUnidad <> '' then
      Exit(ResultadoTexto(TrF('Vista previa, no se ha lanzado nada. Con confirmar=1 se ejecutaría Atlas (--check) sobre ' +
        '«%s» de «%s» limitado a %s. Solo lee: no escribe en el proyecto. La primera vez construye el índice (unos 40 s ' +
        'en MiGuguel); una unidad suelta tarda después unos 4 s, el proyecto entero unos 3 minutos. Se corta a los %d s.',
        [LPedido, ATrabajo.Nombre, LUnidad, AConfig.AtlasTiempoMaxSeg]), False));
    Exit(ResultadoTexto(TrF('Vista previa, no se ha lanzado nada. Con confirmar=1 se ejecutaría Atlas (--check) sobre ' +
      '«%s» de «%s», proyecto entero. Solo lee: no escribe en el proyecto. La primera vez construye el índice (unos 40 s ' +
      'en MiGuguel); una unidad suelta tarda después unos 4 s, el proyecto entero unos 3 minutos. Se corta a los %d s.',
      [LPedido, ATrabajo.Nombre, AConfig.AtlasTiempoMaxSeg]), False));
  end;
  Result := nil;
end;

function HerramientaRevisar(AArgumentos: TJSONObject): TJSONObject;
var
  LTrabajo: TTrabajo;
  LProyecto, LRegla, LUnidad: string;
  LConfig: TConfiguracion;
  LResultado: TResultadoAtlas;
begin
  Result := Obligatorio(AArgumentos, 'regla', LRegla);
  if Result <> nil then
    Exit;
  LRegla := Trim(LRegla);
  if not TAtlas.EsReglaFiable(LRegla) then
    Exit(ResultadoTexto(TrF('La regla «%s» no está permitida. Las que acertaron sobre MiGuguel: %s.', [LRegla,
      string.Join(', ', TAtlas.ReglasFiables)]), True));
  LUnidad := Trim(ArgumentoTexto(AArgumentos, 'unidad'));
  Result := Preparar(AArgumentos, LTrabajo, LProyecto, LConfig);
  if Result <> nil then
    Exit;
  LResultado := TAtlas.Revisar(TAtlas.Exe(LConfig.AtlasExe), LProyecto, LRegla, LUnidad, LConfig.AtlasTiempoMaxSeg * 1000,
    ArgumentoEnteroEntre(AArgumentos, 'limite', MaxLineasPorDefecto, 1, 2000));
  Result := ResultadoTexto(LResultado.Texto, not LResultado.Correcto);
end;

procedure RegistrarHerramientasAtlas(ALista: TJSONArray);
begin
  ALista.AddElement(Herramienta('atlas_revisar',
    Tr('Pasa el linter de Atlas por un proyecto Delphi con una regla que acertó sobre MiGuguel: unused-uses (usos sobrantes de la cláusula ' +
    'uses, los mismos que dice el compilador, en segundos en vez de minutos), load-without-encoding (TFile.ReadAllText/ReadAllLines ' +
    'sin codificación), ifthen-side-effect (IfThen evalúa las dos ramas) y sql-write-without-where (UPDATE/DELETE sin WHERE; a veces es ' +
    'intencionado). Devuelve archivo:línea [confianza] mensaje. Mejor con unidad=: el proyecto entero tarda minutos. Necesita el plugin ' +
    'Atlas (AtlasActivo, AtlasExe y AtlasTrabajos en MiGuguel.ini o la tarjeta de /estado) y confirmar=1; sin confirmar solo da una vista ' +
    'previa. Solo lee: no escribe nada en el proyecto.') + NotaApagado,
    Esquema([
      'root|string|' + Tr('Nombre del trabajo (debe estar en AtlasTrabajos).'),
      'regla|string|' + Tr('unused-uses, load-without-encoding, ifthen-side-effect o sql-write-without-where.'),
      'unidad|string|' + Tr('Nombre de la unidad (o patrón con * y ?) a revisar. Opcional: sin ella, el proyecto entero.'),
      'limite|integer|' + Tr('Máximo de líneas de la respuesta (por defecto 200).'),
      'proyecto|string|' + Tr('Nombre o ruta relativa de un .dproj del trabajo (se busca hasta 3 niveles de carpetas). ' +
        'Por defecto el primero, empezando por la raíz.'),
      'confirmar|string|' + Tr('Pon 1 para ejecutar Atlas; sin él, solo vista previa.')], ['root', 'regla'])));
end;

function DespacharAtlas(const ANombre: string; AArgumentos: TJSONObject): TJSONObject;
begin
  Result := nil;
  if ANombre = 'atlas_revisar' then
    Result := HerramientaRevisar(AArgumentos);
end;

initialization
  TRegistroMcp.Registrar(RegistrarHerramientasAtlas, DespacharAtlas);

end.
