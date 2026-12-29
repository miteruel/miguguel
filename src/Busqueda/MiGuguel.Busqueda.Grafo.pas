// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Grafo;

interface

uses
  System.Generics.Collections,
  System.SysUtils;

type
  /// <summary>Una dependencia entre dos unidades: Desde usa a Hacia.</summary>
  TAristaUnidad = record
    Desde: string;
    Hacia: string;
    /// <summary>interface si la cláusula uses está en la interface; implementation si está en la implementation.</summary>
    Seccion: string;
  end;

  /// <summary>Cuántas unidades usan una unidad (Entrada) y cuántas usa ella (Salida).</summary>
  TAcoplamiento = record
    Nombre: string;
    Entrada: Integer;
    Salida: Integer;
  end;

  /// <summary>
  /// Grafo dirigido de dependencias entre unidades, en memoria. Una unidad se identifica por su nombre sin
  /// distinguir mayúsculas. Los resultados son deterministas: a igualdad de valores, orden alfabético.
  /// Cargar lee las dependencias indexadas (de todos los trabajos visibles, o solo del trabajo ARaiz). Cada
  /// pareja de unidades aparece una sola vez, con la sección más fuerte (interface antes que implementation).
  /// </summary>
  TGrafoUnidades = class sealed
  public const
    MaxRondasComunidades = 20;
  strict private
    FNombres: TDictionary<string, string>;
    FClaves: TArray<string>;
    FAristas: TArray<TAristaUnidad>;
    FSalida: TObjectDictionary<string, TList<string>>;
    FEntrada: TObjectDictionary<string, TList<string>>;
    /// <summary>Unidades definidas en el índice. Nil: todas se consideran definidas (grafo construido a mano).</summary>
    FDefinidas: TDictionary<string, Boolean>;
    class function Clave(const AUnidad: string): string; static;
    function NombreDe(const AClave: string): string;
  public
    constructor Crear(const ANombres: TArray<string>; const AAristas: TArray<TAristaUnidad>);
    destructor Destroy; override;
    /// <summary>Carga las dependencias. ARaiz vacía: todos los trabajos visibles; si no, solo ese trabajo.</summary>
    class function Cargar(const ARaiz: string): TGrafoUnidades; static;
    /// <summary>Coincidencia con comodín * (cualquier texto), sin distinguir mayúsculas.</summary>
    class function GlobCoincide(const APatron, ATexto: string): Boolean; static;
    /// <summary>
    /// Indica qué unidades están definidas en el índice. Las demás (RTL, librerías) siguen en el grafo, pero
    /// MasAcopladas no las lista: no son código del proyecto.
    /// </summary>
    procedure MarcarDefinidas(const ANombres: TArray<string>);
    function Nodos: TArray<string>;
    function Aristas: TArray<TAristaUnidad>;
    /// <summary>Camino de dependencias de ADesde a AHasta, con los dos extremos. Vacío si no hay camino.</summary>
    function CaminoMasCorto(const ADesde, AHasta: string): TArray<string>;
    /// <summary>Las unidades con más conexiones (entrada más salida), de más a menos. Sin conexiones, no aparecen.</summary>
    function MasAcopladas(ALimite: Integer): TArray<TAcoplamiento>;
    /// <summary>
    /// Grupos de unidades que se relacionan entre sí, ignorando la dirección (propagación de etiquetas). Solo
    /// grupos de dos o más unidades; el más grande primero.
    /// </summary>
    function Comunidades: TArray<TArray<string>>;
    /// <summary>
    /// Aristas cuyo origen casa con APatronDesde y su destino con APatronHacia (* cubre cualquier texto, un patrón
    /// vacío equivale a *). ASeccion vacía: cualquier sección. Como máximo ALimite aristas.
    /// </summary>
    function Filtrar(const APatronDesde, APatronHacia, ASeccion: string; ALimite: Integer): TArray<TAristaUnidad>;
  end;

implementation

uses
  System.Generics.Defaults,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Ambito,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

class function TGrafoUnidades.Clave(const AUnidad: string): string;
begin
  Result := LowerCase(Trim(AUnidad));
end;

function TGrafoUnidades.NombreDe(const AClave: string): string;
begin
  if not FNombres.TryGetValue(AClave, Result) then
    Result := AClave;
end;

constructor TGrafoUnidades.Crear(const ANombres: TArray<string>; const AAristas: TArray<TAristaUnidad>);
var
  LVistas: TDictionary<string, Boolean>;
  LLista: TList<TAristaUnidad>;
  LArista, LNormalizada: TAristaUnidad;
  LNombre, LDesde, LHacia: string;

  procedure AgregarNodo(const ANombre: string);
  var
    LClave: string;
  begin
    LClave := Clave(ANombre);
    if (LClave = '') or FNombres.ContainsKey(LClave) then
      Exit;
    FNombres.Add(LClave, Trim(ANombre));
    FSalida.Add(LClave, TList<string>.Create);
    FEntrada.Add(LClave, TList<string>.Create);
  end;
