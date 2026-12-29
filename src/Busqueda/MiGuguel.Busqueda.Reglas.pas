// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Reglas;

interface

type
  /// <summary>Un incumplimiento de una regla del proyecto, con el archivo y, si aplica, la línea.</summary>
  TInfraccion = record
    Codigo: string;
    Titulo: string;
    /// <summary>error: rompe la compilación o la base. aviso: revisar a mano (heurística).</summary>
    Severidad: string;
    ArchivoId: Integer;
    Ruta: string;
    /// <summary>Línea del incumplimiento, o 0 si la regla es sobre el archivo entero.</summary>
    Linea: Integer;
    Detalle: string;
  end;

  /// <summary>
  /// Reglas de CLAUDE.md que se pueden comprobar sobre el índice. Son comprobaciones aproximadas: las de aviso son
  /// heurísticas y pueden dar falsos positivos.
  /// </summary>
  TReglas = class sealed
  public
    const
      /// <summary>Tope de incumplimientos por regla: la página muestra los primeros.</summary>
      MaximoPorRegla = 200;
    /// <summary>Todas las infracciones de todas las reglas, agrupadas por regla en el orden de su código.</summary>
    /// <summary>Con ATrabajoId > 0, solo las del trabajo indicado.</summary>
    class function Evaluar(ATrabajoId: Integer = 0): TArray<TInfraccion>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Idioma;

const
  CodigoUnidadNoRegistrada = 'R1';
  CodigoSqlConcatenado = 'R2';
  CodigoSinBom = 'R3';

/// <summary>Condición SQL para acotar a un trabajo (alias a de archivos); vacía si ATrabajoId no es positivo.</summary>
function FiltroTrabajo(ATrabajoId: Integer): string;
begin
  if ATrabajoId > 0 then
    Result := ' AND a.trabajo_id = ' + IntToStr(ATrabajoId)
  else
    Result := '';
end;

/// <summary>R1: una unidad del trabajo que ningún .dpr ni .dproj registra. Solo se comprueba si hay proyectos indexados.</summary>
function UnidadesNoRegistradas(ATrabajoId: Integer): TArray<TInfraccion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TInfraccion>;
  LInfraccion: TInfraccion;
begin
  LLista := TList<TInfraccion>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, a.ruta, s.nombre FROM archivos a JOIN simbolos s ON s.archivo_id = a.id ' +
      'WHERE s.tipo = ''unit'' AND a.extension = ''pas'' AND ' + CondicionTrabajoVisible('a.trabajo_id') + FiltroTrabajo(ATrabajoId) + ' AND a.ruta_minusculas NOT LIKE ''%\vendor\%'' AND EXISTS (SELECT 1 FROM proyecto_miembros m ' +
      'JOIN archivos p ON p.id = m.archivo_id WHERE p.trabajo_id = a.trabajo_id) AND NOT EXISTS ' +
      '(SELECT 1 FROM proyecto_miembros m WHERE m.absoluta = a.ruta_minusculas) ORDER BY a.ruta_minusculas ' +
      'LIMIT ' + IntToStr(TReglas.MaximoPorRegla));
    while not LConsulta.Eof do
    begin
      LInfraccion := Default(TInfraccion);
      LInfraccion.Codigo := CodigoUnidadNoRegistrada;
      LInfraccion.Titulo := Tr('Unidad sin registrar en el .dpr o .dproj');
      LInfraccion.Severidad := 'error';
      LInfraccion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LInfraccion.Ruta := LConsulta.Fields[1].AsString;
      LInfraccion.Detalle := TrF('La unidad %s no está en ningún proyecto del trabajo. El IDE no la compila hasta ' +
          'que la añadas al .dpr.', [LConsulta.Fields[2].AsString]);
      LLista.Add(LInfraccion);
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

/// <summary>R2: líneas que parecen SQL armado con + en vez de parámetros ?. Heurística: aviso.</summary>
function SqlConcatenado(ATrabajoId: Integer): TArray<TInfraccion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TInfraccion>;
  LInfraccion: TInfraccion;
