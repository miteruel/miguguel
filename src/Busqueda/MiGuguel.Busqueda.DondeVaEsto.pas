// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.DondeVaEsto;

interface

const
  /// <summary>Cuántas unidades candidatas devuelve Proponer si no se pide otra cantidad.</summary>
  MaxUnidadesPorDefecto = 5;

type
  TPuntosCapa = record
    Capa: string;
    Puntos: Integer;
  end;

  TUnidadCandidata = record
    Unidad: string;
    Ruta: string;
    Capa: string;
    Puntos: Integer;
    /// <summary>Las palabras de la descripción que casan con esta unidad.</summary>
    Palabras: string;
  end;

  TPropuestaSitio = record
    /// <summary>Palabras clave sacadas de la descripción (ya sin acentos y recortadas).</summary>
    Palabras: TArray<string>;
    /// <summary>Capas por puntos (suma de sus tres mejores unidades), de más a menos. Vacío: nada del índice se parece.</summary>
    Capas: TArray<TPuntosCapa>;
    /// <summary>Hasta cinco unidades donde encaja o junto a las que ponerlo, de más a menos puntos.</summary>
    Unidades: TArray<TUnidadCandidata>;
  end;

  /// <summary>
  /// Propone dónde poner código nuevo a partir de una descripción: puntúa las unidades del índice por sus nombres, los
  /// nombres de sus símbolos, sus resúmenes y su contenido, y puntúa cada capa con sus mejores unidades. Es una heurística por nombres, no un modelo: un punto de
  /// partida para decidir, no una orden. Solo lee el índice.
  /// </summary>
  TDondeVaEsto = class sealed
  public
    /// <summary>
    /// Palabras clave de una descripción: sin acentos, en minúsculas, sin palabras vacías ni genéricas, recortadas a cinco
    /// letras para casar con variantes («indexar» con Indexador) y sin repetir. Función pura.
    /// </summary>
    class function Palabras(const ADescripcion: string): TArray<string>; static;
    /// <summary>
    /// Capa a la que apunta una raíz de Palabras por el vocabulario propio de las capas («panta» de pantalla: Web), o vacío.
    /// Suma a la capa en Proponer, no a sus unidades. Función pura.
    /// </summary>
    class function CapaDeLaPalabra(const APalabra: string): string; static;
    /// <summary>AMaxUnidades: cuántas unidades candidatas devuelve (por defecto cinco).</summary>
    class function Proponer(ATrabajoId: Integer; const ADescripcion: string; AMaxUnidades: Integer = MaxUnidadesPorDefecto): TPropuestaSitio;
      static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Datos.Conexion;

const
  MaxPalabras = 8;
  // Cuántas unidades de cada capa cuentan para puntuarla.
  UnidadesPorCapa = 3;
  LargoRaiz = 5;
  // Puntos: coincidir con el nombre del archivo pesa más que con un símbolo o con el resumen.
  // Los puntos van en cuartos para poder ponderar el contenido por lo rara que es la palabra con enteros.
  PuntosNombre = 12;
  PuntosPorSimbolo = 4;
  PuntosSimboloTope = 3;
  PuntosResumen = 4;
  // Vocabulario propio de cada capa (raíces de LargoRaiz letras, como las de Palabras), sacado de la definición de las capas
  // en AGENTS.md. Cada palabra de la descripción que esté aquí suma PuntosVocabulario a esa capa, no a sus unidades: la
  // lista de unidades parecidas no cambia. Fuera, las palabras que valen para varias capas (guardar, resumen, registro).
  PuntosVocabulario = 30;
  VocabularioCapas: array[0..7] of string = (
    'Web=panta,pagin,boton,pesta,web,htmx,mcp,html,naveg',
    'Datos=base,tabla,sql,sqlit,migra,esque,colum',
    'Semantica=model,chat,embed,ollam,vecto,promp,llm,seman',
    'Indexador=index,reind,recor,vigil,lotes',
    'Parsers=parse,lexer,dfm,token,sinta,grama',
    'Busqueda=busca,busqu,encon,ranki',
    'Nucleo=confi,ini,utili',
    'Aplicacion=arran');
  // Palabras que no distinguen una unidad de otra: artículos, preposiciones y vocabulario de «código nuevo».
  PalabrasVacias: array[0..53] of string = ('de', 'del', 'la', 'las', 'el', 'los', 'lo', 'un', 'una', 'unos', 'unas', 'y', 'o',
    'e', 'a', 'al', 'en', 'con', 'por', 'para', 'que', 'se', 'su', 'sus', 'es', 'como', 'mas', 'si', 'no', 'sin', 'sobre',
    'entre', 'cada', 'codigo', 'funcion', 'rutina', 'procedimiento', 'unidad', 'clase', 'metodo', 'nueva', 'nuevo', 'nuevos',
    'nuevas', 'anadir', 'agregar', 'crear', 'hacer', 'quiero', 'necesito', 'tipo', 'cuando', 'donde', 'poner');

