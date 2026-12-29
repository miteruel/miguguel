// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Enlaces;

// Base de enlaces útiles: un archivo SQLite propio (datos\enlaces.db), aparte de la base del índice. Guarda temas, secciones
// y enlaces con su descripción, sus instrucciones y su resumen. La primera vez se siembra con los enlaces de
// MiGuguel.Nucleo.Enlaces; después todo se edita aquí. Tiene su propio conexión y su propio cerrojo: no toca la base del
// índice ni su cerrojo.

interface

type
  TEnlaceDb = record
    Id: Integer;
    Url: string;
    Titulo: string;
    Descripcion: string;
    Instrucciones: string;
    Resumen: string;
    /// <summary>semilla (de MiGuguel), manual (lo escribió alguien) o indexado (lo resumió el indexador).</summary>
    Origen: string;
    Tema: string;
    Seccion: string;
  end;

  TSeccionDb = record
    Id: Integer;
    Titulo: string;
    /// <summary>Las secciones van por este número y, con el mismo, por el título.</summary>
    Orden: Integer;
    Enlaces: TArray<TEnlaceDb>;
  end;

  TEnlacesDb = class sealed
  public
    /// <summary>Abre (y crea o actualiza el esquema) la base en ARuta. Si ya está abierta, no hace nada.</summary>
    class procedure Abrir(const ARuta: string);
    class procedure Cerrar;
    class function EstaAbierta: Boolean;
    /// <summary>Secciones de un tema, con sus enlaces. Vacío si el tema no tiene ninguno.</summary>
    class function Secciones(const ATema: string): TArray<TSeccionDb>;
    /// <summary>Un enlace por su identificador. False si no existe.</summary>
    class function Buscar(AId: Integer; out AEnlace: TEnlaceDb): Boolean;
    /// <summary>
    /// Crea (AId = 0) o cambia (AId > 0) un enlace. La sección se crea si no existe; sin título, «Añadidos». Devuelve el
    /// identificador, o 0 con AError si la dirección ya existe en otro enlace.
    /// </summary>
    class function Guardar(AId: Integer; const ATema, ASeccion, AUrl, ATitulo, ADescripcion, AInstrucciones, AResumen,
      AOrigen: string; out AError: string): Integer; static;
    class function Borrar(AId: Integer): Boolean;
    /// <summary>Número de enlaces guardados.</summary>
    class function Cuantos: Integer;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.SysUtils,
  System.SyncObjs,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Nucleo.Enlaces;

const
  SeccionPorDefecto = 'Añadidos';
  OrdenDestacada = -1;

var
  GConexion: TFDConnection = nil;
  GCerrojo: TCriticalSection = nil;

function Consulta(const ASql: string; const AParametros: array of Variant): TFDQuery;
begin
  Result := TFDQuery.Create(nil);
  try
    Result.Connection := GConexion;
    Result.Open(ASql, AParametros);
  except
    Result.Free;
    raise;
  end;
end;

procedure Ejecutar(const ASql: string; const AParametros: array of Variant);
begin
  GConexion.ExecSQL(ASql, AParametros);
end;

function LeerEnlace(AConsulta: TFDQuery): TEnlaceDb;
begin
  Result := Default(TEnlaceDb);
  Result.Id := AConsulta.Fields[0].AsInteger;
  Result.Url := AConsulta.Fields[1].AsString;
  Result.Titulo := AConsulta.Fields[2].AsString;
  Result.Descripcion := AConsulta.Fields[3].AsString;
  Result.Instrucciones := AConsulta.Fields[4].AsString;
  Result.Resumen := AConsulta.Fields[5].AsString;
  Result.Origen := AConsulta.Fields[6].AsString;
  Result.Tema := AConsulta.Fields[7].AsString;
  Result.Seccion := AConsulta.Fields[8].AsString;
end;

const
  SelectEnlace = 'SELECT e.id, e.url, e.titulo, e.descripcion, e.instrucciones, e.resumen, e.origen, s.tema, s.titulo ' +
    'FROM enlaces e JOIN secciones s ON s.id = e.seccion_id';
  // Igual, con el identificador de la sección como columna 10 (para agrupar por sección).
  SelectEnlaceConSeccion = 'SELECT e.id, e.url, e.titulo, e.descripcion, e.instrucciones, e.resumen, e.origen, s.tema, s.titulo, s.id ' +
    'FROM enlaces e JOIN secciones s ON s.id = e.seccion_id';