begin
  inherited Create;
  FNombres := TDictionary<string, string>.Create;
  FSalida := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  FEntrada := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  LVistas := TDictionary<string, Boolean>.Create;
  LLista := TList<TAristaUnidad>.Create;
  try
    for LNombre in ANombres do
      AgregarNodo(LNombre);
    for LArista in AAristas do
    begin
      AgregarNodo(LArista.Desde);
      AgregarNodo(LArista.Hacia);
      LDesde := Clave(LArista.Desde);
      LHacia := Clave(LArista.Hacia);
      if (LDesde = '') or (LHacia = '') or (LDesde = LHacia) or LVistas.ContainsKey(LDesde + '>' + LHacia) then
        Continue;
      LVistas.Add(LDesde + '>' + LHacia, True);
      FSalida[LDesde].Add(LHacia);
      FEntrada[LHacia].Add(LDesde);
      LNormalizada.Desde := LDesde;
      LNormalizada.Hacia := LHacia;
      LNormalizada.Seccion := LArista.Seccion;
      LLista.Add(LNormalizada);
    end;
    FAristas := LLista.ToArray;
    FClaves := FNombres.Keys.ToArray;
    TArray.Sort<string>(FClaves);
  finally
    LLista.Free;
    LVistas.Free;
  end;
end;

destructor TGrafoUnidades.Destroy;
begin
  FDefinidas.Free;
  FEntrada.Free;
  FSalida.Free;
  FNombres.Free;
  inherited;
end;

/// <summary>Condición de trabajo para el grafo. Sin raíz, solo los trabajos visibles; con raíz nombrada se acepta también
/// un trabajo oculto, porque quien la pide lo nombra a propósito.</summary>
function CondicionGrafo(const ARaiz: string): string;
begin
  if ARaiz <> '' then
    Result := '1 = 1'
  else
    Result := CondicionTrabajoVisible('a.trabajo_id');
end;

/// <summary>Nombres de las unidades definidas en los trabajos visibles (o solo en ARaiz). Toma el lock.</summary>
function UnidadesDefinidas(const ARaiz: string): TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
  LSql: string;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LSql := 'SELECT DISTINCT s.nombre_minusculas FROM simbolos s JOIN archivos a ON a.id = s.archivo_id ' +
      'WHERE s.tipo = ''unit'' AND ' + CondicionGrafo(ARaiz) + TAmbito.SqlSinVendor('a');
    if ARaiz <> '' then
      LSql := LSql + ' AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
    if ARaiz = '' then
      LConsulta.Open(LSql)
    else
      LConsulta.Open(LSql, [ARaiz]);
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

class function TGrafoUnidades.Cargar(const ARaiz: string): TGrafoUnidades;
var
  LConsulta: TFDQuery;
  LAristas: TList<TAristaUnidad>;
  LArista: TAristaUnidad;
  LSql: string;
begin
  LAristas := TList<TAristaUnidad>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LSql := 'SELECT s.nombre, d.nombre, d.seccion FROM dependencias d ' +
      'JOIN archivos a ON a.id = d.archivo_id ' +
      'JOIN simbolos s ON s.archivo_id = d.archivo_id AND s.tipo = ''unit'' ' +
      'WHERE ' + CondicionGrafo(ARaiz) + TAmbito.SqlSinVendor('a');
    if ARaiz <> '' then
      LSql := LSql + ' AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
    LSql := LSql + ' ORDER BY CASE d.seccion WHEN ''interface'' THEN 0 ELSE 1 END, s.nombre, d.nombre';
    if ARaiz = '' then
      LConsulta.Open(LSql)
    else
      LConsulta.Open(LSql, [ARaiz]);
    while not LConsulta.Eof do
    begin
      LArista.Desde := LConsulta.Fields[0].AsString;
      LArista.Hacia := LConsulta.Fields[1].AsString;
      LArista.Seccion := LConsulta.Fields[2].AsString;
      LAristas.Add(LArista);
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
  try
    Result := TGrafoUnidades.Crear([], LAristas.ToArray);
  finally
    LAristas.Free;
  end;
  Result.MarcarDefinidas(UnidadesDefinidas(ARaiz));
end;

class function TGrafoUnidades.GlobCoincide(const APatron, ATexto: string): Boolean;
var
  LPatron, LTexto: string;
  P, T, Estrella, Marca: Integer;
