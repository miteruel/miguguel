// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Errores;

interface

uses
  System.SysUtils,
  MiGuguel.Datos.Conexion;

type
  /// <summary>Un error guardado en el registro, tal como se muestra en /errores.</summary>
  TErrorRegistrado = record
    Id: Integer;
    Fecha: string;
    Origen: string;
    Trabajo: string;
    Ruta: string;
    Mensaje: string;
  end;

  /// <summary>Cuántos errores hay de un origen.</summary>
  TCuentaOrigen = record
    Origen: string;
    Total: Integer;
  end;

  /// <summary>
  /// Registro de errores de la aplicación en la base: timeouts de Ollama, archivos que no se pueden leer o están
  /// dañados, fallos de la web. Escribir nunca lanza excepciones: si falla, el error original sigue su curso.
  /// Solo se conservan los últimos MaximoRegistros errores.
  /// </summary>
  TErrores = class sealed
  public const
    MaximoRegistros = 10000;
  public
    /// <summary>origen: indexado, ollama, parcelas, ultraresumen o web. ATrabajoId 0 si no es de un trabajo.</summary>
    class procedure Registrar(const AOrigen: string; ATrabajoId: Integer; const ARuta, AMensaje: string); static;
    /// <summary>Errores más recientes primero. AOrigen vacío = todos; ATrabajoId 0 = todos los trabajos.</summary>
    class function Listar(const AOrigen: string; ATrabajoId, ALimite: Integer): TArray<TErrorRegistrado>; static;
    /// <summary>Como Listar, pero saltándose ADesde errores (para paginar).</summary>
    class function ListarPagina(const AOrigen: string; ATrabajoId, ADesde, ALimite: Integer): TArray<TErrorRegistrado>; static;
    /// <summary>Cuántos errores hay con esos mismos filtros (origen y trabajo), sin el límite de Listar.</summary>
    class function Contar(const AOrigen: string; ATrabajoId: Integer): Integer; static;
    /// <summary>Cuántos errores hay de cada origen que tenga alguno, por orden de origen. ATrabajoId 0 = todos los trabajos.</summary>
    class function ContarPorOrigen(ATrabajoId: Integer): TArray<TCuentaOrigen>; static;
  end;

implementation

uses
  System.DateUtils,
  System.Generics.Collections,
  System.SyncObjs,
  System.Variants,
  FireDAC.Comp.Client;

var
  GCerrojoRepetidos: TCriticalSection;
  GUltimoMensaje: string;
  GUltimoMomento: TDateTime;
  GSuprimidos: Integer;
  GSinRecortar: Integer;

class procedure TErrores.Registrar(const AOrigen: string; ATrabajoId: Integer; const ARuta, AMensaje: string);
var
  LRepetidos: Integer;
  LAhora: TDateTime;
begin
  // Un mismo error de Ollama repetido en menos de un minuto no genera una fila por cada vez: se cuenta y se
  // resume en la siguiente fila distinta.
  LAhora := Now;
  GCerrojoRepetidos.Enter;
  try
    if (AOrigen = 'ollama') and (AMensaje = GUltimoMensaje) and (SecondsBetween(LAhora, GUltimoMomento) < 60) then
    begin
      Inc(GSuprimidos);
      GUltimoMomento := LAhora;
      Exit;
    end;
    LRepetidos := GSuprimidos;
    GSuprimidos := 0;
    GUltimoMensaje := AMensaje;
    GUltimoMomento := LAhora;
  finally
    GCerrojoRepetidos.Leave;
  end;
  if LRepetidos > 0 then
    TErrores.Registrar('ollama', 0, '', Format('(%d errores iguales suprimidos en el último minuto)', [LRepetidos]));

  try
    TFabricaConexiones.Bloquear;
    try
      // Sin trabajo se guarda NULL: un 0 incumpliría la clave externa.
      if ATrabajoId > 0 then
        TFabricaConexiones.Conexion.ExecSQL('INSERT INTO errores (fecha, origen, trabajo_id, ruta, mensaje) ' +
          'VALUES (?, ?, ?, ?, ?)', [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), AOrigen, ATrabajoId, ARuta, AMensaje])
      else
        TFabricaConexiones.Conexion.ExecSQL('INSERT INTO errores (fecha, origen, trabajo_id, ruta, mensaje) ' +
          'VALUES (?, ?, NULL, ?, ?)', [FormatDateTime('yyyy-mm-dd hh:nn:ss', Now), AOrigen, ARuta, AMensaje]);
      // Recortar la tabla cuesta una subconsulta: se hace cada 100 registros, no en cada uno.
      Inc(GSinRecortar);
      if GSinRecortar >= 100 then
      begin
        GSinRecortar := 0;
        TFabricaConexiones.Conexion.ExecSQL('DELETE FROM errores WHERE id IN (SELECT id FROM errores ORDER BY id DESC ' +
          'LIMIT -1 OFFSET ' + IntToStr(MaximoRegistros) + ')');
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
  except
    // Sin base abierta o con la base ocupada: el error se pierde del registro, no de la aplicación.
  end;
