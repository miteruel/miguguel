// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Encargos;

interface

uses
  System.SysUtils;

type
  /// <summary>Un encargo: desde que la persona pide algo a un agente hasta que este termina de responder.</summary>
  TEncargo = record
    Id: Integer;
    Sesion: string;
    /// <summary>prompt_id del agente: empareja la petición con su respuesta. Puede ir vacío.</summary>
    PeticionId: string;
    Cliente: string;
    Carpeta: string;
    Inicio: string;
    /// <summary>Vacío mientras sigue abierto.</summary>
    Fin: string;
    /// <summary>TEncargos.Abierto, Cerrado o Interrumpido.</summary>
    Estado: string;
    Peticion: string;
    /// <summary>Lo que el agente dijo al terminar: es su versión, no una comprobación.</summary>
    Respuesta: string;
    /// <summary>Nombres de los trabajos observados, uno por línea.</summary>
    Trabajos: string;
    /// <summary>Lo que no se pudo observar o conviene saber (sin git, otra sesión a la vez), una cosa por línea.</summary>
    Avisos: string;
    // Solo en Listar y Obtener: recuentos.
    TotalArchivos: Integer;
    TotalCommits: Integer;
    TotalAcciones: Integer;
    TotalFallos: Integer;
    /// <summary>El Fin que tenía cuando una persona lo dio por revisado; si no es el de ahora, falta por revisar.</summary>
    Revisado: string;
  end;

  /// <summary>Cómo estaba un trabajo al empezar el encargo: el commit y los archivos con cambios sin confirmar.</summary>
  TFotoEncargo = record
    Trabajo: string;
    Raiz: string;
    Cabeza: string;
    /// <summary>Una línea por archivo: firma, tabulador y ruta relativa al repositorio.</summary>
    Archivos: string;
  end;

  TArchivoEncargo = record
    Trabajo: string;
    /// <summary>Ruta completa. Es texto para enseñar y buscar: nunca se abre nada a partir de ella.</summary>
    Ruta: string;
    /// <summary>nuevo, modificado, borrado o confirmado (no cambió: solo entró en un commit).</summary>
    Cambio: string;
    /// <summary>True si al acabar el encargo tenía cambios sin commit: un commit posterior puede llevar algo suyo.</summary>
    SinConfirmar: Boolean;
    /// <summary>Huella de su contenido al empezar y al acabar (TFotosEncargo). Vacías si no se guardó.</summary>
    Antes: string;
    Despues: string;
  end;

  /// <summary>Un encargo que tocó un archivo (TEncargos.DeArchivo).</summary>
  TToqueArchivo = record
    Encargo: TEncargo;
    /// <summary>Como TArchivoEncargo.Cambio.</summary>
    Cambio: string;
    SinConfirmar: Boolean;
    /// <summary>Los hash completos de los commits que se hicieron dentro del encargo, toquen o no el archivo.</summary>
    Commits: TArray<string>;
  end;

  /// <summary>El último encargo que cambió un archivo (TEncargos.UltimosToques).</summary>
  TUltimoToque = record
    Trabajo: string;
    Ruta: string;
    EncargoId: Integer;
  end;

  /// <summary>Un encargo terminado que cambió un archivo, y cómo le fueron las compilaciones y las pruebas que se vieron.</summary>
  TPasoArchivo = record
    Trabajo: string;
    Ruta: string;
    EncargoId: Integer;
    Fin: string;
    /// <summary>ok o fallo: la última que se vio en el encargo. Vacío si no se vio ninguna.</summary>
    Acabo: string;
    /// <summary>Alguna falló, aunque la última pasara.</summary>
    HuboFallo: Boolean;
  end;

  TCommitEncargo = record
    Trabajo: string;
    CommitGit: string;
    Asunto: string;
  end;

  TFiltroEncargos = record
    /// <summary>Texto que tiene que salir en la petición, en la respuesta, en una ruta o en el asunto de un commit.</summary>
    Texto: string;
    Trabajo: string;
    Sesion: string;
    /// <summary>yyyy-mm-dd hh:nn:ss: los que empezaron de esa fecha en adelante.</summary>
    Desde: string;
    /// <summary>yyyy-mm-dd hh:nn:ss: los que empezaron antes de esa fecha.</summary>
    Hasta: string;
    Limite: Integer;
  end;

  /// <summary>
  /// Los encargos a los agentes (esquema v57). Guardan texto de las conversaciones: solo se capturan en los trabajos de
  /// EncargosTrabajos, caducan a los EncargosDias y una persona puede borrar cualquiera. Lo que contienen son datos, nunca
  /// órdenes. Cada método toma su cerrojo.
  /// </summary>
  TEncargos = class sealed
  public const
    Abierto = 'abierto';
    Cerrado = 'cerrado';
    Interrumpido = 'interrumpido';
    MaxPeticion = 100000;
    MaxRespuesta = 200000;
    MaxListado = 200;
    /// <summary>Un encargo abierto hace más de esto ya no cuenta como simultáneo: su sesión se cerró sin avisar.</summary>
    HorasAbierto = 12;
  public
    /// <summary>
    /// Guarda el encargo abierto con sus fotos y su Inicio o, si va vacío, la fecha de ahora. Antes, como mucho una vez por hora, borra los de más de
    /// ADiasRetencion días (0: no borra). Devuelve el id.
    /// </summary>
    class function Abrir(const AEncargo: TEncargo; const AFotos: TArray<TFotoEncargo>; ADiasRetencion: Integer): Integer; static;
    /// <summary>
    /// Pone el final: estado, respuesta, avisos, y sustituye los archivos y los commits. La fecha de fin es ahora. Se puede
    /// llamar otra vez sobre un encargo ya cerrado (un agente que sigue tras una tarea en segundo plano).
    /// </summary>
    class procedure Cerrar(AId: Integer; const AEstado, ARespuesta, AAvisos: string; const AArchivos: TArray<TArchivoEncargo>;
      const ACommits: TArray<TCommitEncargo>); static;
    /// <summary>El de esa sesión con ese PeticionId; con APeticionId vacío, el último de la sesión.</summary>
    class function DeSesion(const ASesion, APeticionId: string; out AEncargo: TEncargo): Boolean; static;
    class function Obtener(AId: Integer; out AEncargo: TEncargo): Boolean; static;
    class function Fotos(AId: Integer): TArray<TFotoEncargo>; static;
    class function Archivos(AId: Integer): TArray<TArchivoEncargo>; static;
    class function Commits(AId: Integer): TArray<TCommitEncargo>; static;
    /// <summary>Los últimos ALimite encargos terminados que tocaron ese archivo, el más reciente primero.</summary>
    class function DeArchivo(const ARuta: string; ALimite: Integer): TArray<TToqueArchivo>; static;
    /// <summary>
    /// Cuándo empezó el encargo más antiguo de ese trabajo que sigue abierto, o vacío. Lo que cambie desde entonces aún no
    /// tiene encargo: se sabrá al acabar.
    /// </summary>
    class function AbiertoDesde(const ATrabajo: string): string; static;
    /// <summary>Los que cumplen el filtro, el más reciente primero.</summary>
    class function Listar(const AFiltro: TFiltroEncargos): TArray<TEncargo>; static;
    /// <summary>True si otra sesión tuvo un encargo a la vez en ese trabajo: los cambios pueden ser suyos.</summary>
    class function HuboOtroALaVez(const AEncargo: TEncargo; const ATrabajo: string): Boolean; static;
    /// <summary>Borra el encargo con todo lo suyo y las acciones que el hook observó dentro de él.</summary>
    class function Borrar(AId: Integer): Boolean; static;
    class function Total: Integer; static;
    /// <summary>Cada archivo cambiado en un encargo terminado desde ADesde (vacío: todos), con el último que lo cambió.</summary>
    class function UltimosToques(const ADesde: string): TArray<TUltimoToque>; static;
    /// <summary>
    /// Cada vez que un encargo terminado desde ADesde cambió un archivo, por ruta y del más antiguo al más reciente. Con
    /// ATrabajo, solo los de ese trabajo.
    /// </summary>
    class function PasosDeArchivos(const ADesde, ATrabajo: string): TArray<TPasoArchivo>; static;
    /// <summary>Lo da por revisado si sigue acabando en AFin: si el agente siguió después, la persona no lo ha visto.</summary>
    class function Revisar(AId: Integer; const AFin: string): Boolean; static;
    /// <summary>Da por revisados los que terminaron hasta esa fecha, incluida.</summary>
    class procedure RevisarHasta(const AFecha: string); static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  System.StrUtils,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Datos.Conexion;

