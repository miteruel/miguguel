// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.PlanDeCambio;

interface

type
  /// <summary>Un uso entre dos unidades del plan: Usa necesita a Usada, así que Usada se edita antes.</summary>
  TUsoEntreUnidades = record
    Usa: string;
    Usada: string;
  end;

  TUnidadDelPlan = record
    Unidad: string;
    Ruta: string;
    Capa: string;
    /// <summary>Puntos de la búsqueda (los de donde_va_esto).</summary>
    Puntos: Integer;
    /// <summary>Archivos del trabajo que usan esta unidad.</summary>
    Dependientes: Integer;
    /// <summary>Archivos de pruebas que nombran la unidad.</summary>
    Pruebas: TArray<string>;
    Riesgos: TArray<string>;
  end;

  TPlanDeCambio = record
    Palabras: TArray<string>;
    /// <summary>Las unidades afectadas, ya en orden de edición.</summary>
    Unidades: TArray<TUnidadDelPlan>;
    /// <summary>Riesgos que no son de una sola unidad.</summary>
    Riesgos: TArray<string>;
    /// <summary>False si el trabajo no tiene carpeta tests\: entonces las pruebas no se han podido mirar.</summary>
    ConCarpetaDePruebas: Boolean;
  end;

  /// <summary>
  /// Un plan para una tarea escrita en texto, compuesto solo con lo que ya hay en el índice: las unidades que la tarea nombra
  /// (las que da donde_va_esto), el orden en que conviene editarlas (las dependencias antes que quien las usa), las pruebas que
  /// las nombran y los riesgos. No es un modelo opinando: si la tarea no comparte palabras con el código, no encuentra nada.
  /// </summary>
  TPlanes = class sealed
  public
    /// <summary>
    /// Ordena las unidades para editarlas: primero las que no usan a ninguna otra del plan, y entre las que pueden ir a la vez, la
    /// de la capa más baja (Nucleo antes que Web) y, a igual capa, la de más puntos. Un ciclo se rompe por esa misma regla.
    /// Función pura.
    /// </summary>
    class function Ordenar(const AUnidades: TArray<TUnidadDelPlan>; const AUsos: TArray<TUsoEntreUnidades>): TArray<TUnidadDelPlan>; static;
    /// <summary>
    /// Construye el plan de una tarea. ARaizTrabajo es la raíz del trabajo (su carpeta tests\ se mira para las pruebas) y AMaxUnidades
    /// cuántas unidades afectadas se consideran. Las unidades de tests\ no cuentan como afectadas: ya salen en las pruebas de cada
    /// unidad, y ocupaban sitio de unidades de código.
    /// </summary>
    class function Construir(ATrabajoId: Integer; const ARaizTrabajo, ATarea: string; AMaxUnidades: Integer): TPlanDeCambio; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Capas,
  MiGuguel.Busqueda.DecisionesAbiertas,
  MiGuguel.Busqueda.DondeVaEsto,
  MiGuguel.Busqueda.Impacto,
  MiGuguel.Busqueda.PruebasDe,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Decisiones,
  MiGuguel.Nucleo.Idioma;

/// <summary>Posición de una capa de abajo arriba: Nucleo 0 ... Web 6. Una capa desconocida va la última.</summary>
function RangoDeCapa(const ACapa: string): Integer;
var
  LOrden: TArray<string>;
  I: Integer;
begin
  LOrden := TCapas.Orden;
  for I := 0 to Integer(Length(LOrden)) - 1 do
    if SameText(LOrden[I], ACapa) then
      Exit(Integer(Length(LOrden)) - 1 - I);
  Result := Integer(Length(LOrden));
end;

/// <summary>True si A va antes que B: capa más baja, luego más puntos, luego nombre.</summary>
function VaAntes(const A, B: TUnidadDelPlan): Boolean;
begin
  if RangoDeCapa(A.Capa) <> RangoDeCapa(B.Capa) then
    Exit(RangoDeCapa(A.Capa) < RangoDeCapa(B.Capa));
  if A.Puntos <> B.Puntos then
    Exit(A.Puntos > B.Puntos);
  Result := CompareText(A.Unidad, B.Unidad) < 0;
