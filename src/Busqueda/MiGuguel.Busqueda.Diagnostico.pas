// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Diagnostico;

interface

uses
  System.Generics.Collections;

type
  /// <summary>Un identificador citado en un comentario que ya no existe en el código indexado.</summary>
  TDocHuerfana = record
    Ruta: string;
    Linea: Integer;
    Identificador: string;
  end;

  /// <summary>Una unidad con demasiadas responsabilidades: muchas rutinas que no se parecen entre sí.</summary>
  TUnidadDios = record
    Ruta: string;
    Rutinas: Integer;
    Prefijos: Integer;
    Puntuacion: Integer;
  end;

  /// <summary>Un identificador usado muchas veces con un nombre que no dice qué es.</summary>
  TNombreMejorable = record
    Nombre: string;
    Ruta: string;
    Usos: Integer;
  end;

  /// <summary>
  /// Diagnóstico del código indexado: documentación que miente, unidades que hacen demasiado y nombres poco claros.
  /// Son señales heurísticas: cada resultado es una pista para mirar, no un veredicto.
  /// </summary>
  TDiagnostico = class sealed
  public const
    /// <summary>Una unidad es «dios» con al menos tantas rutinas...</summary>
    MinimoDios = 25;
    /// <summary>...y al menos tantos prefijos distintos (Calcular, Guardar, Imprimir...).</summary>
    MinimoPrefijos = 6;
    /// <summary>Un nombre genérico solo se señala si se usa al menos tantas veces.</summary>
    MinimoUsosNombre = 3;
    MaxArchivosDoc = 400;
    MaxResultados = 30;
  public
    /// <summary>Primera palabra de un identificador CamelCase, sin la T/F/E/I inicial de los tipos: CalcularTotal → Calcular.</summary>
    class function PrefijoCamel(const ANombre: string): string; static;
    class function EsDios(ARutinas, APrefijos: Integer): Boolean; static;
    class function EsGenerico(const ANombre: string): Boolean; static;
    /// <summary>Identificadores CamelCase de un comentario (lo que va tras //) que no están en ASimbolos (en minúsculas).</summary>
    class function IdentificadoresHuerfanos(const ATexto: string; ASimbolos: TDictionary<string, Boolean>): TArray<string>; static;
    class function DocHuerfana(ATrabajoId: Integer): TArray<TDocHuerfana>; static;
    class function Dioses(ATrabajoId: Integer): TArray<TUnidadDios>; static;
    class function Mejorables(ATrabajoId: Integer): TArray<TNombreMejorable>; static;
  end;

implementation

uses
  System.Generics.Defaults,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.UsosVisibles,
  MiGuguel.Datos.Conexion;

const
  RutinasSql = '(''procedure'', ''function'', ''constructor'', ''destructor'')';
  NombresGenericos: array[0..19] of string = ('datos', 'data', 'util', 'utils', 'helper', 'helpers', 'temp', 'tmp',
    'aux', 'cosa', 'misc', 'manager', 'handler', 'procesar', 'proceso', 'valor', 'value', 'item', 'obj', 'foo');

class function TDiagnostico.PrefijoCamel(const ANombre: string): string;
var
  LNombre: string;
  I: Integer;
begin
  LNombre := ANombre;
  if (Length(LNombre) > 1) and CharInSet(LNombre[1], ['T', 'F', 'E', 'I']) and CharInSet(LNombre[2], ['A'..'Z']) then
    LNombre := Copy(LNombre, 2, MaxInt);
  if LNombre = '' then
    Exit('');
  Result := LNombre[1];
  for I := 2 to Length(LNombre) do
  begin
    if CharInSet(LNombre[I], ['A'..'Z']) then
      Break;
    Result := Result + LNombre[I];
  end;
end;

class function TDiagnostico.EsDios(ARutinas, APrefijos: Integer): Boolean;
begin
  Result := (ARutinas >= MinimoDios) and (APrefijos >= MinimoPrefijos);
end;

class function TDiagnostico.EsGenerico(const ANombre: string): Boolean;
var
  LNombre: string;
begin
  LNombre := ANombre;
  if (Length(LNombre) > 1) and CharInSet(LNombre[1], ['T', 'F', 'E', 'I']) and CharInSet(LNombre[2], ['A'..'Z']) then
    LNombre := Copy(LNombre, 2, MaxInt);
  LNombre := LowerCase(LNombre);
  Result := (Length(LNombre) <= 2) or MatchText(LNombre, NombresGenericos);
end;

class function TDiagnostico.IdentificadoresHuerfanos(const ATexto: string;
  ASimbolos: TDictionary<string, Boolean>): TArray<string>;
var
  LComentario, LToken: string;
  LLista: TList<string>;
  I, LInicio, LMayusculas, LMinusculas: Integer;