/// <summary>
/// Añade los enlaces de semilla que todavía no se aplicaron a esta base. Cada enlace de semilla se apunta en
/// semillas_aplicadas: lo que se quita después no vuelve, pero los enlaces nuevos de semilla sí aparecen al abrir.
/// </summary>
procedure Sembrar;
var
  LTema: string;
  LSeccion: TSeccionEnlaces;
  LEnlace: TEnlace;
  LConsulta: TFDQuery;
  LSeccionId, LOrden: Integer;
  LAplicada, LExiste: Boolean;
begin
  GConexion.StartTransaction;
  try
    for LEnlace in TEnlaces.Retirados do
      Ejecutar('DELETE FROM enlaces WHERE url = ? AND origen = ''semilla'' AND titulo = ? AND descripcion = ? ' +
        'AND instrucciones = '''' AND resumen = ''''', [LEnlace.Url, LEnlace.Titulo, LEnlace.Descripcion]);
    for LTema in TEnlaces.Temas do
      for LSeccion in TEnlaces.Secciones(LTema) do
        for LEnlace in LSeccion.Enlaces do
        begin
          LConsulta := Consulta('SELECT COUNT(*) FROM semillas_aplicadas WHERE url = ?', [LEnlace.Url]);
          try
            LAplicada := LConsulta.Fields[0].AsInteger > 0;
          finally
            LConsulta.Free;
          end;
          if not LAplicada then
          begin
            // Si la dirección ya está (de una versión anterior de la semilla), solo se apunta como aplicada.
            LConsulta := Consulta('SELECT COUNT(*) FROM enlaces WHERE url = ?', [LEnlace.Url]);
            try
              LExiste := LConsulta.Fields[0].AsInteger > 0;
            finally
              LConsulta.Free;
            end;
            if not LExiste then
            begin
              LOrden := 0;
              if LSeccion.Destacada then
                LOrden := OrdenDestacada;
              Ejecutar('INSERT OR IGNORE INTO secciones (tema, titulo, orden) VALUES (?, ?, ?)', [LTema, LSeccion.Titulo, LOrden]);
              LConsulta := Consulta('SELECT id FROM secciones WHERE tema = ? AND titulo = ?', [LTema, LSeccion.Titulo]);
              try
                LSeccionId := LConsulta.Fields[0].AsInteger;
              finally
                LConsulta.Free;
              end;
              Ejecutar('INSERT INTO enlaces (seccion_id, url, titulo, descripcion, origen, actualizado) ' +
                'VALUES (?, ?, ?, ?, ''semilla'', ?)', [LSeccionId, LEnlace.Url, LEnlace.Titulo, LEnlace.Descripcion,
                FormatDateTime('yyyy-mm-dd', Now)]);
            end;
            Ejecutar('INSERT OR IGNORE INTO semillas_aplicadas (url) VALUES (?)', [LEnlace.Url]);
          end;
        end;
    GConexion.Commit;
  except
    GConexion.Rollback;
    raise;
  end;
end;

class procedure TEnlacesDb.Abrir(const ARuta: string);
var
  LCarpeta: string;
