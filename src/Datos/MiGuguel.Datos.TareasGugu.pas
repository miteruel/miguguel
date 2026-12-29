// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.TareasGugu;

// Tareas de las parejas en dos sentidos. «recibida»: una pareja nos la pide; la aprobamos aquí. «enviada»: la pedimos
// nosotros a una pareja; su estado se actualiza con los avisos de la pareja (remoto_id es su id).

interface

uses
  System.SysUtils;

type
  TTareaGugu = record
    Id: Integer;
    Pareja: string;
    Tarea: string;
    Repo: string;
    Estado: string;
    Creada: string;
    Resuelta: string;
    Codigo: Integer;
    Log: string;
    Sentido: string;
    RemotoId: Integer;
  end;

  TTareasGugu = class sealed
  public const
    EstadoPendiente = 'pendiente';
    EstadoEnCurso = 'en_curso';
    EstadoTerminada = 'terminada';
    EstadoFallida = 'fallida';
    EstadoRechazada = 'rechazada';
    SentidoRecibida = 'recibida';
    SentidoEnviada = 'enviada';
    /// <summary>Tamaño máximo del log guardado: el final, que es donde está el error.</summary>
    MaxLog = 8000;
  public
    /// <summary>Añade una tarea recibida, pendiente de aprobación. Devuelve su id.</summary>
    class function Crear(const APareja, ATarea, ARepo: string): Integer; static;
    /// <summary>Copia local de una tarea que pedimos a una pareja. Empieza pendiente, con el id de la pareja.</summary>
    class function CrearEnviada(const APareja, ATarea, ARepo: string; ARemotoId: Integer): Integer; static;
    /// <summary>Actualiza la copia local de una tarea enviada con el aviso de la pareja.</summary>
    class procedure ActualizarEnviada(const APareja: string; ARemotoId: Integer; const AEstado: string;
      ACodigo: Integer; const ALog: string); static;
    class function Obtener(AId: Integer; out ATarea: TTareaGugu): Boolean; static;
    /// <summary>Tareas, de la más reciente a la más antigua. AEstado y ASentido vacíos: todas.</summary>
    class function Listar(const AEstado, ASentido: string; ALimite: Integer): TArray<TTareaGugu>; static;
    /// <summary>Cambia el estado. Los estados finales guardan la hora de resolución.</summary>
    class procedure Cambiar(AId: Integer; const AEstado: string); static;
    /// <summary>Guarda el resultado de una tarea que ha acabado.</summary>
    class procedure Terminar(AId, ACodigo: Integer; const AEstado, ALog: string); static;
    /// <summary>Al arrancar: las tareas recibidas que estaban en curso ya no tienen proceso. Se marcan como fallidas.</summary>
    class procedure RecuperarInterrumpidas; static;
    /// <summary>Ids de las tareas terminadas (ni pendientes ni en curso) creadas hace más de AHoras horas.</summary>
    class function Antiguas(AHoras: Integer): TArray<Integer>; static;
    /// <summary>Borra una tarea de la base, solo si ya terminó: las pendientes y en curso no se tocan.</summary>
    class procedure Borrar(AId: Integer); static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  Campos = 'id, pareja, tarea, repo, estado, creada, resuelta, codigo, log, sentido, remoto_id';

function Ahora: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

function LeerTarea(AConsulta: TFDQuery): TTareaGugu;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Pareja := AConsulta.Fields[1].AsString;
  Result.Tarea := AConsulta.Fields[2].AsString;
  Result.Repo := AConsulta.Fields[3].AsString;
  Result.Estado := AConsulta.Fields[4].AsString;
  Result.Creada := AConsulta.Fields[5].AsString;
  Result.Resuelta := AConsulta.Fields[6].AsString;
  Result.Codigo := AConsulta.Fields[7].AsInteger;
  Result.Log := AConsulta.Fields[8].AsString;
  Result.Sentido := AConsulta.Fields[9].AsString;
  Result.RemotoId := AConsulta.Fields[10].AsInteger;
end;

function UltimoId: Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT last_insert_rowid()');
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Free;
  end;
end;

