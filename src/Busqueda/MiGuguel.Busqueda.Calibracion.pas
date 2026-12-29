// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Calibracion;

interface

uses
  System.SysUtils;

type
  /// <summary>Una consulta de prueba y lo que debería encontrar (nombres de archivo, rutas o símbolos).</summary>
  TCasoCalibracion = record
    Consulta: string;
    Esperados: TArray<string>;
  end;

  /// <summary>Un resultado de una búsqueda: el archivo y los símbolos que define (en minúsculas, también «clase.rutina»).</summary>
  TResultadoRanking = record
    Ruta: string;
    Simbolos: TArray<string>;
  end;

  TMetricasCaso = record
    Consulta: string;
    /// <summary>Posición (desde 1) del primer resultado correcto, o 0 si no hay ninguno en el top K.</summary>
    Rango: Integer;
    /// <summary>Resultados correctos en el top K, y esperados encontrados.</summary>
    Correctos: Integer;
    Encontrados: Integer;
    Esperados: Integer;
    /// <summary>Correctos del top K entre K.</summary>
    Precision: Double;
    /// <summary>Esperados encontrados entre esperados.</summary>
    Recall: Double;
    /// <summary>1 / Rango (0 si no se encontró).</summary>
    ReciprocoRango: Double;
  end;

  TMetricasModo = record
    Nombre: string;
    Casos: TArray<TMetricasCaso>;
    /// <summary>Medias de todos los casos.</summary>
    Precision: Double;
    Recall: Double;
    /// <summary>Media del recíproco del rango (MRR).</summary>
    MRR: Double;
    /// <summary>Fracción de casos con un resultado correcto en primer lugar.</summary>
    Acierto1: Double;
  end;

  /// <summary>
  /// Calibración de la búsqueda: se dan consultas con su resultado esperado y se mide la calidad del ranking
  /// (precision@K, recall@K y MRR). Sirve para comparar modos (palabras clave, semántica, híbrida) o ver el efecto de
  /// cambiar el modelo de embeddings o el troceo.
  /// </summary>
  TCalibracion = class sealed
  public
    /// <summary>
    /// Un caso por línea: «consulta => esperado1 | esperado2». Las líneas vacías y las que empiezan por # se ignoran.
    /// Un caso sin «=>» no tiene esperados y se descarta.
    /// </summary>
    class function ParsearCasos(const ATexto: string): TArray<TCasoCalibracion>; static;
    /// <summary>
    /// True si el resultado cumple lo esperado: el esperado es el nombre del archivo (con o sin extensión), el final
    /// de su ruta o un símbolo que define. No distingue mayúsculas.
    /// </summary>
    class function Coincide(const AEsperado: string; const AResultado: TResultadoRanking): Boolean; static;
    /// <summary>Métricas de una consulta sobre el ranking devuelto; solo cuentan los K primeros.</summary>
    class function MetricasCaso(const ACaso: TCasoCalibracion; const ARanking: TArray<TResultadoRanking>;
      AK: Integer): TMetricasCaso; static;
    /// <summary>Medias de un conjunto de casos.</summary>
    class function Resumir(const ANombre: string; const ACasos: TArray<TMetricasCaso>): TMetricasModo; static;
    /// <summary>
    /// Ejecuta todos los casos con un buscador. ARanker devuelve los ids de archivo del ranking de una consulta;
    /// ADatos da la ruta y los símbolos de un archivo.
    /// </summary>
    class function Evaluar(const ANombre: string; const ACasos: TArray<TCasoCalibracion>; AK: Integer;
      ARanker: TFunc<string, TArray<Integer>>; ADatos: TFunc<Integer, TResultadoRanking>): TMetricasModo; static;
    /// <summary>Ruta y símbolos de un archivo leídos de la base de datos.</summary>
    class function DatosDeArchivo(AId: Integer): TResultadoRanking; static;
  end;

implementation

uses
  System.Generics.Collections,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

class function TCalibracion.ParsearCasos(const ATexto: string): TArray<TCasoCalibracion>;
var
  LLista: TList<TCasoCalibracion>;
  LCaso: TCasoCalibracion;
  LLinea, LConsulta, LEsperado: string;
  LPosicion: Integer;
  LEsperados: TList<string>;
