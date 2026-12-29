unit MiGuguel.Datos.CentinelaSql;

// Copyright: Antonio Alcazar Ruiz 2026

/// <summary>
/// Centinela de SQL lento: anota cada sentencia de SQLite que tarda más de UmbralMs, con su texto, su duración, la hora
/// y el hilo. Usa sqlite3_trace_v2 con SQLITE_TRACE_PROFILE, que SQLite llama al terminar cada sentencia con lo que ha
/// tardado, así que vale para todas las consultas de todas las conexiones sin tocar cada TFDQuery. El texto es el de la
/// sentencia preparada (sqlite3_sql, con los «?»), nunca con los valores: los parámetros pueden llevar texto del usuario.
/// Se ven en /perfil y en el registro. Si la DLL de SQLite no tiene sqlite3_trace_v2 (anterior a 3.14), no hace nada.
/// </summary>

interface

uses
  FireDAC.Comp.Client;

type
  TConsultaLenta = record
    Hora: TDateTime;
    Ms: Int64;
    Hilo: Cardinal;
    Sql: string;
  end;

  TCentinelaSql = class
  public const
    /// <summary>Cuántas consultas lentas se guardan (las últimas).</summary>
    MaxGuardadas = 50;
    /// <summary>Largo máximo del texto guardado de cada sentencia.</summary>
    MaxTextoSql = 600;
  public
    /// <summary>Sentencias más lentas que esto se anotan. 0 apaga el centinela. Por defecto, 2000 ms.</summary>
    class var UmbralMs: Integer;
    /// <summary>Engancha el centinela a una conexión ya abierta. Nunca lanza una excepción.</summary>
    class procedure Vigilar(AConexion: TFDConnection); static;
    /// <summary>Las últimas consultas lentas, la más reciente primero.</summary>
    class function Ultimas: TArray<TConsultaLenta>; static;
    /// <summary>Cuántas ha habido desde que arrancó el programa (no solo las guardadas).</summary>
    class function Total: Integer; static;
    /// <summary>Anota una consulta lenta (lo usa la retrollamada de SQLite; público para las pruebas).</summary>
    class procedure Anotar(const ASql: string; AMs: Int64); static;
    /// <summary>Vacía la lista (pruebas).</summary>
    class procedure Reiniciar; static;
  end;

implementation

uses
  System.Classes, System.SyncObjs, System.SysUtils, Winapi.Windows,
  FireDAC.Phys.SQLiteWrapper,
  MiGuguel.Nucleo.Registro;

const
  TraceProfile = $02;

type
  TSqliteTraceV2 = function(ADb: Pointer; AMascara: Cardinal; ARetro: Pointer; AContexto: Pointer): Integer; cdecl;
  TSqliteSql = function(ASentencia: Pointer): PAnsiChar; cdecl;

var
  GCerrojo: TCriticalSection;
  GLista: TArray<TConsultaLenta>;
  GTotal: Integer;
  GTraceV2: TSqliteTraceV2;
  GSql: TSqliteSql;
  GCargadas: Boolean;

function Retrollamada(AMascara: Cardinal; AContexto, ASentencia, ANanos: Pointer): Integer; cdecl;
var
  LMs: Int64;
begin
  Result := 0;
  try
    if (AMascara <> TraceProfile) or (TCentinelaSql.UmbralMs <= 0) or (ANanos = nil) then
      Exit;
    LMs := PInt64(ANanos)^ div 1000000;
    if LMs < TCentinelaSql.UmbralMs then
      Exit;
    if Assigned(GSql) and (ASentencia <> nil) then
      TCentinelaSql.Anotar(UTF8ToString(GSql(ASentencia)), LMs)
    else
      TCentinelaSql.Anotar('(sin texto)', LMs);
  except
    // Dentro de SQLite no puede escapar ninguna excepción.
    on Exception do
      ;
  end;
end;

function CargarFunciones: Boolean;
var
  LModulo: HMODULE;
begin
  if not GCargadas then
  begin
    GCargadas := True;
    LModulo := GetModuleHandle('sqlite3.dll');
    if LModulo <> 0 then
    begin
      @GTraceV2 := GetProcAddress(LModulo, 'sqlite3_trace_v2');
      @GSql := GetProcAddress(LModulo, 'sqlite3_sql');
    end;
  end;
  Result := Assigned(GTraceV2);
end;

class procedure TCentinelaSql.Vigilar(AConexion: TFDConnection);
var
  LObjeto: TObject;
  LPuntero: Pointer;
begin
  try
    if (AConexion = nil) or not AConexion.Connected then
      Exit;
    GCerrojo.Enter;
    try
      if not CargarFunciones then
        Exit;
    finally
      GCerrojo.Leave;
    end;
    // CliObj es un Pointer al objeto del controlador (TSQLiteDatabase con SQLite); se copia sin moldeado inseguro.
    LPuntero := AConexion.CliObj;
    Move(LPuntero, LObjeto, SizeOf(Pointer));
    if LObjeto is TSQLiteDatabase then
      GTraceV2(TSQLiteDatabase(LObjeto).Handle, TraceProfile, @Retrollamada, nil);
  except
    on E: Exception do
      TRegistro.Aviso('Centinela de SQL lento: no se pudo enganchar (' + E.Message + ').');
  end;
end;

class procedure TCentinelaSql.Anotar(const ASql: string; AMs: Int64);
var
  LConsulta: TConsultaLenta;
  LLista: TArray<TConsultaLenta>;
  I: Integer;
begin
  LConsulta.Hora := Now;
  LConsulta.Ms := AMs;
  LConsulta.Hilo := TThread.CurrentThread.ThreadID;
  LConsulta.Sql := Copy(ASql.Replace(#13, ' ').Replace(#10, ' '), 1, MaxTextoSql);
  GCerrojo.Enter;
  try
    Inc(GTotal);
    // La más reciente primero; se descartan las más antiguas.
    SetLength(LLista, 1);
    LLista[0] := LConsulta;
    for I := 0 to Integer(Length(GLista)) - 1 do
      if Length(LLista) < MaxGuardadas then
        LLista := LLista + [GLista[I]];
    GLista := LLista;
  finally
    GCerrojo.Leave;
  end;
  TRegistro.Aviso(Format('SQL lento (%d ms, hilo %d): %s', [AMs, LConsulta.Hilo, Copy(LConsulta.Sql, 1, 300)]));
end;

class function TCentinelaSql.Ultimas: TArray<TConsultaLenta>;
begin
  GCerrojo.Enter;
  try
    Result := Copy(GLista);
  finally
    GCerrojo.Leave;
  end;
end;

class function TCentinelaSql.Total: Integer;
begin
  GCerrojo.Enter;
  try
    Result := GTotal;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TCentinelaSql.Reiniciar;
begin
  GCerrojo.Enter;
  try
    GLista := nil;
    GTotal := 0;
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;
  TCentinelaSql.UmbralMs := 2000;

finalization
  GCerrojo.Free;

end.