/// <summary>Capa a la que apunta una raíz de la descripción según VocabularioCapas, o vacío si no es de ninguna.</summary>
function CapaDelVocabulario(const APalabra: string): string;
var
  LEntrada, LCapa, LRaices: string;
  LPartes: TArray<string>;
begin
  Result := '';
  for LEntrada in VocabularioCapas do
  begin
    LPartes := LEntrada.Split(['=']);
    LCapa := LPartes[0];
    LRaices := ',' + LPartes[1] + ',';
    if Pos(',' + APalabra + ',', LRaices) > 0 then
      Exit(LCapa);
  end;
end;

/// <summary>El texto en minúsculas y sin acentos ni eñes. LowerCase solo baja las letras ASCII: las acentuadas se mapean aquí.</summary>
function SinAcentos(const ATexto: string): string;
var
  I: Integer;
  LCaracter: Char;
begin
  Result := LowerCase(ATexto);
  for I := 1 to Length(Result) do
  begin
    LCaracter := Result[I];
    case LCaracter of
      'á', 'à', 'ä', 'â', 'Á', 'À', 'Ä', 'Â': Result[I] := 'a';
      'é', 'è', 'ë', 'ê', 'É', 'È', 'Ë', 'Ê': Result[I] := 'e';
      'í', 'ì', 'ï', 'î', 'Í', 'Ì', 'Ï', 'Î': Result[I] := 'i';
      'ó', 'ò', 'ö', 'ô', 'Ó', 'Ò', 'Ö', 'Ô': Result[I] := 'o';
      'ú', 'ù', 'ü', 'û', 'Ú', 'Ù', 'Ü', 'Û': Result[I] := 'u';
      'ñ', 'Ñ': Result[I] := 'n';
    end;
  end;
end;

