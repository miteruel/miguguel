// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Ramas;

interface

uses
  FireDAC.Comp.Client;

type
  /// <summary>Una rama quitada del índice: no se vuelve a indexar hasta que se incluya otra vez.</summary>
  TRamaExcluida = record
    /// <summary>rowid de la fila de ramas_excluidas (identifica la rama sin enviar rutas desde el cliente).</summary>
    Id: Integer;
    Trabajo: string;
    Ruta: string;
  end;

  /// <summary>
  /// Ramas de un trabajo quitadas del índice. Solo toca la base de datos: los archivos del disco no se modifican.
  /// </summary>
  TRamas = class sealed
  strict private
    class function Contar(AConexion: TFDConnection; const ASql: string; const AValores: array of Variant): Integer; static;
  public
    /// <summary>Rutas en minúsculas de las ramas excluidas de un trabajo.</summary>
    class function Excluidas(AConexion: TFDConnection; ATrabajo: Integer): TArray<string>; static;
    /// <summary>True si la ruta (en cualquier capitalización) es una rama excluida o está dentro de una.</summary>
    class function EstaExcluida(const ARuta: string; const AExcluidas: TArray<string>): Boolean; static;
    /// <summary>Todas las ramas excluidas, de todos los trabajos.</summary>
    class function Listar(AConexion: TFDConnection): TArray<TRamaExcluida>; static;
    /// <summary>
    /// Quita la carpeta y todo lo que cuelga de ella del índice, y recuerda la exclusión. Devuelve los archivos
    /// quitados, o -1 si no se puede (AMensaje explica por qué). No borra nada del disco.
    /// </summary>
    class function Quitar(AConexion: TFDConnection; ACarpeta: Integer; out AMensaje: string): Integer; static;
    /// <summary>
    /// Lo que quitaría Quitar, sin cambiar nada: ruta de la carpeta, nombre del trabajo y archivos de la rama.
    /// Devuelve -1 y AMensaje si no se puede quitar.
    /// </summary>
    class function Describir(AConexion: TFDConnection; ACarpeta: Integer; out ARuta, ATrabajo, AMensaje: string): Integer; static;
    /// <summary>Quita una exclusión. La siguiente indexación volverá a leer esa rama. True si existía.</summary>
    class function Incluir(AConexion: TFDConnection; AId: Integer): Boolean; static;
    /// <summary>
    /// False si el archivo ya no está en el índice. Los pasos que llaman a un modelo leen su lista al empezar y tardan: si
    /// mientras tanto se quita una rama, guardar lo de un archivo borrado incumple la clave externa y tiraba el trabajo
    /// entero. Quien vaya a guardar lo pregunta con el lock tomado, y si es False se lo salta.
    /// </summary>
    class function SigueArchivo(AConexion: TFDConnection; AId: Integer): Boolean; static;
    /// <summary>Como SigueArchivo, para una carpeta.</summary>
    class function SigueCarpeta(AConexion: TFDConnection; AId: Integer): Boolean; static;
    /// <summary>Como SigueArchivo, para un fragmento.</summary>
    class function SigueFragmento(AConexion: TFDConnection; AId: Integer): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Datos.Conexion;

class function TRamas.Contar(AConexion: TFDConnection; const ASql: string; const AValores: array of Variant): Integer;
var
  LConsulta: TFDQuery;
begin
  // Un TFDQuery por consulta con parámetros distintos (CLAUDE.md).
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open(ASql, AValores);
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TRamas.SigueArchivo(AConexion: TFDConnection; AId: Integer): Boolean;
begin
  Result := Contar(AConexion, 'SELECT COUNT(*) FROM archivos WHERE id = ?', [AId]) > 0;
end;

class function TRamas.SigueCarpeta(AConexion: TFDConnection; AId: Integer): Boolean;
begin
  Result := Contar(AConexion, 'SELECT COUNT(*) FROM carpetas WHERE id = ?', [AId]) > 0;
end;

class function TRamas.SigueFragmento(AConexion: TFDConnection; AId: Integer): Boolean;
begin
  Result := Contar(AConexion, 'SELECT COUNT(*) FROM fragmentos WHERE id = ?', [AId]) > 0;
end;

