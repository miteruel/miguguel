// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Analisis;

interface

type
  /// <summary>Ámbito del análisis. Raiz vacía = todas las raíces; Carpeta vacía = todas las carpetas.</summary>
  TAmbitoAnalisis = record
    /// <summary>Nombre de la raíz (trabajo), sin distinguir mayúsculas.</summary>
    Raiz: string;
    /// <summary>Ruta absoluta de una carpeta, sin '\' final. Incluye sus subcarpetas.</summary>
    Carpeta: string;
  end;

  /// <summary>Métricas de una raíz. Las líneas son las filas de lineas_fts (solo se indexan las no vacías).</summary>
  TResumenRaiz = record
    Nombre: string;
    Archivos: Int64;
    Tamano: Int64;
    Lineas: Int64;
    Unidades: Int64;
    Clases: Int64;
    Rutinas: Int64;
    Propiedades: Int64;
  end;

  TResumenExtension = record
    Extension: string;
    Archivos: Int64;
    Tamano: Int64;
    Lineas: Int64;
  end;

  /// <summary>Rutina con su nombre completo (padre.nombre si tiene padre) y sus líneas.</summary>
  TRutinaLarga = record
    Nombre: string;
    Raiz: string;
    ArchivoId: Int64;
    Archivo: string;
    Ruta: string;
    LineaInicio: Int64;
    Lineas: Int64;
  end;

  TArchivoGrande = record
    Id: Int64;
    Nombre: string;
    Raiz: string;
    Ruta: string;
    Tamano: Int64;
  end;

  /// <summary>Clase con el número de métodos distintos (nombres sin repetir) que tiene en su archivo.</summary>
  TClaseConMetodos = record
    Nombre: string;
    Raiz: string;
    ArchivoId: Int64;
    Archivo: string;
    Ruta: string;
    Metodos: Int64;
  end;

  TRangoRutina = record
    Etiqueta: string;
    Rutinas: Int64;
  end;

  /// <summary>
  /// Métricas del código indexado para la página /analisis. Cada método abre sus consultas con el lock de la
  /// conexión compartida y con un TFDQuery propio. El ámbito se aplica con parámetros ? en la CTE f.
  /// </summary>
  TAnalisisCodigo = class sealed
  public
    /// <summary>Nombres de las raíces indexadas, ordenados.</summary>
    class function Raices: TArray<string>; static;
    /// <summary>Una fila por raíz del ámbito, con archivos, tamaño, líneas y recuento de símbolos por tipo.</summary>
    class function ResumenPorRaiz(const AAmbito: TAmbitoAnalisis): TArray<TResumenRaiz>; static;
    /// <summary>Una fila por extensión, de más archivos a menos.</summary>
    class function PorExtension(const AAmbito: TAmbitoAnalisis): TArray<TResumenExtension>; static;
    /// <summary>Rutinas (function, procedure, constructor, destructor) de mayor a menor longitud.</summary>
    class function RutinasMasLargas(const AAmbito: TAmbitoAnalisis; ALimite: Integer): TArray<TRutinaLarga>; static;
    /// <summary>Archivos de mayor a menor tamaño.</summary>
    class function ArchivosMasGrandes(const AAmbito: TAmbitoAnalisis; ALimite: Integer): TArray<TArchivoGrande>; static;
    /// <summary>Clases con más métodos distintos, de mayor a menor.</summary>
    class function ClasesConMasMetodos(const AAmbito: TAmbitoAnalisis; ALimite: Integer): TArray<TClaseConMetodos>; static;
    /// <summary>Seis rangos fijos de longitud de rutina (líneas), con su recuento.</summary>
    class function HistogramaRutinas(const AAmbito: TAmbitoAnalisis): TArray<TRangoRutina>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  System.Classes,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Datos.Conexion;