begin
  Result := nil;
  I := Pos('//', ATexto);
  if I = 0 then
    Exit;
  LComentario := Copy(ATexto, I + 2, MaxInt);
  LLista := TList<string>.Create;
  try
    I := 1;
    while I <= Length(LComentario) do
    begin
      if not CharInSet(LComentario[I], ['A'..'Z', 'a'..'z']) then
      begin
        Inc(I);
        Continue;
      end;
      LInicio := I;
      while (I <= Length(LComentario)) and CharInSet(LComentario[I], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(I);
      LToken := Copy(LComentario, LInicio, I - LInicio);
      // Un identificador CamelCase tiene al menos dos mayúsculas y alguna minúscula, y no es una palabra corta. Sin
      // minúsculas es una palabra de SQL o una sigla (SELECT, ORDER, OOXML), no un nombre.
      LMayusculas := 0;
      LMinusculas := 0;
      for LInicio := 1 to Length(LToken) do
        if CharInSet(LToken[LInicio], ['A'..'Z']) then
          Inc(LMayusculas)
        else if CharInSet(LToken[LInicio], ['a'..'z']) then
          Inc(LMinusculas);
      if (Length(LToken) >= 5) and (LMayusculas >= 2) and (LMinusculas > 0) and
        not ASimbolos.ContainsKey(LowerCase(LToken)) and
        not LLista.Contains(LToken) then
        LLista.Add(LToken);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TDiagnostico.DocHuerfana(ATrabajoId: Integer): TArray<TDocHuerfana>;
var
  LSimbolos: TDictionary<string, Boolean>;
  LArchivos: TList<string>;
  LConsulta, LConsulta2, LConsulta3: TFDQuery;
  LLista: TList<TDocHuerfana>;
  LRegistro: TDocHuerfana;
  LLineas: TArray<string>;
  LIdentificadores: TArray<string>;
  LRuta, LIdentificador: string;
  I, J: Integer;
begin
  LSimbolos := TDictionary<string, Boolean>.Create;
  LArchivos := TList<string>.Create;
  LLista := TList<TDocHuerfana>.Create;
  LConsulta := TFDQuery.Create(nil);
  LConsulta2 := TFDQuery.Create(nil);
  LConsulta3 := TFDQuery.Create(nil);
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT DISTINCT s.nombre_minusculas FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ?', [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LSimbolos.AddOrSetValue(LConsulta.Fields[0].AsString, True);
        LConsulta.Next;
      end;
      LConsulta.Close;
      // Un nombre que el código del trabajo usa existe, aunque se declare fuera del índice: funciones de la RTL
      // (ExtractFileName), clases de librerías y parámetros (AOrden). referencias no guarda lo que va en comentarios.
      LConsulta3.Connection := TFabricaConexiones.Conexion;
      LConsulta3.Open('SELECT DISTINCT r.nombre FROM referencias r JOIN archivos a ON a.id = r.archivo_id ' +
        'WHERE a.trabajo_id = ?', [ATrabajoId]);
      while not LConsulta3.Eof do
      begin
        LSimbolos.AddOrSetValue(LConsulta3.Fields[0].AsString, True);
        LConsulta3.Next;
      end;
      LConsulta3.Close;
      // Otra consulta con otros parámetros: va en su propio TFDQuery (reutilizar el mismo deja la lista de campos vacía).
      LConsulta2.Connection := TFabricaConexiones.Conexion;
      LConsulta2.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND LOWER(extension) = ''pas'' ORDER BY ruta LIMIT ?',
        [ATrabajoId, MaxArchivosDoc]);
      while not LConsulta2.Eof do
      begin
        LArchivos.Add(LConsulta2.Fields[0].AsString);
        LConsulta2.Next;
      end;
      LConsulta2.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LRuta in LArchivos do
    begin
      if not TFile.Exists(LRuta) then
        Continue;
      try
        LLineas := TFile.ReadAllLines(LRuta);
      except
        // Archivo que no se puede leer ahora mismo: se salta sin parar el diagnóstico.
        Continue;
      end;
      for I := 0 to Integer(High(LLineas)) do
      begin
        LIdentificadores := IdentificadoresHuerfanos(LLineas[I], LSimbolos);
        for J := 0 to Integer(High(LIdentificadores)) do
        begin
          LIdentificador := LIdentificadores[J];
          LRegistro.Ruta := LRuta;
          LRegistro.Linea := I + 1;
          LRegistro.Identificador := LIdentificador;
          LLista.Add(LRegistro);
          if LLista.Count >= MaxResultados * 4 then
            Break;
        end;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta3.Free;
    LConsulta2.Free;
    LConsulta.Free;
    LLista.Free;
    LArchivos.Free;
    LSimbolos.Free;
  end;
end;

class function TDiagnostico.Dioses(ATrabajoId: Integer): TArray<TUnidadDios>;
type
  TCuenta = record
    Rutinas: Integer;
    Prefijos: TDictionary<string, Boolean>;
  end;