begin
  LPatron := LowerCase(APatron);
  LTexto := LowerCase(ATexto);
  P := 1;
  T := 1;
  Estrella := 0;
  Marca := 0;
  while T <= Length(LTexto) do
  begin
    if (P <= Length(LPatron)) and (LPatron[P] = '*') then
    begin
      // Un * se queda con lo que venga; si luego falla, se retrocede a él y se ceden más caracteres.
      Estrella := P;
      Marca := T;
      Inc(P);
    end
    else if (P <= Length(LPatron)) and (LPatron[P] = LTexto[T]) then
    begin
      Inc(P);
      Inc(T);
    end
    else if Estrella > 0 then
    begin
      Inc(Marca);
      T := Marca;
      P := Estrella + 1;
    end
    else
      Exit(False);
  end;
  while (P <= Length(LPatron)) and (LPatron[P] = '*') do
    Inc(P);
  Result := P > Length(LPatron);
end;

procedure TGrafoUnidades.MarcarDefinidas(const ANombres: TArray<string>);
var
  LNombre: string;
begin
  FDefinidas.Free;
  FDefinidas := TDictionary<string, Boolean>.Create;
  for LNombre in ANombres do
    FDefinidas.AddOrSetValue(Clave(LNombre), True);
end;

function TGrafoUnidades.Nodos: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(FClaves));
  for I := 0 to Integer(High(FClaves)) do
    Result[I] := NombreDe(FClaves[I]);
end;

function TGrafoUnidades.Aristas: TArray<TAristaUnidad>;
var
  I: Integer;
begin
  SetLength(Result, Length(FAristas));
  for I := 0 to Integer(High(FAristas)) do
  begin
    Result[I].Desde := NombreDe(FAristas[I].Desde);
    Result[I].Hacia := NombreDe(FAristas[I].Hacia);
    Result[I].Seccion := FAristas[I].Seccion;
  end;
end;

function TGrafoUnidades.CaminoMasCorto(const ADesde, AHasta: string): TArray<string>;
var
  LInicio, LFin, LActual, LVecino: string;
  LPadres: TDictionary<string, string>;
  LCola: TQueue<string>;
  LCamino: TList<string>;
begin
  LInicio := Clave(ADesde);
  LFin := Clave(AHasta);
  if (not FNombres.ContainsKey(LInicio)) or (not FNombres.ContainsKey(LFin)) then
    Exit(nil);

  // Búsqueda en anchura: el primer camino que llega al destino es el más corto.
  LPadres := TDictionary<string, string>.Create;
  LCola := TQueue<string>.Create;
  LCamino := TList<string>.Create;
  try
    LPadres.Add(LInicio, '');
    LCola.Enqueue(LInicio);
    while (LCola.Count > 0) and (not LPadres.ContainsKey(LFin)) do
    begin
      LActual := LCola.Dequeue;
      for LVecino in FSalida[LActual] do
        if not LPadres.ContainsKey(LVecino) then
        begin
          LPadres.Add(LVecino, LActual);
          LCola.Enqueue(LVecino);
        end;
    end;
    if not LPadres.ContainsKey(LFin) then
      Exit(nil);

    LActual := LFin;
    while LActual <> '' do
    begin
      LCamino.Insert(0, NombreDe(LActual));
      LActual := LPadres[LActual];
    end;
    Result := LCamino.ToArray;
  finally
    LCamino.Free;
    LCola.Free;
    LPadres.Free;
  end;
end;

function TGrafoUnidades.MasAcopladas(ALimite: Integer): TArray<TAcoplamiento>;
var
  LLista: TList<TAcoplamiento>;
  LClave: string;
  LAcoplamiento: TAcoplamiento;
begin
  LLista := TList<TAcoplamiento>.Create;
  try
    for LClave in FClaves do
    begin
      if (FDefinidas <> nil) and (not FDefinidas.ContainsKey(LClave)) then
        Continue;
      LAcoplamiento.Nombre := NombreDe(LClave);
      LAcoplamiento.Entrada := Integer(FEntrada[LClave].Count);
      LAcoplamiento.Salida := Integer(FSalida[LClave].Count);
      if LAcoplamiento.Entrada + LAcoplamiento.Salida > 0 then
        LLista.Add(LAcoplamiento);
    end;
    LLista.Sort(TComparer<TAcoplamiento>.Construct(
      function(const A, B: TAcoplamiento): Integer
      begin
        Result := (B.Entrada + B.Salida) - (A.Entrada + A.Salida);
        if Result = 0 then
          Result := CompareText(A.Nombre, B.Nombre);
      end));
    Result := LLista.ToArray;
    if (ALimite >= 0) and (Length(Result) > ALimite) then
      SetLength(Result, ALimite);
  finally
    LLista.Free;
  end;
