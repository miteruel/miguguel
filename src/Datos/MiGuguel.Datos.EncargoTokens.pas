// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.EncargoTokens;

interface

uses
  MiGuguel.Nucleo.Tokens;

type
  /// <summary>
  /// Los tokens de cada encargo (esquema v62). Son solo cifras: ningún texto de la conversación. Un encargo puede juntar varias
  /// peticiones del agente (la de la persona y los avisos internos que la siguen), y cada una se guarda aparte: así, si el hook
  /// vuelve a contar una, se sustituye y no se suma dos veces. Cada método toma su cerrojo.
  /// </summary>
  TEncargoTokens = class sealed
  public
    /// <summary>Sustituye lo que hubiera de esa petición en ese encargo.</summary>
    class procedure Guardar(AEncargoId: Integer; const APeticionId: string; const ATokens: TArray<TTokensModelo>); static;
    /// <summary>Por modelo, el que más salida dio primero. Vacío: no se sabe, que no es lo mismo que cero.</summary>
    class function DeEncargo(AEncargoId: Integer): TArray<TTokensModelo>; static;
    /// <summary>
    /// El encargo que lleva los tokens de este, o 0. Lo que la persona escribe mientras el agente trabaja abre otro encargo, pero
    /// para Claude Code es la misma petición (mismo peticion_id) y la cuenta junta: va toda en el último.
    /// </summary>
    class function ContadoEn(AEncargoId: Integer): Integer; static;
  end;

implementation

uses
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class procedure TEncargoTokens.Guardar(AEncargoId: Integer; const APeticionId: string; const ATokens: TArray<TTokensModelo>);
var
  LConexion: TFDConnection;
  LUno: TTokensModelo;
begin
  TFabricaConexiones.Bloquear;
  try
    LConexion := TFabricaConexiones.Conexion;
    LConexion.StartTransaction;
    try
      LConexion.ExecSQL('DELETE FROM encargo_tokens WHERE encargo_id = ? AND peticion_id = ?', [AEncargoId, APeticionId]);
      // Sumar deja un modelo una sola vez, que es lo que pide la clave de la tabla.
      for LUno in TTokens.Sumar(nil, ATokens) do
        LConexion.ExecSQL('INSERT INTO encargo_tokens (encargo_id, peticion_id, modelo, entrada, escritura_5m, escritura_1h, ' +
          'lectura, salida) VALUES (?, ?, ?, ?, ?, ?, ?, ?)', [AEncargoId, APeticionId, LUno.Modelo, LUno.Entrada, LUno.Escritura5m,
          LUno.Escritura1h, LUno.Lectura, LUno.Salida]);
      LConexion.Commit;
    except
      LConexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TEncargoTokens.DeEncargo(AEncargoId: Integer): TArray<TTokensModelo>;
var
  LConsulta: TFDQuery;
  LUno: TTokensModelo;
begin
  Result := nil;
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT modelo, CAST(SUM(entrada) AS INTEGER), CAST(SUM(escritura_5m) AS INTEGER), ' +
        'CAST(SUM(escritura_1h) AS INTEGER), CAST(SUM(lectura) AS INTEGER), CAST(SUM(salida) AS INTEGER) FROM encargo_tokens ' +
        'WHERE encargo_id = ? GROUP BY modelo ORDER BY SUM(salida) DESC, modelo', [AEncargoId]);
      while not LConsulta.Eof do
      begin
        LUno.Modelo := LConsulta.Fields[0].AsString;
        LUno.Entrada := LConsulta.Fields[1].AsLargeInt;
        LUno.Escritura5m := LConsulta.Fields[2].AsLargeInt;
        LUno.Escritura1h := LConsulta.Fields[3].AsLargeInt;
        LUno.Lectura := LConsulta.Fields[4].AsLargeInt;
        LUno.Salida := LConsulta.Fields[5].AsLargeInt;
        Result := Result + [LUno];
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

class function TEncargoTokens.ContadoEn(AEncargoId: Integer): Integer;
begin
  TFabricaConexiones.BloquearLectura;
  try
    Result := TFabricaConexiones.Conexion.ExecSQLScalar('SELECT COALESCE(MAX(o.id), 0) FROM encargos e JOIN encargos o ON ' +
      'o.sesion = e.sesion AND o.peticion_id = e.peticion_id AND o.id > e.id WHERE e.id = ? AND e.peticion_id <> '''' AND ' +
      'EXISTS (SELECT 1 FROM encargo_tokens t WHERE t.encargo_id = o.id AND t.peticion_id = o.peticion_id)', [AEncargoId]);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

end.
