// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Tablas;

interface

uses
  FireDAC.Comp.Client;

type
  /// <summary>Un filtro sobre una columna: columna, operador (código de la lista de Operadores) y valor.</summary>
  TFiltroTabla = record
    Columna: string;
    Operador: string;
    Valor: string;
  end;

  TTablaResultado = record
    Columnas: TArray<string>;
    Filas: TArray<TArray<string>>;
    /// <summary>Filas que cumplen el filtro (no solo las de la página).</summary>
    Total: Integer;
  end;

  /// <summary>
  /// Acceso de solo lectura a las tablas del índice, con filtros estructurados y una consulta SELECT. El borrado por
  /// grupo solo se permite en tablas de datos del usuario y siempre con al menos un filtro.
  /// </summary>
  TTablas = class sealed
  public
    const
      /// <summary>Filas por página en el editor.</summary>
      FilasPorPagina = 50;
      /// <summary>Filas máximas de una exportación.</summary>
      MaximoExportacion = 100000;
      /// <summary>Filas máximas de una consulta SELECT libre.</summary>
      MaximoSelect = 500;
    /// <summary>Nombres de las tablas que el editor muestra (sin las internas de FTS ni de sqlite-vec).</summary>
    class function Nombres(AConexion: TFDConnection): TArray<string>; static;
    /// <summary>Columnas de una tabla, en su orden.</summary>
    class function Columnas(AConexion: TFDConnection; const ATabla: string): TArray<string>; static;
    /// <summary>True si el editor puede borrar filas de la tabla.</summary>
    class function EsBorrable(const ATabla: string): Boolean; static;
    /// <summary>Página de filas que cumplen los filtros, ordenada por AOrden (vacío = sin orden).</summary>
    class function Consultar(AConexion: TFDConnection; const ATabla: string; const AFiltros: TArray<TFiltroTabla>;
      const AOrden, ASentido: string; APagina, ATamano: Integer): TTablaResultado; static;
    /// <summary>Número de filas que cumplen los filtros.</summary>
    class function Contar(AConexion: TFDConnection; const ATabla: string; const AFiltros: TArray<TFiltroTabla>): Integer; static;
    /// <summary>Borra las filas que cumplen los filtros. Solo tablas borrables y con al menos un filtro.</summary>
    class function Borrar(AConexion: TFDConnection; const ATabla: string; const AFiltros: TArray<TFiltroTabla>): Integer; static;
    /// <summary>Ejecuta un SELECT escrito por el usuario, con la base en modo solo lectura (PRAGMA query_only).</summary>
    class function EjecutarSelect(AConexion: TFDConnection; const ASql: string): TTablaResultado; static;
    /// <summary>Lista de operadores válidos: código, etiqueta.</summary>
    class function Operadores: TArray<string>; static;
    /// <summary>True si las filas de la tabla se pueden editar: solo los datos del usuario (notas).</summary>
    class function EsEditable(const ATabla: string): Boolean; static;
    /// <summary>Columnas que se pueden cambiar en una tabla editable.</summary>
    class function ColumnasEditables(const ATabla: string): TArray<string>; static;
    /// <summary>Cambia columnas de la fila AId. Solo columnas editables; el texto de notas no puede quedar vacío.</summary>
    class procedure Actualizar(AConexion: TFDConnection; const ATabla: string; AId: Integer;
      const ACambios: TArray<TFiltroTabla>); static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  Data.DB,
  MiGuguel.Datos.Conexion;

const
  Operadores_: array[0..7] of string = ('igual', 'distinto', 'contiene', 'empieza', 'mayor', 'menor', 'nulo', 'no_nulo');
  MaximoLongitudSelect = 4000;

function Pertenece(const AValor: string; const AValores: TArray<string>): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to Integer(High(AValores)) do
    if AValores[I] = AValor then
      Exit(True);
end;

function EscaparLike(const ATexto: string): string;
begin
  // Escape con '~' (el mismo que usa la búsqueda por nombre).
  Result := StringReplace(ATexto, '~', '~~', [rfReplaceAll]);
  Result := StringReplace(Result, '%', '~%', [rfReplaceAll]);
  Result := StringReplace(Result, '_', '~_', [rfReplaceAll]);
end;

/// <summary>Columna comprobada contra la lista real de la tabla, entre comillas: nunca llega texto del usuario al SQL.</summary>
function ColumnaValida(const AColumna: string; const AColumnas: TArray<string>): string;
begin
  if not Pertenece(AColumna, AColumnas) then
    raise Exception.Create(TrF('Columna no válida: %s', [AColumna]));
  Result := '"' + AColumna + '"';
end;

/// <summary>Cláusula WHERE con sus parámetros. Vacía si no hay filtros.</summary>
function ClausulaWhere(const AFiltros: TArray<TFiltroTabla>; const AColumnas: TArray<string>;
  out AValores: TArray<Variant>): string;
var
  I, N: Integer;
  LCondicion: string;
