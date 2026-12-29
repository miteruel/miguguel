// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Repos;

interface

uses
  System.SysUtils,
  MiGuguel.Nucleo.Git;

type
  /// <summary>Estado de un repositorio git dentro de una carpeta indexada.</summary>
  TRepositorio = record
    CarpetaId: Integer;
    Ruta: string;
    Nombre: string;
    Trabajo: string;
    Rama: string;
    Upstream: string;
    Commit: string;
    Remoto: string;
    Adelantados: Integer;
    Retrasados: Integer;
    /// <summary>Archivos con cambios sin confirmar (modificados, borrados, renombrados o en conflicto).</summary>
    Cambios: Integer;
    SinSeguimiento: Integer;
    Stashes: Integer;
    /// <summary>Motivo si git no pudo leer el repositorio (vacío si todo fue bien).</summary>
    Error: string;
  end;

  TCommitRepo = record
    Hash: string;
    Autor: string;
    Fecha: string;
    Asunto: string;
  end;

  TArchivoCambiado = record
    Ruta: string;
    Commits: Integer;
  end;

  /// <summary>Carpeta indexada en la que se puede crear un repositorio.</summary>
  TCarpetaSinRepo = record
    CarpetaId: Integer;
    Ruta: string;
    Nombre: string;
    Trabajo: string;
  end;

  /// <summary>Resultado de una acción sobre un repositorio (crear o actualizar).</summary>
  TAccionRepo = record
    Correcto: Boolean;
    Mensaje: string;
    Salida: string;
  end;

  /// <summary>
  /// Repositorios git de las carpetas indexadas: estado, historial, archivos más cambiados, y dos acciones con
  /// confirmación previa en la web: crear el repositorio (git init) y actualizarlo (git pull --ff-only).
  /// Solo se trabaja con carpetas de la base: el id llega del cliente, la ruta nunca.
  /// </summary>
  TRepos = class sealed
  public
    /// <summary>Repositorios que hay dentro de las carpetas indexadas (cualquier profundidad), con su estado.</summary>
    class function Lista: TArray<TRepositorio>; static;
    /// <summary>La próxima Lista vuelve a preguntar a git aunque la guardada sea reciente.</summary>
    class procedure OlvidarLista; static;
    /// <summary>Carpetas de primer nivel (raíz del trabajo y sus subcarpetas directas) sin repositorio.</summary>
    class function Candidatas: TArray<TCarpetaSinRepo>; static;
    /// <summary>Estado completo de un repositorio: estado, remoto y número de stashes.</summary>
    class function Estado(AId: Integer): TRepositorio; static;
    /// <summary>Últimos commits del repositorio, del más reciente al más antiguo.</summary>
    class function Historial(AId, ALimite: Integer): TArray<TCommitRepo>; static;
    /// <summary>Archivos que más veces aparecen en los últimos commits.</summary>
    class function ArchivosMasCambiados(AId, ALimite: Integer): TArray<TArchivoCambiado>; static;
    /// <summary>True si git pull --ff-only puede avanzar sin riesgo. Si no, AMotivo dice por qué.</summary>
    class function PuedeActualizar(const AInfo: TRepositorio; out AMotivo: string): Boolean; static;
    /// <summary>git init en la carpeta. No hace commits ni cambia ningún archivo.</summary>
    class function Inicializar(AId: Integer): TAccionRepo; static;
    /// <summary>git pull --ff-only, solo si PuedeActualizar. Nunca fusiona, rebasa ni descarta cambios.</summary>
    class function Actualizar(AId: Integer): TAccionRepo; static;
    /// <summary>True si la carpeta tiene un .git (carpeta o fichero, como en submódulos y worktrees).</summary>
    class function EsRepositorio(const ARuta: string): Boolean; static;
    /// <summary>Lee la salida de git status --porcelain=v2 --branch en AInfo.</summary>
    class procedure ParsearEstado(const ASalida: string; var AInfo: TRepositorio); static;
    /// <summary>Quita usuario y contraseña de una URL remota (https://usuario:clave@host/...).</summary>
    class function SinCredenciales(const AUrl: string): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.IOUtils,
  System.Classes,
  System.Diagnostics,
  System.SyncObjs,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  SeparadorCampos = #31;
  /// <summary>Cuánto dura la lista de repositorios antes de volver a preguntar a git.</summary>
  DuracionCacheMs = 5000;

