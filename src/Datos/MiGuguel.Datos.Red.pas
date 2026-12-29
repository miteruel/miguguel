// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Red;

interface

uses
  System.JSON;

type
  /// <summary>
  /// Avisos de indexación para las parejas. Se registra cada trabajo visible que termina, con un id creciente: la
  /// pareja pide «lo que haya después de mi último id» y no pierde avisos.
  /// </summary>
  TRedEventos = class sealed
  public
    /// <summary>Registra el fin de la indexación de un trabajo, si es visible. No lanza excepciones.</summary>
    class procedure RegistrarTrabajo(ATrabajoId: Integer); static;
    /// <summary>Como RegistrarTrabajo, pero devuelve si se registró y los datos del aviso (para difundirlo).</summary>
    class function RegistrarTrabajoOut(ATrabajoId: Integer; out ANombre, AEstado, ACreado: string): Boolean; static;
    /// <summary>Avisos con id mayor que AId, como máximo 100, en orden. Cada uno: id, creado, trabajo y estado.</summary>
    class function Desde(AId: Integer): TJSONArray; static;
    /// <summary>Último aviso que ya se entregó a una pareja (0 si ninguno).</summary>
    class function Cursor(const APareja: string): Integer; static;
    class procedure GuardarCursor(const APareja: string; AId: Integer); static;
  end;

  /// <summary>
  /// Avisos que las parejas han enviado o que se han pedido con avisos_parejas. Cada uno aparece una sola vez
  /// (pareja, trabajo y fecha) aunque llegue por dos caminos.
  /// </summary>
  TRedAvisos = class sealed
  public
    class procedure Recibir(const APareja, ATrabajo, AEstado, ACreado: string); static;
    /// <summary>Avisos no leídos (como máximo 200) y los marca como leídos.</summary>
    class function Pendientes: TJSONArray; static;
  end;

  /// <summary>
  /// Fallos de la suite de pruebas por trabajo, para comparar entre ordenadores. Solo se guardan los nombres que
  /// fallan: si una prueba falla aquí y allí no, el problema suele ser del entorno.
  /// </summary>
  TRedPruebas = class sealed
  public
    const
      MaxFallos = 5000;
      MaxNombre = 300;
  public
    /// <summary>
    /// Sustituye los fallos guardados del trabajo. Devuelve cuántos se guardaron, o -1 si el trabajo no existe o
    /// no es visible.
    /// </summary>
    class function Reemplazar(const ATrabajo: string; const AFallos: TArray<string>): Integer; static;
    /// <summary>Nombres de las pruebas que fallan en el trabajo, ordenados. Vacío si no es visible.</summary>
    class function Fallos(const ATrabajo: string): TArray<string>; static;
  end;

  /// <summary>
  /// Huella de las unidades de un trabajo: el hash del archivo (para ver copias idénticas) y el hash de su sección
  /// interface (para ver si dos ordenadores tienen versiones con interfaces distintas). No se envía código.
  /// </summary>
  TRedUnidades = class sealed
  public
    /// <summary>Huellas de los archivos .pas del trabajo visible. Cada una: unidad, archivo, hash_archivo y hash_interfaz.</summary>
    class function Lista(const ATrabajo: string): TJSONArray; static;
  end;

  /// <summary>Reclamos de archivos hechos en los últimos días, con la sesión y los minutos desde el reclamo.</summary>
  TRedReclamos = class sealed
  public
    class function Lista: TJSONArray; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Hash,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  DiasReclamos = 1;

/// <summary>Consulta nueva: un TFDQuery por consulta. El llamador tiene el lock y libera el resultado.</summary>
function Consultar(const ASql: string; const AParams: array of Variant): TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  try
    Result.Connection := TFabricaConexiones.Conexion;
    Result.Open(ASql, AParams);
  except
    Result.Free;
    raise;
  end;
end;

/// <summary>Id y raíz de un trabajo visible por su nombre. False si no existe o está oculto.</summary>
function TrabajoVisible(const ANombre: string; out AId: Integer; out ARaiz: string): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  AId := 0;
  ARaiz := '';
  for LTrabajo in TRepositorioTrabajos.Listar(TFabricaConexiones.Conexion) do
    if LTrabajo.Visible and SameText(LTrabajo.Nombre, ANombre) then
    begin
      AId := LTrabajo.Id;
      ARaiz := LTrabajo.RutaRaiz;
      Exit(True);
    end;
end;

function HashTexto(const ATexto: string): string;
var
  LHash: THashSHA2;
begin
  // THashSHA2 es un registro: no se libera.
  LHash := THashSHA2.Create;
  LHash.Update(TEncoding.UTF8.GetBytes(ATexto));
  Result := LHash.HashAsString;
