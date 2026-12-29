// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Atencion;

interface

uses
  MiGuguel.Nucleo.MisReglas,
  MiGuguel.Datos.Encargos,
  MiGuguel.Datos.MisReglas,
  MiGuguel.Busqueda.MisReglas,
  MiGuguel.Busqueda.Repos;

type
  /// <summary>Un repositorio y lo que en él puede necesitar a la persona.</summary>
  TRepoAtencion = record
    Repo: TRepositorio;
    SinRemoto: Boolean;
    /// <summary>Commits de cualquier rama local que no están en ningún remoto. Sin remoto no se cuentan: lo son todos.</summary>
    CommitsSinSubir: Integer;
    /// <summary>Archivos sin confirmar, nuevos incluidos. En Muestra, los primeros.</summary>
    TotalArchivos: Integer;
    Muestra: TArray<string>;
    /// <summary>Fecha del archivo sin confirmar más antiguo, o vacío si solo hay borrados.</summary>
    DesdeCuando: string;
    /// <summary>Los últimos encargos que tocaron esos archivos, el más reciente primero.</summary>
    Encargos: TArray<Integer>;
  end;

  /// <summary>Un encargo terminado que nadie ha dado por revisado, y por qué merece una mirada.</summary>
  TEncargoAtencion = record
    Encargo: TEncargo;
    /// <summary>La última compilación o prueba vista falló y no se ha visto otra igual que pase; vacío si no.</summary>
    Fallando: string;
    /// <summary>Es lo último de su sesión y la respuesta acaba preguntando.</summary>
    EsperaRespuesta: Boolean;
    /// <summary>Los nombres de las reglas de la persona que cumple.</summary>
    Reglas: TArray<string>;
  end;

  /// <summary>Una regla de la persona sobre el código y los archivos que la cumplen y han cambiado hace poco.</summary>
  TReglaIncumplida = record
    Regla: TReglaActiva;
    Total: Integer;
    /// <summary>Los primeros, el cambiado más tarde delante.</summary>
    Muestra: TArray<TArchivoDeRegla>;
  end;

  /// <summary>Un trabajo con código que cambió en un encargo después de las últimas pruebas que se vieron pasar.</summary>
  TTrabajoSinProbar = record
    Trabajo: string;
    UltimaPrueba: string;
    Total: Integer;
    Muestra: TArray<string>;
  end;

  /// <summary>Los encargos que empezaron hoy: los que salen por revisar, los revisados y todos.</summary>
  TResumenHoy = record
    Total: Integer;
    PorRevisar: Integer;
    Revisados: Integer;
  end;

  /// <summary>Cuántos repositorios piden algo.</summary>
  TResumenGit = record
    ConCambios: Integer;
    SinSubir: Integer;
  end;

  /// <summary>
  /// Lo que necesita la atención de una persona, de todos los repositorios a la vez (página /atencion). Solo lee: la base y git.
  /// </summary>
  TAtencion = class sealed
  public const
    /// <summary>Un encargo más antiguo ya no se enseña: una portada que siempre avisa deja de mirarse.</summary>
    Dias = 14;
    MaxMuestra = 5;
    /// <summary>Cuánto vale lo último que dijo git para ResumenGit: preguntar a todos los repositorios tarda segundos.</summary>
    MinutosResumenGit = 5;
  public
    /// <summary>Los que se pudieron leer. Ejecuta git en cada uno: puede tardar.</summary>
    class function Repositorios(out AConError: TArray<TRepositorio>): TArray<TRepoAtencion>; static;
    /// <summary>Los números de Repositorios, sin volver a preguntar a git si se hizo hace menos de MinutosResumenGit.</summary>
    class function ResumenGit: TResumenGit; static;
    /// <summary>Del que acabó más tarde al más antiguo.</summary>
    class function Encargos: TArray<TEncargoAtencion>; static;
    /// <summary>
    /// Las reglas de código con algún archivo cambiado en los últimos Dias y después de lo que la persona dio por visto. Lo que
    /// ya estaba así de antes solo sale en /mis-reglas.
    /// </summary>
    class function ReglasDeCodigo: TArray<TReglaIncumplida>; static;
    /// <summary>Los encargos terminados en los últimos Dias que cumplen esa regla, revisados o no.</summary>
    class function EncargosDeRegla(const ARegla: TReglaPersona): TArray<TEncargo>; static;
    /// <summary>Cuántos encargos hay de hoy, para explicar los que no salen en AEncargos (el resultado de Encargos).</summary>
    class function ResumenHoy(const AEncargos: TArray<TEncargoAtencion>): TResumenHoy; static;
    /// <summary>Solo los trabajos en los que se ha visto pasar alguna prueba: de los demás no se sabe.</summary>
    class function SinProbar: TArray<TTrabajoSinProbar>; static;
    /// <summary>True si el último párrafo del texto acaba en pregunta.</summary>
    class function AcabaPreguntando(const ATexto: string): Boolean; static;
    /// <summary>
    /// El resumen de la última compilación o prueba del encargo que falló sin que después se viera pasar otra, o vacío.
    /// </summary>
    class function QuedoFallando(const AEncargo: TEncargo): string; static;
    /// <summary>True si es código por su extensión: ni documentos ni datos.</summary>
    class function EsCodigo(const ARuta: string): Boolean; static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.StrUtils,
  System.SyncObjs,
  System.SysUtils,
  MiGuguel.Nucleo.Git,
  MiGuguel.Datos.Bitacora,
  MiGuguel.Datos.Conexion;