const
  /// <summary>
  /// Parámetros: hay raíz, raíz, hay carpeta, longitud del prefijo y prefijo (en minúsculas, con '\' final).
  /// Con flag 0 el filtro no restringe nada.
  /// </summary>
  CteAmbitoBase =
    'WITH f AS MATERIALIZED (' +
    'SELECT a.id, a.trabajo_id, t.nombre AS raiz, a.nombre, a.ruta, a.extension, a.tamano ' +
    'FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
    'WHERE t.visible = 1 AND (? = 0 OR t.nombre = ? COLLATE NOCASE) ' +
    'AND (? = 0 OR substr(a.ruta_minusculas, 1, ?) = ?))';

  /// <summary>Igual que CteAmbitoBase, con la columna lineas (líneas no vacías de cada archivo). Cuesta una consulta por archivo: solo donde se usa.</summary>
  CteAmbitoConLineas =
    'WITH f AS MATERIALIZED (' +
    'SELECT a.id, a.trabajo_id, t.nombre AS raiz, a.nombre, a.ruta, a.extension, a.tamano, ' +
    '(SELECT COUNT(*) FROM lineas_fts l WHERE l.rowid >= a.id * 4194304 AND l.rowid < (a.id + 1) * 4194304) AS lineas ' +
    'FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
    'WHERE t.visible = 1 AND (? = 0 OR t.nombre = ? COLLATE NOCASE) ' +
    'AND (? = 0 OR substr(a.ruta_minusculas, 1, ?) = ?))';

  EtiquetasRangos: array[0..5] of string =
    ('1-10', '11-25', '26-50', '51-100', '101-250', 'más de 250');

/// <summary>Lista SQL de los tipos de rutina, sin paréntesis.</summary>
function ListaRutinas: string;
begin
  Result := QuotedStr('function') + ',' + QuotedStr('procedure') + ',' + QuotedStr('constructor') + ',' +
    QuotedStr('destructor');
end;

/// <summary>Valores de los cinco parámetros de CteAmbitoBase (y CteAmbitoConLineas) para un ámbito dado.</summary>
function ValoresAmbito(const AAmbito: TAmbitoAnalisis): TArray<Variant>;
var
  LPrefijo: string;
begin
  LPrefijo := '';
  if AAmbito.Carpeta <> '' then
    LPrefijo := TRutas.Minusculas(AAmbito.Carpeta) + '\';
  SetLength(Result, 5);
  Result[0] := Ord(AAmbito.Raiz <> '');
  Result[1] := AAmbito.Raiz;
  Result[2] := Ord(AAmbito.Carpeta <> '');
  Result[3] := Integer(Length(LPrefijo));
  Result[4] := LPrefijo;
end;

/// <summary>Ejecuta una consulta de solo lectura con un TFDQuery propio. Quien llama debe tener el lock.</summary>
function Consultar(const ASql: string; const AValores: TArray<Variant>; AColumnas: Integer): TArray<TArray<string>>;
var
  LConsulta: TFDQuery;
  I, J, LFila: Integer;
begin
  SetLength(Result, 0);
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.SQL.Text := ASql;
    if Integer(LConsulta.Params.Count) <> Integer(Length(AValores)) then
      raise EDatosError.Create('La consulta de análisis espera ' + IntToStr(LConsulta.Params.Count) +
        ' parámetros y recibe ' + IntToStr(Integer(Length(AValores))) + '.');
    for I := 0 to Integer(Length(AValores)) - 1 do
      LConsulta.Params[I].Value := AValores[I];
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

class function TAnalisisCodigo.Raices: TArray<string>;
var
  LFilas: TArray<TArray<string>>;
  I: Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar('SELECT nombre FROM trabajos WHERE visible = 1 ORDER BY nombre', [], 1);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  SetLength(Result, Integer(Length(LFilas)));
  for I := 0 to Integer(Length(LFilas)) - 1 do
    Result[I] := LFilas[I][0];
end;

class function TAnalisisCodigo.ResumenPorRaiz(const AAmbito: TAmbitoAnalisis): TArray<TResumenRaiz>;
var
  LFilas, LTipos: TArray<TArray<string>>;
  LValores: TArray<Variant>;
  LCuenta: Int64;
  I, J: Integer;
  LTipo: string;