end;

{ TRedEventos }

class procedure TRedEventos.RegistrarTrabajo(ATrabajoId: Integer);
var
  LNombre, LEstado, LCreado: string;
begin
  RegistrarTrabajoOut(ATrabajoId, LNombre, LEstado, LCreado);
end;

class function TRedEventos.RegistrarTrabajoOut(ATrabajoId: Integer; out ANombre, AEstado, ACreado: string): Boolean;
var
  LTrabajo: TTrabajo;
begin
  Result := False;
  ANombre := '';
  AEstado := '';
  ACreado := '';
  // Un fallo aquí no debe afectar al cierre del hilo de indexación: por eso va todo dentro de un try.
  try
    LTrabajo := TRepositorioTrabajos.Obtener(TFabricaConexiones.Conexion, ATrabajoId);
    if not LTrabajo.Visible then
      Exit;
    ACreado := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
    TFabricaConexiones.Bloquear;
    try
      TFabricaConexiones.Conexion.ExecSQL('INSERT INTO gugu_eventos (creado, trabajo, estado) VALUES (?, ?, ?)',
        [ACreado, LTrabajo.Nombre, LTrabajo.Estado]);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    ANombre := LTrabajo.Nombre;
    AEstado := LTrabajo.Estado;
    Result := True;
  except
    on E: Exception do
      ; // El aviso es secundario: se pierde antes que romper la indexación.
  end;
end;


class function TRedEventos.Desde(AId: Integer): TJSONArray;
var
  LConsulta: TFDQuery;
  LObjeto: TJSONObject;