end;

class function TPlanes.Ordenar(const AUnidades: TArray<TUnidadDelPlan>; const AUsos: TArray<TUsoEntreUnidades>): TArray<TUnidadDelPlan>;
var
  LPendientes, LResultado, LCandidatas: TList<TUnidadDelPlan>;
  LUnidad, LMejor, LOtra: TUnidadDelPlan;
  LUso: TUsoEntreUnidades;
  LListo: Boolean;
  I: Integer;
begin
  LPendientes := TList<TUnidadDelPlan>.Create;
  LResultado := TList<TUnidadDelPlan>.Create;
  LCandidatas := TList<TUnidadDelPlan>.Create;
  try
    LPendientes.AddRange(AUnidades);
    while LPendientes.Count > 0 do
    begin
      LCandidatas.Clear;
      for LUnidad in LPendientes do
      begin
        // Está lista si nada de lo que usa sigue pendiente en el plan.
        LListo := True;
        for LUso in AUsos do
          if SameText(LUso.Usa, LUnidad.Unidad) and not SameText(LUso.Usada, LUnidad.Unidad) then
            for LOtra in LPendientes do
              if SameText(LOtra.Unidad, LUso.Usada) then
                LListo := False;
        if LListo then
          LCandidatas.Add(LUnidad);
      end;
      // Un ciclo (nadie está listo): se elige entre todas las pendientes.
      if LCandidatas.Count = 0 then
        LCandidatas.AddRange(LPendientes);
      LMejor := LCandidatas[0];
      for LUnidad in LCandidatas do
        if VaAntes(LUnidad, LMejor) then
          LMejor := LUnidad;
      LResultado.Add(LMejor);
      for I := 0 to Integer(LPendientes.Count) - 1 do
        if SameText(LPendientes[I].Unidad, LMejor.Unidad) then
        begin
          LPendientes.Delete(I);
          Break;
        end;
    end;
    Result := LResultado.ToArray;
  finally
    LCandidatas.Free;
    LResultado.Free;
    LPendientes.Free;
  end;
end;

/// <summary>Las unidades que usa el archivo, en minúsculas. El cerrojo de lectura ya debe estar tomado.</summary>
function UnidadesQueUsa(ATrabajoId: Integer; const ARuta: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT lower(d.unidad) FROM dependencias d JOIN archivos a ON a.id = d.archivo_id ' +
      'WHERE a.trabajo_id = ? AND a.ruta = ?', [ATrabajoId, ARuta]);
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TPlanes.Construir(ATrabajoId: Integer; const ARaizTrabajo, ATarea: string; AMaxUnidades: Integer): TPlanDeCambio;
var
  LPropuesta: TPropuestaSitio;
  LCandidata: TUnidadCandidata;
  LOtra: TUnidadDelPlan;
  LUnidades: TList<TUnidadDelPlan>;
  LUsos: TList<TUsoEntreUnidades>;
  LNombres, LRiesgos, LGenerales: TList<string>;
  LUnidad: TUnidadDelPlan;
  LUso: TUsoEntreUnidades;
  LCarpetaPruebas, LMotivo, LNivel, LUsada: string;
  LArchivosPruebas: TArray<TArchivoDePruebas>;
  LArchivo: TArchivoDePruebas;
  LAbiertas: TArray<TDecisionAbierta>;
  LUsadas: TArray<string>;
  LMuyUsadas: Integer;
