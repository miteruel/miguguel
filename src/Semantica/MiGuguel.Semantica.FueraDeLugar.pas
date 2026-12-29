// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.FueraDeLugar;

// Unidades «extrañas» de cada carpeta según los embeddings de sus resúmenes. Solo lee: no cambia nada.

interface

uses
  System.Generics.Collections,
  FireDAC.Comp.Client;

type
  /// <summary>Una unidad cuyo resumen se parece poco al de las demás de su carpeta.</summary>
  TUnidadFueraDeLugar = record
    ArchivoId: Integer;
    CarpetaId: Integer;
    Ruta: string;
    CarpetaRuta: string;
    /// <summary>Parecido de la unidad con el resto de su carpeta (coseno, de -1 a 1). Más bajo, más extraña.</summary>
    Similitud: Double;
    /// <summary>Carpeta del mismo trabajo que más se parece a la unidad. Vacía si ninguna se parece más que su carpeta.</summary>
    MejorCarpeta: string;
    /// <summary>Parecido de la unidad con MejorCarpeta.</summary>
    SimilitudMejor: Double;
    /// <summary>Id de MejorCarpeta en la base; 0 si no hay.</summary>
    MejorCarpetaId: Integer;
  end;

  /// <summary>
  /// Una unidad es extraña si se aparta más de 1,5 desviaciones típicas por debajo de la media de su carpeta, y la
  /// carpeta del trabajo que mejor la acoge se indica solo si se parece más a ella que la suya.
  /// Requiere los resúmenes vectorizados (hash «resumen») con el modelo indicado.
  /// </summary>
  TFueraDeLugar = class sealed
  public
    class function Buscar(AConexion: TFDConnection; const AModelo: string; ATrabajoId, AMinimoUnidades,
      AMaximo: Integer): TArray<TUnidadFueraDeLugar>; static;
  end;

implementation

uses
  System.Generics.Defaults,
  System.Math,
  System.SysUtils,
  MiGuguel.Datos.Conexion;

type
  TUnidadVector = record
    ArchivoId: Integer;
    CarpetaId: Integer;
    Ruta: string;
    CarpetaRuta: string;
    Vector: TArray<Single>;
  end;

function Coseno(const A, B: TArray<Single>): Double;
var
  I: Integer;
  LProducto, LNormaA, LNormaB: Double;
begin
  LProducto := 0;
  LNormaA := 0;
  LNormaB := 0;
  for I := 0 to Integer(High(A)) do
  begin
    LProducto := LProducto + A[I] * B[I];
    LNormaA := LNormaA + A[I] * A[I];
    LNormaB := LNormaB + B[I] * B[I];
  end;
  if (LNormaA = 0) or (LNormaB = 0) then
    Result := 0
  else
    Result := LProducto / (Sqrt(LNormaA) * Sqrt(LNormaB));
end;

function VectorDeBytes(const ABytes: TBytes): TArray<Single>;
begin
  SetLength(Result, Length(ABytes) div SizeOf(Single));
  if Length(Result) > 0 then
    Move(ABytes[0], Result[0], Length(Result) * SizeOf(Single));
end;

class function TFueraDeLugar.Buscar(AConexion: TFDConnection; const AModelo: string; ATrabajoId, AMinimoUnidades,
  AMaximo: Integer): TArray<TUnidadFueraDeLugar>;
var
  LConsulta: TFDQuery;
  LUnidades: TList<TUnidadVector>;
  LUnidad: TUnidadVector;
  LMiembros: TObjectDictionary<Integer, TList<Integer>>;
  LSumas: TDictionary<Integer, TArray<Single>>;
  LRutasCarpeta: TDictionary<Integer, string>;
  LResultado: TList<TUnidadFueraDeLugar>;
  LFuera: TUnidadFueraDeLugar;
  LLista: TList<Integer>;
  LCarpetaId, LGrupo: Integer;
  LVector, LSuma, LSinEl, LMejorSuma: TArray<Single>;
  LSims: TArray<Double>;
  I, J, K, N, Dim: Integer;
  LMedia, LSigma, LSuma2, LMejorSim, LSimOtra: Double;
  LSinSigma: Boolean;
  LMejorCarpeta: Integer;