const
  FormatoFecha = 'yyyy-mm-dd hh:nn:ss';
  /// Documentos y datos no cuentan: cambiar un manual no deja las pruebas viejas.
  ExtensionesCodigo: array[0..23] of string = ('.pas', '.dpr', '.dpk', '.inc', '.dfm', '.fmx', '.pp', '.lpr', '.cs', '.js',
    '.ts', '.jsx', '.tsx', '.py', '.as', '.mxml', '.java', '.c', '.cpp', '.h', '.hpp', '.go', '.rs', '.sql');

var
  GCerrojoResumen: TCriticalSection;
  GResumen: TResumenGit;
  GResumenMomento: TDateTime;
  /// La base de la que salió: al cambiar de base cambian los repositorios.
  GResumenBase: string;

function HaceDias: string;
begin
  Result := FormatDateTime(FormatoFecha, IncDay(Now, -TAtencion.Dias));
end;

/// <summary>Cuándo se escribió el archivo, o vacío si no está (o es una carpeta).</summary>
function FechaDe(const ARuta: string): string;
var
  LFecha: TDateTime;
begin
  Result := '';
  if FileAge(ARuta, LFecha) then
    Result := FormatDateTime(FormatoFecha, LFecha);
end;

class function TAtencion.AcabaPreguntando(const ATexto: string): Boolean;
var
  LTexto: string;