begin
  GCerrojo.Enter;
  try
    if GConexion <> nil then
      Exit;
    LCarpeta := ExtractFilePath(ARuta);
    if LCarpeta <> '' then
      ForceDirectories(LCarpeta);
    GConexion := TFDConnection.Create(nil);
    try
    GConexion.DriverName := 'SQLite';
    GConexion.LoginPrompt := False;
    GConexion.Params.Database := ARuta;
    GConexion.Connected := True;
    GConexion.ExecSQL('PRAGMA foreign_keys = ON');
    GConexion.ExecSQL('CREATE TABLE IF NOT EXISTS meta (clave TEXT PRIMARY KEY, valor TEXT NOT NULL)');
    GConexion.ExecSQL('CREATE TABLE IF NOT EXISTS semillas_aplicadas (url TEXT PRIMARY KEY)');
    GConexion.ExecSQL('CREATE TABLE IF NOT EXISTS secciones (id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
      'tema TEXT NOT NULL, titulo TEXT NOT NULL, orden INTEGER NOT NULL DEFAULT 0, UNIQUE (tema, titulo))');
    GConexion.ExecSQL('CREATE TABLE IF NOT EXISTS enlaces (id INTEGER PRIMARY KEY AUTOINCREMENT, ' +
      'seccion_id INTEGER NOT NULL REFERENCES secciones(id) ON DELETE CASCADE, url TEXT NOT NULL UNIQUE, ' +
      'titulo TEXT NOT NULL, descripcion TEXT NOT NULL DEFAULT '''', instrucciones TEXT NOT NULL DEFAULT '''', ' +
      'resumen TEXT NOT NULL DEFAULT '''', origen TEXT NOT NULL DEFAULT ''manual'', actualizado TEXT NOT NULL DEFAULT '''')');
    GConexion.ExecSQL('CREATE INDEX IF NOT EXISTS ix_enlaces_seccion ON enlaces(seccion_id)');
    Sembrar;
    except
      FreeAndNil(GConexion);
      raise;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class procedure TEnlacesDb.Cerrar;
begin
  GCerrojo.Enter;
  try
    FreeAndNil(GConexion);
  finally
    GCerrojo.Leave;
  end;
end;

class function TEnlacesDb.EstaAbierta: Boolean;
begin
  Result := GConexion <> nil;
end;

class function TEnlacesDb.Secciones(const ATema: string): TArray<TSeccionDb>;
var
  LConsulta: TFDQuery;
  LLista: TList<TSeccionDb>;
  LSeccion: TSeccionDb;
  LEnlaces: TList<TEnlaceDb>;
  LPorSeccion: TDictionary<Integer, TList<TEnlaceDb>>;
  LEnlace: TEnlaceDb;
  LPar: TPair<Integer, TList<TEnlaceDb>>;
  LIdSeccion, I: Integer;
begin
  Result := nil;
  GCerrojo.Enter;
  try
    LLista := TList<TSeccionDb>.Create;
    LPorSeccion := TDictionary<Integer, TList<TEnlaceDb>>.Create;
    try
      LConsulta := Consulta('SELECT id, titulo, orden FROM secciones WHERE tema = ? ORDER BY orden, titulo', [ATema]);
      try
        while not LConsulta.Eof do
        begin
          LSeccion := Default(TSeccionDb);
          LSeccion.Id := LConsulta.Fields[0].AsInteger;
          LSeccion.Titulo := LConsulta.Fields[1].AsString;
          LSeccion.Orden := LConsulta.Fields[2].AsInteger;
          LLista.Add(LSeccion);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
      LConsulta := Consulta(SelectEnlaceConSeccion + ' WHERE s.tema = ? ORDER BY e.titulo', [ATema]);
      try
        while not LConsulta.Eof do
        begin
          LEnlace := LeerEnlace(LConsulta);
          LIdSeccion := LConsulta.Fields[9].AsInteger;
          LConsulta.Next;
          if not LPorSeccion.TryGetValue(LIdSeccion, LEnlaces) then
          begin
            LEnlaces := TList<TEnlaceDb>.Create;
            LPorSeccion.Add(LIdSeccion, LEnlaces);
          end;
          LEnlaces.Add(LEnlace);
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
      for I := 0 to Integer(LLista.Count) - 1 do
      begin
        LSeccion := LLista[I];
        if LPorSeccion.TryGetValue(LSeccion.Id, LEnlaces) then
          LSeccion.Enlaces := LEnlaces.ToArray
        else
          LSeccion.Enlaces := nil;
        LLista[I] := LSeccion;
      end;
      Result := LLista.ToArray;
    finally
      for LPar in LPorSeccion do
        LPar.Value.Free;
      LPorSeccion.Free;
      LLista.Free;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TEnlacesDb.Buscar(AId: Integer; out AEnlace: TEnlaceDb): Boolean;
var
  LConsulta: TFDQuery;