begin
  Result := nil;
  LUnidades := TList<TUnidadVector>.Create;
  LMiembros := TObjectDictionary<Integer, TList<Integer>>.Create([doOwnsValues]);
  LSumas := TDictionary<Integer, TArray<Single>>.Create;
  LRutasCarpeta := TDictionary<Integer, string>.Create;
  LResultado := TList<TUnidadFueraDeLugar>.Create;
  try
    // Vectores de los resúmenes de cada unidad del trabajo.
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT a.id, COALESCE(a.carpeta_id, 0), a.ruta, COALESCE(c.ruta, ''''), e.vector ' +
          'FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id AND f.hash = ''resumen'' ' +
          'JOIN archivos a ON a.id = f.archivo_id LEFT JOIN carpetas c ON c.id = a.carpeta_id ' +
          'WHERE a.trabajo_id = ? AND e.modelo = ? AND e.indice = 0', [ATrabajoId, AModelo]);
        while not LConsulta.Eof do
        begin
          LUnidad.ArchivoId := LConsulta.Fields[0].AsInteger;
          LUnidad.CarpetaId := LConsulta.Fields[1].AsInteger;
          LUnidad.Ruta := LConsulta.Fields[2].AsString;
          LUnidad.CarpetaRuta := LConsulta.Fields[3].AsString;
          LUnidad.Vector := VectorDeBytes(LConsulta.Fields[4].AsBytes);
          if Length(LUnidad.Vector) > 0 then
            LUnidades.Add(LUnidad);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    if LUnidades.Count = 0 then
      Exit;

    // Solo se comparan vectores de la misma dimensión que el primero.
    Dim := Integer(Length(LUnidades[0].Vector));
    for I := Integer(LUnidades.Count) - 1 downto 0 do
      if Length(LUnidades[I].Vector) <> Dim then
        LUnidades.Delete(I);

    // Miembros y suma de vectores por carpeta.
    for I := 0 to Integer(LUnidades.Count) - 1 do
    begin
      LUnidad := LUnidades[I];
      if not LMiembros.TryGetValue(LUnidad.CarpetaId, LLista) then
      begin
        LLista := TList<Integer>.Create;
        LMiembros.Add(LUnidad.CarpetaId, LLista);
        SetLength(LSuma, Dim);
        for K := 0 to Dim - 1 do
          LSuma[K] := 0;
        LSumas.Add(LUnidad.CarpetaId, LSuma);
        LRutasCarpeta.Add(LUnidad.CarpetaId, LUnidad.CarpetaRuta);
      end;
      LLista.Add(I);
      LSuma := LSumas[LUnidad.CarpetaId];
      for K := 0 to Dim - 1 do
        LSuma[K] := LSuma[K] + LUnidad.Vector[K];
      LSumas[LUnidad.CarpetaId] := LSuma;
    end;

    for LCarpetaId in LMiembros.Keys do
    begin
      LLista := LMiembros[LCarpetaId];
      N := Integer(LLista.Count);
      if N < AMinimoUnidades then
        Continue;
      LSuma := LSumas[LCarpetaId];

      // Parecido de cada unidad con el resto de su carpeta: el coseno con la suma sin ella (la escala no cuenta).
      SetLength(LSims, N);
      LSuma2 := 0;
      for J := 0 to N - 1 do
      begin
        LVector := LUnidades[LLista[J]].Vector;
        SetLength(LSinEl, Dim);
        for K := 0 to Dim - 1 do
          LSinEl[K] := LSuma[K] - LVector[K];
        LSims[J] := Coseno(LVector, LSinEl);
        LSuma2 := LSuma2 + LSims[J];
      end;
      LMedia := LSuma2 / N;
      LSigma := 0;
      for J := 0 to N - 1 do
        LSigma := LSigma + Sqr(LSims[J] - LMedia);
      LSigma := Sqrt(LSigma / N);
      LSinSigma := LSigma = 0;
      if LSinSigma then
        Continue;

      for J := 0 to N - 1 do
      begin
        if LSims[J] >= LMedia - 1.5 * LSigma then
          Continue;
        LUnidad := LUnidades[LLista[J]];
        // Carpeta del trabajo que mejor acoge la unidad: su suma completa, que no contiene a la unidad.
        LMejorSim := -2;
        LMejorCarpeta := -1;
        for LGrupo in LMiembros.Keys do
        begin
          if LGrupo = LCarpetaId then
            Continue;
          LMejorSuma := LSumas[LGrupo];
          LSimOtra := Coseno(LUnidad.Vector, LMejorSuma);
          if LSimOtra > LMejorSim then
          begin
            LMejorSim := LSimOtra;
            LMejorCarpeta := LGrupo;
          end;
        end;
        LFuera.ArchivoId := LUnidad.ArchivoId;
        LFuera.CarpetaId := LUnidad.CarpetaId;
        LFuera.MejorCarpetaId := 0;
        LFuera.Ruta := LUnidad.Ruta;
        LFuera.CarpetaRuta := LUnidad.CarpetaRuta;
        LFuera.Similitud := LSims[J];
        LFuera.MejorCarpeta := '';
        LFuera.SimilitudMejor := 0;
        if (LMejorCarpeta >= 0) and (LMejorSim > LSims[J]) then
        begin
          LFuera.MejorCarpeta := LRutasCarpeta[LMejorCarpeta];
          LFuera.MejorCarpetaId := LMejorCarpeta;
          LFuera.SimilitudMejor := LMejorSim;
        end;
        LResultado.Add(LFuera);
      end;
    end;

    LResultado.Sort(TComparer<TUnidadFueraDeLugar>.Construct(
      function(const A, B: TUnidadFueraDeLugar): Integer
      begin
        Result := CompareValue(A.Similitud, B.Similitud);
      end));
    if LResultado.Count > AMaximo then
      LResultado.Count := AMaximo;
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
    LRutasCarpeta.Free;
    LSumas.Free;
    LMiembros.Free;
    LUnidades.Free;
  end;
end;

end.