function EsVacia(const APalabra: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := Low(PalabrasVacias) to High(PalabrasVacias) do
    if PalabrasVacias[I] = APalabra then
      Exit(True);
end;

class function TDondeVaEsto.CapaDeLaPalabra(const APalabra: string): string;
begin
  Result := CapaDelVocabulario(APalabra);
end;

class function TDondeVaEsto.Palabras(const ADescripcion: string): TArray<string>;
var
  LTexto, LPalabra: string;
  LLista: TList<string>;
  I: Integer;

  procedure Cerrar;
  begin
    if LPalabra = '' then
      Exit;
    if (Length(LPalabra) >= 3) and not EsVacia(LPalabra) then
    begin
      if Length(LPalabra) > LargoRaiz then
        LPalabra := Copy(LPalabra, 1, LargoRaiz);
      if (not LLista.Contains(LPalabra)) and (LLista.Count < MaxPalabras) then
        LLista.Add(LPalabra);
    end;
    LPalabra := '';
  end;

begin
  LTexto := SinAcentos(ADescripcion);
  LLista := TList<string>.Create;
  try
    LPalabra := '';
    for I := 1 to Length(LTexto) do
      if CharInSet(LTexto[I], ['a'..'z', '0'..'9']) then
        LPalabra := LPalabra + LTexto[I]
      else
        Cerrar;
    Cerrar;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Suma puntos a una unidad (por su ruta) y apunta la palabra que los dio.</summary>
procedure Sumar(APuntos: TDictionary<string, Integer>; APalabras: TDictionary<string, string>; const ARuta, APalabra: string;
  ACantidad: Integer);
var
  LActual: Integer;
  LPalabras: string;
begin
  if APuntos.TryGetValue(ARuta, LActual) then
    APuntos[ARuta] := LActual + ACantidad
  else
    APuntos.Add(ARuta, ACantidad);
  if APalabras.TryGetValue(ARuta, LPalabras) then
  begin
    if Pos(APalabra, LPalabras) = 0 then
      APalabras[ARuta] := LPalabras + ', ' + APalabra;
  end
  else
    APalabras.Add(ARuta, APalabra);
end;

/// <summary>Capa de una ruta: la del nombre de la unidad (MiGuguel.Datos.X) o, si no la tiene, la carpeta que la contiene.</summary>
function CapaDeRuta(const ARuta: string): string;
begin
  Result := TCapas.CapaDe(ChangeFileExt(ExtractFileName(ARuta), ''));
  if Result = '' then
    Result := ExtractFileName(ExcludeTrailingPathDelimiter(ExtractFilePath(ARuta)));
end;

class function TDondeVaEsto.Proponer(ATrabajoId: Integer; const ADescripcion: string; AMaxUnidades: Integer): TPropuestaSitio;
var
  LPalabras: TArray<string>;
  LPalabra, LPatron, LRuta: string;
  LPuntos: TDictionary<string, Integer>;
  LCasadas: TDictionary<string, string>;
  LCapas: TDictionary<string, Integer>;
  LUnidades: TList<TUnidadCandidata>;
  LCandidata: TUnidadCandidata;
  LPuntosCapa: TList<TPuntosCapa>;
  LParCapa: TPuntosCapa;
  LPar: TPair<string, Integer>;
  LConsultaNombre, LConsultaSimbolo, LConsultaResumen, LConsultaContenido, LConsultaTotal: TFDQuery;
  LActual, LVeces, LTotalArchivos, LTier, LRareza, K: Integer;
  LRutasContenido: TList<string>;
  LCuentasContenido: TList<Integer>;
  LCuentas: TDictionary<string, Integer>;
begin
  Result := Default(TPropuestaSitio);
  LPalabras := Palabras(ADescripcion);
  Result.Palabras := LPalabras;
  if Integer(Length(LPalabras)) = 0 then
    Exit;

  LPuntos := TDictionary<string, Integer>.Create;
  LCasadas := TDictionary<string, string>.Create;
  LCapas := TDictionary<string, Integer>.Create;
  LUnidades := TList<TUnidadCandidata>.Create;
  LPuntosCapa := TList<TPuntosCapa>.Create;
  LConsultaNombre := TFDQuery.Create(nil);
  LConsultaSimbolo := TFDQuery.Create(nil);
  LConsultaResumen := TFDQuery.Create(nil);
  LConsultaContenido := TFDQuery.Create(nil);
  LConsultaTotal := TFDQuery.Create(nil);
  LRutasContenido := TList<string>.Create;
  LCuentasContenido := TList<Integer>.Create;
  try
    TFabricaConexiones.BloquearLectura;
    try
      LConsultaNombre.Connection := TFabricaConexiones.Conexion;
      LConsultaSimbolo.Connection := TFabricaConexiones.Conexion;
      LConsultaResumen.Connection := TFabricaConexiones.Conexion;
      LConsultaContenido.Connection := TFabricaConexiones.Conexion;
      LConsultaTotal.Connection := TFabricaConexiones.Conexion;
      LConsultaTotal.Open('SELECT COUNT(*) FROM archivos WHERE trabajo_id = ? AND extension = ''pas''', [ATrabajoId]);
      LTotalArchivos := LConsultaTotal.Fields[0].AsInteger;
      LConsultaTotal.Close;
      for LPalabra in LPalabras do
      begin
        LPatron := '%' + LPalabra + '%';
        // El nombre del archivo.
        LConsultaNombre.Open('SELECT ruta FROM archivos WHERE trabajo_id = ? AND extension = ''pas'' AND lower(nombre) LIKE ?',
          [ATrabajoId, LPatron]);
        while not LConsultaNombre.Eof do
        begin
          Sumar(LPuntos, LCasadas, LConsultaNombre.Fields[0].AsString, LPalabra, PuntosNombre);
          LConsultaNombre.Next;
        end;
        LConsultaNombre.Close;
        // Los nombres de sus símbolos: hasta PuntosSimboloTope por unidad y palabra.
        LConsultaSimbolo.Open('SELECT a.ruta, COUNT(*) FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
          'WHERE a.trabajo_id = ? AND a.extension = ''pas'' AND s.nombre_minusculas LIKE ? GROUP BY a.ruta',
          [ATrabajoId, LPatron]);
        while not LConsultaSimbolo.Eof do
        begin
          LActual := LConsultaSimbolo.Fields[1].AsInteger;
          if LActual > PuntosSimboloTope then
            LActual := PuntosSimboloTope;
          Sumar(LPuntos, LCasadas, LConsultaSimbolo.Fields[0].AsString, LPalabra, LActual * PuntosPorSimbolo);
          LConsultaSimbolo.Next;
        end;
        LConsultaSimbolo.Close;
        // El resumen de la unidad, si lo hay.
        LConsultaResumen.Open('SELECT a.ruta FROM resumenes r JOIN archivos a ON a.id = r.archivo_id ' +
          'WHERE a.trabajo_id = ? AND lower(r.texto) LIKE ?', [ATrabajoId, LPatron]);
        while not LConsultaResumen.Eof do
        begin
          Sumar(LPuntos, LCasadas, LConsultaResumen.Fields[0].AsString, LPalabra, PuntosResumen);
          LConsultaResumen.Next;
        end;
        LConsultaResumen.Close;
        // El contenido: líneas de código, comentarios y cadenas con una palabra que empieza así. Pesa según lo rara que sea la
        // palabra: una que sale en media base de código no distingue nada.
        LRutasContenido.Clear;
        LCuentasContenido.Clear;
        LConsultaContenido.Open('SELECT a.ruta, COUNT(*) FROM lineas_fts JOIN archivos a ON a.id = lineas_fts.archivo_id ' +
          'WHERE a.trabajo_id = ? AND a.extension = ''pas'' AND lineas_fts MATCH ? GROUP BY a.ruta',
          [ATrabajoId, '"' + LPalabra + '"*']);
        while not LConsultaContenido.Eof do
        begin
          LRutasContenido.Add(LConsultaContenido.Fields[0].AsString);
          LCuentasContenido.Add(LConsultaContenido.Fields[1].AsInteger);
          LConsultaContenido.Next;
        end;
        LConsultaContenido.Close;
        if (LTotalArchivos > 0) and (Integer(LRutasContenido.Count) > 0) then
        begin
          // Rareza en cuartos: 4 si la palabra sale en menos del 10 % de las unidades, 2 si en menos del 30 %, 1 si en más.
          if Integer(LRutasContenido.Count) * 10 < LTotalArchivos then
            LRareza := 4
          else if Integer(LRutasContenido.Count) * 10 < LTotalArchivos * 3 then
            LRareza := 2
          else
            LRareza := 1;
          for K := 0 to Integer(LRutasContenido.Count) - 1 do
          begin
            // Por número de líneas: una o dos, de tres a siete, ocho o más.
            if LCuentasContenido[K] >= 8 then
              LTier := 3
            else if LCuentasContenido[K] >= 3 then
              LTier := 2
            else
              LTier := 1;
            Sumar(LPuntos, LCasadas, LRutasContenido[K], LPalabra, LTier * LRareza);
          end;
        end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;

    for LPar in LPuntos do
    begin
      LRuta := LPar.Key;
      LCandidata.Ruta := LRuta;
      LCandidata.Unidad := ChangeFileExt(ExtractFileName(LRuta), '');
      LCandidata.Capa := CapaDeRuta(LRuta);
      LCandidata.Puntos := LPar.Value;
      LCasadas.TryGetValue(LRuta, LCandidata.Palabras);
      LUnidades.Add(LCandidata);
    end;

    LUnidades.Sort(TComparer<TUnidadCandidata>.Construct(
      function(const A, B: TUnidadCandidata): Integer
      begin
        Result := B.Puntos - A.Puntos;
        if Result = 0 then
          Result := CompareText(A.Unidad, B.Unidad);
      end));
    // La capa se decide por sus mejores unidades, no por cuántas unidades flojas tiene: si se sumaran todas, una capa con muchas
    // unidades (Web) ganaría casi siempre. Las unidades ya están de más a menos puntos.
    LCuentas := TDictionary<string, Integer>.Create;
    try
      for LCandidata in LUnidades do
      begin
        if not LCuentas.TryGetValue(LCandidata.Capa, LVeces) then
          LVeces := 0;
        if LVeces >= UnidadesPorCapa then
          Continue;
        LCuentas.AddOrSetValue(LCandidata.Capa, LVeces + 1);
        if LCapas.TryGetValue(LCandidata.Capa, LActual) then
          LCapas.AddOrSetValue(LCandidata.Capa, LActual + LCandidata.Puntos)
        else
          LCapas.Add(LCandidata.Capa, LCandidata.Puntos);
      end;
    finally
      LCuentas.Free;
    end;
    // El vocabulario propio de cada capa: «pantalla» apunta a Web aunque ninguna unidad de Web se llame así.
    for LPalabra in LPalabras do
    begin
      LRuta := CapaDelVocabulario(LPalabra);
      if LRuta = '' then
        Continue;
      if LCapas.TryGetValue(LRuta, LActual) then
        LCapas.AddOrSetValue(LRuta, LActual + PuntosVocabulario)
      else
        LCapas.Add(LRuta, PuntosVocabulario);
    end;
    if Integer(LUnidades.Count) > AMaxUnidades then
      LUnidades.DeleteRange(AMaxUnidades, Integer(LUnidades.Count) - AMaxUnidades);
    Result.Unidades := LUnidades.ToArray;

    for LPar in LCapas do
    begin
      LParCapa.Capa := LPar.Key;
      LParCapa.Puntos := LPar.Value;
      LPuntosCapa.Add(LParCapa);
    end;
    LPuntosCapa.Sort(TComparer<TPuntosCapa>.Construct(
      function(const A, B: TPuntosCapa): Integer
      begin
        Result := B.Puntos - A.Puntos;
        if Result = 0 then
          Result := CompareText(A.Capa, B.Capa);
      end));
    Result.Capas := LPuntosCapa.ToArray;
  finally
    LCuentasContenido.Free;
    LRutasContenido.Free;
    LConsultaTotal.Free;
    LConsultaContenido.Free;
    LConsultaResumen.Free;
    LConsultaSimbolo.Free;
    LConsultaNombre.Free;
    LPuntosCapa.Free;
    LUnidades.Free;
    LCapas.Free;
    LCasadas.Free;
    LPuntos.Free;
  end;
end;

end.
