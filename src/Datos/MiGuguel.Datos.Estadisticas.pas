// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Estadisticas;

interface

uses
  FireDAC.Comp.Client;

type
  /// <summary>Contadores globales del índice, para la página de inicio.</summary>
  TResumenEstadisticas = record
    Raices: Int64;
    Carpetas: Int64;
    Archivos: Int64;
    Lineas: Int64;
  end;

  /// <summary>Lo que la página de estado cuenta de la base: versiones y recuentos por trabajo, archivos, fragmentos y vectores.</summary>
  TRecuentosBd = record
    VersionSqlite: string;
    VersionEsquema: string;
    /// <summary>Filas de «estado, cuántos trabajos», ordenadas por estado.</summary>
    Trabajos: TArray<TArray<string>>;
    Archivos: string;
    Fragmentos: string;
    /// <summary>Filas de «modelo, vectores, dimensión máxima», ordenadas por modelo.</summary>
    Vectores: TArray<TArray<string>>;
  end;

  TRepositorioEstadisticas = class sealed
  public
    class function Obtener(AConexion: TFDConnection): TResumenEstadisticas; static;
    /// <summary>
    /// Recuentos de la base con la conexión de lectura. COUNT(*) de fragmentos y vectores recorre toda la tabla (7 s en un
    /// índice grande): quien lo pide con frecuencia debe guardarlo en caché. Una excepción de la base se propaga.
    /// </summary>
    class function RecuentosBd: TRecuentosBd; static;
  end;

implementation

uses
  System.SysUtils,
  MiGuguel.Datos.Conexion;

/// <summary>Filas de una consulta de solo lectura como texto, con AColumnas columnas. El llamador tiene el lock de lectura.</summary>
function FilasDeTexto(const ASql: string; AColumnas: Integer): TArray<TArray<string>>;
var
  LConsulta: TFDQuery;
  LFila: Integer;
  J: Integer;
begin
  SetLength(Result, 0);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.SQL.Text := ASql;
    LConsulta.Open;
    while not LConsulta.Eof do
    begin
      LFila := Integer(Length(Result));
      SetLength(Result, LFila + 1);
      SetLength(Result[LFila], AColumnas);
      for J := 0 to AColumnas - 1 do
        Result[LFila][J] := LConsulta.Fields[J].AsString;
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

class function TRepositorioEstadisticas.Obtener(AConexion: TFDConnection): TResumenEstadisticas;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      // ParaLeer, no AConexion: quien llama pasa la compartida, y usarla aquí, sin su cerrojo, choca con el indexador
      // (FireDAC rompía su lista de consultas: «List index out of bounds» en TList<TDataSet>).
      LConsulta.Connection := TFabricaConexiones.ParaLeer(AConexion);
      LConsulta.SQL.Text :=
        'SELECT' +
        ' (SELECT COUNT(*) FROM trabajos) AS raices,' +
        ' (SELECT COUNT(*) FROM carpetas) AS carpetas,' +
        ' (SELECT COUNT(*) FROM archivos) AS archivos,' +
        // Las líneas se cuentan en lineas_fts_docsize (la tabla auxiliar de FTS5, una fila por línea indexada): da lo
        // mismo que contar lineas_fts y es trece veces más rápido (0,5 s frente a 6 s con 3,3 millones de líneas). Contar
        // lineas_fts retenía la lectura unos 9 s cada vez que se refrescaba la portada.
        ' (SELECT COUNT(*) FROM lineas_fts_docsize) AS lineas';
      LConsulta.Open;
      Result.Raices := LConsulta.FieldByName('raices').AsLargeInt;
      Result.Carpetas := LConsulta.FieldByName('carpetas').AsLargeInt;
      Result.Archivos := LConsulta.FieldByName('archivos').AsLargeInt;
      Result.Lineas := LConsulta.FieldByName('lineas').AsLargeInt;
    finally
      LConsulta.Close;
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

/// <summary>
/// FilasDeTexto con su propia sección de lectura. Los recuentos de /estado toman la lectura consulta a consulta: el de
/// fragmentos y el de embeddings tardaron 9,7 s en la base del usuario, y retenerla para todos paraba las demás lecturas
/// mientras tanto (con LectoresParalelos = 1, el valor por defecto).
/// </summary>
function FilasLeidas(const ASql: string; AColumnas: Integer): TArray<TArray<string>>;
begin
  TFabricaConexiones.BloquearLectura;
  try
    Result := FilasDeTexto(ASql, AColumnas);
  finally
    TFabricaConexiones.DesbloquearLectura;
  end;
end;

class function TRepositorioEstadisticas.RecuentosBd: TRecuentosBd;
begin
  Result := Default(TRecuentosBd);
  Result.VersionSqlite := FilasLeidas('SELECT sqlite_version()', 1)[0][0];
  Result.VersionEsquema := FilasLeidas('PRAGMA user_version', 1)[0][0];
  Result.Trabajos := FilasLeidas('SELECT estado, COUNT(*) FROM trabajos GROUP BY estado ORDER BY estado', 2);
  Result.Archivos := FilasLeidas('SELECT COUNT(*) FROM archivos', 1)[0][0];
  Result.Fragmentos := FilasLeidas('SELECT COUNT(*) FROM fragmentos', 1)[0][0];
  Result.Vectores := FilasLeidas(
    'SELECT modelo, COUNT(*), MAX(dimension) FROM embeddings GROUP BY modelo ORDER BY modelo', 3);
end;

end.
