// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.MapaBD;

// Mapa de la base: por cada tabla, sus registros, sus campos y sus claves foráneas, en las dos direcciones. Solo lee:
// COUNT(*) y los pragmas de metadatos. Las tablas internas de FTS5 y de sqlite-vec se marcan aparte, porque repiten el
// contenido de otras tablas. Si una tabla virtual no se puede leer (por ejemplo, sqlite-vec no está cargado), su
// número de registros queda en -1 y sus campos vacíos, en vez de fallar todo el mapa.

interface

uses
  FireDAC.Comp.Client;

type
  TColumnaBD = record
    Nombre: string;
    Tipo: string;
    EsClavePrimaria: Boolean;
  end;

  /// <summary>Una clave foránea: la columna de una tabla y la columna de la otra a la que apunta.</summary>
  TRelacionBD = record
    /// <summary>Columna de la tabla que contiene la clave (la que tiene la referencia).</summary>
    ColumnaOrigen: string;
    /// <summary>Tabla a la que apunta la clave.</summary>
    TablaDestino: string;
    /// <summary>Columna de esa tabla a la que apunta.</summary>
    ColumnaDestino: string;
  end;

  TTablaBD = record
    Nombre: string;
    /// <summary>True para las tablas internas de FTS5 y de sqlite-vec.</summary>
    Interna: Boolean;
    /// <summary>Número de registros; -1 si no se pudo contar.</summary>
    Registros: Int64;
    Columnas: TArray<TColumnaBD>;
    /// <summary>Claves foráneas de esta tabla: ella apunta a otras.</summary>
    Salientes: TArray<TRelacionBD>;
    /// <summary>Claves foráneas de otras tablas que apuntan a esta. TablaDestino es la tabla que contiene la clave.</summary>
    Entrantes: TArray<TRelacionBD>;
  end;

  TMapaBD = class sealed
  public
    /// <summary>True para las tablas de apoyo de FTS5 y sqlite-vec (sus sufijos o el prefijo vec_).</summary>
    class function EsInterna(const ANombre: string): Boolean; static;
    /// <summary>Todas las tablas de la base, en orden de nombre, con sus relaciones en las dos direcciones.</summary>
    class function Leer(AConexion: TFDConnection): TArray<TTablaBD>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Datos.Conexion;

function Comillas(const ANombre: string): string;
begin
  Result := '"' + StringReplace(ANombre, '"', '""', [rfReplaceAll]) + '"';
end;

class function TMapaBD.EsInterna(const ANombre: string): Boolean;
begin
  Result := EndsText('_data', ANombre) or EndsText('_idx', ANombre) or EndsText('_content', ANombre) or
    EndsText('_docsize', ANombre) or EndsText('_config', ANombre) or ContainsText(ANombre, 'vec_') or
    ContainsText(ANombre, '_fts');
end;

class function TMapaBD.Leer(AConexion: TFDConnection): TArray<TTablaBD>;
var
  LNombres: TList<string>;
  LConsulta: TFDQuery;
  LLista: TList<TColumnaBD>;
  LRels: TList<TRelacionBD>;
  LColumna: TColumnaBD;
  LRelacion: TRelacionBD;
  LTabla: TTablaBD;
  LTablas: TList<TTablaBD>;
  I, J, K: Integer;
  LNombre: string;
begin
  LNombres := TList<string>.Create;
  LTablas := TList<TTablaBD>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := AConexion;
      LConsulta.Open('SELECT name FROM sqlite_master WHERE type = ''table'' AND name NOT LIKE ''sqlite_%'' ORDER BY name');
      while not LConsulta.Eof do
      begin
        LNombres.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LNombre in LNombres do
    begin
      LTabla := Default(TTablaBD);
      LTabla.Nombre := LNombre;
      LTabla.Interna := EsInterna(LNombre);
      LTabla.Registros := -1;
      LLista := TList<TColumnaBD>.Create;
      LRels := TList<TRelacionBD>.Create;
      try
        TFabricaConexiones.Bloquear;
        try
          // Cada consulta va en su propio try: una tabla virtual que no se puede leer no tumba el resto del mapa.
          try
            LConsulta.Connection := AConexion;
            LConsulta.Open('SELECT COUNT(*) FROM ' + Comillas(LNombre));
            LTabla.Registros := LConsulta.Fields[0].AsLargeInt;
            LConsulta.Close;
          except
            on Exception do
              LConsulta.Close;
          end;
          try
            LConsulta.Open('SELECT name, type, pk FROM pragma_table_info(''' + StringReplace(LNombre, '''', '''''', [rfReplaceAll]) + ''')');
            while not LConsulta.Eof do
            begin
              LColumna := Default(TColumnaBD);
              LColumna.Nombre := LConsulta.Fields[0].AsString;
              LColumna.Tipo := LConsulta.Fields[1].AsString;
              LColumna.EsClavePrimaria := LConsulta.Fields[2].AsInteger > 0;
              LLista.Add(LColumna);
              LConsulta.Next;
            end;
            LConsulta.Close;
          except
            on Exception do
              LConsulta.Close;
          end;
          try
            LConsulta.Open('SELECT "table", "from", "to" FROM pragma_foreign_key_list(''' + StringReplace(LNombre, '''', '''''', [rfReplaceAll]) + ''')');
            while not LConsulta.Eof do
            begin
              LRelacion := Default(TRelacionBD);
              LRelacion.TablaDestino := LConsulta.Fields[0].AsString;
              LRelacion.ColumnaOrigen := LConsulta.Fields[1].AsString;
              LRelacion.ColumnaDestino := LConsulta.Fields[2].AsString;
              LRels.Add(LRelacion);
              LConsulta.Next;
            end;
            LConsulta.Close;
          except
            on Exception do
              LConsulta.Close;
          end;
        finally
          TFabricaConexiones.Desbloquear;
        end;
        LTabla.Columnas := LLista.ToArray;
        LTabla.Salientes := LRels.ToArray;
      finally
        LLista.Free;
        LRels.Free;
      end;
      LTablas.Add(LTabla);
    end;

    // Las entrantes se calculan a partir de las salientes de todas las tablas.
    for I := 0 to Integer(LTablas.Count) - 1 do
    begin
      LTabla := LTablas[I];
      K := 0;
      SetLength(LTabla.Entrantes, 0);
      for J := 0 to Integer(LTablas.Count) - 1 do
        for LRelacion in LTablas[J].Salientes do
          if SameText(LRelacion.TablaDestino, LTabla.Nombre) then
          begin
            SetLength(LTabla.Entrantes, K + 1);
            LTabla.Entrantes[K].ColumnaOrigen := LRelacion.ColumnaDestino;
            LTabla.Entrantes[K].TablaDestino := LTablas[J].Nombre;
            LTabla.Entrantes[K].ColumnaDestino := LRelacion.ColumnaOrigen;
            Inc(K);
          end;
      LTablas[I] := LTabla;
    end;

    Result := LTablas.ToArray;
  finally
    LConsulta.Free;
    LTablas.Free;
    LNombres.Free;
  end;
end;

end.
