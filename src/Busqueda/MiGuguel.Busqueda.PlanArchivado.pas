// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.PlanArchivado;

interface

type
  /// <summary>Qué clase de rechazo es, para quien ofrece una salida (archivar con el grupo, forzar) sin leer el
  /// motivo, que sale en el idioma del hilo.</summary>
  TBloqueoArchivo = (
    /// <summary>Cualquier otro motivo, o ninguno.</summary>
    baOtro,
    /// <summary>Un .groupproj o un .dpk que se queda nombra al proyecto.</summary>
    baLoNombran,
    /// <summary>El proyecto dejaría unidades suyas sin proyecto.</summary>
    baDejaSinProyecto);

  /// <summary>Un movimiento previsto: de Desde a Hacia. Si Motivo no está vacío, se rechaza y no se mueve.</summary>
  TMovimientoArchivo = record
    Desde: string;
    Hacia: string;
    Motivo: string;
    /// <summary>La clase del rechazo: baOtro si se mueve.</summary>
    Bloqueo: TBloqueoArchivo;
  end;

  /// <summary>Una línea de «_Archivados\movimientos.txt»: qué se hizo, cuándo y con qué archivo.</summary>
  TEntradaArchivado = record
    /// <summary>Número de línea en el registro (desde 1): identifica la entrada en la web.</summary>
    Linea: Integer;
    /// <summary>archivado o restaurado.</summary>
    Accion: string;
    Fecha: string;
    Hash: string;
    /// <summary>
    /// Identifica la operación (una llamada a Aplicar) que escribió la entrada. Las líneas de antes de que existiera
    /// van sin él: se agrupan por fecha.
    /// </summary>
    Lote: string;
    /// <summary>Dónde estaba el archivo antes de archivarlo.</summary>
    Origen: string;
    /// <summary>Dónde quedó en _Archivados.</summary>
    Destino: string;
    /// <summary>
    /// True si es la última acción de ese origen y fue «archivado»: el archivo sigue archivado y se puede restaurar. Una
    /// entrada anterior, o ya restaurada, no es vigente.
    /// </summary>
    Vigente: Boolean;
    /// <summary>True si el archivo sigue en su destino (si alguien lo movió a mano, no se podría restaurar).</summary>
    Presente: Boolean;
  end;

  /// <summary>El plan de archivado de los archivos de un trabajo. Raiz vacía: archivos que ya no están en el índice.</summary>
  TPlanDeTrabajo = record
    TrabajoId: Integer;
    Raiz: string;
    Movimientos: TArray<TMovimientoArchivo>;
  end;

  /// <summary>
  /// Plan y registro del archivado de unidades (.pas) y proyectos (.dpr, .dpk) que nadie usa (el destino y el
  /// movimiento son los de TArchivado, en MiGuguel.Nucleo.Archivado: «_Archivados\» dentro de la raíz del trabajo, sin
  /// sobrescribir). Cada movimiento se anota en «_Archivados\movimientos.txt» para poder deshacerlo. Planificar y
  /// PlanificarRestauracion solo leen; Aplicar es lo único que mueve archivos.
  /// </summary>
  TPlanArchivado = class sealed
  public const
    Registro = 'movimientos.txt';
    MaxArchivos = 100;
    /// <summary>Un compilado (.exe, .dll, .bpl) más reciente que estos días hace pensar que el proyecto sigue vivo.</summary>
    DiasCompiladoVivo = 90;
  public
    /// <summary>
    /// Qué pasaría al archivar estos .pas, .dpr y .dpk (rutas absolutas dentro de ARaiz). Lo que va en la misma llamada
    /// no cuenta como «uso» entre sí: una unidad que solo usan o registran los proyectos y unidades archivados a la vez
    /// puede irse con ellos. Rechaza los que no están indexados, los de vendor\, los ya archivados y los que ya tienen
    /// destino. Una unidad, además, si otra unidad la usa o un proyecto que se queda la registra. Un proyecto, si un
    /// .groupproj o un .dpk lo nombra, si tiene un compilado reciente o si dejaría unidades suyas sin proyecto.
    /// Con cada archivo van sus complementos (.dfm, .fmx, .dproj, .res...).
    /// </summary>
    /// <summary>
    /// Con AConGrupos, los .groupproj de la raíz que nombran a alguno de los proyectos (.dpr, .dpk) van en la misma
    /// llamada: el proyecto deja de estar «nombrado» por un grupo que se queda, y el grupo se archiva con él. Los otros
    /// proyectos que el grupo incluya se quedan donde están, sin su grupo.
    /// </summary>
    class function Planificar(ATrabajoId: Integer; const ARaiz: string; const ARutas: TArray<string>;
      AConGrupos: Boolean = False; AForzar: Boolean = False): TArray<TMovimientoArchivo>; static;
    /// <summary>El plan sin ampliar con grupos: lo que se pide es exactamente lo que se evalúa.</summary>
    class function PlanificarBase(ATrabajoId: Integer; const ARaiz: string; const ARutas: TArray<string>; AForzar: Boolean = False): TArray<TMovimientoArchivo>; static;
    /// <summary>Los .groupproj de la raíz que nombran el proyecto (rutas con sus mayúsculas). Lee el disco.</summary>
    class function GruposDe(ATrabajoId: Integer; const ARaiz, ARutaProyecto: string): TArray<string>; static;
    /// <summary>Otra copia del mismo nombre de unidad (un .pas indexado, no archivado) del archivo AArchivoId. Vacía si no hay.</summary>
    class function CopiaDelMismoNombre(AArchivoId: Integer): string; static;
    /// <summary>Nombres (los .dproj) de los proyectos que un .groupproj incluye, tal como están escritos en él.</summary>
    class function ProyectosDelGrupo(const ARutaGrupo: string): TArray<string>; static;
    /// <summary>
    /// Igual que Planificar, pero a partir de ids de archivo del índice (es lo que mandan las páginas web: las rutas y
    /// la raíz salen siempre de la base, nunca de la petición). Agrupa por trabajo; solo trabajos visibles. Los ids que
    /// ya no existen salen como rechazados en un plan sin raíz.
    /// </summary>
    class function PlanificarIds(const AIds: TArray<Integer>; AConGrupos: Boolean = False; AForzar: Boolean = False): TArray<TPlanDeTrabajo>; static;
    /// <summary>Mueve lo aceptado de un plan y lo anota en el registro. Un plan sin raíz no mueve nada.</summary>
    class function AplicarPlan(const APlan: TPlanDeTrabajo): Integer; static;
    /// <summary>
    /// Las entradas del registro de un trabajo, de la más antigua a la más nueva. Vacío si nunca se ha archivado nada.
    /// </summary>
    class function Historial(const ARaiz: string): TArray<TEntradaArchivado>; static;
    /// <summary>Qué pasaría al restaurar estas rutas originales según el registro de movimientos.</summary>
    class function PlanificarRestauracion(const ARaiz: string; const ARutas: TArray<string>): TArray<TMovimientoArchivo>; static;
    /// <summary>
    /// Las entradas de la última operación del registro, si fue un archivado y siguen archivadas y en su destino. Si la
    /// última operación fue una restauración (o no hay registro), no hay nada que deshacer y devuelve vacío.
    /// </summary>
    class function UltimaOperacion(const ARaiz: string): TArray<TEntradaArchivado>; static;
    /// <summary>Qué pasaría al deshacer la última operación de archivado: su restauración, con complementos.</summary>
    class function PlanificarDeshacer(const ARaiz: string): TArray<TMovimientoArchivo>; static;
    /// <summary>
    /// Mueve los no rechazados y anota cada uno en el registro (AAccion: «archivado» o «restaurado»). Devuelve cuántos
    /// movió. Si un movimiento falla, deja los anteriores hechos y anotados, y la excepción sube.
    /// </summary>
    class function Aplicar(const ARaiz, AAccion: string; const AMovimientos: TArray<TMovimientoArchivo>): Integer; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Classes,
  System.DateUtils,
  System.Generics.Collections,
  System.Hash,
  System.IOUtils,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Archivado,
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.RutaLarga;

