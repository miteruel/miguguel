// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Migraciones;

interface

uses
  FireDAC.Comp.Client;

type
  /// <summary>
  /// Crea o actualiza el esquema de una base SQLite según PRAGMA user_version.
  /// Cada versión se aplica en una transacción; si falla, no queda nada a medias.
  /// </summary>
  TMigraciones = class sealed
  strict private
    /// <summary>
    /// v66: pasa a TRutas.Minusculas las rutas guardadas con LowerCase, que dejaba en mayúscula las letras con tilde. Lo que
    /// cuelga de ellas (notas, decisiones, reclamos...) no se encontraba al compararlo con archivos.ruta_minusculas.
    /// </summary>
    class procedure RutasConTilde(AConexion: TFDConnection); static;
    class function VersionActual(AConexion: TFDConnection): Integer; static;
  public
    class procedure Aplicar(AConexion: TFDConnection); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Rutas,
  System.Generics.Collections,
  System.SysUtils,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Esquema;

class function TMigraciones.VersionActual(AConexion: TFDConnection): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.SQL.Text := 'PRAGMA user_version';
    LConsulta.Open;
    Result := LConsulta.Fields[0].AsInteger;
  finally
    LConsulta.Close;
    LConsulta.Free;
  end;
end;

class procedure TMigraciones.RutasConTilde(AConexion: TFDConnection);
const
  Columnas: array[0..5, 0..1] of string = (('notas', 'ruta_minusculas'), ('decisiones', 'ruta_minusculas'),
    ('reclamos', 'ruta_minusculas'), ('tipos_manuales', 'ruta_minusculas'), ('ramas_excluidas', 'ruta_minusculas'),
    ('proyecto_miembros', 'absoluta'));
var
  LConsulta: TFDQuery;
  LCambios: TList<TPair<Int64, string>>;
  LCambio: TPair<Int64, string>;
  LRuta: string;
  I: Integer;
begin
  LCambios := TList<TPair<Int64, string>>.Create;
  try
    for I := Low(Columnas) to High(Columnas) do
    begin
      LCambios.Clear;
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        // Solo las que llevan algo fuera del ASCII: las demás ya están bien.
        LConsulta.Open(Format('SELECT rowid, %1:s FROM %0:s WHERE %1:s GLOB ''*[^ -~]*''', [Columnas[I, 0], Columnas[I, 1]]));
        while not LConsulta.Eof do
        begin
          LRuta := LConsulta.Fields[1].AsString;
          if TRutas.Minusculas(LRuta) <> LRuta then
            LCambios.Add(TPair<Int64, string>.Create(LConsulta.Fields[0].AsLargeInt, TRutas.Minusculas(LRuta)));
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
      // REPLACE: en las tablas con la ruta por clave podía haber dos filas del mismo archivo, con «Í» y con «í».
      for LCambio in LCambios do
        AConexion.ExecSQL(Format('UPDATE OR REPLACE %s SET %s = ? WHERE rowid = ?', [Columnas[I, 0], Columnas[I, 1]]),
          [LCambio.Value, LCambio.Key]);
    end;
  finally
    LCambios.Free;
  end;
end;

class procedure TMigraciones.Aplicar(AConexion: TFDConnection);
var
  LVersion: Integer;
  LSentencia: string;
