// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Dependencias;

interface

uses
  System.SysUtils;

type
  /// <summary>Una unidad relacionada con otra por una cláusula uses.</summary>
  TRelacionUnidad = record
    /// <summary>Nombre tal como está escrito en el código.</summary>
    Nombre: string;
    /// <summary>interface, implementation o programa: dónde está la cláusula uses.</summary>
    Seccion: string;
    /// <summary>Archivo que define la unidad (el que la usa, en UsadaPor), o 0 si no está indexada.</summary>
    ArchivoId: Integer;
    /// <summary>Ruta del archivo. Solo la rellenan Definiciones, para distinguir copias de una misma unidad, y UsadaPor.</summary>
    Ruta: string;
  end;

  /// <summary>Una unidad y por cuántos archivos distintos es usada.</summary>
  TUnidadUsada = record
    Nombre: string;
    Usos: Integer;
    ArchivoId: Integer;
  end;

  /// <summary>
  /// Dependencias entre unidades a partir de las cláusulas uses indexadas. Una unidad se identifica por su nombre
  /// (sin distinguir mayúsculas), también con puntos: MiGuguel.Datos.Conexion. Si dos trabajos definen una unidad con
  /// el mismo nombre se tratan como una. Cada método toma el lock de la conexión compartida.
  /// </summary>
  TDependencias = class sealed
  public const
    MaxRelaciones = 300;
    MaxUnidades = 100;
    /// <summary>Se compara en minúsculas y sin espacios.</summary>
    class function Normalizar(const AUnidad: string): string; static;
    /// <summary>Unidades que usa la indicada, las de interface primero. ARaiz opcional: nombre de un trabajo.</summary>
    class function Usa(const AUnidad, ARaiz: string): TArray<TRelacionUnidad>; static;
    /// <summary>Unidades que usan la indicada (ArchivoId es el archivo de la unidad que la usa).</summary>
    class function UsadaPor(const AUnidad, ARaiz: string): TArray<TRelacionUnidad>; static;
    /// <summary>Archivos que definen la unidad (normalmente uno).</summary>
    class function Definiciones(const AUnidad, ARaiz: string): TArray<TRelacionUnidad>; static;
    /// <summary>
    /// Proyectos indexados (.dpr, .dpk) con ese nombre, escrito con o sin extensión. Un programa no tiene símbolo de
    /// unidad, así que Definiciones no lo encuentra. ArchivoId y Ruta van rellenos; Nombre es el del archivo.
    /// </summary>
    class function Proyectos(const AProyecto, ARaiz: string): TArray<TRelacionUnidad>; static;
    /// <summary>Unidades (.pas indexados) que registra un proyecto en su .dpr o .dpk: ArchivoId y Ruta van rellenos.</summary>
    class function MiembrosDe(AProyectoId: Integer): TArray<TRelacionUnidad>; static;
    /// <summary>
    /// Unidades (.pas) que un proyecto nombra en su .dpr o .dpk pero que no están en el índice de su trabajo: rutas en
    /// minúsculas, tal como las guarda el índice. Pueden faltar en el disco (un submódulo de git sin descargar), estar
    /// en una carpeta excluida o ser de una extensión que el trabajo no indexa.
    /// </summary>
    class function MiembrosNoIndexados(AProyectoId: Integer): TArray<string>; static;
    /// <summary>Las unidades más usadas por el resto del código indexado.</summary>
    class function MasUsadas(const ARaiz: string; ALimite: Integer): TArray<TUnidadUsada>; static;
    /// <summary>Nombres que aparecen en las dos listas: unidades que se usan entre sí (dependencia circular directa).</summary>
    class function Mutuas(const AUsa, AUsadaPor: TArray<TRelacionUnidad>): TArray<string>; static;
  end;

implementation

uses
  System.Generics.Collections,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  // Orden de las secciones: la interface es la dependencia «fuerte».
  OrdenSeccion = 'CASE d.seccion WHEN ''interface'' THEN 0 WHEN ''implementation'' THEN 1 ELSE 2 END';

class function TDependencias.Normalizar(const AUnidad: string): string;
begin
  Result := LowerCase(Trim(AUnidad));
end;

/// <summary>
/// Condición SQL de ámbito: solo trabajos visibles y, si hay raíz, solo ese trabajo por nombre.
/// El parámetro de la raíz va al final de la lista.
/// </summary>
function CondicionRaiz(const ARaiz, AAlias: string): string;
begin
  Result := ' AND ' + CondicionTrabajoVisible(AAlias + '.trabajo_id');
  if ARaiz <> '' then
    Result := Result + ' AND ' + AAlias + '.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
