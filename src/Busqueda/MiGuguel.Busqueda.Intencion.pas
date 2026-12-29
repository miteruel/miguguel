// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Intencion;

interface

type
  /// <summary>Un archivo encontrado por intención, con los criterios que lo trajeron («léxico #2, semántico #1»).</summary>
  TResultadoIntencion = record
    ArchivoId: Integer;
    Ruta: string;
    Criterios: string;
    /// <summary>Rutina más parecida a la pregunta dentro del archivo, si el criterio semántico la encontró.</summary>
    Simbolo: string;
  end;

  /// <summary>
  /// Búsqueda por intención: una pregunta en lenguaje natural («dónde se valida el NIF») se busca por palabras (léxico)
  /// y por similitud de significado (semántico, si está activada), y los dos rankings se fusionan con RRF. Cada resultado
  /// indica qué criterio lo trajo, para que se vea por qué aparece. El criterio de grafo queda para una versión posterior.
  /// </summary>
  TIntencion = class sealed
  public const
    MaxPorCriterio = 30;
    /// <summary>
    /// Un término propuesto por el modelo solo cuenta si aparece en el índice y en no más archivos que esto: uno que está en casi
    /// todos (el nombre del proyecto, una palabra de uso general) no distingue nada y arrastra ruido.
    /// </summary>
    MaxArchivosPorTermino = 60;
  public
    /// <summary>Fusiona dos listas de ids de archivo por orden de aparición (RRF), sin repetir y hasta ALimite.</summary>
    class function Fusionar(const ALexico, ASemantico: TArray<Integer>; ALimite: Integer): TArray<Integer>; static;
    /// <summary>Busca AConsulta bajo la raíz ARaiz (vacía: todo el índice). ASemantica indica si se usa el modelo.</summary>
    /// <summary>
    /// ATerminosExtra son identificadores que se buscan además de la pregunta (los propone el modelo local): entran como un
    /// criterio léxico más, «ampliado», y se fusionan con los otros por RRF. Un término que no existe en el código no trae nada.
    /// </summary>
    class function Buscar(const AConsulta, ARaiz: string; ALimite: Integer; ASemantica: Boolean;
      const ATerminosExtra: TArray<string> = nil): TArray<TResultadoIntencion>; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Busqueda.Buscador,
  MiGuguel.Busqueda.Consulta,
  MiGuguel.Busqueda.Fusion,
  MiGuguel.Semantica.Proveedores,
  MiGuguel.Semantica.Buscador,
  MiGuguel.Semantica.Interfaces;

class function TIntencion.Fusionar(const ALexico, ASemantico: TArray<Integer>; ALimite: Integer): TArray<Integer>;
begin
  Result := FusionarRankings([ALexico, ASemantico]);
  if Length(Result) > ALimite then
    SetLength(Result, ALimite);
end;

class function TIntencion.Buscar(const AConsulta, ARaiz: string; ALimite: Integer; ASemantica: Boolean;
  const ATerminosExtra: TArray<string>): TArray<TResultadoIntencion>;
var
  LConsulta: TConsulta;
  LArchivos: TArray<TArchivoEncontrado>;
  LSemanticos: TArray<TResultadoSemantico>;
  LBuscador: IBuscadorSemantico;
  LAmbito: TAmbitoBusqueda;
  LTotal, I, J: Integer;
  LLexico, LSemantico, LAmpliado, LFusion: TArray<Integer>;
  LRutas: TDictionary<Integer, string>;
  LSimbolos: TDictionary<Integer, string>;
  LLexPos, LSemPos, LAmpPos: TDictionary<Integer, Integer>;
  LResultado: TResultadoIntencion;
  LLista: TList<TResultadoIntencion>;
  LCriterios, LTermino, LExtra: string;