const
  /// <summary>Tope de bytes que se leen de cada .groupproj o .dpk al buscar quién nombra a un proyecto.</summary>
  MaxBytesProyecto = 2 * 1024 * 1024;

type
  /// <summary>Contexto de una llamada a Planificar: qué archivos van juntos y qué texto de grupos y paquetes hay.</summary>
  TContextoPlan = class
  public
    Raiz: string;
    TrabajoId: Integer;
    /// <summary>Rutas en minúsculas de todo lo que se archiva en esta llamada.</summary>
    EnLlamada: TDictionary<string, Boolean>;
    /// <summary>Ids (enteros) de los archivos indexados de la llamada, separados por comas; «0» si no hay ninguno.</summary>
    IdsLlamada: string;
    /// <summary>.groupproj de la raíz y .dpk del trabajo: ruta y contenido en minúsculas. Se cargan al primer uso.</summary>
    Referentes: TDictionary<string, string>;
    /// <summary>Ruta con sus mayúsculas originales de cada referente (la clave de Referentes va en minúsculas).</summary>
    Originales: TDictionary<string, string>;
    /// <summary>Si no se pudieron recorrer las carpetas en busca de .groupproj: el motivo. Entonces no se archiva ningún proyecto.</summary>
    ErrorReferentes: string;
    /// <summary>Los proyectos (.dpr, .dpk) por los que se busca quién los nombra: sus carpetas dicen dónde mirar.</summary>
    Proyectos: TStringList;
    /// <summary>Con Forzar, los rechazos por uso (la usan otras unidades, la registra un proyecto que se queda, dejaría
    /// unidades sin proyecto) no bloquean: lo pide el usuario. Lo de seguridad (vendor, destino, compilado) sigue igual.</summary>
    Forzar: Boolean;
    constructor Create;
    destructor Destroy; override;
  end;

constructor TContextoPlan.Create;
begin
  inherited Create;
  EnLlamada := TDictionary<string, Boolean>.Create;
  Originales := TDictionary<string, string>.Create;
  Proyectos := TStringList.Create;
  Referentes := nil;
end;

destructor TContextoPlan.Destroy;
begin
  Proyectos.Free;
  Originales.Free;
  Referentes.Free;
  EnLlamada.Free;
  inherited Destroy;
end;

function EsProyecto(const ARuta: string): Boolean;
var
  LExtension: string;
begin
  LExtension := LowerCase(ExtractFileExt(ARuta));
  Result := (LExtension = '.dpr') or (LExtension = '.dpk');
end;

function EsGrupo(const ARuta: string): Boolean;
begin
  Result := SameText(ExtractFileExt(ARuta), '.groupproj');
end;

/// <summary>Extensiones de los archivos que acompañan a este y se mueven con él (si existen).</summary>
function ExtensionesComplementarias(const ARuta: string): TArray<string>;
begin
  // Se aplican con ChangeFileExt: «.dproj.local» sustituye a «.dpr» y da Nombre.dproj.local. Son los archivos que el IDE
  // genera junto al proyecto (configuración, estado del escritorio, caché de identificadores).
  if EsGrupo(ARuta) then
    Result := ['.groupproj.local']
  else if SameText(ExtractFileExt(ARuta), '.dpr') then
    Result := ['.dproj', '.dproj.local', '.bdsproj', '.bdsproj.local', '.res', '.dsk', '.dof', '.cfg', '.identcache',
      '.stat']
  else if SameText(ExtractFileExt(ARuta), '.dpk') then
    Result := ['.dproj', '.dproj.local', '.bdsproj', '.bdsproj.local', '.res', '.dsk', '.dof', '.cfg', '.identcache']
  else
    Result := ['.dfm', '.fmx'];
end;

function Rechazo(const ADesde, AMotivo: string; ABloqueo: TBloqueoArchivo = baOtro): TMovimientoArchivo;
begin
  Result.Desde := ADesde;
  Result.Hacia := '';
  Result.Motivo := AMotivo;
  Result.Bloqueo := ABloqueo;