end;

function TGrafoUnidades.Comunidades: TArray<TArray<string>>;
var
  LEtiquetas: TDictionary<string, string>;
  LConteo: TDictionary<string, Integer>;
  LGrupos: TObjectDictionary<string, TList<string>>;
  LListas: TList<TArray<string>>;
  LGrupo: TList<string>;
  LClave, LVecino, LMejor: string;
  LMejorCuenta, LRonda: Integer;
  LCambio: Boolean;
  LCuenta: TPair<string, Integer>;
  LArr: TArray<string>;

  procedure Contar(const AEtiqueta: string);
  begin
    if LConteo.ContainsKey(AEtiqueta) then
      LConteo[AEtiqueta] := LConteo[AEtiqueta] + 1
    else
      LConteo.Add(AEtiqueta, 1);
  end;
begin
  LEtiquetas := TDictionary<string, string>.Create;
  LGrupos := TObjectDictionary<string, TList<string>>.Create([doOwnsValues]);
  LListas := TList<TArray<string>>.Create;
  try
    for LClave in FClaves do
      LEtiquetas.Add(LClave, LClave);

    // Cada unidad adopta la etiqueta más frecuente entre sus vecinas; a igualdad, la alfabéticamente menor.
    for LRonda := 1 to MaxRondasComunidades do
    begin
      LCambio := False;
      for LClave in FClaves do
      begin
        LConteo := TDictionary<string, Integer>.Create;
        try
          for LVecino in FSalida[LClave] do
            Contar(LEtiquetas[LVecino]);
          for LVecino in FEntrada[LClave] do
            Contar(LEtiquetas[LVecino]);
          if LConteo.Count = 0 then
            Continue;
          LMejor := '';
          LMejorCuenta := 0;
          for LCuenta in LConteo do
            if (LCuenta.Value > LMejorCuenta) or
              ((LCuenta.Value = LMejorCuenta) and (CompareStr(LCuenta.Key, LMejor) < 0)) then
            begin
              LMejor := LCuenta.Key;
              LMejorCuenta := LCuenta.Value;
            end;
          if LMejor <> LEtiquetas[LClave] then
          begin
            LEtiquetas[LClave] := LMejor;
            LCambio := True;
          end;
        finally
          LConteo.Free;
        end;
      end;
      if not LCambio then
        Break;
    end;

    for LClave in FClaves do
    begin
      if not LGrupos.ContainsKey(LEtiquetas[LClave]) then
        LGrupos.Add(LEtiquetas[LClave], TList<string>.Create);
      LGrupos[LEtiquetas[LClave]].Add(NombreDe(LClave));
    end;
    for LGrupo in LGrupos.Values do
      if LGrupo.Count >= 2 then
      begin
        LArr := LGrupo.ToArray;
        TArray.Sort<string>(LArr, TComparer<string>.Construct(
          function(const A, B: string): Integer
          begin
            Result := CompareText(A, B);
          end));
        LListas.Add(LArr);
      end;
    LListas.Sort(TComparer<TArray<string>>.Construct(
      function(const A, B: TArray<string>): Integer
      begin
        Result := Integer(Length(B)) - Integer(Length(A));
        if Result = 0 then
          Result := CompareText(A[0], B[0]);
      end));
    Result := LListas.ToArray;
  finally
    LListas.Free;
    LGrupos.Free;
    LEtiquetas.Free;
  end;
end;

function TGrafoUnidades.Filtrar(const APatronDesde, APatronHacia, ASeccion: string;
  ALimite: Integer): TArray<TAristaUnidad>;
var
  LLista: TList<TAristaUnidad>;
  LArista, LSalida: TAristaUnidad;
  LPatronDesde, LPatronHacia: string;
begin
  LPatronDesde := Trim(APatronDesde);
  LPatronHacia := Trim(APatronHacia);
  if LPatronDesde = '' then
    LPatronDesde := '*';
  if LPatronHacia = '' then
    LPatronHacia := '*';
  LLista := TList<TAristaUnidad>.Create;
  try
    for LArista in FAristas do
    begin
      if LLista.Count >= ALimite then
        Break;
      if (ASeccion <> '') and (not SameText(LArista.Seccion, ASeccion)) then
        Continue;
      if not GlobCoincide(LPatronDesde, NombreDe(LArista.Desde)) then
        Continue;
      if not GlobCoincide(LPatronHacia, NombreDe(LArista.Hacia)) then
        Continue;
      LSalida.Desde := NombreDe(LArista.Desde);
      LSalida.Hacia := NombreDe(LArista.Hacia);
      LSalida.Seccion := LArista.Seccion;
      LLista.Add(LSalida);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

end.