end;

class function TErrores.Contar(const AOrigen: string; ATrabajoId: Integer): Integer;
var
  LConsulta: TFDQuery;
  LSql: string;
begin
  LSql := 'SELECT COUNT(*) FROM errores WHERE 1 = 1';
  if AOrigen <> '' then
    LSql := LSql + ' AND origen = ''' + StringReplace(AOrigen, '''', '''''', [rfReplaceAll]) + '''';
  if ATrabajoId > 0 then
    LSql := LSql + ' AND trabajo_id = ' + IntToStr(ATrabajoId);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(LSql);
      Result := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TErrores.Listar(const AOrigen: string; ATrabajoId, ALimite: Integer): TArray<TErrorRegistrado>;
begin
  Result := ListarPagina(AOrigen, ATrabajoId, 0, ALimite);
end;

class function TErrores.ListarPagina(const AOrigen: string; ATrabajoId, ADesde, ALimite: Integer): TArray<TErrorRegistrado>;
var
  LConsulta: TFDQuery;
  LLista: TList<TErrorRegistrado>;
  LError: TErrorRegistrado;
  LSql: string;
begin
  LLista := TList<TErrorRegistrado>.Create;
  try
    LSql := 'SELECT e.id, e.fecha, e.origen, COALESCE(t.nombre, ''''), COALESCE(e.ruta, ''''), e.mensaje ' +
      'FROM errores e LEFT JOIN trabajos t ON t.id = e.trabajo_id WHERE 1 = 1';
    if AOrigen <> '' then
      LSql := LSql + ' AND e.origen = ''' + StringReplace(AOrigen, '''', '''''', [rfReplaceAll]) + '''';
    if ATrabajoId > 0 then
      LSql := LSql + ' AND e.trabajo_id = ' + IntToStr(ATrabajoId);
    LSql := LSql + ' ORDER BY e.id DESC LIMIT ' + IntToStr(ALimite) + ' OFFSET ' + IntToStr(ADesde);

    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(LSql);
        while not LConsulta.Eof do
        begin
          LError.Id := LConsulta.Fields[0].AsInteger;
          LError.Fecha := LConsulta.Fields[1].AsString;
          LError.Origen := LConsulta.Fields[2].AsString;
          LError.Trabajo := LConsulta.Fields[3].AsString;
          LError.Ruta := LConsulta.Fields[4].AsString;
          LError.Mensaje := LConsulta.Fields[5].AsString;
          LLista.Add(LError);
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

class function TErrores.ContarPorOrigen(ATrabajoId: Integer): TArray<TCuentaOrigen>;
var
  LConsulta: TFDQuery;
  LSql: string;
  LLista: TList<TCuentaOrigen>;
  LCuenta: TCuentaOrigen;
begin
  LSql := 'SELECT origen, COUNT(*) FROM errores';
  if ATrabajoId > 0 then
    LSql := LSql + ' WHERE trabajo_id = ' + IntToStr(ATrabajoId);
  LSql := LSql + ' GROUP BY origen ORDER BY origen';
  LLista := TList<TCuentaOrigen>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(LSql);
        while not LConsulta.Eof do
        begin
          LCuenta.Origen := LConsulta.Fields[0].AsString;
          LCuenta.Total := LConsulta.Fields[1].AsInteger;
          LLista.Add(LCuenta);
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
initialization
  GCerrojoRepetidos := TCriticalSection.Create;

finalization
  GCerrojoRepetidos.Free;

end.