begin
  TFabricaConexiones.Bloquear;
  try
    LVersion := VersionActual(AConexion);
    if LVersion > VersionEsquemaActual then
      raise EDatosError.Create(TrF(
        'La base de datos tiene el esquema v%d, posterior a la v%d que entiende esta versión.',
        [LVersion, VersionEsquemaActual]));
    if LVersion < VersionEsquemaActual then
    begin
      // El modo WAL se fija aquí, una vez por base y fuera de transacción.
      AConexion.ExecSQL('PRAGMA journal_mode = WAL');

      // Cada versión solo se aplica si la base aún no la tiene; las nuevas se añaden al final, por orden.
      AConexion.StartTransaction;
      try
        if LVersion < 1 then
          for LSentencia in SentenciasEsquemaV1 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 2 then
          for LSentencia in SentenciasEsquemaV2 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 3 then
          for LSentencia in SentenciasEsquemaV3 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 4 then
          for LSentencia in SentenciasEsquemaV4 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 5 then
          for LSentencia in SentenciasEsquemaV5 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 6 then
          for LSentencia in SentenciasEsquemaV6 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 7 then
          for LSentencia in SentenciasEsquemaV7 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 8 then
          for LSentencia in SentenciasEsquemaV8 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 9 then
          for LSentencia in SentenciasEsquemaV9 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 10 then
          for LSentencia in SentenciasEsquemaV10 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 11 then
          for LSentencia in SentenciasEsquemaV11 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 12 then
          for LSentencia in SentenciasEsquemaV12 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 13 then
          for LSentencia in SentenciasEsquemaV13 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 14 then
          for LSentencia in SentenciasEsquemaV14 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 15 then
          for LSentencia in SentenciasEsquemaV15 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 16 then
          for LSentencia in SentenciasEsquemaV16 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 17 then
          for LSentencia in SentenciasEsquemaV17 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 18 then
          for LSentencia in SentenciasEsquemaV18 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 19 then
          for LSentencia in SentenciasEsquemaV19 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 20 then
          for LSentencia in SentenciasEsquemaV20 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 21 then
          for LSentencia in SentenciasEsquemaV21 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 22 then
          for LSentencia in SentenciasEsquemaV22 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 23 then
          for LSentencia in SentenciasEsquemaV23 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 24 then
          for LSentencia in SentenciasEsquemaV24 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 25 then
          for LSentencia in SentenciasEsquemaV25 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 26 then
          for LSentencia in SentenciasEsquemaV26 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 27 then
          for LSentencia in SentenciasEsquemaV27 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 28 then
          for LSentencia in SentenciasEsquemaV28 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 29 then
          for LSentencia in SentenciasEsquemaV29 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 30 then
          for LSentencia in SentenciasEsquemaV30 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 31 then
          for LSentencia in SentenciasEsquemaV31 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 32 then
          for LSentencia in SentenciasEsquemaV32 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 33 then
          for LSentencia in SentenciasEsquemaV33 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 34 then
          for LSentencia in SentenciasEsquemaV34 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 35 then
          for LSentencia in SentenciasEsquemaV35 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 36 then
          for LSentencia in SentenciasEsquemaV36 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 37 then
          for LSentencia in SentenciasEsquemaV37 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 38 then
          for LSentencia in SentenciasEsquemaV38 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 39 then
          for LSentencia in SentenciasEsquemaV39 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 40 then
          for LSentencia in SentenciasEsquemaV40 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 41 then
          for LSentencia in SentenciasEsquemaV41 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 42 then
          for LSentencia in SentenciasEsquemaV42 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 43 then
          for LSentencia in SentenciasEsquemaV43 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 44 then
          for LSentencia in SentenciasEsquemaV44 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 45 then
          for LSentencia in SentenciasEsquemaV45 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 46 then
          for LSentencia in SentenciasEsquemaV46 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 47 then
          for LSentencia in SentenciasEsquemaV47 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 48 then
          for LSentencia in SentenciasEsquemaV48 do
            AConexion.ExecSQL(LSentencia);
        // La v49 añade una columna: ADD COLUMN no admite IF NOT EXISTS, así que se comprueba antes. Así volver a migrar
        // una base que ya la tiene (las pruebas de migración lo hacen) no falla.
        if (LVersion < 49) and (AConexion.ExecSQLScalar(
          'SELECT COUNT(*) FROM pragma_table_info(''trabajos'') WHERE name = ''solo_lectura''') = 0) then
          for LSentencia in SentenciasEsquemaV49 do
            AConexion.ExecSQL(LSentencia);
        // La v50 añade una columna a trabajo_fases; igual que la v49, se comprueba antes de añadirla.
        if (LVersion < 50) and (AConexion.ExecSQLScalar(
          'SELECT COUNT(*) FROM pragma_table_info(''trabajo_fases'') WHERE name = ''actualizado''') = 0) then
          for LSentencia in SentenciasEsquemaV50 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 51 then
          for LSentencia in SentenciasEsquemaV51 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 52 then
          for LSentencia in SentenciasEsquemaV52 do
            AConexion.ExecSQL(LSentencia);
        // La v53 añade una columna; como la v49 y la v50, se mira antes por si una base nueva ya la trae.
        if (LVersion < 53) and (AConexion.ExecSQLScalar(
          'SELECT COUNT(*) FROM pragma_table_info(''referencias'') WHERE name = ''tipo''') = 0) then
          for LSentencia in SentenciasEsquemaV53 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 54 then
          for LSentencia in SentenciasEsquemaV54 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 55 then
          for LSentencia in SentenciasEsquemaV55 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 56 then
          for LSentencia in SentenciasEsquemaV56 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 57 then
          for LSentencia in SentenciasEsquemaV57 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 58 then
        begin
          if AConexion.ExecSQLScalar(
            'SELECT COUNT(*) FROM pragma_table_info(''encargo_archivos'') WHERE name = ''sin_confirmar''') = 0 then
            for LSentencia in SentenciasEsquemaV58 do
              AConexion.ExecSQL(LSentencia);
          for LSentencia in SentenciasCapturadosV58 do
            AConexion.ExecSQL(LSentencia);
        end;
        // La v59 añade una columna; como la v49, se mira antes por si la base ya la trae.
        if (LVersion < 59) and (AConexion.ExecSQLScalar(
          'SELECT COUNT(*) FROM pragma_table_info(''encargos'') WHERE name = ''revisado''') = 0) then
          for LSentencia in SentenciasEsquemaV59 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 60 then
          for LSentencia in SentenciasEsquemaV60 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 61 then
        begin
          for LSentencia in SentenciasEsquemaV61 do
            AConexion.ExecSQL(LSentencia);
          if AConexion.ExecSQLScalar(
            'SELECT COUNT(*) FROM pragma_table_info(''decisiones'') WHERE name = ''encargo''') = 0 then
            for LSentencia in SentenciasEncargoV61 do
              AConexion.ExecSQL(LSentencia);
        end;
        if LVersion < 62 then
          for LSentencia in SentenciasEsquemaV62 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 63 then
          for LSentencia in SentenciasEsquemaV63 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 64 then
          for LSentencia in SentenciasEsquemaV64 do
            AConexion.ExecSQL(LSentencia);
        if (LVersion < 65) and (AConexion.ExecSQLScalar(
          'SELECT COUNT(*) FROM pragma_table_info(''encargo_archivos'') WHERE name = ''antes''') = 0) then
          for LSentencia in SentenciasEsquemaV65 do
            AConexion.ExecSQL(LSentencia);
        if LVersion < 66 then
          RutasConTilde(AConexion);
        AConexion.ExecSQL('PRAGMA user_version = ' + IntToStr(VersionEsquemaActual));
        AConexion.Commit;
      except
        AConexion.Rollback;
        raise;
      end;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

end.