begin
  Result := Default(TPlanDeCambio);
  // Se piden candidatas de más porque las de tests\ se descartan abajo.
  LPropuesta := TDondeVaEsto.Proponer(ATrabajoId, ATarea, AMaxUnidades * 2);
  Result.Palabras := LPropuesta.Palabras;
  LCarpetaPruebas := TPath.Combine(ARaizTrabajo, 'tests');
  Result.ConCarpetaDePruebas := TDirectory.Exists(LCarpetaPruebas);

  LUnidades := TList<TUnidadDelPlan>.Create;
  LUsos := TList<TUsoEntreUnidades>.Create;
  LGenerales := TList<string>.Create;
  try
    for LCandidata in LPropuesta.Unidades do
    begin
      if Integer(LUnidades.Count) >= AMaxUnidades then
        Break;
      if StartsText(IncludeTrailingPathDelimiter(LCarpetaPruebas), LCandidata.Ruta) then
        Continue;
      LUnidad := Default(TUnidadDelPlan);
      LUnidad.Unidad := LCandidata.Unidad;
      LUnidad.Ruta := LCandidata.Ruta;
      LUnidad.Capa := LCandidata.Capa;
      LUnidad.Puntos := LCandidata.Puntos;
      LUnidad.Dependientes := TDecisionesAbiertas.ContarDependientes(ATrabajoId, LCandidata.Ruta);

      // Las pruebas que nombran la unidad.
      LNombres := TList<string>.Create;
      try
        if Result.ConCarpetaDePruebas then
        begin
          LArchivosPruebas := TPruebasDe.Buscar(LCarpetaPruebas, LCandidata.Unidad);
          for LArchivo in LArchivosPruebas do
            LNombres.Add(ExtractFileName(LArchivo.Ruta));
        end;
        LUnidad.Pruebas := LNombres.ToArray;
      finally
        LNombres.Free;
      end;

      // Riesgos de la unidad: los mismos umbrales que impact, las pruebas que faltan y las decisiones abiertas.
      LRiesgos := TList<string>.Create;
      try
        LNivel := TAnalisisImpacto.RiesgoPorUsos(LUnidad.Dependientes, LMotivo);
        if LNivel <> 'bajo' then
          LRiesgos.Add(TrF('%s: %s Un cambio en su interfaz las rompe.', [LNivel, LMotivo]));
        if Result.ConCarpetaDePruebas and (Length(LUnidad.Pruebas) = 0) then
          LRiesgos.Add(Tr('ninguna prueba nombra esta unidad: nada avisará si se rompe'));
        LAbiertas := TDecisionesAbiertas.Abiertas(TDecisiones.DeArchivo(LCandidata.Ruta), Now);
        if Length(LAbiertas) > 0 then
          LRiesgos.Add(TrF('tiene %d decisión(es) abierta(s), la #%d: conviene resolverla antes de tocarla',
            [Length(LAbiertas), LAbiertas[0].Id]));
        LUnidad.Riesgos := LRiesgos.ToArray;
      finally
        LRiesgos.Free;
      end;
      LUnidades.Add(LUnidad);
    end;

    // Qué unidades del plan usa cada una, para el orden de edición.
    TFabricaConexiones.BloquearLectura;
    try
      for LUnidad in LUnidades do
      begin
        LUsadas := UnidadesQueUsa(ATrabajoId, LUnidad.Ruta);
        // Solo entre las unidades que entran en el plan (no las candidatas descartadas).
        for LUsada in LUsadas do
          for LOtra in LUnidades do
            if SameText(LOtra.Unidad, LUsada) and not SameText(LOtra.Unidad, LUnidad.Unidad) then
            begin
              LUso.Usa := LUnidad.Unidad;
              LUso.Usada := LOtra.Unidad;
              LUsos.Add(LUso);
            end;
      end;
    finally
      TFabricaConexiones.DesbloquearLectura;
    end;
    Result.Unidades := Ordenar(LUnidades.ToArray, LUsos.ToArray);

    LMuyUsadas := 0;
    for LUnidad in Result.Unidades do
      if LUnidad.Dependientes >= 10 then
        Inc(LMuyUsadas);
    if LMuyUsadas > 0 then
      LGenerales.Add(TrF('%d de las unidades afectadas las usan diez archivos o más: revisa cada cambio de firma.',
        [LMuyUsadas]));
    if Integer(Length(Result.Unidades)) >= AMaxUnidades then
      LGenerales.Add(TrF('La tarea toca muchas unidades (%d o más): considera dividirla.', [Length(Result.Unidades)]));
    if not Result.ConCarpetaDePruebas then
      LGenerales.Add(Tr('El trabajo no tiene carpeta tests\: no se han podido mirar las pruebas.'));
    Result.Riesgos := LGenerales.ToArray;
  finally
    LGenerales.Free;
    LUsos.Free;
    LUnidades.Free;
  end;
end;

end.