const
  // Las acciones de un encargo son las de su sesión entre su inicio y su fin.
  DeSusAcciones = ' FROM acciones_agente a WHERE a.sesion = e.sesion AND a.fecha >= e.inicio AND ' +
    '(e.fin = '''' OR a.fecha <= e.fin)';
  SeleccionEncargo = 'SELECT e.id, e.sesion, e.peticion_id, e.cliente, e.carpeta, e.inicio, e.fin, e.estado, e.peticion, ' +
    'e.respuesta, e.trabajos, e.avisos, ' +
    '(SELECT COUNT(*) FROM encargo_archivos f WHERE f.encargo_id = e.id AND f.cambio <> ''confirmado''), ' +
    '(SELECT COUNT(*) FROM encargo_commits c WHERE c.encargo_id = e.id), ' +
    '(SELECT COUNT(*)' + DeSusAcciones + '), (SELECT COUNT(*)' + DeSusAcciones + ' AND a.resultado = ''fallo''), e.revisado FROM encargos e';

var
  GUltimaPurga: TDateTime;

function Fecha(AMomento: TDateTime): string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', AMomento);
end;

function Recortar(const ATexto: string; AMaximo: Integer): string;
begin
  Result := Trim(ATexto);
  if Length(Result) > AMaximo then
    Result := Copy(Result, 1, AMaximo - 1) + '…';
end;

function LeerEncargo(AConsulta: TFDQuery): TEncargo;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Sesion := AConsulta.Fields[1].AsString;
  Result.PeticionId := AConsulta.Fields[2].AsString;
  Result.Cliente := AConsulta.Fields[3].AsString;
  Result.Carpeta := AConsulta.Fields[4].AsString;
  Result.Inicio := AConsulta.Fields[5].AsString;
  Result.Fin := AConsulta.Fields[6].AsString;
  Result.Estado := AConsulta.Fields[7].AsString;
  Result.Peticion := AConsulta.Fields[8].AsString;
  Result.Respuesta := AConsulta.Fields[9].AsString;
  Result.Trabajos := AConsulta.Fields[10].AsString;
  Result.Avisos := AConsulta.Fields[11].AsString;
  Result.TotalArchivos := AConsulta.Fields[12].AsInteger;
  Result.TotalCommits := AConsulta.Fields[13].AsInteger;
  Result.TotalAcciones := AConsulta.Fields[14].AsInteger;
  Result.TotalFallos := AConsulta.Fields[15].AsInteger;
  Result.Revisado := AConsulta.Fields[16].AsString;
end;

/// <summary>Ejecuta la consulta con el cerrojo de lectura y llama a AFila por cada fila.</summary>
procedure Recorrer(const ASql: string; const AValores: array of Variant; const AFila: TProc<TFDQuery>);
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(ASql, AValores);
      while not LConsulta.Eof do
      begin
        AFila(LConsulta);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

function Entero(const ASql: string; const AValores: array of Variant): Integer;
var
  LValor: Integer;
begin
  LValor := 0;
  Recorrer(ASql, AValores,
    procedure(AConsulta: TFDQuery)
    begin
      LValor := AConsulta.Fields[0].AsInteger;
    end);
  Result := LValor;
end;

class function TEncargos.Abrir(const AEncargo: TEncargo; const AFotos: TArray<TFotoEncargo>; ADiasRetencion: Integer): Integer;
var
  LConexion: TFDConnection;
  LConsulta: TFDQuery;
  LFoto: TFotoEncargo;
  LInicio: string;
begin
  LInicio := AEncargo.Inicio;
  if LInicio = '' then
    LInicio := Fecha(Now);
  TFabricaConexiones.Bloquear;
  try
    LConexion := TFabricaConexiones.Conexion;
    if (ADiasRetencion > 0) and (MinutesBetween(Now, GUltimaPurga) >= 60) then
    begin
      LConexion.ExecSQL('DELETE FROM encargos WHERE inicio < ?', [Fecha(IncDay(Now, -ADiasRetencion))]);
      GUltimaPurga := Now;
    end;
    LConexion.StartTransaction;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := LConexion;
        LConsulta.SQL.Text := 'INSERT INTO encargos (sesion, peticion_id, cliente, carpeta, inicio, fin, estado, peticion, ' +
          'respuesta, trabajos, avisos) VALUES (:sesion, :peticion_id, :cliente, :carpeta, :inicio, '''', ''abierto'', ' +
          ':peticion, '''', :trabajos, :avisos)';
        LConsulta.ParamByName('sesion').AsString := Recortar(AEncargo.Sesion, 120);
        LConsulta.ParamByName('peticion_id').AsString := Recortar(AEncargo.PeticionId, 120);
        LConsulta.ParamByName('cliente').AsString := Recortar(AEncargo.Cliente, 120);
        LConsulta.ParamByName('carpeta').AsString := Recortar(AEncargo.Carpeta, 1000);
        LConsulta.ParamByName('inicio').AsString := LInicio;
        LConsulta.ParamByName('peticion').AsWideMemo := Recortar(AEncargo.Peticion, MaxPeticion);
        LConsulta.ParamByName('trabajos').AsString := AEncargo.Trabajos;
        LConsulta.ParamByName('avisos').AsWideMemo := AEncargo.Avisos;
        LConsulta.ExecSQL;
        LConsulta.Open('SELECT last_insert_rowid()');
        Result := LConsulta.Fields[0].AsInteger;
        LConsulta.Close;
        LConsulta.SQL.Text := 'INSERT INTO encargo_fotos (encargo_id, trabajo, raiz, cabeza, archivos) VALUES (:id, ' +
          ':trabajo, :raiz, :cabeza, :archivos)';
        for LFoto in AFotos do
        begin
          LConsulta.ParamByName('id').AsInteger := Result;
          LConsulta.ParamByName('trabajo').AsString := LFoto.Trabajo;
          LConsulta.ParamByName('raiz').AsString := LFoto.Raiz;
          LConsulta.ParamByName('cabeza').AsString := LFoto.Cabeza;
          LConsulta.ParamByName('archivos').AsWideMemo := LFoto.Archivos;
          LConsulta.ExecSQL;
        end;
        // La foto solo sirve mientras el encargo puede seguir: las de los anteriores de la sesión sobran.
        LConexion.ExecSQL('DELETE FROM encargo_fotos WHERE encargo_id IN (SELECT id FROM encargos WHERE sesion = ? AND id < ?)',
          [AEncargo.Sesion, Result]);
      finally
        LConsulta.Free;
      end;
      LConexion.Commit;
    except
      LConexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TEncargos.Cerrar(AId: Integer; const AEstado, ARespuesta, AAvisos: string;
  const AArchivos: TArray<TArchivoEncargo>; const ACommits: TArray<TCommitEncargo>);
var
  LConexion: TFDConnection;
  LConsulta: TFDQuery;
  LArchivo: TArchivoEncargo;
  LCommit: TCommitEncargo;
begin
  TFabricaConexiones.Bloquear;
  try
    LConexion := TFabricaConexiones.Conexion;
    LConexion.StartTransaction;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := LConexion;
        LConsulta.SQL.Text := 'UPDATE encargos SET fin = :fin, estado = :estado, respuesta = :respuesta, avisos = :avisos ' +
          'WHERE id = :id';
        LConsulta.ParamByName('fin').AsString := Fecha(Now);
        LConsulta.ParamByName('estado').AsString := AEstado;
        LConsulta.ParamByName('respuesta').AsWideMemo := Recortar(ARespuesta, MaxRespuesta);
        LConsulta.ParamByName('avisos').AsWideMemo := AAvisos;
        LConsulta.ParamByName('id').AsInteger := AId;
        LConsulta.ExecSQL;
        LConexion.ExecSQL('DELETE FROM encargo_archivos WHERE encargo_id = ?', [AId]);
        LConexion.ExecSQL('DELETE FROM encargo_commits WHERE encargo_id = ?', [AId]);
        for LArchivo in AArchivos do
          LConexion.ExecSQL('INSERT INTO encargo_archivos (encargo_id, trabajo, ruta, cambio, sin_confirmar, antes, despues) VALUES ' +
            '(?, ?, ?, ?, ?, ?, ?)', [AId, LArchivo.Trabajo, LArchivo.Ruta, LArchivo.Cambio, Ord(LArchivo.SinConfirmar),
            LArchivo.Antes, LArchivo.Despues]);
        for LCommit in ACommits do
          LConexion.ExecSQL('INSERT INTO encargo_commits (encargo_id, trabajo, commit_git, asunto) VALUES (?, ?, ?, ?)',
            [AId, LCommit.Trabajo, LCommit.CommitGit, Recortar(LCommit.Asunto, 500)]);
      finally
        LConsulta.Free;
      end;
      LConexion.Commit;
    except
      LConexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

function UnEncargo(const ACondicion: string; const AValores: array of Variant; out AEncargo: TEncargo): Boolean;
var
  LEncargo: TEncargo;
  LHay: Boolean;
begin
  LEncargo := Default(TEncargo);
  LHay := False;
  Recorrer(SeleccionEncargo + ' WHERE ' + ACondicion + ' ORDER BY e.id DESC LIMIT 1', AValores,
    procedure(AConsulta: TFDQuery)
    begin
      LEncargo := LeerEncargo(AConsulta);
      LHay := True;
    end);
  AEncargo := LEncargo;
  Result := LHay;
end;

class function TEncargos.DeSesion(const ASesion, APeticionId: string; out AEncargo: TEncargo): Boolean;
begin
  if APeticionId = '' then
    Result := UnEncargo('e.sesion = ?', [ASesion], AEncargo)
  else
    Result := UnEncargo('e.sesion = ? AND e.peticion_id = ?', [ASesion, APeticionId], AEncargo);
end;

class function TEncargos.Obtener(AId: Integer; out AEncargo: TEncargo): Boolean;
begin
  Result := UnEncargo('e.id = ?', [AId], AEncargo);
end;

class function TEncargos.Fotos(AId: Integer): TArray<TFotoEncargo>;
var
  LLista: TList<TFotoEncargo>;
begin
  LLista := TList<TFotoEncargo>.Create;
  try
    Recorrer('SELECT trabajo, raiz, cabeza, archivos FROM encargo_fotos WHERE encargo_id = ? ORDER BY trabajo', [AId],
      procedure(AConsulta: TFDQuery)
      var
        LFoto: TFotoEncargo;
      begin
        LFoto.Trabajo := AConsulta.Fields[0].AsString;
        LFoto.Raiz := AConsulta.Fields[1].AsString;
        LFoto.Cabeza := AConsulta.Fields[2].AsString;
        LFoto.Archivos := AConsulta.Fields[3].AsString;
        LLista.Add(LFoto);
      end);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEncargos.Archivos(AId: Integer): TArray<TArchivoEncargo>;
var
  LLista: TList<TArchivoEncargo>;
begin
  LLista := TList<TArchivoEncargo>.Create;
  try
    Recorrer('SELECT trabajo, ruta, cambio, sin_confirmar, antes, despues FROM encargo_archivos WHERE encargo_id = ? ' +
      'ORDER BY trabajo, ruta', [AId],
      procedure(AConsulta: TFDQuery)
      var
        LArchivo: TArchivoEncargo;
      begin
        LArchivo.Trabajo := AConsulta.Fields[0].AsString;
        LArchivo.Ruta := AConsulta.Fields[1].AsString;
        LArchivo.Cambio := AConsulta.Fields[2].AsString;
        LArchivo.SinConfirmar := AConsulta.Fields[3].AsInteger <> 0;
        LArchivo.Antes := AConsulta.Fields[4].AsString;
        LArchivo.Despues := AConsulta.Fields[5].AsString;
        LLista.Add(LArchivo);
      end);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEncargos.Commits(AId: Integer): TArray<TCommitEncargo>;
var
  LLista: TList<TCommitEncargo>;
begin
  LLista := TList<TCommitEncargo>.Create;
  try
    Recorrer('SELECT trabajo, commit_git, asunto FROM encargo_commits WHERE encargo_id = ? ORDER BY id', [AId],
      procedure(AConsulta: TFDQuery)
      var
        LCommit: TCommitEncargo;
      begin
        LCommit.Trabajo := AConsulta.Fields[0].AsString;
        LCommit.CommitGit := AConsulta.Fields[1].AsString;
        LCommit.Asunto := AConsulta.Fields[2].AsString;
        LLista.Add(LCommit);
      end);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEncargos.DeArchivo(const ARuta: string; ALimite: Integer): TArray<TToqueArchivo>;
var
  LLista: TList<TToqueArchivo>;
  LToque: TToqueArchivo;
  LCommit: TCommitEncargo;
  I: Integer;
begin
  LLista := TList<TToqueArchivo>.Create;
  try
    Recorrer('SELECT f.encargo_id, f.cambio, f.sin_confirmar FROM encargo_archivos f JOIN encargos e ON e.id = f.encargo_id ' +
      'WHERE f.ruta = ? AND e.fin <> '''' ORDER BY f.encargo_id DESC LIMIT ' + IntToStr(ALimite), [ARuta],
      procedure(AConsulta: TFDQuery)
      var
        LFila: TToqueArchivo;
      begin
        LFila := Default(TToqueArchivo);
        LFila.Encargo.Id := AConsulta.Fields[0].AsInteger;
        LFila.Cambio := AConsulta.Fields[1].AsString;
        LFila.SinConfirmar := AConsulta.Fields[2].AsInteger <> 0;
        LLista.Add(LFila);
      end);
    for I := Integer(LLista.Count) - 1 downto 0 do
    begin
      LToque := LLista[I];
      // Entre una consulta y otra alguien pudo borrarlo.
      if not Obtener(LToque.Encargo.Id, LToque.Encargo) then
      begin
        LLista.Delete(I);
        Continue;
      end;
      for LCommit in Commits(LToque.Encargo.Id) do
        LToque.Commits := LToque.Commits + [LCommit.CommitGit];
      LLista[I] := LToque;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEncargos.AbiertoDesde(const ATrabajo: string): string;