begin
  Result := TJSONArray.Create;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := Consultar('SELECT id, creado, trabajo, estado FROM gugu_eventos WHERE id > ? ORDER BY id LIMIT 100',
      [AId]);
    try
      while not LConsulta.Eof do
      begin
        LObjeto := TJSONObject.Create;
        LObjeto.AddPair('id', TJSONNumber.Create(LConsulta.Fields[0].AsInteger));
        LObjeto.AddPair('creado', LConsulta.Fields[1].AsString);
        LObjeto.AddPair('trabajo', LConsulta.Fields[2].AsString);
        LObjeto.AddPair('estado', LConsulta.Fields[3].AsString);
        Result.AddElement(LObjeto);
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TRedEventos.Cursor(const APareja: string): Integer;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := Consultar('SELECT valor FROM ajustes_internos WHERE clave = ?', ['gugu.cursor.' + LowerCase(APareja)]);
    try
      if not LConsulta.Eof then
        Result := StrToIntDef(LConsulta.Fields[0].AsString, 0);
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TRedEventos.GuardarCursor(const APareja: string; AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR REPLACE INTO ajustes_internos (clave, valor) VALUES (?, ?)',
      ['gugu.cursor.' + LowerCase(APareja), IntToStr(AId)]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

{ TRedAvisos }

class procedure TRedAvisos.Recibir(const APareja, ATrabajo, AEstado, ACreado: string);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('INSERT OR IGNORE INTO avisos_recibidos (pareja, trabajo, estado, creado, leido) VALUES (?, ?, ?, ?, 0)',
      [APareja, ATrabajo, AEstado, ACreado]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TRedAvisos.Pendientes: TJSONArray;
var
  LConsulta: TFDQuery;
  LObjeto: TJSONObject;
  LMayor: Int64;
begin
  Result := TJSONArray.Create;
  LMayor := 0;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := Consultar('SELECT id, pareja, trabajo, estado, creado FROM avisos_recibidos WHERE leido = 0 ORDER BY id LIMIT 200', []);
    try
      while not LConsulta.Eof do
      begin
        LObjeto := TJSONObject.Create;
        LObjeto.AddPair('id', TJSONNumber.Create(LConsulta.Fields[0].AsLargeInt));
        LObjeto.AddPair('pareja', LConsulta.Fields[1].AsString);
        LObjeto.AddPair('trabajo', LConsulta.Fields[2].AsString);
        LObjeto.AddPair('estado', LConsulta.Fields[3].AsString);
        LObjeto.AddPair('creado', LConsulta.Fields[4].AsString);
        Result.AddElement(LObjeto);
        LMayor := LConsulta.Fields[0].AsLargeInt;
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
    if LMayor > 0 then
      TFabricaConexiones.Conexion.ExecSQL('UPDATE avisos_recibidos SET leido = 1 WHERE leido = 0 AND id <= ?', [LMayor]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

{ TRedPruebas }

class function TRedPruebas.Reemplazar(const ATrabajo: string; const AFallos: TArray<string>): Integer;
var
  LId: Integer;
  LRaiz, LNombre: string;
  LGuardados: Integer;
begin
  if not TrabajoVisible(ATrabajo, LId, LRaiz) then
    Exit(-1);
  LGuardados := 0;
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM pruebas_fallos WHERE trabajo_id = ?', [LId]);
    for LNombre in AFallos do
    begin
      if LGuardados >= MaxFallos then
        Break;
      if (Trim(LNombre) = '') or (Length(LNombre) > MaxNombre) then
        Continue;
      TFabricaConexiones.Conexion.ExecSQL('INSERT INTO pruebas_fallos (trabajo_id, nombre, registrado) VALUES (?, ?, ?)',
        [LId, Trim(LNombre), FormatDateTime('yyyy-mm-dd hh:nn:ss', Now)]);
      Inc(LGuardados);
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
  Result := LGuardados;
end;

class function TRedPruebas.Fallos(const ATrabajo: string): TArray<string>;
var
  LId: Integer;
  LRaiz: string;
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  SetLength(Result, 0);
  if not TrabajoVisible(ATrabajo, LId, LRaiz) then
    Exit;
  LLista := TList<string>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := Consultar('SELECT nombre FROM pruebas_fallos WHERE trabajo_id = ? ORDER BY nombre', [LId]);
      try
        while not LConsulta.Eof do
        begin
          LLista.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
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

{ TRedUnidades }

class function TRedUnidades.Lista(const ATrabajo: string): TJSONArray;
var
  LId: Integer;
  LRaiz: string;
  LArchivos, LSimbolos: TFDQuery;
  LObjeto: TJSONObject;
  LRuta, LRelativa, LInterfaz, LLinea: string;
  LTexto: TStringBuilder;
begin
  Result := TJSONArray.Create;
  if not TrabajoVisible(ATrabajo, LId, LRaiz) then
    Exit;
  TFabricaConexiones.Bloquear;
  try
    LArchivos := Consultar('SELECT id, ruta, COALESCE(hash, '''') FROM archivos WHERE trabajo_id = ? AND extension = ? ORDER BY ruta',
      [LId, 'pas']);
    try
      while not LArchivos.Eof do
      begin
        LRuta := LArchivos.Fields[1].AsString;
        LTexto := TStringBuilder.Create;
        try
          LSimbolos := Consultar('SELECT tipo, nombre, COALESCE(firma, '''') FROM simbolos ' +
            'WHERE archivo_id = ? AND publico = 1 ORDER BY tipo, nombre, firma', [LArchivos.Fields[0].AsInteger]);
          try
            while not LSimbolos.Eof do
            begin
              LLinea := LSimbolos.Fields[0].AsString + '|' + LSimbolos.Fields[1].AsString + '|' +
                LSimbolos.Fields[2].AsString;
              LTexto.AppendLine(LLinea);
              LSimbolos.Next;
            end;
          finally
            LSimbolos.Free;
          end;
          LInterfaz := HashTexto(LTexto.ToString);
        finally
          LTexto.Free;
        end;
        if StartsText(IncludeTrailingPathDelimiter(LRaiz), LRuta) then
          LRelativa := Copy(LRuta, Length(IncludeTrailingPathDelimiter(LRaiz)) + 1, MaxInt)
        else
          LRelativa := LRuta;
        LObjeto := TJSONObject.Create;
        LObjeto.AddPair('unidad', LowerCase(ChangeFileExt(ExtractFileName(LRuta), '')));
        LObjeto.AddPair('archivo', LRelativa);
        LObjeto.AddPair('hash_archivo', LArchivos.Fields[2].AsString);
        LObjeto.AddPair('hash_interfaz', LInterfaz);
        Result.AddElement(LObjeto);
        LArchivos.Next;
      end;
    finally
      LArchivos.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

{ TRedReclamos }

class function TRedReclamos.Lista: TJSONArray;
var
  LConsulta: TFDQuery;
  LObjeto: TJSONObject;
  LAhora: Double;
begin
  Result := TJSONArray.Create;
  LAhora := Now;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := Consultar('SELECT ruta, sesion, fecha FROM reclamos WHERE fecha > ? ORDER BY fecha DESC',
      [LAhora - DiasReclamos]);
    try
      while not LConsulta.Eof do
      begin
        LObjeto := TJSONObject.Create;
        LObjeto.AddPair('ruta', LConsulta.Fields[0].AsString);
        LObjeto.AddPair('sesion', LConsulta.Fields[1].AsString);
        LObjeto.AddPair('minutos', TJSONNumber.Create(Round((LAhora - LConsulta.Fields[2].AsFloat) * 1440)));
        Result.AddElement(LObjeto);
        LConsulta.Next;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
