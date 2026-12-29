// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Proyecto;

interface

type
  /// <summary>Carpetas por número de archivos cambiados en la última indexación de su trabajo (mapa de calor).</summary>
  TCarpetaCalor = record
    Trabajo: string;
    Ruta: string;
    Cambios: Integer;
  end;

  /// <summary>Archivo sin cambios recientes, sin tests que lo usen y con rutinas que nadie llama.</summary>
  TZombi = record
    Id: Integer;
    Trabajo: string;
    Ruta: string;
    DiasSinCambio: Integer;
    Rutinas: Integer;
    RutinasSinUsos: Integer;
    RutaRaiz: string;
    /// <summary>.dpr o .dpk: un proyecto no tiene rutinas, así que solo cuenta su antigüedad.</summary>
    Proyecto: Boolean;
  end;

  /// <summary>Qué archivos dependen de las unidades de un archivo, y cuáles son tests.</summary>
  TImpactoArchivo = record
    Ruta: string;
    Unidades: TArray<string>;
    Usuarios: TArray<string>;
    UsuariosTests: TArray<string>;
  end;

  TCalor = class sealed
  public
    class function Mapa(ADias, ALimite: Integer): TArray<TCarpetaCalor>; static;
  end;

  TZombis = class sealed
  public
    /// <summary>Archivos sin cambios desde hace ADias, sin tests que los usen y con rutinas sin usos.</summary>
    class function Lista(ADias, ALimite: Integer): TArray<TZombi>; static;
    /// <summary>Ruta absoluta del archivo y raíz de su trabajo. False si no existe o su trabajo está oculto.</summary>
    class function Archivo(AId: Integer; out ARuta, ARutaRaiz: string): Boolean; static;
  end;

  TImpactoArchivos = class sealed
  public
    /// <summary>Dependencias del archivo. AArchivo es el id que aparece en el índice.</summary>
    class function Calcular(AArchivo: Integer): TImpactoArchivo; static;
  end;

  /// <summary>Documento Markdown de la arquitectura de un trabajo: unidades por capa, con su resumen y sus símbolos.</summary>
  TDocumentacion = class sealed
  public
    class function Markdown(ATrabajo: Integer): string; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Perfil,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Busqueda.Informes,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  MaximoUsuarios = 200;

/// <summary>
/// Filas de una consulta, con AColumnas columnas como texto. Cada llamada usa su propio TFDQuery. Solo lee: con la
/// conexión de lectura (antes el cerrojo de escritura, y /zombis con la consulta lenta de código muerto paraba la web
/// y el indexado mientras duraba).
/// </summary>
function Filas(const ASql: string; const AValores: array of Variant; AColumnas: Integer): TArray<TArray<string>>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArray<string>>;
  LFila: TArray<string>;
  I: Integer;
begin
  LLista := TList<TArray<string>>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open(ASql, AValores);
      while not LConsulta.Eof do
      begin
        SetLength(LFila, AColumnas);
        for I := 0 to AColumnas - 1 do
          LFila[I] := LConsulta.Fields[I].AsString;
        LLista.Add(LFila);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

{ TCalor }