var
  LInicio: string;
begin
  LInicio := '';
  Recorrer('SELECT COALESCE(MIN(inicio), '''') FROM encargos WHERE fin = '''' AND inicio >= ? AND ' +
    'instr(char(10) || lower(trabajos) || char(10), char(10) || lower(?) || char(10)) > 0',
    [Fecha(IncHour(Now, -HorasAbierto)), ATrabajo],
    procedure(AConsulta: TFDQuery)
    begin
      LInicio := AConsulta.Fields[0].AsString;
    end);
  Result := LInicio;
end;

class function TEncargos.Listar(const AFiltro: TFiltroEncargos): TArray<TEncargo>;
var
  LSql, LPatron: string;
  LValores: TList<Variant>;
  LLista: TList<TEncargo>;
  LLimite: Integer;
begin
  LLimite := AFiltro.Limite;
  if (LLimite < 1) or (LLimite > MaxListado) then
    LLimite := MaxListado;
  LValores := TList<Variant>.Create;
  LLista := TList<TEncargo>.Create;
  try
    LSql := SeleccionEncargo + ' WHERE 1 = 1';
    if Trim(AFiltro.Sesion) <> '' then
    begin
      LSql := LSql + ' AND e.sesion = ?';
      LValores.Add(Trim(AFiltro.Sesion));
    end;
    if Trim(AFiltro.Trabajo) <> '' then
    begin
      LSql := LSql + ' AND instr(char(10) || lower(e.trabajos) || char(10), char(10) || lower(?) || char(10)) > 0';
      LValores.Add(Trim(AFiltro.Trabajo));
    end;
    if Trim(AFiltro.Desde) <> '' then
    begin
      LSql := LSql + ' AND e.inicio >= ?';
      LValores.Add(Trim(AFiltro.Desde));
    end;
    if Trim(AFiltro.Hasta) <> '' then
    begin
      LSql := LSql + ' AND e.inicio < ?';
      LValores.Add(Trim(AFiltro.Hasta));
    end;
    if Trim(AFiltro.Texto) <> '' then
    begin
      LPatron := '%' + Trim(AFiltro.Texto).Replace('\', '\\').Replace('%', '\%').Replace('_', '\_') + '%';
      LSql := LSql + ' AND (e.peticion LIKE ? ESCAPE ''\'' OR e.respuesta LIKE ? ESCAPE ''\'' OR EXISTS (SELECT 1 FROM ' +
        'encargo_archivos f WHERE f.encargo_id = e.id AND f.ruta LIKE ? ESCAPE ''\'') OR EXISTS (SELECT 1 FROM ' +
        'encargo_commits c WHERE c.encargo_id = e.id AND (c.asunto LIKE ? ESCAPE ''\'' OR c.commit_git LIKE ? ESCAPE ''\'')))';
      LValores.AddRange([LPatron, LPatron, LPatron, LPatron, LPatron]);
    end;
    Recorrer(LSql + ' ORDER BY e.id DESC LIMIT ' + IntToStr(LLimite), LValores.ToArray,
      procedure(AConsulta: TFDQuery)
      begin
        LLista.Add(LeerEncargo(AConsulta));
      end);
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LValores.Free;
  end;