begin
  // La primera consulta añade el filtro de raíz de la lista de trabajos: dos parámetros más.
  LValores := ValoresAmbito(AAmbito);
  SetLength(LValores, 7);
  LValores[5] := Ord(AAmbito.Raiz <> '');
  LValores[6] := AAmbito.Raiz;

  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar(CteAmbitoConLineas +
      ' SELECT t.nombre, COUNT(f.id), COALESCE(SUM(f.tamano), 0), COALESCE(SUM(f.lineas), 0)' +
      ' FROM trabajos t LEFT JOIN f ON f.trabajo_id = t.id' +
      ' WHERE t.visible = 1 AND (? = 0 OR t.nombre = ? COLLATE NOCASE)' +
      ' GROUP BY t.id, t.nombre ORDER BY t.nombre',
      LValores, 4);
    LTipos := Consultar(CteAmbitoBase +
      ' SELECT f.raiz, s.tipo, COUNT(*) FROM simbolos s JOIN f ON f.id = s.archivo_id' +
      ' GROUP BY f.raiz, s.tipo',
      ValoresAmbito(AAmbito), 3);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  SetLength(Result, Integer(Length(LFilas)));
  for I := 0 to Integer(Length(LFilas)) - 1 do
  begin
    Result[I].Nombre := LFilas[I][0];
    Result[I].Archivos := StrToInt64Def(LFilas[I][1], 0);
    Result[I].Tamano := StrToInt64Def(LFilas[I][2], 0);
    Result[I].Lineas := StrToInt64Def(LFilas[I][3], 0);
  end;

  for J := 0 to Integer(Length(LTipos)) - 1 do
    for I := 0 to Integer(Length(Result)) - 1 do
      if SameText(Result[I].Nombre, LTipos[J][0]) then
      begin
        LTipo := LTipos[J][1];
        LCuenta := StrToInt64Def(LTipos[J][2], 0);
        if LTipo = 'unit' then
          Inc(Result[I].Unidades, LCuenta)
        else if LTipo = 'clase' then
          Inc(Result[I].Clases, LCuenta)
        else if LTipo = 'property' then
          Inc(Result[I].Propiedades, LCuenta)
        else if IndexText(LTipo, ['function', 'procedure', 'constructor', 'destructor']) >= 0 then
          Inc(Result[I].Rutinas, LCuenta);
      end;
end;

class function TAnalisisCodigo.PorExtension(const AAmbito: TAmbitoAnalisis): TArray<TResumenExtension>;
var
  LFilas: TArray<TArray<string>>;
  I: Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar(CteAmbitoConLineas +
      ' SELECT f.extension, COUNT(*), COALESCE(SUM(f.tamano), 0), COALESCE(SUM(f.lineas), 0)' +
      ' FROM f' +
      ' GROUP BY f.extension ORDER BY COUNT(*) DESC, f.extension',
      ValoresAmbito(AAmbito), 4);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  SetLength(Result, Integer(Length(LFilas)));
  for I := 0 to Integer(Length(LFilas)) - 1 do
  begin
    Result[I].Extension := LFilas[I][0];
    Result[I].Archivos := StrToInt64Def(LFilas[I][1], 0);
    Result[I].Tamano := StrToInt64Def(LFilas[I][2], 0);
    Result[I].Lineas := StrToInt64Def(LFilas[I][3], 0);
  end;
end;

class function TAnalisisCodigo.RutinasMasLargas(const AAmbito: TAmbitoAnalisis;
  ALimite: Integer): TArray<TRutinaLarga>;
var
  LFilas: TArray<TArray<string>>;
  I: Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar(CteAmbitoBase +
      ' SELECT s.nombre, s.padre, f.raiz, f.nombre, f.ruta, f.id, s.linea_inicio, s.linea_fin - s.linea_inicio + 1' +
      ' FROM simbolos s JOIN f ON f.id = s.archivo_id' +
      ' WHERE s.tipo IN (' + ListaRutinas + ')' +
      ' ORDER BY s.linea_fin - s.linea_inicio DESC, f.ruta, s.linea_inicio' +
      ' LIMIT ' + IntToStr(ALimite),
      ValoresAmbito(AAmbito), 8);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  SetLength(Result, Integer(Length(LFilas)));
  for I := 0 to Integer(Length(LFilas)) - 1 do
  begin
    if LFilas[I][1] <> '' then
      Result[I].Nombre := LFilas[I][1] + '.' + LFilas[I][0]
    else
      Result[I].Nombre := LFilas[I][0];
    Result[I].Raiz := LFilas[I][2];
    Result[I].Archivo := LFilas[I][3];
    Result[I].Ruta := LFilas[I][4];
    Result[I].ArchivoId := StrToInt64Def(LFilas[I][5], 0);
    Result[I].LineaInicio := StrToInt64Def(LFilas[I][6], 0);
    Result[I].Lineas := StrToInt64Def(LFilas[I][7], 0);
  end;
end;

class function TAnalisisCodigo.ArchivosMasGrandes(const AAmbito: TAmbitoAnalisis;
  ALimite: Integer): TArray<TArchivoGrande>;