begin
  Result := '';
  AValores := nil;
  for I := 0 to Integer(High(AFiltros)) do
  begin
    if not Pertenece(AFiltros[I].Operador, TTablas.Operadores) then
      raise Exception.Create(TrF('Operador no válido: %s', [AFiltros[I].Operador]));
    LCondicion := ColumnaValida(AFiltros[I].Columna, AColumnas);
    N := Integer(Length(AValores));
    if AFiltros[I].Operador = 'igual' then
      LCondicion := LCondicion + ' = ?'
    else if AFiltros[I].Operador = 'distinto' then
      LCondicion := LCondicion + ' <> ?'
    else if AFiltros[I].Operador = 'contiene' then
      LCondicion := LCondicion + ' LIKE ? ESCAPE ''~'''
    else if AFiltros[I].Operador = 'empieza' then
      LCondicion := LCondicion + ' LIKE ? ESCAPE ''~'''
    else if AFiltros[I].Operador = 'mayor' then
      LCondicion := LCondicion + ' > ?'
    else if AFiltros[I].Operador = 'menor' then
      LCondicion := LCondicion + ' < ?'
    else if AFiltros[I].Operador = 'nulo' then
      LCondicion := LCondicion + ' IS NULL'
    else
      LCondicion := LCondicion + ' IS NOT NULL';

    if LCondicion.Contains('?') then
    begin
      SetLength(AValores, N + 1);
      if AFiltros[I].Operador = 'contiene' then
        AValores[N] := '%' + EscaparLike(AFiltros[I].Valor) + '%'
      else if AFiltros[I].Operador = 'empieza' then
        AValores[N] := EscaparLike(AFiltros[I].Valor) + '%'
      else
        AValores[N] := AFiltros[I].Valor;
    end;
    if Result = '' then
      Result := ' WHERE ' + LCondicion
    else
      Result := Result + ' AND ' + LCondicion;
  end;
end;

class function TTablas.Operadores: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(Operadores_));
  for I := 0 to High(Operadores_) do
    Result[I] := Operadores_[I];
end;

class function TTablas.EsEditable(const ATabla: string): Boolean;
begin
  Result := ATabla = 'notas';
end;

class function TTablas.ColumnasEditables(const ATabla: string): TArray<string>;
begin
  if ATabla = 'notas' then
    Result := ['texto', 'etiquetas', 'simbolo']
  else
    Result := nil;
end;

class procedure TTablas.Actualizar(AConexion: TFDConnection; const ATabla: string; AId: Integer;
  const ACambios: TArray<TFiltroTabla>);
var
  LEditables: TArray<string>;
  LAsignaciones: string;
  LValores: TArray<Variant>;
  I, N: Integer;
begin
  if not EsEditable(ATabla) then
    raise Exception.Create(TrF('Esta tabla no se puede editar desde el editor: %s', [ATabla]));
  if AId < 1 then
    raise Exception.Create(Tr('Fila no válida.'));
  if Length(ACambios) = 0 then
    Exit;
  LEditables := ColumnasEditables(ATabla);
  LAsignaciones := '';
  LValores := nil;
  for I := 0 to Integer(High(ACambios)) do
  begin
    if not Pertenece(ACambios[I].Columna, LEditables) then
      raise Exception.Create(TrF('Columna no editable: %s', [ACambios[I].Columna]));
    if (ACambios[I].Columna = 'texto') and (Trim(ACambios[I].Valor) = '') then
      raise Exception.Create(Tr('El texto de la nota no puede estar vacío.'));
    LAsignaciones := LAsignaciones + IfThen(LAsignaciones = '', '', ', ') + '"' + ACambios[I].Columna + '" = ?';
    N := Integer(Length(LValores));
    SetLength(LValores, N + 1);
    LValores[N] := ACambios[I].Valor;
  end;
  N := Integer(Length(LValores));
  SetLength(LValores, N + 1);
  LValores[N] := AId;
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('UPDATE "' + ATabla + '" SET ' + LAsignaciones + ', "modificada" = datetime(''now'', ''localtime'')' +
      ' WHERE id = ?', LValores);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TTablas.Nombres(AConexion: TFDConnection): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LNombre: string;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT name FROM sqlite_master WHERE type = ''table'' AND name NOT LIKE ''sqlite_%'' ORDER BY name');
    while not LConsulta.Eof do
    begin
      LNombre := LConsulta.Fields[0].AsString;
      // Las tablas internas de FTS5 y de sqlite-vec no se editan: la tabla virtual es la que cuenta.
      if not (EndsText('_data', LNombre) or EndsText('_idx', LNombre) or EndsText('_content', LNombre) or
        EndsText('_docsize', LNombre) or EndsText('_config', LNombre) or ContainsText(LNombre, 'vec_')) then
        LLista.Add(LNombre);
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