begin
  if Trim(AConsulta) = '' then
    Exit(nil);

  LRutas := TDictionary<Integer, string>.Create;
  LSimbolos := TDictionary<Integer, string>.Create;
  LLexPos := TDictionary<Integer, Integer>.Create;
  LSemPos := TDictionary<Integer, Integer>.Create;
  LAmpPos := TDictionary<Integer, Integer>.Create;
  LLista := TList<TResultadoIntencion>.Create;
  try
    // Criterio léxico: las palabras de la pregunta, en el ámbito pedido.
    LConsulta := TParserConsulta.Analizar(AConsulta);
    LConsulta.AplicarAmbito(ARaiz, '');
    LArchivos := TBuscador.Contenido(LConsulta, 1, LTotal);
    SetLength(LLexico, 0);
    for I := 0 to Integer(Length(LArchivos)) - 1 do
    begin
      if I >= TIntencion.MaxPorCriterio then
        Break;
      LRutas.AddOrSetValue(LArchivos[I].Id, LArchivos[I].Ruta);
      LLexPos.AddOrSetValue(LArchivos[I].Id, I + 1);
      LLexico := LLexico + [LArchivos[I].Id];
    end;

    // Criterio ampliado: los identificadores que propuso el modelo, como un grupo OR.
    SetLength(LAmpliado, 0);
    LExtra := '';
    for LTermino in ATerminosExtra do
    begin
      LConsulta := TParserConsulta.Analizar(LTermino);
      LConsulta.AplicarAmbito(ARaiz, '');
      TBuscador.Contenido(LConsulta, 1, LTotal);
      if (LTotal >= 1) and (LTotal <= MaxArchivosPorTermino) then
        LExtra := LExtra + IfThen(LExtra = '', '', ' OR ') + LTermino;
    end;
    if LExtra <> '' then
    begin
      LConsulta := TParserConsulta.Analizar(LExtra);
      LConsulta.AplicarAmbito(ARaiz, '');
      LArchivos := TBuscador.Contenido(LConsulta, 1, LTotal);
      for I := 0 to Integer(Length(LArchivos)) - 1 do
      begin
        if I >= TIntencion.MaxPorCriterio then
          Break;
        LRutas.AddOrSetValue(LArchivos[I].Id, LArchivos[I].Ruta);
        LAmpPos.AddOrSetValue(LArchivos[I].Id, I + 1);
        LAmpliado := LAmpliado + [LArchivos[I].Id];
      end;
    end;

    // Criterio semántico: fragmentos parecidos a la pregunta. Cada archivo cuenta una vez, en su mejor fragmento.
    SetLength(LSemantico, 0);
    if ASemantica then
    begin
      LAmbito.Raiz := ARaiz;
      LAmbito.Dentro := '';
      LBuscador := TBuscadorSemantico.Create(TProveedoresActuales.Embeddings);
      LSemanticos := LBuscador.Buscar(AConsulta, LAmbito, 0, TIntencion.MaxPorCriterio, LTotal);
      for I := 0 to Integer(Length(LSemanticos)) - 1 do
      begin
        if LSemPos.ContainsKey(LSemanticos[I].ArchivoId) then
          Continue;
        LSemPos.Add(LSemanticos[I].ArchivoId, Integer(Length(LSemantico)) + 1);
        LRutas.AddOrSetValue(LSemanticos[I].ArchivoId, LSemanticos[I].Ruta);
        LSimbolos.AddOrSetValue(LSemanticos[I].ArchivoId, LSemanticos[I].Simbolo);
        LSemantico := LSemantico + [LSemanticos[I].ArchivoId];
      end;
    end;

    if Length(LAmpliado) > 0 then
      LFusion := FusionarRankings([LLexico, LSemantico, LAmpliado])
    else
      LFusion := FusionarRankings([LLexico, LSemantico]);
    if Length(LFusion) > ALimite then
      SetLength(LFusion, ALimite);
    for J := 0 to Integer(Length(LFusion)) - 1 do
    begin
      LResultado.ArchivoId := LFusion[J];
      LResultado.Ruta := LRutas[LFusion[J]];
      LResultado.Simbolo := '';
      if LSimbolos.ContainsKey(LFusion[J]) then
        LResultado.Simbolo := LSimbolos[LFusion[J]];
      LCriterios := '';
      if LLexPos.ContainsKey(LFusion[J]) then
        LCriterios := 'léxico #' + IntToStr(LLexPos[LFusion[J]]);
      if LSemPos.ContainsKey(LFusion[J]) then
      begin
        if LCriterios <> '' then
          LCriterios := LCriterios + ', ';
        LCriterios := LCriterios + 'semántico #' + IntToStr(LSemPos[LFusion[J]]);
      end;
      if LAmpPos.ContainsKey(LFusion[J]) then
      begin
        if LCriterios <> '' then
          LCriterios := LCriterios + ', ';
        LCriterios := LCriterios + 'ampliado #' + IntToStr(LAmpPos[LFusion[J]]);
      end;
      LResultado.Criterios := LCriterios;
      LLista.Add(LResultado);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
    LAmpPos.Free;
    LSemPos.Free;
    LLexPos.Free;
    LSimbolos.Free;
    LRutas.Free;
  end;
end;

end.