var
  GCacheCerrojo: TCriticalSection;
  GCacheLista: TArray<TRepositorio>;
  GCacheMomento: Int64;
  GCacheValida: Boolean;

/// <summary>True si la lista guardada sigue vigente; entonces la devuelve en ALista.</summary>
function CacheVigente(out ALista: TArray<TRepositorio>): Boolean;
begin
  GCacheCerrojo.Enter;
  try
    Result := GCacheValida and
      ((TStopwatch.GetTimeStamp - GCacheMomento) * 1000 div TStopwatch.Frequency < DuracionCacheMs);
    if Result then
      ALista := GCacheLista;
  finally
    GCacheCerrojo.Leave;
  end;
end;

procedure GuardarCache(const ALista: TArray<TRepositorio>);
begin
  GCacheCerrojo.Enter;
  try
    GCacheLista := ALista;
    GCacheMomento := TStopwatch.GetTimeStamp;
    GCacheValida := True;
  finally
    GCacheCerrojo.Leave;
  end;
end;

/// <summary>Tras crear o actualizar un repositorio, la siguiente lista se vuelve a calcular.</summary>
procedure InvalidarCache;
begin
  GCacheCerrojo.Enter;
  try
    GCacheValida := False;
  finally
    GCacheCerrojo.Leave;
  end;
end;

/// <summary>Ruta y trabajo de una carpeta de la base. False si no existe.</summary>
function RutaDeCarpeta(AId: Integer; out ARuta, ATrabajo: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT c.ruta, t.nombre FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id WHERE c.id = ?',
        [AId]);
      if not LConsulta.Eof then
      begin
        ARuta := LConsulta.Fields[0].AsString;
        ATrabajo := LConsulta.Fields[1].AsString;
        Result := True;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

function ToInt(const ATexto: string): Integer;
begin
  Result := StrToIntDef(Trim(ATexto), 0);
end;

{ TRepos }

class function TRepos.EsRepositorio(const ARuta: string): Boolean;
var
  LGit: string;
begin
  LGit := TPath.Combine(ARuta, '.git');
  Result := TDirectory.Exists(LGit) or TFile.Exists(LGit);
end;

class procedure TRepos.ParsearEstado(const ASalida: string; var AInfo: TRepositorio);
var
  LLineas: TArray<string>;
  LLinea, LPartes: string;
  LAb: TArray<string>;