var
  LFilas: TArray<TArray<string>>;
  I: Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar(CteAmbitoBase +
      ' SELECT f.id, f.nombre, f.raiz, f.ruta, f.tamano FROM f' +
      ' ORDER BY f.tamano DESC, f.ruta LIMIT ' + IntToStr(ALimite),
      ValoresAmbito(AAmbito), 5);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  SetLength(Result, Integer(Length(LFilas)));
  for I := 0 to Integer(Length(LFilas)) - 1 do
  begin
    Result[I].Id := StrToInt64Def(LFilas[I][0], 0);
    Result[I].Nombre := LFilas[I][1];
    Result[I].Raiz := LFilas[I][2];
    Result[I].Ruta := LFilas[I][3];
    Result[I].Tamano := StrToInt64Def(LFilas[I][4], 0);
  end;
end;

class function TAnalisisCodigo.ClasesConMasMetodos(const AAmbito: TAmbitoAnalisis;
  ALimite: Integer): TArray<TClaseConMetodos>;
var
  LFilas: TArray<TArray<string>>;
  I: Integer;
begin
  // Solo cuentan los padres que son una clase del mismo archivo (así una rutina anidada no aparece como clase).
  // COUNT(DISTINCT) evita contar dos veces un método declarado en interface y implementado después.
  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar(CteAmbitoBase +
      ' SELECT f.raiz, f.nombre, f.ruta, f.id, s.padre, COUNT(DISTINCT s.nombre_minusculas)' +
      ' FROM simbolos s JOIN f ON f.id = s.archivo_id' +
      ' WHERE s.tipo IN (' + ListaRutinas + ') AND s.padre <> ' + QuotedStr('') +
      ' AND EXISTS (SELECT 1 FROM simbolos c WHERE c.archivo_id = s.archivo_id AND c.tipo = ' +
      QuotedStr('clase') + ' AND c.nombre = s.padre COLLATE NOCASE)' +
      ' GROUP BY f.id, s.padre' +
      ' ORDER BY COUNT(DISTINCT s.nombre_minusculas) DESC, s.padre' +
      ' LIMIT ' + IntToStr(ALimite),
      ValoresAmbito(AAmbito), 6);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  SetLength(Result, Integer(Length(LFilas)));
  for I := 0 to Integer(Length(LFilas)) - 1 do
  begin
    Result[I].Nombre := LFilas[I][4];
    Result[I].Raiz := LFilas[I][0];
    Result[I].Archivo := LFilas[I][1];
    Result[I].Ruta := LFilas[I][2];
    Result[I].ArchivoId := StrToInt64Def(LFilas[I][3], 0);
    Result[I].Metodos := StrToInt64Def(LFilas[I][5], 0);
  end;
end;

class function TAnalisisCodigo.HistogramaRutinas(const AAmbito: TAmbitoAnalisis): TArray<TRangoRutina>;
var
  LFilas: TArray<TArray<string>>;
  I, LIndice: Integer;
begin
  TFabricaConexiones.Bloquear;
  try
    LFilas := Consultar(CteAmbitoBase +
      ' SELECT CASE WHEN n <= 10 THEN 1 WHEN n <= 25 THEN 2 WHEN n <= 50 THEN 3' +
      ' WHEN n <= 100 THEN 4 WHEN n <= 250 THEN 5 ELSE 6 END AS rango, COUNT(*)' +
      ' FROM (SELECT s.linea_fin - s.linea_inicio + 1 AS n FROM simbolos s JOIN f ON f.id = s.archivo_id' +
      ' WHERE s.tipo IN (' + ListaRutinas + ')) GROUP BY rango',
      ValoresAmbito(AAmbito), 2);
  finally
    TFabricaConexiones.Desbloquear;
  end;

  SetLength(Result, Length(EtiquetasRangos));
  for I := 0 to High(EtiquetasRangos) do
  begin
    Result[I].Etiqueta := EtiquetasRangos[I];
    Result[I].Rutinas := 0;
  end;
  for I := 0 to Integer(Length(LFilas)) - 1 do
  begin
    LIndice := StrToIntDef(LFilas[I][0], 0) - 1;
    if (LIndice >= 0) and (LIndice <= High(Result)) then
      Result[LIndice].Rutinas := StrToInt64Def(LFilas[I][1], 0);
  end;
end;

end.