class function TTareasGugu.Crear(const APareja, ATarea, ARepo: string): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO tareas_gugu (pareja, tarea, repo, estado, creada, sentido) VALUES (?, ?, ?, ?, ?, ?)',
      [APareja, ATarea, ARepo, EstadoPendiente, Ahora, SentidoRecibida]);
    Result := UltimoId;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TTareasGugu.CrearEnviada(const APareja, ATarea, ARepo: string; ARemotoId: Integer): Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO tareas_gugu (pareja, tarea, repo, estado, creada, sentido, remoto_id) VALUES (?, ?, ?, ?, ?, ?, ?)',
      [APareja, ATarea, ARepo, EstadoPendiente, Ahora, SentidoEnviada, ARemotoId]);
    Result := UltimoId;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TTareasGugu.ActualizarEnviada(const APareja: string; ARemotoId: Integer; const AEstado: string;
  ACodigo: Integer; const ALog: string);
var
  LLog: string;
begin
  LLog := ALog;
  if Length(LLog) > MaxLog then
    LLog := Copy(LLog, Length(LLog) - MaxLog + 1, MaxLog);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE tareas_gugu SET estado = ?, codigo = ?, log = ?, resuelta = ? ' +
      'WHERE sentido = ? AND pareja = ? AND remoto_id = ?',
      [AEstado, ACodigo, LLog, Ahora, SentidoEnviada, APareja, ARemotoId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TTareasGugu.Obtener(AId: Integer; out ATarea: TTareaGugu): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  ATarea := Default(TTareaGugu);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ' + Campos + ' FROM tareas_gugu WHERE id = ?', [AId]);
      if not LConsulta.Eof then
      begin
        ATarea := LeerTarea(LConsulta);
        Result := True;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TTareasGugu.Listar(const AEstado, ASentido: string; ALimite: Integer): TArray<TTareaGugu>;
var
  LConsulta: TFDQuery;
  LLista: TList<TTareaGugu>;
  LSql: string;
begin
  LLista := TList<TTareaGugu>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LSql := 'SELECT ' + Campos + ' FROM tareas_gugu WHERE 1 = 1';
        if AEstado <> '' then
          LSql := LSql + ' AND estado = ' + QuotedStr(AEstado);
        if ASentido <> '' then
          LSql := LSql + ' AND sentido = ' + QuotedStr(ASentido);
        LSql := LSql + ' ORDER BY id DESC LIMIT ' + IntToStr(ALimite);
        LConsulta.Open(LSql);
        while not LConsulta.Eof do
        begin
          LLista.Add(LeerTarea(LConsulta));
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TTareasGugu.Cambiar(AId: Integer; const AEstado: string);
var
  LResuelta: string;
begin
  if (AEstado = EstadoTerminada) or (AEstado = EstadoFallida) or (AEstado = EstadoRechazada) then
    LResuelta := Ahora
  else
    LResuelta := '';
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('UPDATE tareas_gugu SET estado = ?, resuelta = ? WHERE id = ?',
      [AEstado, LResuelta, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TTareasGugu.Terminar(AId, ACodigo: Integer; const AEstado, ALog: string);
var
  LLog: string;
begin
  LLog := ALog;
  if Length(LLog) > MaxLog then
    LLog := Copy(LLog, Length(LLog) - MaxLog + 1, MaxLog);
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE tareas_gugu SET estado = ?, resuelta = ?, codigo = ?, log = ? WHERE id = ?',
      [AEstado, Ahora, ACodigo, LLog, AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TTareasGugu.RecuperarInterrumpidas;
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'UPDATE tareas_gugu SET estado = ?, resuelta = ?, codigo = -1, log = ? ' +
      'WHERE estado = ? AND sentido = ?',
      [EstadoFallida, Ahora, 'Interrumpida: el servidor se reinició mientras se ejecutaba.',
       EstadoEnCurso, SentidoRecibida]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TTareasGugu.Antiguas(AHoras: Integer): TArray<Integer>;
var
  LConsulta: TFDQuery;
  LLista: TList<Integer>;
begin
  LLista := TList<Integer>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        // Las fechas van como texto «aaaa-mm-dd hh:nn:ss», que se ordena igual que la fecha.
        LConsulta.Open('SELECT id FROM tareas_gugu WHERE estado IN (?, ?, ?) AND creada < ?',
          [EstadoTerminada, EstadoFallida, EstadoRechazada, FormatDateTime('yyyy-mm-dd hh:nn:ss', Now - AHoras / 24)]);
        while not LConsulta.Eof do
        begin
          LLista.Add(LConsulta.Fields[0].AsInteger);
          LConsulta.Next;
        end;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TTareasGugu.Borrar(AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    // El estado va en el DELETE por seguridad: nunca se borra una tarea que siga en marcha.
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM tareas_gugu WHERE id = ? AND estado IN (?, ?, ?)',
      [AId, EstadoTerminada, EstadoFallida, EstadoRechazada]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