begin
  LLista := TList<TInfraccion>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, a.ruta, l.num_linea, l.texto FROM lineas_fts l JOIN archivos a ON a.id = l.archivo_id ' +
      'WHERE ' + CondicionTrabajoVisible('a.trabajo_id') + FiltroTrabajo(ATrabajoId) + ' AND (l.texto LIKE ''%select %'' OR l.texto LIKE ''%update %'' OR l.texto LIKE ''%insert into%'' ' +
      'OR l.texto LIKE ''%delete from%'') AND l.texto LIKE ''%''''%'' AND l.texto LIKE ''%+%'' ' +
      'AND l.texto NOT LIKE ''%?%'' ORDER BY a.ruta_minusculas, l.num_linea LIMIT ' + IntToStr(TReglas.MaximoPorRegla));
    while not LConsulta.Eof do
    begin
      LInfraccion := Default(TInfraccion);
      LInfraccion.Codigo := CodigoSqlConcatenado;
      LInfraccion.Titulo := Tr('SQL armado con + (usar parámetros ?)');
      LInfraccion.Severidad := 'aviso';
      LInfraccion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LInfraccion.Ruta := LConsulta.Fields[1].AsString;
      LInfraccion.Linea := LConsulta.Fields[2].AsInteger;
      LInfraccion.Detalle := Trim(LConsulta.Fields[3].AsString);
      LLista.Add(LInfraccion);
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

/// <summary>
/// R3: archivos .pas sin BOM que tienen letras acentuadas. Sin BOM, Delphi los lee como ANSI y los textos salen rotos.
/// Las letras se buscan en las líneas indexadas del archivo (rowid = archivo_id * 4194304 + línea).
/// </summary>
function PasSinBomConAcentos(ATrabajoId: Integer): TArray<TInfraccion>;
var
  LConsulta: TFDQuery;
  LLista: TList<TInfraccion>;
  LInfraccion: TInfraccion;
  LAcentos: string;
begin
  LAcentos := 'l.texto LIKE ''%á%'' OR l.texto LIKE ''%é%'' OR l.texto LIKE ''%í%'' OR l.texto LIKE ''%ó%'' ' +
    'OR l.texto LIKE ''%ú%'' OR l.texto LIKE ''%ñ%'' OR l.texto LIKE ''%Á%'' OR l.texto LIKE ''%É%'' ' +
    'OR l.texto LIKE ''%Í%'' OR l.texto LIKE ''%Ó%'' OR l.texto LIKE ''%Ú%'' OR l.texto LIKE ''%Ñ%''';
  LLista := TList<TInfraccion>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, a.ruta FROM archivos a WHERE a.extension = ''pas'' AND ' + CondicionTrabajoVisible('a.trabajo_id') + FiltroTrabajo(ATrabajoId) + ' AND ' +
      'a.codificacion_detectada IN (''utf-8'', ''windows-1252'') AND EXISTS (SELECT 1 FROM lineas_fts l ' +
      'WHERE l.rowid >= a.id * 4194304 AND l.rowid < (a.id + 1) * 4194304 AND (' + LAcentos + ')) ' +
      'ORDER BY a.ruta_minusculas LIMIT ' + IntToStr(TReglas.MaximoPorRegla));
    while not LConsulta.Eof do
    begin
      LInfraccion := Default(TInfraccion);
      LInfraccion.Codigo := CodigoSinBom;
      LInfraccion.Titulo := Tr('Archivo con acentos sin BOM UTF-8');
      LInfraccion.Severidad := 'error';
      LInfraccion.ArchivoId := LConsulta.Fields[0].AsInteger;
      LInfraccion.Ruta := LConsulta.Fields[1].AsString;
      LInfraccion.Detalle := Tr('Guárdalo en UTF-8 con BOM; sin BOM los textos con acentos salen rotos (Ã­ndice).');
      LLista.Add(LInfraccion);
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

class function TReglas.Evaluar(ATrabajoId: Integer): TArray<TInfraccion>;
var
  LLista: TList<TInfraccion>;
  LParte: TArray<TInfraccion>;
  LInfraccion: TInfraccion;
begin
  LLista := TList<TInfraccion>.Create;
  try
    for LInfraccion in UnidadesNoRegistradas(ATrabajoId) do
      LLista.Add(LInfraccion);
    LParte := SqlConcatenado(ATrabajoId);
    for LInfraccion in LParte do
      LLista.Add(LInfraccion);
    LParte := PasSinBomConAcentos(ATrabajoId);
    for LInfraccion in LParte do
      LLista.Add(LInfraccion);
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