class function TCalor.Mapa(ADias, ALimite: Integer): TArray<TCarpetaCalor>;
var
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LCuenta: TDictionary<string, Integer>;
  LClave, LCarpeta: string;
  LLista: TList<TCarpetaCalor>;
  LCarpetaCalor: TCarpetaCalor;
  LPar: TPair<string, Integer>;
  I: Integer;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('calor', 0);
  LCuenta := TDictionary<string, Integer>.Create;
  try
    LFilas := Filas('SELECT c.ruta, t.nombre FROM cambios c JOIN trabajos t ON t.id = c.trabajo_id WHERE c.fecha >= ? AND ' +
      CondicionTrabajoVisible('c.trabajo_id'), [FormatDateTime('yyyy-mm-dd', Now - ADias)], 2);
    for LFila in LFilas do
    begin
      // La clave une trabajo y carpeta con un tabulador, que no puede aparecer en una ruta.
      LCarpeta := ExtractFileDir(LFila[0]);
      LClave := LFila[1] + #9 + LCarpeta;
      if LCuenta.ContainsKey(LClave) then
        LCuenta[LClave] := LCuenta[LClave] + 1
      else
        LCuenta.Add(LClave, 1);
    end;

    LLista := TList<TCarpetaCalor>.Create;
    try
      for LPar in LCuenta do
      begin
        LCarpetaCalor.Trabajo := Copy(LPar.Key, 1, Pos(#9, LPar.Key) - 1);
        LCarpetaCalor.Ruta := Copy(LPar.Key, Pos(#9, LPar.Key) + 1, MaxInt);
        LCarpetaCalor.Cambios := LPar.Value;
        LLista.Add(LCarpetaCalor);
      end;
      LLista.Sort(TComparer<TCarpetaCalor>.Construct(
        function(const AIzquierda, ADerecha: TCarpetaCalor): Integer
        begin
          Result := ADerecha.Cambios - AIzquierda.Cambios;
          if Result = 0 then
            Result := CompareText(AIzquierda.Ruta, ADerecha.Ruta);
        end));
      SetLength(Result, Min(ALimite, Integer(LLista.Count)));
      for I := 0 to Integer(High(Result)) do
        Result[I] := LLista[I];
    finally
      LLista.Free;
    end;
  finally
    LCuenta.Free;
  end;
end;

{ TZombis }

class function TZombis.Archivo(AId: Integer; out ARuta, ARutaRaiz: string): Boolean;
var
  LFilas: TArray<TArray<string>>;
begin
  LFilas := Filas('SELECT a.ruta, t.ruta_raiz FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
    'WHERE a.id = ? AND ' + CondicionTrabajoVisible('a.trabajo_id'), [AId], 2);
  Result := Length(LFilas) = 1;
  ARuta := '';
  ARutaRaiz := '';
  if Result then
  begin
    ARuta := LFilas[0][0];
    ARutaRaiz := LFilas[0][1];
  end;
end;

class function TZombis.Lista(ADias, ALimite: Integer): TArray<TZombi>;
var
  LFilas: TArray<TArray<string>>;
  LFila: TArray<string>;
  LLista: TList<TZombi>;
  LZombi: TZombi;
  LMuerta: TRutinaSinUsos;
  LSinUsos: TDictionary<Integer, Integer>;
  LTrabajos: TDictionary<Integer, Boolean>;
  I, LTrabajo, LCuenta: Integer;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('zombis', 0);
  // Los archivos viejos que no usa ninguna prueba; las rutinas sin usos de cada uno salen después, de TRutinasMuertas por
  // trabajo (antes una subconsulta por rutina en esta misma consulta: con muchos trabajos, minutos).
  LFilas := Filas(
    'SELECT a.id, t.nombre, a.ruta, ' +
    'CAST(julianday(''now'') - julianday(substr(a.fecha_modificacion, 1, 10)) AS INTEGER), ' +
    '(SELECT COUNT(*) FROM simbolos s WHERE s.archivo_id = a.id AND s.tipo IN (''procedure'', ''function'', ''constructor'', ''destructor'')), ' +
    'a.trabajo_id, t.ruta_raiz, a.extension ' +
    'FROM archivos a JOIN trabajos t ON t.id = a.trabajo_id ' +
    'WHERE a.extension IN (''pas'', ''dpr'', ''dpk'') AND substr(a.fecha_modificacion, 1, 10) < ? AND ' +
    CondicionTrabajoVisible('a.trabajo_id') +
    ' AND (a.extension IN (''dpr'', ''dpk'') OR NOT EXISTS (SELECT 1 FROM simbolos u JOIN dependencias d ON d.unidad = u.nombre_minusculas ' +
    'JOIN archivos p ON p.id = d.archivo_id WHERE u.archivo_id = a.id AND u.tipo = ''unit'' ' +
    'AND p.ruta_minusculas LIKE ''%\tests\%''))',
    [FormatDateTime('yyyy-mm-dd', Now - ADias)], 8);

  LSinUsos := TDictionary<Integer, Integer>.Create;
  LTrabajos := TDictionary<Integer, Boolean>.Create;
  LLista := TList<TZombi>.Create;
  try
    for LFila in LFilas do
      LTrabajos.AddOrSetValue(StrToIntDef(LFila[5], 0), True);
    for LTrabajo in LTrabajos.Keys do
      for LMuerta in TRutinasMuertas.DeTrabajo(LTrabajo) do
        if LSinUsos.TryGetValue(LMuerta.ArchivoId, LCuenta) then
          LSinUsos[LMuerta.ArchivoId] := LCuenta + 1
        else
          LSinUsos.Add(LMuerta.ArchivoId, 1);
    for LFila in LFilas do
    begin
      LZombi.Id := StrToIntDef(LFila[0], 0);
      LZombi.Trabajo := LFila[1];
      LZombi.Ruta := LFila[2];
      LZombi.DiasSinCambio := StrToIntDef(LFila[3], 0);
      LZombi.Rutinas := StrToIntDef(LFila[4], 0);
      if not LSinUsos.TryGetValue(LZombi.Id, LCuenta) then
        LCuenta := 0;
      LZombi.RutinasSinUsos := LCuenta;
      LZombi.RutaRaiz := LFila[6];
      LZombi.Proyecto := (LFila[7] = 'dpr') or (LFila[7] = 'dpk');
      if LZombi.Proyecto or (LZombi.RutinasSinUsos > 0) then
        LLista.Add(LZombi);
    end;
    // Los que más rutinas sin usos tienen primero, y como mucho ALimite (lo que antes hacían ORDER BY y LIMIT).
    LLista.Sort(TComparer<TZombi>.Construct(
      function(const A, B: TZombi): Integer
      begin
        Result := B.RutinasSinUsos - A.RutinasSinUsos;
      end));
    while LLista.Count > ALimite do
      LLista.Delete(LLista.Count - 1);
    SetLength(Result, LLista.Count);
    for I := 0 to Integer(LLista.Count) - 1 do
      Result[I] := LLista[I];
  finally
    LLista.Free;
    LTrabajos.Free;
    LSinUsos.Free;
  end;
end;

{ TImpactoArchivos }

class function TImpactoArchivos.Calcular(AArchivo: Integer): TImpactoArchivo;
var
  LFilas, LUsuarios: TArray<TArray<string>>;
  LFila: TArray<string>;
  LVistos: TDictionary<string, Boolean>;
  LUnidades, LUsos, LTests: TList<string>;
  LUnidad, LRuta: string;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('impacto.archivo', 0);
  Result := Default(TImpactoArchivo);
  LFilas := Filas('SELECT a.ruta FROM archivos a WHERE a.id = ? AND ' + CondicionTrabajoVisible('a.trabajo_id'),
    [AArchivo], 1);
  if Length(LFilas) = 0 then
    Exit;
  Result.Ruta := LFilas[0][0];

  LUnidades := TList<string>.Create;
  LUsos := TList<string>.Create;
  LTests := TList<string>.Create;
  LVistos := TDictionary<string, Boolean>.Create;
  try
    LFilas := Filas('SELECT nombre FROM simbolos WHERE archivo_id = ? AND tipo = ''unit''', [AArchivo], 1);
    for LFila in LFilas do
      LUnidades.Add(LFila[0]);

    for LUnidad in LUnidades do
    begin
      LUsuarios := Filas('SELECT DISTINCT p.ruta FROM dependencias d JOIN archivos p ON p.id = d.archivo_id WHERE ' +
        'd.unidad = ? AND p.id <> ? AND ' + CondicionTrabajoVisible('p.trabajo_id') + ' ORDER BY p.ruta',
        [LowerCase(LUnidad), AArchivo], 1);
      for LFila in LUsuarios do
      begin
        LRuta := LFila[0];
        if LVistos.ContainsKey(LRuta) or (LUsos.Count >= MaximoUsuarios) then
          Continue;
        LVistos.Add(LRuta, True);
        if ContainsText(LRuta, '\tests\') then
          LTests.Add(LRuta)
        else
          LUsos.Add(LRuta);
      end;
    end;

    Result.Unidades := LUnidades.ToArray;
    Result.Usuarios := LUsos.ToArray;
    Result.UsuariosTests := LTests.ToArray;
  finally
    LVistos.Free;
    LTests.Free;
    LUsos.Free;
    LUnidades.Free;
  end;
end;

{ TDocumentacion }

class function TDocumentacion.Markdown(ATrabajo: Integer): string;
var
  LUnidades, LResumen, LSimbolos: TArray<TArray<string>>;
  LFila, LSimbolo: TArray<string>;
  LPorCapa: TDictionary<string, TStringBuilder>;
  LBloque: TStringBuilder;
  LCapa, LNombreTrabajo: string;
  LSalida: TStringBuilder;
  LOrden: TArray<string>;
  LCapaBase: string;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('documentacion', ATrabajo);
  LNombreTrabajo := '';
  LSalida := TStringBuilder.Create;
  LPorCapa := TDictionary<string, TStringBuilder>.Create;
  try
    LSimbolos := Filas('SELECT nombre FROM trabajos WHERE id = ?', [ATrabajo], 1);
    if Length(LSimbolos) > 0 then
      LNombreTrabajo := LSimbolos[0][0];

    LUnidades := Filas('SELECT a.id, s.nombre, a.ruta FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE s.tipo = ''unit'' AND a.trabajo_id = ? ORDER BY s.nombre', [ATrabajo], 3);

    for LFila in LUnidades do
    begin
      LCapa := TCapas.CapaDe(LFila[1]);
      if LCapa = '' then
        LCapa := 'Otras';
      if not LPorCapa.TryGetValue(LCapa, LBloque) then
      begin
        LBloque := TStringBuilder.Create;
        LPorCapa.Add(LCapa, LBloque);
      end;

      LBloque.AppendLine('### ' + LFila[1]);
      LBloque.AppendLine('`' + LFila[2] + '`');
      LBloque.AppendLine;
      LResumen := Filas('SELECT texto FROM resumenes WHERE archivo_id = ?', [StrToIntDef(LFila[0], 0)], 1);
      if Length(LResumen) > 0 then
      begin
        LBloque.AppendLine(LResumen[0][0]);
        LBloque.AppendLine;
      end;

      LSimbolos := Filas('SELECT tipo, nombre, COALESCE(firma, '''') FROM simbolos WHERE archivo_id = ? AND ' +
        'tipo IN (''clase'', ''procedure'', ''function'') AND (padre IS NULL OR padre = '''') ORDER BY linea_inicio',
        [StrToIntDef(LFila[0], 0)], 3);
      for LSimbolo in LSimbolos do
      begin
        if LSimbolo[2] <> '' then
          LBloque.AppendLine('- `' + LSimbolo[2] + '`')
        else
          LBloque.AppendLine('- `' + LSimbolo[0] + ' ' + LSimbolo[1] + '`');
      end;
      LBloque.AppendLine;
    end;

    LSalida.AppendLine('# Arquitectura de ' + LNombreTrabajo);
    LSalida.AppendLine;
    LSalida.AppendLine('Generado el ' + FormatDateTime('yyyy-mm-dd hh:nn', Now) + ' desde el índice de MiGuguel.');
    LSalida.AppendLine;

    // Primero las capas en su orden, y al final las unidades que no pertenecen a ninguna.
    LOrden := TCapas.Orden;
    for LCapaBase in LOrden do
      if LPorCapa.TryGetValue(LCapaBase, LBloque) then
      begin
        LSalida.AppendLine('## ' + LCapaBase);
        LSalida.AppendLine;
        LSalida.Append(LBloque.ToString);
      end;
    if LPorCapa.TryGetValue('Otras', LBloque) then
    begin
      LSalida.AppendLine('## Otras');
      LSalida.AppendLine;
      LSalida.Append(LBloque.ToString);
    end;
    Result := LSalida.ToString;
  finally
    for LBloque in LPorCapa.Values do
      LBloque.Free;
    LPorCapa.Free;
    LSalida.Free;
  end;
end;

end.