class function TRamas.Excluidas(AConexion: TFDConnection; ATrabajo: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT ruta_minusculas FROM ramas_excluidas WHERE trabajo_id = ?', [ATrabajo]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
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

class function TRamas.EstaExcluida(const ARuta: string; const AExcluidas: TArray<string>): Boolean;
var
  LRuta: string;
  I: Integer;
begin
  Result := False;
  LRuta := TRutas.Minusculas(ARuta);
  for I := 0 to Integer(High(AExcluidas)) do
    if (LRuta = AExcluidas[I]) or LRuta.StartsWith(IncludeTrailingPathDelimiter(AExcluidas[I])) then
      Exit(True);
end;

class function TRamas.Listar(AConexion: TFDConnection): TArray<TRamaExcluida>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRamaExcluida>;
  LRama: TRamaExcluida;
begin
  LLista := TList<TRamaExcluida>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT r.rowid, t.nombre, r.ruta_minusculas FROM ramas_excluidas r ' +
      'JOIN trabajos t ON t.id = r.trabajo_id ORDER BY t.nombre, r.ruta_minusculas');
    while not LConsulta.Eof do
    begin
      LRama.Id := LConsulta.Fields[0].AsInteger;
      LRama.Trabajo := LConsulta.Fields[1].AsString;
      LRama.Ruta := LConsulta.Fields[2].AsString;
      LLista.Add(LRama);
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

class function TRamas.Quitar(AConexion: TFDConnection; ACarpeta: Integer; out AMensaje: string): Integer;
var
  LConsulta: TFDQuery;
  LRuta, LRaiz, LPrefijo: string;
  LTrabajo: Integer;
begin
  Result := -1;
  AMensaje := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT c.ruta, c.trabajo_id, t.ruta_raiz FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id ' +
      'WHERE c.id = ?', [ACarpeta]);
    if LConsulta.Eof then
    begin
      AMensaje := Tr('La carpeta no está en el índice.');
      LConsulta.Close;
      Exit;
    end;
    LRuta := LConsulta.Fields[0].AsString;
    LTrabajo := LConsulta.Fields[1].AsInteger;
    LRaiz := LConsulta.Fields[2].AsString;
    LConsulta.Close;

    if SameText(LRuta, LRaiz) then
    begin
      AMensaje := Tr('Es la raíz del trabajo: para quitarla, elimina el trabajo.');
      Exit;
    end;

    LPrefijo := TRutas.Minusculas(IncludeTrailingPathDelimiter(LRuta));
    Result := Contar(AConexion, 'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND substr(ruta_minusculas, 1, ?) = ?',
      [LTrabajo, Length(LPrefijo), LPrefijo]);

    // La exclusión va antes de borrar: si algo falla, la rama no vuelve a entrar en la siguiente indexación.
    AConexion.ExecSQL('INSERT OR IGNORE INTO ramas_excluidas (trabajo_id, ruta_minusculas) VALUES (?, ?)',
      [LTrabajo, TRutas.Minusculas(LRuta)]);
    // Borrar la carpeta arrastra en cascada a sus subcarpetas y archivos; los triggers limpian las tablas FTS.
    AConexion.ExecSQL('DELETE FROM carpetas WHERE id = ?', [ACarpeta]);
    // num_archivos cuenta los archivos directos de cada carpeta: se recalcula para el trabajo.
    AConexion.ExecSQL('UPDATE carpetas SET num_archivos = (SELECT COUNT(*) FROM archivos a WHERE a.carpeta_id = carpetas.id) ' +
      'WHERE trabajo_id = ?', [LTrabajo]);
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TRamas.Describir(AConexion: TFDConnection; ACarpeta: Integer; out ARuta, ATrabajo, AMensaje: string): Integer;
var
  LConsulta: TFDQuery;
  LRaiz, LPrefijo: string;
  LTrabajo: Integer;
begin
  Result := -1;
  ARuta := '';
  ATrabajo := '';
  AMensaje := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT c.ruta, c.trabajo_id, t.ruta_raiz, t.nombre FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id ' +
      'WHERE c.id = ?', [ACarpeta]);
    if LConsulta.Eof then
      AMensaje := Tr('La carpeta no está en el índice.')
    else
    begin
      ARuta := LConsulta.Fields[0].AsString;
      LTrabajo := LConsulta.Fields[1].AsInteger;
      LRaiz := LConsulta.Fields[2].AsString;
      ATrabajo := LConsulta.Fields[3].AsString;
      if SameText(ARuta, LRaiz) then
        AMensaje := Tr('Es la raíz del trabajo: para quitarla, elimina el trabajo.')
      else
      begin
        LPrefijo := TRutas.Minusculas(IncludeTrailingPathDelimiter(ARuta));
        // Otra consulta con parámetros distintos: Contar usa su propio TFDQuery.
        Result := Contar(AConexion, 'SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND substr(ruta_minusculas, 1, ?) = ?',
          [LTrabajo, Length(LPrefijo), LPrefijo]);
      end;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TRamas.Incluir(AConexion: TFDConnection; AId: Integer): Boolean;
begin
  Result := Contar(AConexion, 'SELECT COUNT(*) FROM ramas_excluidas WHERE rowid = ?', [AId]) > 0;
  if Result then
  begin
    TFabricaConexiones.Bloquear;
    try
      AConexion.ExecSQL('DELETE FROM ramas_excluidas WHERE rowid = ?', [AId]);
    finally
      TFabricaConexiones.Desbloquear;
    end;
  end;
end;

end.