begin
  AInfo.Cambios := 0;
  AInfo.SinSeguimiento := 0;
  LLineas := ASalida.Split([#10]);
  for LLinea in LLineas do
  begin
    LPartes := LLinea.TrimRight([#13]);
    if LPartes.StartsWith('# branch.oid ') then
    begin
      AInfo.Commit := Copy(LPartes.Substring(13), 1, 7);
      if AInfo.Commit = '(initial)' then
        AInfo.Commit := '';
    end
    else if LPartes.StartsWith('# branch.head ') then
      AInfo.Rama := LPartes.Substring(14)
    else if LPartes.StartsWith('# branch.upstream ') then
      AInfo.Upstream := LPartes.Substring(18)
    else if LPartes.StartsWith('# branch.ab ') then
    begin
      // Formato: "+adelantados -retrasados".
      LAb := LPartes.Substring(12).Split([' ']);
      if Length(LAb) = 2 then
      begin
        AInfo.Adelantados := ToInt(LAb[0].TrimLeft(['+']));
        AInfo.Retrasados := ToInt(LAb[1].TrimLeft(['-']));
      end;
    end
    else if (LPartes.StartsWith('1 ') or LPartes.StartsWith('2 ') or LPartes.StartsWith('u ')) then
      Inc(AInfo.Cambios)
    else if LPartes.StartsWith('? ') then
      Inc(AInfo.SinSeguimiento);
  end;
end;

class function TRepos.SinCredenciales(const AUrl: string): string;
var
  LInicio, LArroba, LBarra: Integer;
  LResto: string;
begin
  Result := AUrl;
  LInicio := Pos('://', AUrl);
  if LInicio = 0 then
    Exit;
  LResto := Copy(AUrl, LInicio + 3, MaxInt);
  LArroba := Pos('@', LResto);
  LBarra := Pos('/', LResto);
  // Solo hay credenciales si la @ viene antes de la primera barra del host.
  if (LArroba > 0) and ((LBarra = 0) or (LArroba < LBarra)) then
    Result := Copy(AUrl, 1, LInicio + 2) + Copy(LResto, LArroba + 1, MaxInt);
end;

class function TRepos.Estado(AId: Integer): TRepositorio;
var
  LRuta, LTrabajo: string;
  LResultado: TResultadoGit;
begin
  Result := Default(TRepositorio);
  Result.CarpetaId := AId;
  if not RutaDeCarpeta(AId, LRuta, LTrabajo) then
  begin
    Result.Error := Tr('La carpeta ya no está en el índice.');
    Exit;
  end;
  Result.Ruta := LRuta;
  Result.Nombre := ExtractFileName(LRuta);
  Result.Trabajo := LTrabajo;
  if not EsRepositorio(LRuta) then
  begin
    Result.Error := Tr('No es un repositorio git.');
    Exit;
  end;

  LResultado := TGit.Ejecutar(LRuta, ['status', '--porcelain=v2', '--branch']);
  if not LResultado.Correcto then
  begin
    Result.Error := Trim(LResultado.Salida);
    Exit;
  end;
  ParsearEstado(LResultado.Salida, Result);

  LResultado := TGit.Ejecutar(LRuta, ['remote', 'get-url', 'origin']);
  if LResultado.Correcto then
    Result.Remoto := SinCredenciales(Trim(LResultado.Salida));

  LResultado := TGit.Ejecutar(LRuta, ['stash', 'list']);
  if LResultado.Correcto and (Trim(LResultado.Salida) <> '') then
    Result.Stashes := Integer(Length(Trim(LResultado.Salida).Split([#10])));
end;

class procedure TRepos.OlvidarLista;
begin
  InvalidarCache;
end;

class function TRepos.Lista: TArray<TRepositorio>;
var
  LConsulta: TFDQuery;
  LCarpetas: TList<TCarpetaSinRepo>;
  LCarpeta: TCarpetaSinRepo;
  LRepos: TList<TRepositorio>;
  LInfo: TRepositorio;
  LResultado: TResultadoGit;
begin
  // Varias recargas seguidas de la página no vuelven a ejecutar git en cada repositorio.
  if CacheVigente(Result) then
    Exit;
  LCarpetas := TList<TCarpetaSinRepo>.Create;
  LRepos := TList<TRepositorio>.Create;
  try
    // Primero se leen las carpetas de la base; el trabajo con git y el disco va fuera del lock.
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT c.id, c.ruta, c.nombre, t.nombre FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id ' +
          'ORDER BY c.ruta');
        while not LConsulta.Eof do
        begin
          LCarpeta.CarpetaId := LConsulta.Fields[0].AsInteger;
          LCarpeta.Ruta := LConsulta.Fields[1].AsString;
          LCarpeta.Nombre := LConsulta.Fields[2].AsString;
          LCarpeta.Trabajo := LConsulta.Fields[3].AsString;
          LCarpetas.Add(LCarpeta);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LCarpeta in LCarpetas do
    begin
      if not EsRepositorio(LCarpeta.Ruta) then
        Continue;
      LInfo := Default(TRepositorio);
      LInfo.CarpetaId := LCarpeta.CarpetaId;
      LInfo.Ruta := LCarpeta.Ruta;
      LInfo.Nombre := LCarpeta.Nombre;
      LInfo.Trabajo := LCarpeta.Trabajo;
      LResultado := TGit.Ejecutar(LCarpeta.Ruta, ['status', '--porcelain=v2', '--branch']);
      if LResultado.Correcto then
        ParsearEstado(LResultado.Salida, LInfo)
      else
        LInfo.Error := Trim(LResultado.Salida);
      LRepos.Add(LInfo);
    end;
    Result := LRepos.ToArray;
    GuardarCache(Result);
  finally
    LRepos.Free;
    LCarpetas.Free;
  end;
end;

class function TRepos.Candidatas: TArray<TCarpetaSinRepo>;
var
  LConsulta: TFDQuery;
  LLista, LFiltradas: TList<TCarpetaSinRepo>;
  LCandidata: TCarpetaSinRepo;
begin
  LLista := TList<TCarpetaSinRepo>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT c.id, c.ruta, c.nombre, t.nombre FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id ' +
          'WHERE c.carpeta_padre_id IS NULL OR c.carpeta_padre_id IN ' +
          '(SELECT id FROM carpetas WHERE carpeta_padre_id IS NULL) ORDER BY c.ruta');
        while not LConsulta.Eof do
        begin
          LCandidata.CarpetaId := LConsulta.Fields[0].AsInteger;
          LCandidata.Ruta := LConsulta.Fields[1].AsString;
          LCandidata.Nombre := LConsulta.Fields[2].AsString;
          LCandidata.Trabajo := LConsulta.Fields[3].AsString;
          LLista.Add(LCandidata);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    // Solo las que existen en el disco y todavía no tienen repositorio.
    LFiltradas := TList<TCarpetaSinRepo>.Create;
    try
      for LCandidata in LLista do
        if TDirectory.Exists(LCandidata.Ruta) and not EsRepositorio(LCandidata.Ruta) then
          LFiltradas.Add(LCandidata);
      Result := LFiltradas.ToArray;
    finally
      LFiltradas.Free;
    end;
  finally
    LLista.Free;
  end;
end;

class function TRepos.Historial(AId, ALimite: Integer): TArray<TCommitRepo>;
var
  LRuta, LTrabajo: string;
  LResultado: TResultadoGit;
  LLineas, LCampos: TArray<string>;
  LLinea: string;
  LLista: TList<TCommitRepo>;
  LCommit: TCommitRepo;
begin
  Result := nil;
  if not RutaDeCarpeta(AId, LRuta, LTrabajo) then
    Exit;
  // %x1f separa los campos (unit separator): el asunto puede llevar comas o barras.
  LResultado := TGit.Ejecutar(LRuta, ['log', '-n', IntToStr(ALimite), '--date=short',
    '--pretty=format:%h%x1f%an%x1f%ad%x1f%s']);
  if not LResultado.Correcto then
    Exit;
  LLista := TList<TCommitRepo>.Create;
  try
    LLineas := LResultado.Salida.Split([#10]);
    for LLinea in LLineas do
    begin
      LCampos := LLinea.TrimRight([#13]).Split([SeparadorCampos]);
      if Length(LCampos) = 4 then
      begin
        LCommit.Hash := LCampos[0];
        LCommit.Autor := LCampos[1];
        LCommit.Fecha := LCampos[2];
        LCommit.Asunto := LCampos[3];
        LLista.Add(LCommit);
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TRepos.ArchivosMasCambiados(AId, ALimite: Integer): TArray<TArchivoCambiado>;
var
  LRuta, LTrabajo: string;
  LResultado: TResultadoGit;
  LConteo: TDictionary<string, Integer>;
  LLista: TList<TArchivoCambiado>;
  LPar: TPair<string, Integer>;
  LArchivo: TArchivoCambiado;
  LLinea: string;
begin
  Result := nil;
  if not RutaDeCarpeta(AId, LRuta, LTrabajo) then
    Exit;
  LResultado := TGit.Ejecutar(LRuta, ['log', '-n', '300', '--name-only', '--pretty=format:']);
  if not LResultado.Correcto then
    Exit;
  LConteo := TDictionary<string, Integer>.Create;
  LLista := TList<TArchivoCambiado>.Create;
  try
    for LLinea in LResultado.Salida.Split([#10]) do
      if Trim(LLinea) <> '' then
      begin
        if LConteo.ContainsKey(Trim(LLinea)) then
          LConteo[Trim(LLinea)] := LConteo[Trim(LLinea)] + 1
        else
          LConteo.Add(Trim(LLinea), 1);
      end;
    for LPar in LConteo do
    begin
      LArchivo.Ruta := LPar.Key;
      LArchivo.Commits := LPar.Value;
      LLista.Add(LArchivo);
    end;
    LLista.Sort(TComparer<TArchivoCambiado>.Construct(
      function(const A, B: TArchivoCambiado): Integer
      begin
        if A.Commits <> B.Commits then
          Result := B.Commits - A.Commits
        else
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    if LLista.Count > ALimite then
      LLista.Count := ALimite;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LConteo.Free;
  end;
end;

class function TRepos.PuedeActualizar(const AInfo: TRepositorio; out AMotivo: string): Boolean;
begin
  Result := False;
  AMotivo := '';
  if AInfo.Error <> '' then
    AMotivo := AInfo.Error
  else if (AInfo.Rama = '') or (AInfo.Rama = '(detached)') then
    AMotivo := Tr('No está en una rama: HEAD está separado.')
  else if AInfo.Upstream = '' then
    AMotivo := Tr('La rama no tiene rama remota configurada (upstream).')
  else if AInfo.Cambios > 0 then
    AMotivo := Tr('Hay cambios sin confirmar: confírmalos o guárdalos antes de actualizar.')
  else if AInfo.Adelantados > 0 then
    AMotivo := Tr('Tiene commits locales que no están en el remoto: avanzar exigiría fusionar.')
  else if AInfo.Retrasados = 0 then
    AMotivo := Tr('Ya está al día con el remoto.')
  else
    Result := True;
end;

class function TRepos.Inicializar(AId: Integer): TAccionRepo;
var
  LRuta, LTrabajo: string;
  LResultado: TResultadoGit;
begin
  Result.Correcto := False;
  Result.Salida := '';
  if not RutaDeCarpeta(AId, LRuta, LTrabajo) then
  begin
    Result.Mensaje := Tr('La carpeta ya no está en el índice.');
    Exit;
  end;
  if not TDirectory.Exists(LRuta) then
  begin
    Result.Mensaje := Tr('La carpeta no existe en el disco.');
    Exit;
  end;
  if EsRepositorio(LRuta) then
  begin
    Result.Mensaje := Tr('Ya es un repositorio git.');
    Exit;
  end;

  LResultado := TGit.Ejecutar(LRuta, ['init', '-q']);
  InvalidarCache;
  Result.Salida := LResultado.Salida;
  Result.Correcto := LResultado.Correcto;
  if Result.Correcto then
    Result.Mensaje := Tr('Repositorio creado. No se ha hecho ningún commit.')
  else
    Result.Mensaje := Tr('git init ha fallado.');
end;

class function TRepos.Actualizar(AId: Integer): TAccionRepo;
var
  LInfo: TRepositorio;
  LMotivo: string;
  LResultado: TResultadoGit;
begin
  Result.Correcto := False;
  Result.Salida := '';
  LInfo := Estado(AId);
  if not PuedeActualizar(LInfo, LMotivo) then
  begin
    Result.Mensaje := LMotivo;
    Exit;
  end;

  LResultado := TGit.Ejecutar(LInfo.Ruta, ['pull', '--ff-only']);
  InvalidarCache;
  Result.Salida := LResultado.Salida;
  Result.Correcto := LResultado.Correcto;
  if Result.Correcto then
    Result.Mensaje := Tr('Repositorio actualizado.')
  else
    Result.Mensaje := Tr('git pull --ff-only no ha podido avanzar. Revisa la salida.');
end;

initialization
  GCacheCerrojo := TCriticalSection.Create;

finalization
  GCacheCerrojo.Free;

end.