begin
  LLista := TList<TCasoCalibracion>.Create;
  try
    for LLinea in ATexto.Replace(#13, '').Split([#10]) do
    begin
      if (Trim(LLinea) = '') or Trim(LLinea).StartsWith('#') then
        Continue;
      LPosicion := Pos('=>', LLinea);
      if LPosicion = 0 then
        Continue;
      LConsulta := Trim(Copy(LLinea, 1, LPosicion - 1));
      if LConsulta = '' then
        Continue;
      LEsperados := TList<string>.Create;
      try
        for LEsperado in Copy(LLinea, LPosicion + 2, MaxInt).Split(['|']) do
          if Trim(LEsperado) <> '' then
            LEsperados.Add(Trim(LEsperado));
        if LEsperados.Count = 0 then
          Continue;
        LCaso.Consulta := LConsulta;
        LCaso.Esperados := LEsperados.ToArray;
        LLista.Add(LCaso);
      finally
        LEsperados.Free;
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TCalibracion.Coincide(const AEsperado: string; const AResultado: TResultadoRanking): Boolean;
var
  LEsperado, LRuta, LNombre, LSimbolo: string;
begin
  Result := False;
  LEsperado := LowerCase(Trim(AEsperado)).Replace('/', '\');
  if LEsperado = '' then
    Exit;
  LRuta := LowerCase(AResultado.Ruta);
  LNombre := ExtractFileName(LRuta);
  if (LNombre = LEsperado) or (ChangeFileExt(LNombre, '') = LEsperado) then
    Exit(True);
  // El final de la ruta, completando por componentes: «src\u.pas» coincide con «c:\x\src\u.pas», «rc\u.pas» no.
  if LEsperado.Contains('\') and (LRuta.EndsWith('\' + LEsperado) or (LRuta = LEsperado)) then
    Exit(True);
  for LSimbolo in AResultado.Simbolos do
    if LowerCase(LSimbolo) = LEsperado then
      Exit(True);
end;

class function TCalibracion.MetricasCaso(const ACaso: TCasoCalibracion; const ARanking: TArray<TResultadoRanking>;
  AK: Integer): TMetricasCaso;
var
  I, J, LTope: Integer;
  LCorrecto: Boolean;
  LEncontrado: TArray<Boolean>;
begin
  Result := Default(TMetricasCaso);
  Result.Consulta := ACaso.Consulta;
  Result.Esperados := Integer(Length(ACaso.Esperados));
  if AK < 1 then
    AK := 1;
  LTope := Integer(Length(ARanking));
  if LTope > AK then
    LTope := AK;
  SetLength(LEncontrado, Length(ACaso.Esperados));

  for I := 0 to LTope - 1 do
  begin
    LCorrecto := False;
    for J := 0 to Integer(Length(ACaso.Esperados)) - 1 do
      if Coincide(ACaso.Esperados[J], ARanking[I]) then
      begin
        LCorrecto := True;
        LEncontrado[J] := True;
      end;
    if LCorrecto then
    begin
      Inc(Result.Correctos);
      if Result.Rango = 0 then
        Result.Rango := I + 1;
    end;
  end;

  for J := 0 to Integer(Length(LEncontrado)) - 1 do
    if LEncontrado[J] then
      Inc(Result.Encontrados);
  Result.Precision := Result.Correctos / AK;
  if Result.Esperados > 0 then
    Result.Recall := Result.Encontrados / Result.Esperados;
  if Result.Rango > 0 then
    Result.ReciprocoRango := 1 / Result.Rango;
end;

class function TCalibracion.Resumir(const ANombre: string; const ACasos: TArray<TMetricasCaso>): TMetricasModo;
var
  LCaso: TMetricasCaso;
  LAciertos1: Integer;
begin
  Result := Default(TMetricasModo);
  Result.Nombre := ANombre;
  Result.Casos := ACasos;
  if Length(ACasos) = 0 then
    Exit;
  LAciertos1 := 0;
  for LCaso in ACasos do
  begin
    Result.Precision := Result.Precision + LCaso.Precision;
    Result.Recall := Result.Recall + LCaso.Recall;
    Result.MRR := Result.MRR + LCaso.ReciprocoRango;
    if LCaso.Rango = 1 then
      Inc(LAciertos1);
  end;
  Result.Precision := Result.Precision / Length(ACasos);
  Result.Recall := Result.Recall / Length(ACasos);
  Result.MRR := Result.MRR / Length(ACasos);
  Result.Acierto1 := LAciertos1 / Length(ACasos);
end;

class function TCalibracion.Evaluar(const ANombre: string; const ACasos: TArray<TCasoCalibracion>; AK: Integer;
  ARanker: TFunc<string, TArray<Integer>>; ADatos: TFunc<Integer, TResultadoRanking>): TMetricasModo;
var
  LMetricas: TArray<TMetricasCaso>;
  LRanking: TArray<TResultadoRanking>;
  LIds: TArray<Integer>;
  I, J, LCantidad: Integer;
begin
  SetLength(LMetricas, Length(ACasos));
  for I := 0 to Integer(Length(ACasos)) - 1 do
  begin
    LIds := ARanker(ACasos[I].Consulta);
    LCantidad := Integer(Length(LIds));
    if LCantidad > AK then
      LCantidad := AK;
    SetLength(LRanking, LCantidad);
    for J := 0 to LCantidad - 1 do
      LRanking[J] := ADatos(LIds[J]);
    LMetricas[I] := MetricasCaso(ACasos[I], LRanking, AK);
  end;
  Result := Resumir(ANombre, LMetricas);
end;

class function TCalibracion.DatosDeArchivo(AId: Integer): TResultadoRanking;
var
  LConsulta: TFDQuery;
  LSimbolos: TList<string>;
  LPadre, LNombre: string;
begin
  Result := Default(TResultadoRanking);
  LSimbolos := TList<string>.Create;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT ruta FROM archivos WHERE id = ?', [AId]);
      if not LConsulta.Eof then
        Result.Ruta := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT nombre, COALESCE(padre, '''') FROM simbolos WHERE archivo_id = ?', [AId]);
      while not LConsulta.Eof do
      begin
        LNombre := LowerCase(LConsulta.Fields[0].AsString);
        LPadre := LowerCase(LConsulta.Fields[1].AsString);
        LSimbolos.Add(LNombre);
        if LPadre <> '' then
          LSimbolos.Add(LPadre + '.' + LNombre);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
    Result.Simbolos := LSimbolos.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LSimbolos.Free;
  end;
end;

end.