var
  LCuentas: TDictionary<string, TCuenta>;
  LConsulta: TFDQuery;
  LCuenta: TCuenta;
  LUnidad: TUnidadDios;
  LRuta, LNombre, LTipo, LPrefijo: string;
  LClave: string;
  LFiltradas: TList<TUnidadDios>;
begin
  LCuentas := TDictionary<string, TCuenta>.Create;
  LConsulta := TFDQuery.Create(nil);
  LFiltradas := TList<TUnidadDios>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT a.ruta, s.nombre, s.tipo FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND (s.tipo IN ' + RutinasSql + ' OR s.tipo = ''clase'')' + TAmbito.SqlSinVendor('a'), [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        LRuta := LConsulta.Fields[0].AsString;
        LNombre := LConsulta.Fields[1].AsString;
        LTipo := LConsulta.Fields[2].AsString;
        if not LCuentas.TryGetValue(LRuta, LCuenta) then
        begin
          LCuenta.Rutinas := 0;
          LCuenta.Prefijos := TDictionary<string, Boolean>.Create;
        end;
        if LTipo <> 'clase' then
          Inc(LCuenta.Rutinas);
        LPrefijo := LowerCase(TDiagnostico.PrefijoCamel(LNombre));
        LCuenta.Prefijos.AddOrSetValue(LPrefijo, True);
        LCuentas.AddOrSetValue(LRuta, LCuenta);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LClave in LCuentas.Keys do
    begin
      LCuenta := LCuentas[LClave];
      if TDiagnostico.EsDios(LCuenta.Rutinas, Integer(LCuenta.Prefijos.Count)) then
      begin
        LUnidad.Ruta := LClave;
        LUnidad.Rutinas := LCuenta.Rutinas;
        LUnidad.Prefijos := Integer(LCuenta.Prefijos.Count);
        LUnidad.Puntuacion := LCuenta.Rutinas + 2 * LUnidad.Prefijos;
        LFiltradas.Add(LUnidad);
      end;
    end;
    LFiltradas.Sort(TComparer<TUnidadDios>.Construct(
      function(const A, B: TUnidadDios): Integer
      begin
        Result := B.Puntuacion - A.Puntuacion;
        if Result = 0 then
          Result := CompareText(A.Ruta, B.Ruta);
      end));
    if LFiltradas.Count > MaxResultados then
      LFiltradas.Count := MaxResultados;
    Result := LFiltradas.ToArray;
  finally
    for LClave in LCuentas.Keys do
      LCuentas[LClave].Prefijos.Free;
    LFiltradas.Free;
    LConsulta.Free;
    LCuentas.Free;
  end;
end;

class function TDiagnostico.Mejorables(ATrabajoId: Integer): TArray<TNombreMejorable>;
var
  LConsulta: TFDQuery;
  LLista: TList<TNombreMejorable>;
  LRegistro: TNombreMejorable;
  LUsos: TDictionary<Integer, Integer>;
  LVistos: TDictionary<string, Boolean>;
begin
  LConsulta := TFDQuery.Create(nil);
  LLista := TList<TNombreMejorable>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  // Los usos, solo los que pueden ver cada símbolo, de una pasada por trabajo (TUsosVisibles): la subconsulta por
  // símbolo tardaba minutos con varios trabajos grandes.
  LUsos := TUsosVisibles.DeTrabajo(ATrabajoId, '''const'', ''clase'', ''procedure'', ''function''');
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT s.id, s.nombre, a.ruta FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
        'WHERE a.trabajo_id = ? AND s.tipo IN (''const'', ''clase'', ''procedure'', ''function'') ' +
        TAmbito.SqlSinVendor('a'), [ATrabajoId]);
      while not LConsulta.Eof do
      begin
        // Una fila por nombre y archivo: la declaración en interface y la de implementation son el mismo nombre.
        if EsGenerico(LConsulta.Fields[1].AsString) and
          not LVistos.ContainsKey(LConsulta.Fields[1].AsString + '|' + LConsulta.Fields[2].AsString) and
          LUsos.TryGetValue(LConsulta.Fields[0].AsInteger, LRegistro.Usos) and (LRegistro.Usos >= MinimoUsosNombre) then
        begin
          LVistos.Add(LConsulta.Fields[1].AsString + '|' + LConsulta.Fields[2].AsString, True);
          LRegistro.Nombre := LConsulta.Fields[1].AsString;
          LRegistro.Ruta := LConsulta.Fields[2].AsString;
          LLista.Add(LRegistro);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    LLista.Sort(TComparer<TNombreMejorable>.Construct(
      function(const A, B: TNombreMejorable): Integer
      begin
        Result := B.Usos - A.Usos;
        if Result = 0 then
          Result := CompareText(A.Nombre, B.Nombre);
      end));
    if LLista.Count > MaxResultados then
      LLista.Count := MaxResultados;
    Result := LLista.ToArray;
  finally
    LUsos.Free;
    LVistos.Free;
    LLista.Free;
    LConsulta.Free;
  end;
end;

end.