end;

function ConValores(const AValores: array of Variant; const ARaiz: string): TArray<Variant>;
var
  I: Integer;
begin
  SetLength(Result, Length(AValores) + Ord(ARaiz <> ''));
  for I := 0 to Integer(Length(AValores)) - 1 do
    Result[I] := AValores[I];
  if ARaiz <> '' then
    Result[High(Result)] := ARaiz;
end;

class function TDependencias.Proyectos(const AProyecto, ARaiz: string): TArray<TRelacionUnidad>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
  LNombre: string;
begin
  LNombre := Normalizar(AProyecto);
  LLista := TList<TRelacionUnidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, a.nombre, a.ruta FROM archivos a WHERE a.extension IN (''dpr'', ''dpk'') ' +
      'AND LOWER(a.nombre) IN (?, ? || ''.dpr'', ? || ''.dpk'')' + CondicionRaiz(ARaiz, 'a') +
      ' ORDER BY a.ruta_minusculas LIMIT 20', ConValores([LNombre, LNombre, LNombre], ARaiz));
    while not LConsulta.Eof do
    begin
      LRelacion := Default(TRelacionUnidad);
      LRelacion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LRelacion.Nombre := LConsulta.Fields[1].AsString;
      LRelacion.Ruta := LConsulta.Fields[2].AsString;
      LLista.Add(LRelacion);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.MiembrosDe(AProyectoId: Integer): TArray<TRelacionUnidad>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
begin
  LLista := TList<TRelacionUnidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // Solo los miembros que están en el índice del mismo trabajo: los demás (RTL, librerías) no se pueden archivar.
    LConsulta.Open('SELECT a.id, a.nombre, a.ruta FROM proyecto_miembros m JOIN archivos p ON p.id = m.archivo_id ' +
      'JOIN archivos a ON a.ruta_minusculas = m.absoluta AND a.trabajo_id = p.trabajo_id ' +
      'WHERE m.archivo_id = ? AND a.extension = ''pas'' ORDER BY a.ruta_minusculas LIMIT ' + IntToStr(MaxRelaciones),
      [AProyectoId]);
    while not LConsulta.Eof do
    begin
      LRelacion := Default(TRelacionUnidad);
      LRelacion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LRelacion.Nombre := LConsulta.Fields[1].AsString;
      LRelacion.Ruta := LConsulta.Fields[2].AsString;
      LLista.Add(LRelacion);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.MiembrosNoIndexados(AProyectoId: Integer): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT m.absoluta FROM proyecto_miembros m JOIN archivos p ON p.id = m.archivo_id ' +
      'WHERE m.archivo_id = ? AND m.absoluta LIKE ''%.pas'' AND NOT EXISTS (SELECT 1 FROM archivos a ' +
      'WHERE a.ruta_minusculas = m.absoluta AND a.trabajo_id = p.trabajo_id) ORDER BY m.absoluta LIMIT ' +
      IntToStr(MaxRelaciones), [AProyectoId]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.Definiciones(const AUnidad, ARaiz: string): TArray<TRelacionUnidad>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
begin
  LLista := TList<TRelacionUnidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT s.archivo_id, s.nombre, a.ruta FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE s.tipo = ''unit'' AND s.nombre_minusculas = ?' + CondicionRaiz(ARaiz, 'a') +
      ' ORDER BY a.ruta_minusculas LIMIT 20', ConValores([Normalizar(AUnidad)], ARaiz));
    while not LConsulta.Eof do
    begin
      LRelacion := Default(TRelacionUnidad);
      LRelacion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LRelacion.Nombre := LConsulta.Fields[1].AsString;
      LRelacion.Ruta := LConsulta.Fields[2].AsString;
      LLista.Add(LRelacion);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.Usa(const AUnidad, ARaiz: string): TArray<TRelacionUnidad>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