end;

class function TEncargos.HuboOtroALaVez(const AEncargo: TEncargo; const ATrabajo: string): Boolean;
var
  LAhora: string;
begin
  LAhora := Fecha(Now);
  Result := Entero('SELECT COUNT(*) FROM encargos e WHERE e.sesion <> ? AND e.inicio <= ? AND ((e.fin = '''' AND e.inicio >= ?) ' +
    'OR (e.fin <> '''' AND e.fin >= ?)) AND instr(char(10) || lower(e.trabajos) || char(10), char(10) || lower(?) || char(10)) > 0',
    [AEncargo.Sesion, LAhora, Fecha(IncHour(Now, -HorasAbierto)), AEncargo.Inicio, ATrabajo]) > 0;
end;

class function TEncargos.Borrar(AId: Integer): Boolean;
var
  LEncargo: TEncargo;
  LConexion: TFDConnection;
begin
  Result := Obtener(AId, LEncargo);
  if not Result then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    LConexion := TFabricaConexiones.Conexion;
    LConexion.StartTransaction;
    try
      LConexion.ExecSQL('DELETE FROM acciones_agente WHERE origen = ''observado'' AND sesion = ? AND fecha >= ? AND ' +
        '(? = '''' OR fecha <= ?)', [LEncargo.Sesion, LEncargo.Inicio, LEncargo.Fin, LEncargo.Fin]);
      LConexion.ExecSQL('DELETE FROM encargo_fotos WHERE encargo_id = ?', [AId]);
      LConexion.ExecSQL('DELETE FROM encargo_archivos WHERE encargo_id = ?', [AId]);
      LConexion.ExecSQL('DELETE FROM encargo_commits WHERE encargo_id = ?', [AId]);
      LConexion.ExecSQL('DELETE FROM encargos WHERE id = ?', [AId]);
      LConexion.Commit;
    except
      LConexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEncargos.Total: Integer;
begin
  Result := Entero('SELECT COUNT(*) FROM encargos', []);
end;

class function TEncargos.UltimosToques(const ADesde: string): TArray<TUltimoToque>;
var
  LLista: TList<TUltimoToque>;
begin
  LLista := TList<TUltimoToque>.Create;
  try
    // Con MAX, SQLite da las demás columnas de la fila que tiene el máximo.
    Recorrer('SELECT f.trabajo, f.ruta, MAX(f.encargo_id) FROM encargo_archivos f JOIN encargos e ON e.id = f.encargo_id ' +
      'WHERE f.cambio <> ''confirmado'' AND e.fin <> '''' AND e.fin >= ? GROUP BY f.ruta ORDER BY f.ruta', [ADesde],
      procedure(AConsulta: TFDQuery)
      var
        LToque: TUltimoToque;
      begin
        LToque.Trabajo := AConsulta.Fields[0].AsString;
        LToque.Ruta := AConsulta.Fields[1].AsString;
        LToque.EncargoId := AConsulta.Fields[2].AsInteger;
        LLista.Add(LToque);
      end);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEncargos.PasosDeArchivos(const ADesde, ATrabajo: string): TArray<TPasoArchivo>;
