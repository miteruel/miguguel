// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.TareasPerfil;

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Conexion;

type
  /// <summary>Una tarea larga registrada en el historial, tal como se muestra en /perfil.</summary>
  TTareaRegistrada = record
    Id: Integer;
    Nombre: string;
    Trabajo: string;
    Inicio: string;
    DuracionMs: Double;
  end;

  /// <summary>
  /// Historial de tareas largas (indexación por fases, zombis, análisis cruzados) con su duración. Escribir nunca
  /// lanza excepciones. Solo se conservan las últimas MaximoRegistros tareas.
  /// </summary>
  TTareasPerfil = class sealed
  public const
    MaximoRegistros = 2000;
  public
    /// <summary>ATrabajoId 0 si la tarea no es de un trabajo. AInicio es el instante de comienzo.</summary>
    class procedure Registrar(const ANombre: string; ATrabajoId: Integer; AInicio: TDateTime;
      ADuracionMs: Double); static;
    /// <summary>Tareas más recientes primero.</summary>
    /// <summary>ATrabajoId 0: todas las tareas. Si no, solo las de ese trabajo.</summary>
    class function Listar(ALimite: Integer; ATrabajoId: Integer = 0): TArray<TTareaRegistrada>; static;
    /// <summary>Vacía el historial.</summary>
    class procedure Vaciar; static;
    /// <summary>Nombres distintos de las tareas registradas, por orden alfabético.</summary>
    class function NombresRegistrados: TArray<string>; static;
    /// <summary>
    /// Duraciones (ms) de las últimas ALimite ejecuciones de ANombre, de la más antigua a la más reciente.
    /// </summary>
    class function DuracionesRecientes(const ANombre: string; ALimite: Integer): TArray<Double>; static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client;

class procedure TTareasPerfil.Registrar(const ANombre: string; ATrabajoId: Integer; AInicio: TDateTime;
  ADuracionMs: Double);
begin
  try
    TFabricaConexiones.Bloquear;
    try
      // Sin trabajo se guarda NULL: un 0 incumpliría la clave externa.
      if ATrabajoId > 0 then
        TFabricaConexiones.Conexion.ExecSQL('INSERT INTO tareas_perfil (nombre, trabajo_id, inicio, duracion_ms) ' +
          'VALUES (?, ?, ?, ?)', [ANombre, ATrabajoId, FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AInicio), ADuracionMs])
      else
        TFabricaConexiones.Conexion.ExecSQL('INSERT INTO tareas_perfil (nombre, trabajo_id, inicio, duracion_ms) ' +
          'VALUES (?, NULL, ?, ?)', [ANombre, FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AInicio), ADuracionMs]);
      TFabricaConexiones.Conexion.ExecSQL('DELETE FROM tareas_perfil WHERE id IN (SELECT id FROM tareas_perfil ' +
        'ORDER BY id DESC LIMIT -1 OFFSET ' + IntToStr(MaximoRegistros) + ')');
    finally
      TFabricaConexiones.Desbloquear;
    end;
  except
    // Sin base abierta o con la base ocupada: la tarea se pierde del historial, no de la aplicación.
  end;
end;

class function TTareasPerfil.Listar(ALimite: Integer; ATrabajoId: Integer): TArray<TTareaRegistrada>;
var
  LConsulta: TFDQuery;
  LLista: TList<TTareaRegistrada>;
  LTarea: TTareaRegistrada;
  LSql: string;
begin
  LLista := TList<TTareaRegistrada>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LSql := 'SELECT p.id, p.nombre, COALESCE(t.nombre, ''''), p.inicio, p.duracion_ms ' +
          'FROM tareas_perfil p LEFT JOIN trabajos t ON t.id = p.trabajo_id ';
        if ATrabajoId > 0 then
          LSql := LSql + 'WHERE p.trabajo_id = ? ';
        LSql := LSql + 'ORDER BY p.id DESC LIMIT ' + IntToStr(ALimite);
        if ATrabajoId > 0 then
          LConsulta.Open(LSql, [ATrabajoId])
        else
          LConsulta.Open(LSql);
        while not LConsulta.Eof do
        begin
          LTarea.Id := LConsulta.Fields[0].AsInteger;
          LTarea.Nombre := LConsulta.Fields[1].AsString;
          LTarea.Trabajo := LConsulta.Fields[2].AsString;
          LTarea.Inicio := LConsulta.Fields[3].AsString;
          LTarea.DuracionMs := LConsulta.Fields[4].AsFloat;
          LLista.Add(LTarea);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class procedure TTareasPerfil.Vaciar;
begin
  try
    TFabricaConexiones.Bloquear;
    try
      TFabricaConexiones.Conexion.ExecSQL('DELETE FROM tareas_perfil');
    finally
      TFabricaConexiones.Desbloquear;
    end;
  except
    // Igual que el registro: un fallo no debe tumbar la página.
  end;
end;

class function TTareasPerfil.NombresRegistrados: TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open('SELECT DISTINCT nombre FROM tareas_perfil ORDER BY nombre');
        while not LConsulta.Eof do
        begin
          LLista.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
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

class function TTareasPerfil.DuracionesRecientes(const ANombre: string; ALimite: Integer): TArray<Double>;
var
  LConsulta: TFDQuery;
  LLista: TList<Double>;
begin
  LLista := TList<Double>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        // El nombre va como parámetro; el límite es un entero y puede ir literal.
        LConsulta.Open('SELECT duracion_ms FROM (SELECT id, duracion_ms FROM tareas_perfil WHERE nombre = ? ' +
          'ORDER BY id DESC LIMIT ' + IntToStr(ALimite) + ') ORDER BY id', [ANombre]);
        while not LConsulta.Eof do
        begin
          LLista.Add(LConsulta.Fields[0].AsFloat);
          LConsulta.Next;
        end;
        LConsulta.Close;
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

end.