end;

/// <summary>Primera fila (columna 0) de una consulta con parámetros, o vacío. Un TFDQuery por consulta.</summary>
function PrimerValor(const ASql: string; const AParametros: array of Variant): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AParametros);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Primera columna de todas las filas de una consulta. Un TFDQuery por consulta.</summary>
function Columna(const ASql: string; const AParametros: array of Variant): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open(ASql, AParametros);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

/// <summary>Motivos comunes a unidades y proyectos, o vacío.</summary>
function MotivoComun(const ARuta: string): string;
var
  LMinusculas: string;
begin
  LMinusculas := TRutas.Minusculas(ARuta);
  if Pos('\' + LowerCase(NombreCarpetaArchivo) + '\', LMinusculas) > 0 then
    Exit(Tr('ya está archivado'));
  if Pos('\vendor\', LMinusculas) > 0 then
    Exit(Tr('es código de terceros (vendor\)'));
  Result := '';
end;

/// <summary>
/// Otra copia de la misma unidad que queda en el trabajo (no archivada, ni en AExcluidos, que son los archivos de esta
/// llamada). Vacía si no hay ninguna. Llamar entre BloquearLectura y DesbloquearLectura.
/// </summary>
function CopiaQueQueda(ATrabajoId, AArchivoId: Integer; const AExcluidos: string): string;
var
  LUnidad: string;
  LCopias: TArray<string>;
  LCopia: string;
begin
  Result := '';
  LUnidad := PrimerValor('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1', [AArchivoId]);
  if LUnidad = '' then
    Exit;
  LCopias := Columna('SELECT a.ruta FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
    'WHERE a.trabajo_id = ? AND s.tipo = ''unit'' AND s.nombre_minusculas = ? AND a.id <> ? AND a.id NOT IN (' + AExcluidos + ') ' +
    'ORDER BY a.ruta', [ATrabajoId, LowerCase(LUnidad), AArchivoId]);
  for LCopia in LCopias do
    if MotivoComun(LCopia) = '' then
      Exit(LCopia);
end;

/// <summary>Por qué un .pas no se puede archivar, o vacío si se puede. Llamar entre BloquearLectura y DesbloquearLectura.</summary>
function MotivoUnidad(AContexto: TContextoPlan; const ARuta: string): string;
var
  LMinusculas, LId, LUnidad, LUsuaria, LUsos: string;
begin
  Result := MotivoComun(ARuta);
  if Result <> '' then
    Exit;
  LMinusculas := TRutas.Minusculas(ARuta);
  LId := PrimerValor('SELECT id FROM archivos WHERE trabajo_id = ? AND ruta_minusculas = ?', [AContexto.TrabajoId, LMinusculas]);
  if LId = '' then
    Exit(Tr('no está en el índice del trabajo (indexa antes de archivar)'));
  // Un proyecto que se archiva en esta misma llamada no cuenta: la unidad se va con él.
  if (not AContexto.Forzar) and (PrimerValor('SELECT 1 FROM proyecto_miembros WHERE absoluta = ? AND archivo_id NOT IN (' + AContexto.IdsLlamada + ') LIMIT 1',
    [LMinusculas]) <> '') then
    Exit(Tr('un .dpr o .dpk que se queda la registra'));
  LUnidad := PrimerValor('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit'' LIMIT 1', [StrToInt(LId)]);
  if LUnidad = '' then
    Exit(Tr('el índice no sabe qué unidad es'));
  LUsos := PrimerValor('SELECT COUNT(*) FROM dependencias d JOIN archivos b ON b.id = d.archivo_id ' +
    'WHERE b.trabajo_id = ? AND LOWER(d.unidad) = ? AND b.id <> ? AND b.id NOT IN (' + AContexto.IdsLlamada + ')',
    [AContexto.TrabajoId, LowerCase(LUnidad), StrToInt(LId)]);
  if (not AContexto.Forzar) and (LUsos <> '') and (StrToInt(LUsos) > 0) then
  begin
    // Si queda otra copia con el mismo nombre, las unidades que la usan se resuelven contra ella: no bloquea.
    if CopiaQueQueda(AContexto.TrabajoId, StrToInt(LId), AContexto.IdsLlamada) = '' then
    begin
      LUsuaria := PrimerValor('SELECT b.ruta FROM dependencias d JOIN archivos b ON b.id = d.archivo_id ' +
        'WHERE b.trabajo_id = ? AND LOWER(d.unidad) = ? AND b.id <> ? AND b.id NOT IN (' + AContexto.IdsLlamada + ') ' +
        'ORDER BY b.ruta LIMIT 1', [AContexto.TrabajoId, LowerCase(LUnidad), StrToInt(LId)]);
      Exit(TrF('la usan %s unidad(es) que se quedan, por ejemplo %s', [LUsos, LUsuaria]));
    end;
  end;
  Result := '';
end;

/// <summary>
/// Texto en minúsculas de un archivo de proyecto. Muchos .groupproj y .dpk antiguos están en ANSI: UTF-8 estricto lanza
/// una excepción con ellos, así que si no es UTF-8 válido se lee como ANSI.
/// </summary>
function TextoDeProyecto(const ARuta: string): string;
var
  LBytes: TBytes;
begin
  LBytes := TFile.ReadAllBytes(ARuta);
  try
    Result := LowerCase(TEncoding.UTF8.GetString(LBytes));
  except
    on EEncodingError do
      Result := LowerCase(TEncoding.ANSI.GetString(LBytes));
  end;
end;

/// <summary>Añade un .groupproj o .dpk a los referentes si se puede leer y no es de vendor\ ni de _Archivados\.</summary>
procedure AnadirReferente(AContexto: TContextoPlan; const ARuta: string);
begin
  if AContexto.Originales.ContainsKey(TRutas.Minusculas(ARuta)) then
    Exit;
  if (MotivoComun(ARuta) <> '') or (not TFile.Exists(ARuta)) or (TFile.GetSize(ARuta) > MaxBytesProyecto) then
    Exit;
  AContexto.Referentes.AddOrSetValue(TRutas.Minusculas(ARuta), TextoDeProyecto(ARuta));
  AContexto.Originales.AddOrSetValue(TRutas.Minusculas(ARuta), ARuta);
end;

/// <summary>
/// Carga, una vez, los .groupproj y .dpk que pueden nombrar a los proyectos de la llamada. NO recorre el árbol entero:
/// en un recurso de red (proyecto-a vive en \\servidor) eso tardaba de 45 a 80 s por petición. Mira los que el índice tiene
/// (si el trabajo indexa la extensión groupproj, es la vía completa) y los de la carpeta de cada proyecto y de sus
/// carpetas superiores hasta la raíz, que es donde se guardan casi siempre.
/// </summary>
procedure CargarReferentes(AContexto: TContextoPlan);
var
  LRuta, LCarpeta, LRaiz, LArchivo: string;
  LVistas: TDictionary<string, Boolean>;
begin
  if AContexto.Referentes <> nil then
    Exit;
  AContexto.Referentes := TDictionary<string, string>.Create;
  TFabricaConexiones.BloquearLectura;
  try
    for LRuta in Columna('SELECT ruta FROM archivos WHERE trabajo_id = ? AND extension IN (''groupproj'', ''dpk'') ' +
      'AND ruta_minusculas NOT LIKE ''%\vendor\%''', [AContexto.TrabajoId]) do
      AnadirReferente(AContexto, LRuta);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;

  LVistas := TDictionary<string, Boolean>.Create;
  try
    LRaiz := TRutas.Minusculas(IncludeTrailingPathDelimiter(AContexto.Raiz));
    for LRuta in AContexto.Proyectos do
    begin
      LCarpeta := ExtractFilePath(LRuta);
      // De la carpeta del proyecto hacia arriba, sin salirse de la raíz del trabajo.
      while (LCarpeta <> '') and StartsText(LRaiz, TRutas.Minusculas(IncludeTrailingPathDelimiter(LCarpeta))) and
        (not LVistas.ContainsKey(TRutas.Minusculas(LCarpeta))) do
      begin
        LVistas.Add(TRutas.Minusculas(LCarpeta), True);
        try
          for LArchivo in TDirectory.GetFiles(LCarpeta, '*.groupproj', TSearchOption.soTopDirectoryOnly) do
            AnadirReferente(AContexto, LArchivo);
        except
          on E: Exception do
            AContexto.ErrorReferentes := E.Message;
        end;
        LCarpeta := ExtractFilePath(ExcludeTrailingPathDelimiter(LCarpeta));
      end;
    end;
  finally
    LVistas.Free;
  end;
end;

/// <summary>Ruta de un .groupproj o .dpk (que no esté en la llamada) que nombra el proyecto, o vacío.</summary>
function QuienNombraAlProyecto(AContexto: TContextoPlan; const ARuta: string): string;
var
  LPar: TPair<string, string>;
  LNombre, LBase: string;
begin
  Result := '';
  CargarReferentes(AContexto);
  if AContexto.ErrorReferentes <> '' then
    Exit(TrF('no se pudieron revisar los .groupproj (%s)', [AContexto.ErrorReferentes]));
  LBase := LowerCase(ChangeFileExt(ExtractFileName(ARuta), ''));
  LNombre := LowerCase(ExtractFileName(ARuta));
  for LPar in AContexto.Referentes do
  begin
    if (LPar.Key = TRutas.Minusculas(ARuta)) or AContexto.EnLlamada.ContainsKey(LPar.Key) then
      Continue;
    if SameText(ExtractFileExt(LPar.Key), '.groupproj') then
    begin
      // Un grupo nombra el .dproj (o el .dpr) del proyecto.
      if ContainsText(LPar.Value, LBase + '.dproj') or ContainsText(LPar.Value, LNombre) then
        Exit(AContexto.Originales[LPar.Key]);
    end
    else if SameText(ExtractFileExt(ARuta), '.dpk') and TRegEx.IsMatch(LPar.Value, '\b' + TRegEx.Escape(LBase) + '\b') then
      Exit(AContexto.Originales[LPar.Key]);
  end;
end;

/// <summary>Los .groupproj de la raíz que nombran el proyecto, con sus mayúsculas originales. Lee el disco.</summary>
function GruposQueNombran(AContexto: TContextoPlan; const ARuta: string): TArray<string>;
var
  LPar: TPair<string, string>;
  LNombre, LBase: string;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    CargarReferentes(AContexto);
    if AContexto.ErrorReferentes = '' then
    begin
      LBase := LowerCase(ChangeFileExt(ExtractFileName(ARuta), ''));
      LNombre := LowerCase(ExtractFileName(ARuta));
      for LPar in AContexto.Referentes do
        if SameText(ExtractFileExt(LPar.Key), '.groupproj') and
          (ContainsText(LPar.Value, LBase + '.dproj') or ContainsText(LPar.Value, LNombre)) then
          LLista.Add(AContexto.Originales[LPar.Key]);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Compilado (.exe, .dll, .bpl) reciente del proyecto, junto a él o en Win32\ y Win64\. Vacío si no hay.</summary>
function CompiladoReciente(const ARuta: string): string;
const
  Subcarpetas: array[0..6] of string = ('', 'Win32', 'Win64', 'Win32\Debug', 'Win32\Release', 'Win64\Debug', 'Win64\Release');
var
  LCarpeta, LBase, LCandidato, LExtension, LSub: string;
  LExtensiones: TArray<string>;
begin
  Result := '';
  LCarpeta := ExtractFilePath(ARuta);
  LBase := ChangeFileExt(ExtractFileName(ARuta), '');
  if SameText(ExtractFileExt(ARuta), '.dpk') then
    LExtensiones := ['.bpl', '.dll']
  else
    LExtensiones := ['.exe', '.dll'];
  for LSub in Subcarpetas do
    for LExtension in LExtensiones do
    begin
      LCandidato := TPath.Combine(TPath.Combine(LCarpeta, LSub), LBase + LExtension);
      if TFile.Exists(LCandidato) and
        (DaysBetween(Now, TFile.GetLastWriteTime(LCandidato)) <= TPlanArchivado.DiasCompiladoVivo) then
        Exit(LCandidato);
    end;
end;

/// <summary>
/// Por qué un .groupproj no se puede archivar, o vacío. Un grupo solo reúne proyectos: nadie lo usa, así que basta con
/// que exista, no sea de vendor\ y no esté ya archivado. No está en el índice (no es una extensión que se indexe).
/// </summary>
function MotivoGrupo(const ARuta: string): string;
begin
  Result := MotivoComun(ARuta);
  if (Result = '') and (not TFile.Exists(ARuta)) then
    Result := Tr('no existe en el disco');
end;

/// <summary>Por qué un .dpr o .dpk no se puede archivar, o vacío. Llamar entre BloquearLectura y DesbloquearLectura.</summary>
function MotivoProyecto(AContexto: TContextoPlan; const ARuta: string; out ABloqueo: TBloqueoArchivo): string;
var
  LMinusculas, LId, LQuien, LCompilado, LEjemplo, LMiembro: string;
  LHuerfanas: Integer;
begin
  ABloqueo := baOtro;
  Result := MotivoComun(ARuta);
  if Result <> '' then
    Exit;
  LMinusculas := TRutas.Minusculas(ARuta);
  LId := PrimerValor('SELECT id FROM archivos WHERE trabajo_id = ? AND ruta_minusculas = ?', [AContexto.TrabajoId, LMinusculas]);
  if LId = '' then
    Exit(Tr('no está en el índice del trabajo (indexa antes de archivar)'));

  LCompilado := CompiladoReciente(ARuta);
  if LCompilado <> '' then
    Exit(TrF('tiene un compilado de menos de %d días (%s)', [TPlanArchivado.DiasCompiladoVivo, LCompilado]));

  LQuien := QuienNombraAlProyecto(AContexto, ARuta);
  if LQuien <> '' then
  begin
    ABloqueo := baLoNombran;
    Exit(TrF('lo nombra %s', [LQuien]));
  end;

  // Las unidades que solo registra este proyecto se quedarían sin proyecto, salvo que se archiven en la misma llamada.
  LHuerfanas := 0;
  LEjemplo := '';
  for LMiembro in Columna('SELECT m.absoluta FROM proyecto_miembros m WHERE m.archivo_id = ? AND m.absoluta LIKE ''%.pas'' ' +
    'AND NOT EXISTS (SELECT 1 FROM proyecto_miembros o WHERE o.absoluta = m.absoluta AND o.archivo_id <> m.archivo_id ' +
    'AND o.archivo_id NOT IN (' + AContexto.IdsLlamada + '))', [StrToInt(LId)]) do
    if (not AContexto.EnLlamada.ContainsKey(LMiembro)) and TFile.Exists(LMiembro) and (MotivoComun(LMiembro) = '') then
    begin
      Inc(LHuerfanas);
      if LEjemplo = '' then
        LEjemplo := LMiembro;
    end;
  if (LHuerfanas > 0) and (not AContexto.Forzar) then
  begin
    ABloqueo := baDejaSinProyecto;
    Exit(TrF('dejaría %d unidad(es) sin proyecto, por ejemplo %s; inclúyelas en la misma llamada', [LHuerfanas,
      LEjemplo]));
  end;
  Result := '';
end;

/// <summary>Por qué un archivo no puede ir a _Archivados por su destino (fuera de la raíz, o ya ocupado), o vacío.</summary>
function MotivoDestino(const ARaiz, ARuta: string): string;
var
  LDestino, LCompanero, LExtension: string;
begin
  Result := '';
  LDestino := TArchivado.Destino(ARaiz, ARuta);
  if LDestino = '' then
    Exit(Tr('está fuera de la raíz del trabajo'));
  if TRutaLarga.Existe(LDestino) then
    Exit(TrF('ya existe el destino %s', [LDestino]));
  // Los complementos van con el archivo; si el destino de alguno ya existe, no se mueve nada de este grupo.
  for LExtension in ExtensionesComplementarias(ARuta) do
  begin
    LCompanero := ChangeFileExt(ARuta, LExtension);
    if TFile.Exists(LCompanero) and TRutaLarga.Existe(TArchivado.Destino(ARaiz, LCompanero)) then
      Exit(TrF('ya existe el destino de %s', [ExtractFileName(LCompanero)]));
  end;
end;

class function TPlanArchivado.CopiaDelMismoNombre(AArchivoId: Integer): string;
var
  LTrabajo: string;
begin
  Result := '';
  TFabricaConexiones.BloquearLectura;
  try
    LTrabajo := PrimerValor('SELECT trabajo_id FROM archivos WHERE id = ?', [AArchivoId]);
    if LTrabajo <> '' then
      Result := CopiaQueQueda(StrToInt(LTrabajo), AArchivoId, '0');
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TPlanArchivado.GruposDe(ATrabajoId: Integer; const ARaiz, ARutaProyecto: string): TArray<string>;
var
  LContexto: TContextoPlan;
begin
  LContexto := TContextoPlan.Create;
  try
    LContexto.Raiz := ARaiz;
    LContexto.TrabajoId := ATrabajoId;
    LContexto.Proyectos.Add(ARutaProyecto);
    Result := GruposQueNombran(LContexto, ARutaProyecto);
  finally
    LContexto.Free;
  end;
end;

class function TPlanArchivado.ProyectosDelGrupo(const ARutaGrupo: string): TArray<string>;
var
  LCoincidencia: TMatch;
  LLista: TList<string>;
  LTexto: string;
  LBytes: TBytes;
begin
  LLista := TList<string>.Create;
  try
    if TFile.Exists(ARutaGrupo) and (TFile.GetSize(ARutaGrupo) <= MaxBytesProyecto) then
    begin
      // Con sus mayúsculas, porque se enseña tal cual; los .groupproj antiguos pueden estar en ANSI.
      LBytes := TFile.ReadAllBytes(ARutaGrupo);
      try
        LTexto := TEncoding.UTF8.GetString(LBytes);
      except
        on EEncodingError do
          LTexto := TEncoding.ANSI.GetString(LBytes);
      end;
      for LCoincidencia in TRegEx.Matches(LTexto, '<Projects\s+Include="([^"]+)"', [roIgnoreCase]) do
        LLista.Add(ExtractFileName(StringReplace(LCoincidencia.Groups[1].Value, '/', '\', [rfReplaceAll])));
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPlanArchivado.Planificar(ATrabajoId: Integer; const ARaiz: string; const ARutas: TArray<string>;
  AConGrupos: Boolean; AForzar: Boolean): TArray<TMovimientoArchivo>;
var
  LContexto: TContextoPlan;
  LTodas: TList<string>;
  LRuta, LGrupo, LExistente: string;
  LYaEsta: Boolean;
begin
  if not AConGrupos then
    Exit(PlanificarBase(ATrabajoId, ARaiz, ARutas, AForzar));
  LTodas := TList<string>.Create;
  LContexto := TContextoPlan.Create;
  try
    LContexto.Raiz := ARaiz;
    LContexto.TrabajoId := ATrabajoId;
    for LRuta in ARutas do
    begin
      LTodas.Add(LRuta);
      if EsProyecto(LRuta) then
        LContexto.Proyectos.Add(LRuta);
    end;
    for LRuta in ARutas do
      if EsProyecto(LRuta) then
        for LGrupo in GruposQueNombran(LContexto, LRuta) do
        begin
          LYaEsta := False;
          for LExistente in LTodas do
            if SameText(LExistente, LGrupo) then
              LYaEsta := True;
          if not LYaEsta then
            LTodas.Add(LGrupo);
        end;
    Result := PlanificarBase(ATrabajoId, ARaiz, LTodas.ToArray, AForzar);
  finally
    LContexto.Free;
    LTodas.Free;
  end;
end;

class function TPlanArchivado.PlanificarBase(ATrabajoId: Integer; const ARaiz: string;
  const ARutas: TArray<string>; AForzar: Boolean): TArray<TMovimientoArchivo>;
var
  LLista: TList<TMovimientoArchivo>;
  LContexto: TContextoPlan;
  LRuta, LMotivo, LCompanero, LDestino, LExtension: string;
  LMovimiento: TMovimientoArchivo;
  LMotivos, LIds: TArray<string>;
  LBloqueos: TArray<TBloqueoArchivo>;
  I: Integer;
  LCambio: Boolean;
begin
  LLista := TList<TMovimientoArchivo>.Create;
  LContexto := TContextoPlan.Create;
  try
    LContexto.Raiz := ARaiz;
    LContexto.TrabajoId := ATrabajoId;
    LContexto.Forzar := AForzar;
    for I := 0 to Integer(High(ARutas)) do
      if EsProyecto(ARutas[I]) then
        LContexto.Proyectos.Add(ARutas[I]);
    SetLength(LMotivos, Length(ARutas));
    SetLength(LBloqueos, Length(ARutas));
    SetLength(LIds, Length(ARutas));
    // Primero lo que no depende de los demás: destino fuera de la raíz o ya ocupado.
    for I := 0 to Integer(High(ARutas)) do
    begin
      LMotivos[I] := MotivoDestino(ARaiz, ARutas[I]);
      LBloqueos[I] := baOtro;
    end;
    TFabricaConexiones.BloquearLectura;
    try
      for I := 0 to Integer(High(ARutas)) do
        LIds[I] := PrimerValor('SELECT id FROM archivos WHERE trabajo_id = ? AND ruta_minusculas = ?',
          [ATrabajoId, TRutas.Minusculas(ARutas[I])]);
      // Lo que se archiva a la vez no cuenta como «uso» ni como «registro» entre sí, pero solo si de verdad se va: un
      // archivo rechazado se queda, y lo que él usa tiene que quedarse también. Por eso se repite hasta que ya no
      // cambia nada (cada vuelta puede rechazar más archivos, nunca aceptar).
      repeat
        LCambio := False;
        LContexto.EnLlamada.Clear;
        LContexto.IdsLlamada := '0';
        for I := 0 to Integer(High(ARutas)) do
          if LMotivos[I] = '' then
          begin
            LContexto.EnLlamada.AddOrSetValue(TRutas.Minusculas(ARutas[I]), True);
            if LIds[I] <> '' then
              LContexto.IdsLlamada := LContexto.IdsLlamada + ',' + IntToStr(StrToInt(LIds[I]));
          end;
        for I := 0 to Integer(High(ARutas)) do
          if LMotivos[I] = '' then
          begin
            if EsGrupo(ARutas[I]) then
              LMotivos[I] := MotivoGrupo(ARutas[I])
            else if EsProyecto(ARutas[I]) then
              LMotivos[I] := MotivoProyecto(LContexto, ARutas[I], LBloqueos[I])
            else
              LMotivos[I] := MotivoUnidad(LContexto, ARutas[I]);
            if LMotivos[I] <> '' then
              LCambio := True;
          end;
      until not LCambio;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    for I := 0 to Integer(High(ARutas)) do
    begin
      LRuta := ARutas[I];
      LMotivo := LMotivos[I];
      LDestino := TArchivado.Destino(ARaiz, LRuta);
      if LMotivo <> '' then
      begin
        LLista.Add(Rechazo(LRuta, LMotivo, LBloqueos[I]));
        Continue;
      end;
      LMovimiento.Desde := LRuta;
      LMovimiento.Hacia := LDestino;
      LMovimiento.Motivo := '';
      LMovimiento.Bloqueo := baOtro;
      LLista.Add(LMovimiento);
      for LExtension in ExtensionesComplementarias(LRuta) do
      begin
        LCompanero := ChangeFileExt(LRuta, LExtension);
        // Un complemento que también se pide en la llamada ya tiene su propio movimiento.
        if TFile.Exists(LCompanero) and (not LContexto.EnLlamada.ContainsKey(TRutas.Minusculas(LCompanero))) then
        begin
          LMovimiento.Desde := LCompanero;
          LMovimiento.Hacia := TArchivado.Destino(ARaiz, LCompanero);
          LLista.Add(LMovimiento);
        end;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LContexto.Free;
    LLista.Free;
  end;
end;

class function TPlanArchivado.PlanificarIds(const AIds: TArray<Integer>; AConGrupos: Boolean; AForzar: Boolean): TArray<TPlanDeTrabajo>;
var
  LRutas: TDictionary<Integer, TList<string>>;
  LRaices: TDictionary<Integer, string>;
  LOrden: TList<Integer>;
  LRechazos: TList<TMovimientoArchivo>;
  LConsulta: TFDQuery;
  LId, LTrabajo: Integer;
  LPlan: TPlanDeTrabajo;
  LPlanes: TList<TPlanDeTrabajo>;
  LRechazo: TMovimientoArchivo;
begin
  LRutas := TDictionary<Integer, TList<string>>.Create;
  LRaices := TDictionary<Integer, string>.Create;
  LOrden := TList<Integer>.Create;
  LRechazos := TList<TMovimientoArchivo>.Create;
  LPlanes := TList<TPlanDeTrabajo>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      for LId in AIds do
      begin
        LConsulta := TFDQuery.Create(nil);
        try
          LConsulta.Connection := TFabricaConexiones.Conexion;
          LConsulta.Open('SELECT a.ruta, a.trabajo_id, t.ruta_raiz FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
            'WHERE a.id = ? AND ' + CondicionTrabajoVisible('a.trabajo_id'), [LId]);
          if LConsulta.Eof then
          begin
            LRechazo := Rechazo(TrF('(archivo %d)', [LId]), Tr('ya no está en el índice o su trabajo está oculto'));
            LRechazos.Add(LRechazo);
          end
          else
          begin
            LTrabajo := LConsulta.Fields[1].AsInteger;
            if not LRutas.ContainsKey(LTrabajo) then
            begin
              LRutas.Add(LTrabajo, TList<string>.Create);
              LRaices.Add(LTrabajo, TRutas.Normalizar(LConsulta.Fields[2].AsString));
              LOrden.Add(LTrabajo);
            end;
            LRutas[LTrabajo].Add(TRutas.Normalizar(LConsulta.Fields[0].AsString));
          end;
          LConsulta.Close;
        finally
          LConsulta.Free;
        end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    for LTrabajo in LOrden do
    begin
      LPlan.TrabajoId := LTrabajo;
      LPlan.Raiz := LRaices[LTrabajo];
      LPlan.Movimientos := Planificar(LTrabajo, LPlan.Raiz, LRutas[LTrabajo].ToArray, AConGrupos, AForzar);
      LPlanes.Add(LPlan);
    end;
    if LRechazos.Count > 0 then
    begin
      LPlan.TrabajoId := 0;
      LPlan.Raiz := '';
      LPlan.Movimientos := LRechazos.ToArray;
      LPlanes.Add(LPlan);
    end;
    Result := LPlanes.ToArray;
  finally
    for LTrabajo in LOrden do
      LRutas[LTrabajo].Free;
    LPlanes.Free;
    LRechazos.Free;
    LOrden.Free;
    LRaices.Free;
    LRutas.Free;
  end;
end;

class function TPlanArchivado.AplicarPlan(const APlan: TPlanDeTrabajo): Integer;
begin
  if APlan.Raiz = '' then
    Exit(0);
  Result := Aplicar(APlan.Raiz, 'archivado', APlan.Movimientos);
end;

/// <summary>Última línea del registro para un origen: devuelve su destino si la última acción fue «archivado»; si no, vacío.</summary>
function DestinoRegistrado(const ARaiz, AOrigen: string): string;
var
  LRegistro, LLinea: string;
  LCampos: TArray<string>;
begin
  Result := '';
  LRegistro := TPath.Combine(TArchivado.Carpeta(ARaiz), TPlanArchivado.Registro);
  if not TFile.Exists(LRegistro) then
    Exit;
  for LLinea in TFile.ReadAllLines(LRegistro, TEncoding.UTF8) do
  begin
    // accion|fecha|hash|origen|destino
    LCampos := LLinea.Split(['|']);
    if (Length(LCampos) >= 5) and SameText(LCampos[3], AOrigen) then
      if LCampos[0] = 'archivado' then
        Result := LCampos[4]
      else
        Result := '';
  end;
end;

class function TPlanArchivado.Historial(const ARaiz: string): TArray<TEntradaArchivado>;
var
  LRegistro, LLinea: string;
  LCampos: TArray<string>;
  LLista: TList<TEntradaArchivado>;
  LEntrada: TEntradaArchivado;
  LUltima: TDictionary<string, Integer>;
  I, LNumero: Integer;
begin
  LRegistro := TPath.Combine(TArchivado.Carpeta(ARaiz), Registro);
  LLista := TList<TEntradaArchivado>.Create;
  LUltima := TDictionary<string, Integer>.Create;
  try
    if TFile.Exists(LRegistro) then
    begin
      LNumero := 0;
      for LLinea in TFile.ReadAllLines(LRegistro, TEncoding.UTF8) do
      begin
        Inc(LNumero);
        // accion|fecha|hash|origen|destino[|lote]
        LCampos := LLinea.Split(['|']);
        if Length(LCampos) < 5 then
          Continue;
        LEntrada.Linea := LNumero;
        LEntrada.Accion := LCampos[0];
        LEntrada.Fecha := LCampos[1];
        LEntrada.Hash := LCampos[2];
        LEntrada.Origen := LCampos[3];
        LEntrada.Destino := LCampos[4];
        if Length(LCampos) >= 6 then
          LEntrada.Lote := LCampos[5]
        else
          LEntrada.Lote := LCampos[1];
        LEntrada.Vigente := False;
        LEntrada.Presente := False;
        LLista.Add(LEntrada);
        LUltima.AddOrSetValue(LowerCase(LEntrada.Origen), Integer(LLista.Count) - 1);
      end;
      // Solo la última acción de cada origen cuenta; si fue «archivado», sigue archivado.
      for I := 0 to Integer(LLista.Count) - 1 do
      begin
        LEntrada := LLista[I];
        LEntrada.Vigente := (LEntrada.Accion = 'archivado') and (LUltima[LowerCase(LEntrada.Origen)] = I);
        LEntrada.Presente := LEntrada.Vigente and TRutaLarga.ExisteArchivo(LEntrada.Destino);
        LLista[I] := LEntrada;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LUltima.Free;
    LLista.Free;
  end;
end;

class function TPlanArchivado.UltimaOperacion(const ARaiz: string): TArray<TEntradaArchivado>;
var
  LHistorial: TArray<TEntradaArchivado>;
  LEntrada: TEntradaArchivado;
  LLista: TList<TEntradaArchivado>;
  LLote: string;
begin
  LHistorial := Historial(ARaiz);
  if Length(LHistorial) = 0 then
    Exit(nil);
  // La última línea manda: si es una restauración, la última operación ya está deshecha.
  if LHistorial[High(LHistorial)].Accion <> 'archivado' then
    Exit(nil);
  LLote := LHistorial[High(LHistorial)].Lote;
  LLista := TList<TEntradaArchivado>.Create;
  try
    for LEntrada in LHistorial do
      if (LEntrada.Accion = 'archivado') and (LEntrada.Lote = LLote) and LEntrada.Vigente and LEntrada.Presente then
        LLista.Add(LEntrada);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TPlanArchivado.PlanificarDeshacer(const ARaiz: string): TArray<TMovimientoArchivo>;
var
  LEntradas: TArray<TEntradaArchivado>;
  LOrigenes: TArray<string>;
  I: Integer;
begin
  LEntradas := UltimaOperacion(ARaiz);
  SetLength(LOrigenes, Length(LEntradas));
  for I := 0 to Integer(High(LEntradas)) do
    LOrigenes[I] := LEntradas[I].Origen;
  Result := PlanificarRestauracion(ARaiz, LOrigenes);
end;

class function TPlanArchivado.PlanificarRestauracion(const ARaiz: string;
  const ARutas: TArray<string>): TArray<TMovimientoArchivo>;
var
  LLista: TList<TMovimientoArchivo>;
  LPedidas: TDictionary<string, Boolean>;
  LRuta, LCompanero, LDestino, LExtension: string;
  LMovimiento: TMovimientoArchivo;
begin
  LLista := TList<TMovimientoArchivo>.Create;
  LPedidas := TDictionary<string, Boolean>.Create;
  try
    for LRuta in ARutas do
      LPedidas.AddOrSetValue(TRutas.Minusculas(LRuta), True);
    for LRuta in ARutas do
    begin
      LDestino := DestinoRegistrado(ARaiz, LRuta);
      if LDestino = '' then
        LLista.Add(Rechazo(LRuta, Tr('el registro no la tiene archivada')))
      else if not TRutaLarga.ExisteArchivo(LDestino) then
        LLista.Add(Rechazo(LRuta, TrF('ya no está en %s', [LDestino])))
      else if TRutaLarga.Existe(LRuta) then
        LLista.Add(Rechazo(LRuta, Tr('ya hay un archivo en la ruta original')))
      else
      begin
        LMovimiento.Desde := LDestino;
        LMovimiento.Hacia := LRuta;
        LMovimiento.Motivo := '';
        LLista.Add(LMovimiento);
        for LExtension in ExtensionesComplementarias(LRuta) do
        begin
          LCompanero := ChangeFileExt(LRuta, LExtension);
          LDestino := DestinoRegistrado(ARaiz, LCompanero);
          if (LDestino <> '') and TRutaLarga.ExisteArchivo(LDestino) and (not TRutaLarga.Existe(LCompanero)) and
            (not LPedidas.ContainsKey(TRutas.Minusculas(LCompanero))) then
          begin
            LMovimiento.Desde := LDestino;
            LMovimiento.Hacia := LCompanero;
            LLista.Add(LMovimiento);
          end;
        end;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LPedidas.Free;
    LLista.Free;
  end;
end;

class function TPlanArchivado.Aplicar(const ARaiz, AAccion: string;
  const AMovimientos: TArray<TMovimientoArchivo>): Integer;
var
  LMovimiento: TMovimientoArchivo;
  LRegistro, LHash, LOrigen, LDestino, LError, LLote: string;
begin
  Result := 0;
  LRegistro := TPath.Combine(TArchivado.Carpeta(ARaiz), Registro);
  // Todo lo de esta llamada es una operación: lleva el mismo lote, para poder deshacerla entera.
  LLote := FormatDateTime('yyyymmddhhnnsszzz', Now);
  for LMovimiento in AMovimientos do
  begin
    if LMovimiento.Motivo <> '' then
      Continue;
    LHash := THashSHA2.GetHashStringFromFile(TRutaLarga.Extendida(LMovimiento.Desde));
    // Mover no sobrescribe: si alguien creó el destino entre el plan y ahora, se para.
    if not TArchivado.Mover(LMovimiento.Desde, LMovimiento.Hacia, LError) then
      raise EInOutError.Create(TrF('No se pudo mover «%s»: %s', [LMovimiento.Desde, LError]));
    // En el registro, origen y destino son siempre los de archivar, también al restaurar.
    if AAccion = 'archivado' then
    begin
      LOrigen := LMovimiento.Desde;
      LDestino := LMovimiento.Hacia;
    end
    else
    begin
      LOrigen := LMovimiento.Hacia;
      LDestino := LMovimiento.Desde;
    end;
    TDirectory.CreateDirectory(TArchivado.Carpeta(ARaiz));
    TFile.AppendAllText(LRegistro, AAccion + '|' + FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now) + '|' + LHash + '|' +
      LOrigen + '|' + LDestino + '|' + LLote + sLineBreak, TEncoding.UTF8);
    Inc(Result);
  end;
end;

end.
