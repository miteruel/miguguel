// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Decisiones;

interface

uses
  System.SysUtils;

type
  /// <summary>Una decisión del equipo sobre un archivo: por qué cambió o por qué se deja como está.</summary>
  TDecision = record
    Id: Integer;
    Ruta: string;
    Texto: string;
    Autor: string;
    Creada: string;
    /// <summary>De qué encargo salió, o 0: no salió de ninguno o ya se borró.</summary>
    Encargo: Integer;
  end;

  /// <summary>
  /// Diario de decisiones: qué se decidió sobre un archivo y por qué. Se guarda en la base de datos y se ancla a la
  /// ruta, como las notas, así que sobrevive a vaciar y reindexar. Solo guarda lo que alguien escribe; nunca extrae
  /// nada de las conversaciones. Cada método toma el lock de la conexión compartida.
  /// </summary>
  TDecisiones = class sealed
  public const
    MaxTexto = 2000;
    MaxAutor = 60;
    MaxRecientes = 50;
  public
    /// <summary>Guarda una decisión. Lanza EArgumentException si el texto está vacío. Devuelve el id.</summary>
    class function Agregar(const ARuta, ATexto, AAutor: string; AEncargo: Integer = 0): Integer; static;
    /// <summary>
    /// Si quien pide la decisión puede firmar con ese nombre. Sin autor, sí. Un nombre de sesión con token exige
    /// su token. El nombre «auditor (...)» lo usa solo el auditor, así que nadie más puede firmar con él.
    /// </summary>
    class function AutorPermitido(const AAutor, AToken: string): Boolean; static;
    class procedure Eliminar(AId: Integer); static;
    /// <summary>Decisiones de una ruta, de la más reciente a la más antigua.</summary>
    class function DeArchivo(const ARuta: string): TArray<TDecision>; static;
    /// <summary>Las decisiones más recientes de todo el índice.</summary>
    class function Recientes: TArray<TDecision>; static;
    /// <summary>Las que se guardaron desde un encargo, de la más antigua a la más reciente.</summary>
    class function DeEncargo(AEncargo: Integer): TArray<TDecision>; static;
    /// <summary>Decisiones de los archivos dentro de una carpeta, de la más reciente a la más antigua.</summary>
    class function DeRaiz(const ARaiz: string; ALimite: Integer): TArray<TDecision>; static;
    /// <summary>Todas las decisiones, de la más antigua a la más reciente (para exportarlas en orden).</summary>
    class function Todas: TArray<TDecision>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion;

const
  CamposDecision = 'id, ruta, texto, autor, creada, encargo';
  PrefijoAuditor = 'auditor (';

function Ahora: string;
begin
  Result := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
end;

function LeerDecision(AConsulta: TFDQuery): TDecision;
begin
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Ruta := AConsulta.Fields[1].AsString;
  Result.Texto := AConsulta.Fields[2].AsString;
  Result.Autor := AConsulta.Fields[3].AsString;
  Result.Creada := AConsulta.Fields[4].AsString;
  Result.Encargo := AConsulta.Fields[5].AsInteger;
end;

class function TDecisiones.AutorPermitido(const AAutor, AToken: string): Boolean;
var
  LAutor: string;
begin
  LAutor := Trim(AAutor);
  if LAutor = '' then
    Exit(True);
  if StartsText(PrefijoAuditor, LAutor) then
    Exit(False);
  Result := TBuzon.Autoriza(LAutor, Trim(AToken));
end;

class function TDecisiones.Agregar(const ARuta, ATexto, AAutor: string; AEncargo: Integer): Integer;
var
  LTexto, LAutor: string;
  LConsulta: TFDQuery;
begin
  LTexto := Trim(ATexto);
  if LTexto = '' then
    raise EArgumentException.Create(Tr('La decisión está vacía.'));
  if Length(LTexto) > MaxTexto then
    LTexto := Copy(LTexto, 1, MaxTexto);
  LAutor := Trim(AAutor);
  if Length(LAutor) > MaxAutor then
    LAutor := Copy(LAutor, 1, MaxAutor);

  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL(
      'INSERT INTO decisiones (ruta, ruta_minusculas, texto, autor, creada, encargo) VALUES (?, ?, ?, ?, ?, NULLIF(?, 0))',
      [ARuta, TRutas.Minusculas(ARuta), LTexto, LAutor, Ahora, AEncargo]);
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT last_insert_rowid()');
      Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class procedure TDecisiones.Eliminar(AId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.ExecSQL('DELETE FROM decisiones WHERE id = ?', [AId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TDecisiones.DeArchivo(const ARuta: string): TArray<TDecision>;
var
  LConsulta: TFDQuery;
  LLista: TList<TDecision>;
begin
  LLista := TList<TDecision>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + CamposDecision + ' FROM decisiones WHERE ruta_minusculas = ? ORDER BY id DESC',
      [TRutas.Minusculas(ARuta)]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LeerDecision(LConsulta));
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDecisiones.DeEncargo(AEncargo: Integer): TArray<TDecision>;
var
  LConsulta: TFDQuery;
begin
  Result := nil;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + CamposDecision + ' FROM decisiones WHERE encargo = ? ORDER BY id', [AEncargo]);
    while not LConsulta.Eof do
    begin
      Result := Result + [LeerDecision(LConsulta)];
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

/// <summary>Escapa % y _ para usarlos con LIKE ... ESCAPE '~'.</summary>
function EscaparLike(const ATexto: string): string;
begin
  Result := StringReplace(ATexto, '~', '~~', [rfReplaceAll]);
  Result := StringReplace(Result, '%', '~%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', '~_', [rfReplaceAll]);
end;

class function TDecisiones.DeRaiz(const ARaiz: string; ALimite: Integer): TArray<TDecision>;
var
  LConsulta: TFDQuery;
  LLista: TList<TDecision>;
begin
  LLista := TList<TDecision>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + CamposDecision + ' FROM decisiones WHERE ruta_minusculas LIKE ? ESCAPE ''~'' ' +
      'ORDER BY id DESC LIMIT ' + IntToStr(ALimite),
      [EscaparLike(TRutas.Minusculas(IncludeTrailingPathDelimiter(ARaiz))) + '%']);
    while not LConsulta.Eof do
    begin
      LLista.Add(LeerDecision(LConsulta));
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDecisiones.Todas: TArray<TDecision>;
var
  LConsulta: TFDQuery;
  LLista: TList<TDecision>;
begin
  LLista := TList<TDecision>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + CamposDecision + ' FROM decisiones ORDER BY id');
    while not LConsulta.Eof do
    begin
      LLista.Add(LeerDecision(LConsulta));
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDecisiones.Recientes: TArray<TDecision>;
var
  LConsulta: TFDQuery;
  LLista: TList<TDecision>;
begin
  LLista := TList<TDecision>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT ' + CamposDecision + ' FROM decisiones ORDER BY id DESC LIMIT ' + IntToStr(MaxRecientes));
    while not LConsulta.Eof do
    begin
      LLista.Add(LeerDecision(LConsulta));
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

end.