class function TTablas.Columnas(AConexion: TFDConnection; const ATabla: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  if not Pertenece(ATabla, Nombres(AConexion)) then
    raise Exception.Create(TrF('Tabla no válida: %s', [ATabla]));
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT name FROM pragma_table_info(?)', [ATabla]);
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

class function TTablas.EsBorrable(const ATabla: string): Boolean;
begin
  // Datos del usuario: notas, clics y ramas quitadas. Nada del índice se borra fila a fila.
  Result := (ATabla = 'notas') or (ATabla = 'clics') or (ATabla = 'ramas_excluidas');
end;

class function TTablas.Consultar(AConexion: TFDConnection; const ATabla: string; const AFiltros: TArray<TFiltroTabla>;
  const AOrden, ASentido: string; APagina, ATamano: Integer): TTablaResultado;
var
  LColumnas: TArray<string>;
  LValores: TArray<Variant>;
  LWhere, LSql, LOrden: string;
  LConsulta: TFDQuery;
  LFilas: TList<TArray<string>>;
  LFila: TArray<string>;
  I: Integer;
begin
  LColumnas := Columnas(AConexion, ATabla);
  LWhere := ClausulaWhere(AFiltros, LColumnas, LValores);
  LOrden := '';
  if AOrden <> '' then
    LOrden := ' ORDER BY ' + ColumnaValida(AOrden, LColumnas) + IfThen(SameText(ASentido, 'desc'), ' DESC', ' ASC');
  if APagina < 1 then
    APagina := 1;

  Result := Default(TTablaResultado);
  Result.Columnas := LColumnas;
  Result.Total := Contar(AConexion, ATabla, AFiltros);

  LFilas := TList<TArray<string>>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LSql := 'SELECT * FROM "' + ATabla + '"' + LWhere + LOrden + ' LIMIT ' + IntToStr(ATamano) + ' OFFSET ' +
      IntToStr((APagina - 1) * ATamano);
    LConsulta.Open(LSql, LValores);
    while not LConsulta.Eof do
    begin
      SetLength(LFila, LConsulta.FieldCount);
      for I := 0 to LConsulta.FieldCount - 1 do
        if LConsulta.Fields[I].DataType = ftBlob then
          LFila[I] := '(binario)'
        else
          LFila[I] := LConsulta.Fields[I].AsString;
      LFilas.Add(LFila);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result.Filas := LFilas.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LFilas.Free;
  end;
end;

class function TTablas.Contar(AConexion: TFDConnection; const ATabla: string; const AFiltros: TArray<TFiltroTabla>): Integer;
var
  LConsulta: TFDQuery;
  LValores: TArray<Variant>;
  LWhere: string;
begin
  LWhere := ClausulaWhere(AFiltros, Columnas(AConexion, ATabla), LValores);
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT COUNT(*) FROM "' + ATabla + '"' + LWhere, LValores);
    Result := LConsulta.Fields[0].AsInteger;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TTablas.Borrar(AConexion: TFDConnection; const ATabla: string; const AFiltros: TArray<TFiltroTabla>): Integer;
var
  LValores: TArray<Variant>;
  LWhere: string;
begin
  if not EsBorrable(ATabla) then
    raise Exception.Create(TrF('Esta tabla no se puede borrar desde el editor: %s', [ATabla]));
  if Length(AFiltros) = 0 then
    raise Exception.Create(Tr('Pon al menos un filtro: no se vacía una tabla entera desde aquí.'));
  LWhere := ClausulaWhere(AFiltros, Columnas(AConexion, ATabla), LValores);
  Result := Contar(AConexion, ATabla, AFiltros);
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('DELETE FROM "' + ATabla + '"' + LWhere, LValores);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TTablas.EjecutarSelect(AConexion: TFDConnection; const ASql: string): TTablaResultado;
var
  LConsulta: TFDQuery;
  LTexto: string;
  LFilas: TList<TArray<string>>;
  LFila: TArray<string>;
  I: Integer;
begin
  LTexto := Trim(ASql);
  if LTexto.EndsWith(';') then
    LTexto := Copy(LTexto, 1, Length(LTexto) - 1);
  if (LTexto = '') or (Length(LTexto) > MaximoLongitudSelect) or not LowerCase(LTexto).StartsWith('select') or
    (Pos(';', LTexto) > 0) then
    raise Exception.Create(Tr('Solo se admite una consulta SELECT de una sola sentencia.'));

  Result := Default(TTablaResultado);
  LFilas := TList<TArray<string>>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    // Modo solo lectura para esta consulta: cualquier escritura falla aunque el texto se hubiera colado.
    AConexion.ExecSQL('PRAGMA query_only = ON');
    try
      LConsulta.Open(LTexto + ' LIMIT ' + IntToStr(MaximoSelect));
      SetLength(Result.Columnas, LConsulta.FieldCount);
      for I := 0 to LConsulta.FieldCount - 1 do
        Result.Columnas[I] := LConsulta.Fields[I].FieldName;
      while not LConsulta.Eof do
      begin
        SetLength(LFila, LConsulta.FieldCount);
        for I := 0 to LConsulta.FieldCount - 1 do
          if LConsulta.Fields[I].DataType = ftBlob then
            LFila[I] := '(binario)'
          else
            LFila[I] := LConsulta.Fields[I].AsString;
        LFilas.Add(LFila);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      AConexion.ExecSQL('PRAGMA query_only = OFF');
    end;
    Result.Filas := LFilas.ToArray;
    Result.Total := Integer(Length(Result.Filas));
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LFilas.Free;
  end;
end;

end.