begin
  // El formato y las comillas que puedan ir detrás de la interrogación.
  LTexto := ATexto.TrimRight([' ', #9, #13, #10, '*', '_', '`', '"', '»', ')', '”']);
  Result := LTexto.EndsWith('?');
end;

/// <summary>Los archivos sin confirmar del repositorio: ruta completa.</summary>
function ArchivosSinConfirmar(const ARaiz: string): TArray<string>;
var
  LResultado: TResultadoGit;
  LEntrada: string;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    // Sin cerrojos opcionales: no puede estorbar a un git del agente que corra a la vez.
    LResultado := TGit.Ejecutar(ARaiz, ['--no-optional-locks', 'status', '--porcelain=v1', '-z', '--untracked-files=all',
      '--no-renames']);
    if LResultado.Correcto then
      for LEntrada in LResultado.Salida.Split([#0]) do
        if (Length(LEntrada) > 3) and (LEntrada[3] = ' ') then
          LLista.Add(IncludeTrailingPathDelimiter(ARaiz) + Copy(LEntrada, 4, MaxInt).Replace('/', '\'));
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

procedure MirarArchivos(var ARepo: TRepoAtencion; ATocados: TDictionary<string, Integer>);
var
  LRutas: TArray<string>;
  LRuta, LFecha: string;
  LEncargo: Integer;
  LEncargos: TList<Integer>;
begin
  LRutas := ArchivosSinConfirmar(ARepo.Repo.Ruta);
  ARepo.TotalArchivos := Integer(Length(LRutas));
  ARepo.Muestra := Copy(LRutas, 0, TAtencion.MaxMuestra);
  LEncargos := TList<Integer>.Create;
  try
    for LRuta in LRutas do
    begin
      LFecha := FechaDe(LRuta);
      if (LFecha <> '') and ((ARepo.DesdeCuando = '') or (LFecha < ARepo.DesdeCuando)) then
        ARepo.DesdeCuando := LFecha;
      if ATocados.TryGetValue(LRuta.ToLower, LEncargo) and not LEncargos.Contains(LEncargo) then
        LEncargos.Add(LEncargo);
    end;
    LEncargos.Sort;
    LEncargos.Reverse;
    ARepo.Encargos := LEncargos.ToArray;
  finally
    LEncargos.Free;
  end;
end;

procedure MirarCommits(var ARepo: TRepoAtencion);
var
  LResultado: TResultadoGit;
begin
  LResultado := TGit.Ejecutar(ARepo.Repo.Ruta, ['remote']);
  ARepo.SinRemoto := LResultado.Correcto and (Trim(LResultado.Salida) = '');
  if ARepo.SinRemoto then
    Exit;
  LResultado := TGit.Ejecutar(ARepo.Repo.Ruta, ['rev-list', '--count', '--branches', '--not', '--remotes']);
  if LResultado.Correcto then
    ARepo.CommitsSinSubir := StrToIntDef(Trim(LResultado.Salida), 0);
end;

function Resumir(const ARepos: TArray<TRepoAtencion>): TResumenGit;
var
  LRepo: TRepoAtencion;
begin
  Result := Default(TResumenGit);
  for LRepo in ARepos do
  begin
    if LRepo.TotalArchivos > 0 then
      Inc(Result.ConCambios);
    if LRepo.CommitsSinSubir > 0 then
      Inc(Result.SinSubir);
  end;
end;

procedure GuardarResumen(const ARepos: TArray<TRepoAtencion>);
begin
  GCerrojoResumen.Enter;
  try
    GResumen := Resumir(ARepos);
    GResumenMomento := Now;
    GResumenBase := TFabricaConexiones.Conexion.Params.Database;
  finally
    GCerrojoResumen.Leave;
  end;
end;

class function TAtencion.Repositorios(out AConError: TArray<TRepositorio>): TArray<TRepoAtencion>;
var
  LRepo: TRepositorio;
  LUno: TRepoAtencion;
  LTocados: TDictionary<string, Integer>;
  LToque: TUltimoToque;
begin
  Result := [];
  AConError := [];
  LTocados := TDictionary<string, Integer>.Create;
  try
    for LToque in TEncargos.UltimosToques('') do
      LTocados.AddOrSetValue(LToque.Ruta.ToLower, LToque.EncargoId);
    for LRepo in TRepos.Lista do
    begin
      if LRepo.Error <> '' then
      begin
        AConError := AConError + [LRepo];
        Continue;
      end;
      LUno := Default(TRepoAtencion);
      LUno.Repo := LRepo;
      if LRepo.Cambios + LRepo.SinSeguimiento > 0 then
        MirarArchivos(LUno, LTocados);
      MirarCommits(LUno);
      Result := Result + [LUno];
    end;
  finally
    LTocados.Free;
  end;
  GuardarResumen(Result);
end;

class function TAtencion.ResumenGit: TResumenGit;
var
  LConError: TArray<TRepositorio>;
  LVigente: Boolean;
begin
  GCerrojoResumen.Enter;
  try
    LVigente := (GResumenBase = TFabricaConexiones.Conexion.Params.Database) and
      (MinutesBetween(Now, GResumenMomento) < MinutosResumenGit);
    Result := GResumen;
  finally
    GCerrojoResumen.Leave;
  end;
  if not LVigente then
    Result := Resumir(Repositorios(LConError));
end;

class function TAtencion.EsCodigo(const ARuta: string): Boolean;
begin
  Result := MatchText(ExtractFileExt(ARuta), ExtensionesCodigo);
end;

class function TAtencion.QuedoFallando(const AEncargo: TEncargo): string;
var
  LFiltro: TFiltroBitacora;
  LAcciones: TArray<TAccionAgente>;
  LAccion, LPosterior: TAccionAgente;
  LTipo: string;
begin
  Result := '';
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Sesion := AEncargo.Sesion;
  LFiltro.Origen := TBitacora.Observado;
  LFiltro.Desde := AEncargo.Inicio;
  LFiltro.Hasta := AEncargo.Fin;
  LAcciones := TBitacora.Listar(LFiltro);
  for LTipo in TArray<string>.Create('prueba', 'compilacion') do
    for LAccion in LAcciones do
    begin
      if (LAccion.Tipo <> LTipo) or not MatchStr(LAccion.Resultado, ['ok', 'fallo']) then
        Continue;
      // Van de la más reciente a la más antigua: la primera es la que dice cómo quedó.
      if (LAccion.Resultado = 'fallo') and not ((LAccion.Trabajo <> '') and TBitacora.UltimaObservada(LTipo,
        LAccion.Trabajo, LAccion.Fecha, FormatDateTime(FormatoFecha, Now), LPosterior) and (LPosterior.Resultado = 'ok')) then
        Exit(LAccion.Resumen);
      Break;
    end;
end;

class function TAtencion.Encargos: TArray<TEncargoAtencion>;
var
  LFiltro: TFiltroEncargos;
  LEncargo: TEncargo;
  LUno: TEncargoAtencion;
  LSesiones: TDictionary<string, Boolean>;
  LUltimo: Boolean;
  LReglas: TArray<TReglaActiva>;
  LRegla: TReglaActiva;
begin
  LReglas := TMisReglas.Activas(True);
  Result := nil;
  LFiltro := Default(TFiltroEncargos);
  LFiltro.Desde := HaceDias;
  LFiltro.Limite := TEncargos.MaxListado;
  LSesiones := TDictionary<string, Boolean>.Create;
  try
    for LEncargo in TEncargos.Listar(LFiltro) do
    begin
      LUltimo := LSesiones.TryAdd(LEncargo.Sesion, True);
      if (LEncargo.Fin = '') or (LEncargo.Revisado = LEncargo.Fin) then
        Continue;
      LUno := Default(TEncargoAtencion);
      LUno.Encargo := LEncargo;
      if LEncargo.TotalFallos > 0 then
        LUno.Fallando := QuedoFallando(LEncargo);
      LUno.EsperaRespuesta := LUltimo and (LEncargo.Estado = TEncargos.Cerrado) and AcabaPreguntando(LEncargo.Respuesta);
      for LRegla in LReglas do
        if TMisReglas.Cumple(LRegla.Regla, LEncargo, LUno.Fallando <> '') then
          LUno.Reglas := LUno.Reglas + [LRegla.Guardada.Nombre];
      if (LUno.Fallando <> '') or LUno.EsperaRespuesta or (LEncargo.TotalArchivos > 0) or (Length(LUno.Reglas) > 0) then
        Result := Result + [LUno];
    end;
  finally
    LSesiones.Free;
  end;
  TArray.Sort<TEncargoAtencion>(Result, TComparer<TEncargoAtencion>.Construct(
    function(const AUno, AOtro: TEncargoAtencion): Integer
    begin
      Result := CompareStr(AOtro.Encargo.Fin, AUno.Encargo.Fin);
      if Result = 0 then
        Result := AOtro.Encargo.Id - AUno.Encargo.Id;
    end));
end;

class function TAtencion.ReglasDeCodigo: TArray<TReglaIncumplida>;
var
  LRegla: TReglaActiva;
  LUna: TReglaIncumplida;
  LDesde: string;
begin
  Result := nil;
  for LRegla in TMisReglas.Activas(False) do
  begin
    LDesde := HaceDias;
    if LRegla.Guardada.Visto > LDesde then
      LDesde := LRegla.Guardada.Visto;
    LUna.Regla := LRegla;
    LUna.Muestra := TAlmacenMisReglas.Archivos(LRegla.Regla, LDesde, MaxMuestra, LUna.Total);
    if LUna.Total > 0 then
      Result := Result + [LUna];
  end;
end;

class function TAtencion.EncargosDeRegla(const ARegla: TReglaPersona): TArray<TEncargo>;
var
  LFiltro: TFiltroEncargos;
  LEncargo: TEncargo;
begin
  Result := nil;
  LFiltro := Default(TFiltroEncargos);
  LFiltro.Desde := HaceDias;
  LFiltro.Limite := TEncargos.MaxListado;
  for LEncargo in TEncargos.Listar(LFiltro) do
    if (LEncargo.Fin <> '') and TMisReglas.Cumple(ARegla, LEncargo, (LEncargo.TotalFallos > 0) and
      (QuedoFallando(LEncargo) <> '')) then
      Result := Result + [LEncargo];
end;

class function TAtencion.ResumenHoy(const AEncargos: TArray<TEncargoAtencion>): TResumenHoy;
var
  LFiltro: TFiltroEncargos;
  LEncargo: TEncargo;
  LUno: TEncargoAtencion;
begin
  Result := Default(TResumenHoy);
  LFiltro := Default(TFiltroEncargos);
  LFiltro.Desde := FormatDateTime(FormatoFecha, Date);
  LFiltro.Limite := TEncargos.MaxListado;
  for LEncargo in TEncargos.Listar(LFiltro) do
  begin
    Inc(Result.Total);
    if (LEncargo.Fin <> '') and (LEncargo.Revisado = LEncargo.Fin) then
      Inc(Result.Revisados);
  end;
  for LUno in AEncargos do
    if LUno.Encargo.Inicio >= LFiltro.Desde then
      Inc(Result.PorRevisar);
end;

/// <summary>Cuándo se vio pasar la última prueba de ese trabajo, o vacío.</summary>
function UltimaPruebaBuena(const ATrabajo: string): string;
var
  LFiltro: TFiltroBitacora;
  LAccion: TAccionAgente;
begin
  LFiltro := Default(TFiltroBitacora);
  LFiltro.Trabajo := ATrabajo;
  LFiltro.Tipo := 'prueba';
  LFiltro.Origen := TBitacora.Observado;
  for LAccion in TBitacora.Listar(LFiltro) do
    if LAccion.Resultado = 'ok' then
      Exit(LAccion.Fecha);
  Result := '';
end;

class function TAtencion.SinProbar: TArray<TTrabajoSinProbar>;
var
  LPorTrabajo: TObjectDictionary<string, TList<string>>;
  LToque: TUltimoToque;
  LRutas: TList<string>;
  LTrabajos: TArray<string>;
  LTrabajo, LRuta: string;
  LUno: TTrabajoSinProbar;
begin
  Result := [];
  LPorTrabajo := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  try
    for LToque in TEncargos.UltimosToques(HaceDias) do
      if EsCodigo(LToque.Ruta) then
      begin
        if not LPorTrabajo.TryGetValue(LToque.Trabajo, LRutas) then
        begin
          LRutas := TList<string>.Create;
          LPorTrabajo.Add(LToque.Trabajo, LRutas);
        end;
        LRutas.Add(LToque.Ruta);
      end;
    LTrabajos := LPorTrabajo.Keys.ToArray;
    TArray.Sort<string>(LTrabajos);
    for LTrabajo in LTrabajos do
    begin
      LUno := Default(TTrabajoSinProbar);
      LUno.Trabajo := LTrabajo;
      LUno.UltimaPrueba := UltimaPruebaBuena(LTrabajo);
      if LUno.UltimaPrueba = '' then
        Continue;
      // Manda la fecha del disco: el encargo pudo cambiar el archivo antes de sus propias pruebas.
      for LRuta in LPorTrabajo[LTrabajo] do
        if FechaDe(LRuta) > LUno.UltimaPrueba then
        begin
          Inc(LUno.Total);
          if LUno.Total <= MaxMuestra then
            LUno.Muestra := LUno.Muestra + [LRuta];
        end;
      if LUno.Total > 0 then
        Result := Result + [LUno];
    end;
  finally
    LPorTrabajo.Free;
  end;
end;

initialization
  GCerrojoResumen := TCriticalSection.Create;

finalization
  GCerrojoResumen.Free;

end.