const
  // MATERIALIZED: las acciones se miran una vez por encargo y no una por archivo.
  Vistas = 'a.sesion = e.sesion AND a.origen = ''observado'' AND a.tipo IN (''prueba'', ''compilacion'') AND ' +
    'a.fecha >= e.inicio AND a.fecha <= e.fin';
  Consulta = 'WITH v AS MATERIALIZED (SELECT e.id, e.fin, COALESCE((SELECT a.resultado FROM acciones_agente a WHERE ' + Vistas +
    ' AND a.resultado IN (''ok'', ''fallo'') ORDER BY a.fecha DESC, a.id DESC LIMIT 1), '''') AS acabo, ' +
    'EXISTS (SELECT 1 FROM acciones_agente a WHERE ' + Vistas + ' AND a.resultado = ''fallo'') AS fallo ' +
    'FROM encargos e WHERE e.fin <> '''' AND e.fin >= ?) ' +
    'SELECT f.trabajo, f.ruta, v.id, v.fin, v.acabo, v.fallo FROM encargo_archivos f JOIN v ON v.id = f.encargo_id ' +
    'WHERE f.cambio <> ''confirmado'' AND (? = '''' OR lower(f.trabajo) = lower(?)) ORDER BY f.ruta, v.id';
var
  LLista: TList<TPasoArchivo>;
begin
  LLista := TList<TPasoArchivo>.Create;
  try
    Recorrer(Consulta, [ADesde, ATrabajo, ATrabajo],
      procedure(AConsulta: TFDQuery)
      var
        LPaso: TPasoArchivo;
      begin
        LPaso.Trabajo := AConsulta.Fields[0].AsString;
        LPaso.Ruta := AConsulta.Fields[1].AsString;
        LPaso.EncargoId := AConsulta.Fields[2].AsInteger;
        LPaso.Fin := AConsulta.Fields[3].AsString;
        LPaso.Acabo := AConsulta.Fields[4].AsString;
        LPaso.HuboFallo := AConsulta.Fields[5].AsInteger <> 0;
        LLista.Add(LPaso);
      end);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TEncargos.Revisar(AId: Integer; const AFin: string): Boolean;
begin
  TFabricaConexiones.Bloquear;
  try
    Result := TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET revisado = fin WHERE id = ? AND fin = ? AND fin <> ''''',
      [AId, AFin]) > 0;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TEncargos.RevisarHasta(const AFecha: string);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('UPDATE encargos SET revisado = fin WHERE fin <> '''' AND fin <= ?', [AFecha]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