begin
  LLista := TList<TRelacionUnidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // Si la unidad está en varios archivos, GROUP BY junta sus dependencias repetidas.
    LConsulta.Open('SELECT MIN(d.nombre), d.seccion, COALESCE((SELECT MIN(s.archivo_id) FROM simbolos s ' +
      'WHERE s.tipo = ''unit'' AND s.nombre_minusculas = d.unidad), 0) FROM dependencias d WHERE d.archivo_id IN (' +
      'SELECT s.archivo_id FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE s.tipo = ''unit'' AND s.nombre_minusculas = ?' + CondicionRaiz(ARaiz, 'a') + ') ' +
      'GROUP BY d.unidad, d.seccion ORDER BY ' + OrdenSeccion + ', d.unidad LIMIT ' + IntToStr(MaxRelaciones),
      ConValores([Normalizar(AUnidad)], ARaiz));
    while not LConsulta.Eof do
    begin
      LRelacion.Nombre := LConsulta.Fields[0].AsString;
      LRelacion.Seccion := LConsulta.Fields[1].AsString;
      LRelacion.ArchivoId := LConsulta.Fields[2].AsInteger;
      LLista.Add(LRelacion);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.UsadaPor(const AUnidad, ARaiz: string): TArray<TRelacionUnidad>;
var
  LConsulta: TFDQuery;
  LLista: TList<TRelacionUnidad>;
  LRelacion: TRelacionUnidad;
begin
  LLista := TList<TRelacionUnidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // El nombre de la unidad que usa es el de su símbolo unit; si no lo tiene (un .dpr), el del archivo.
    LConsulta.Open('SELECT COALESCE((SELECT s.nombre FROM simbolos s WHERE s.archivo_id = d.archivo_id AND ' +
      's.tipo = ''unit'' LIMIT 1), a.nombre), d.seccion, d.archivo_id, a.ruta FROM dependencias d ' +
      'JOIN archivos a ON a.id = d.archivo_id WHERE d.unidad = ?' + CondicionRaiz(ARaiz, 'a') +
      ' ORDER BY ' + OrdenSeccion + ', a.ruta_minusculas LIMIT ' + IntToStr(MaxRelaciones),
      ConValores([Normalizar(AUnidad)], ARaiz));
    while not LConsulta.Eof do
    begin
      LRelacion.Nombre := LConsulta.Fields[0].AsString;
      LRelacion.Seccion := LConsulta.Fields[1].AsString;
      LRelacion.ArchivoId := LConsulta.Fields[2].AsInteger;
      LRelacion.Ruta := LConsulta.Fields[3].AsString;
      LLista.Add(LRelacion);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.MasUsadas(const ARaiz: string; ALimite: Integer): TArray<TUnidadUsada>;
var
  LConsulta: TFDQuery;
  LLista: TList<TUnidadUsada>;
  LUnidad: TUnidadUsada;
begin
  if ALimite < 1 then
    ALimite := 1;
  if ALimite > MaxUnidades then
    ALimite := MaxUnidades;
  LLista := TList<TUnidadUsada>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT MIN(d.nombre), COUNT(DISTINCT d.archivo_id), COALESCE((SELECT MIN(s.archivo_id) FROM ' +
      'simbolos s WHERE s.tipo = ''unit'' AND s.nombre_minusculas = d.unidad), 0) FROM dependencias d ' +
      'JOIN archivos a ON a.id = d.archivo_id WHERE 1 = 1' + CondicionRaiz(ARaiz, 'a') +
      ' GROUP BY d.unidad ORDER BY 2 DESC, d.unidad LIMIT ' + IntToStr(ALimite), ConValores([], ARaiz));
    while not LConsulta.Eof do
    begin
      LUnidad.Nombre := LConsulta.Fields[0].AsString;
      LUnidad.Usos := LConsulta.Fields[1].AsInteger;
      LUnidad.ArchivoId := LConsulta.Fields[2].AsInteger;
      LLista.Add(LUnidad);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TDependencias.Mutuas(const AUsa, AUsadaPor: TArray<TRelacionUnidad>): TArray<string>;
var
  LUsadas: TDictionary<string, string>;
  LRelacion: TRelacionUnidad;
  LLista: TList<string>;
begin
  LUsadas := TDictionary<string, string>.Create;
  LLista := TList<string>.Create;
  try
    for LRelacion in AUsa do
      LUsadas.AddOrSetValue(Normalizar(LRelacion.Nombre), LRelacion.Nombre);
    for LRelacion in AUsadaPor do
      if LUsadas.ContainsKey(Normalizar(LRelacion.Nombre)) and not LLista.Contains(LRelacion.Nombre) then
        LLista.Add(LRelacion.Nombre);
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LUsadas.Free;
  end;
end;

end.