begin
  AEnlace := Default(TEnlaceDb);
  Result := False;
  GCerrojo.Enter;
  try
    LConsulta := Consulta(SelectEnlace + ' WHERE e.id = ?', [AId]);
    try
      if not LConsulta.Eof then
      begin
        AEnlace := LeerEnlace(LConsulta);
        Result := True;
      end;
    finally
      LConsulta.Free;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TEnlacesDb.Guardar(AId: Integer; const ATema, ASeccion, AUrl, ATitulo, ADescripcion, AInstrucciones, AResumen,
  AOrigen: string; out AError: string): Integer;
var
  LConsulta: TFDQuery;
  LSeccionId, LExistente: Integer;
  LSeccion, LTitulo: string;
begin
  Result := 0;
  AError := '';
  LSeccion := Trim(ASeccion);
  if LSeccion = '' then
    LSeccion := SeccionPorDefecto;
  LTitulo := Trim(ATitulo);
  if LTitulo = '' then
    LTitulo := AUrl;
  GCerrojo.Enter;
  try
    // La dirección es única: otro enlace con la misma no se acepta.
    LConsulta := Consulta('SELECT id FROM enlaces WHERE url = ?', [AUrl]);
    try
      LExistente := 0;
      if not LConsulta.Eof then
        LExistente := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Free;
    end;
    if (LExistente > 0) and (LExistente <> AId) then
    begin
      AError := Tr('Ya hay un enlace con esa dirección.');
      Exit;
    end;

    GConexion.StartTransaction;
    try
      Ejecutar('INSERT OR IGNORE INTO secciones (tema, titulo, orden) VALUES (?, ?, 0)', [ATema, LSeccion]);
      LConsulta := Consulta('SELECT id FROM secciones WHERE tema = ? AND titulo = ?', [ATema, LSeccion]);
      try
        LSeccionId := LConsulta.Fields[0].AsInteger;
      finally
        LConsulta.Free;
      end;
      if AId = 0 then
      begin
        Ejecutar('INSERT INTO enlaces (seccion_id, url, titulo, descripcion, instrucciones, resumen, origen, actualizado) ' +
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)', [LSeccionId, AUrl, LTitulo, ADescripcion, AInstrucciones, AResumen, AOrigen,
          FormatDateTime('yyyy-mm-dd', Now)]);
        LConsulta := Consulta('SELECT last_insert_rowid()', []);
        try
          Result := LConsulta.Fields[0].AsInteger;
        finally
          LConsulta.Free;
        end;
      end
      else
      begin
        Ejecutar('UPDATE enlaces SET seccion_id = ?, url = ?, titulo = ?, descripcion = ?, instrucciones = ?, resumen = ?, ' +
          'actualizado = ? WHERE id = ?', [LSeccionId, AUrl, LTitulo, ADescripcion, AInstrucciones, AResumen,
          FormatDateTime('yyyy-mm-dd', Now), AId]);
        Result := AId;
      end;
      GConexion.Commit;
    except
      GConexion.Rollback;
      raise;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

class function TEnlacesDb.Borrar(AId: Integer): Boolean;
var
  LConsulta: TFDQuery;
begin
  GCerrojo.Enter;
  try
    LConsulta := Consulta('SELECT COUNT(*) FROM enlaces WHERE id = ?', [AId]);
    try
      Result := LConsulta.Fields[0].AsInteger > 0;
    finally
      LConsulta.Free;
    end;
    if Result then
      Ejecutar('DELETE FROM enlaces WHERE id = ?', [AId]);
  finally
    GCerrojo.Leave;
  end;
end;

class function TEnlacesDb.Cuantos: Integer;
var
  LConsulta: TFDQuery;
begin
  GCerrojo.Enter;
  try
    LConsulta := Consulta('SELECT COUNT(*) FROM enlaces', []);
    try
      Result := LConsulta.Fields[0].AsInteger;
    finally
      LConsulta.Free;
    end;
  finally
    GCerrojo.Leave;
  end;
end;

initialization
  GCerrojo := TCriticalSection.Create;

finalization
  TEnlacesDb.Cerrar;
  GCerrojo.Free;

end.
