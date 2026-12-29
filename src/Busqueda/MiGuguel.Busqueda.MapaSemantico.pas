// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.MapaSemantico;

// Mapa semántico de los archivos de un trabajo: qué archivos se parecen por lo que hacen, aunque no se usen entre
// sí, agrupados en un árbol de temas. Con embeddings, el vector de un archivo es la media de los de sus fragmentos;
// sin ellos, los identificadores que nombra (tabla referencias), ponderados por lo raros que son en el trabajo.
// Solo lee la base. El resultado se guarda en memoria hasta que cambian los archivos indexados del trabajo.

interface

uses
  System.SysUtils;

type
  TModoMapa = (mmLexico, mmSemantico);

  /// <summary>Peso de un identificador en un archivo (TF-IDF normalizado).</summary>
  TPesoTermino = record
    Termino: Integer;
    Peso: Single;
  end;

  TVecinoMapa = record
    /// <summary>Posición del otro archivo en TMapaSemantico.Archivos.</summary>
    Indice: Integer;
    Similitud: Single;
  end;

  /// <summary>Un tema del árbol. La lista es plana: el tema 0 es la raíz y cada tema guarda sus hijos.</summary>
  TTemaMapa = record
    Padre: Integer;
    Profundidad: Integer;
    /// <summary>Identificadores más característicos del tema frente a su padre.</summary>
    Terminos: TArray<string>;
    /// <summary>Archivos del tema y de sus subtemas (posiciones en Archivos).</summary>
    Archivos: TArray<Integer>;
    Hijos: TArray<Integer>;
  end;

  TArchivoMapa = record
    Id: Integer;
    Ruta: string;
  end;

  /// <summary>Dos archivos muy parecidos (posiciones en Archivos).</summary>
  TParMapa = record
    A: Integer;
    B: Integer;
    Similitud: Single;
  end;

  TMapaSemantico = record
    Modo: TModoMapa;
    Modelo: string;
    /// <summary>Carpeta raíz del trabajo, para mostrar las rutas relativas.</summary>
    Raiz: string;
    Archivos: TArray<TArchivoMapa>;
    /// <summary>Los más parecidos a cada archivo, de más a menos.</summary>
    Vecinos: TArray<TArray<TVecinoMapa>>;
    /// <summary>Usa[I]: archivos del mapa que el archivo I nombra en sus uses o imports.</summary>
    Usa: TArray<TArray<Integer>>;
    /// <summary>Conectados[I]: archivos con uses entre ellos y el I (en cualquier sentido), del menos parecido al más.</summary>
    Conectados: TArray<TArray<TVecinoMapa>>;
    /// <summary>Los pares más parecidos sin uses entre ellos (o los más parecidos, si el trabajo no tiene uses).</summary>
    Pares: TArray<TParMapa>;
    Temas: TArray<TTemaMapa>;
    /// <summary>Había más archivos de los que se comparan: se quedan los que más contenido tienen.</summary>
    Truncado: Boolean;
    Candidatos: Integer;
    Milisegundos: Int64;
    function Indice(AArchivoId: Integer): Integer;
    function UsaA(I, J: Integer): Boolean;
    function TieneUses: Boolean;
    function RutaRelativa(I: Integer): string;
  end;

  TMapasSemanticos = class sealed
  public const
    /// <summary>Archivos que se comparan como máximo (la comparación es cuadrática).</summary>
    MaxArchivos = 2000;
    MaxVecinos = 12;
    MaxPares = 40;
    /// <summary>Un tema con estos archivos o menos ya no se divide.</summary>
    HojaMaxima = 12;
    ProfundidadMaxima = 5;
    MaxHijos = 6;
    TerminosPorTema = 3;
    /// <summary>En el modo léxico, un archivo con menos identificadores útiles no entra en el mapa.</summary>
    MinTerminos = 3;
    /// <summary>Vueltas del reparto de cada tema entre sus hijos.</summary>
    Vueltas = 8;
    /// <summary>Mapa del trabajo, de la caché si los archivos indexados no han cambiado desde que se calculó.</summary>
    class function Obtener(ATrabajo: Integer; AModo: TModoMapa; const AModelo: string): TMapaSemantico; static;
    /// <summary>True si el trabajo tiene embeddings de ese modelo.</summary>
    class function HayEmbeddings(ATrabajo: Integer; const AModelo: string): Boolean; static;
    class procedure Olvidar; static;
    // Partes sin base de datos, públicas para las pruebas.
    /// <summary>Similitud de cada par a partir de los pesos de cada archivo (vectores dispersos normalizados).</summary>
    class function SimilitudDispersa(const APesos: TArray<TArray<TPesoTermino>>): TArray<TArray<Single>>; static;
    /// <summary>Similitud de cada par a partir de vectores densos normalizados.</summary>
    class function SimilitudDensa(const AVectores: TArray<TArray<Single>>): TArray<TArray<Single>>; static;
    class function CalcularVecinos(const ASimilitud: TArray<TArray<Single>>; AMaximo: Integer): TArray<TArray<TVecinoMapa>>; static;
    /// <summary>Árbol de temas: cada tema se reparte entre hasta MaxHijos hijos alrededor de sus archivos más centrales.</summary>
    class function Agrupar(const ASimilitud: TArray<TArray<Single>>): TArray<TTemaMapa>; static;
    class procedure Etiquetar(var ATemas: TArray<TTemaMapa>; const APesos: TArray<TArray<TPesoTermino>>;
      const ANombres: TArray<string>); static;
    /// <summary>TF-IDF normalizado. ACuentas[I]: veces que el archivo I nombra cada término.</summary>
    class function Ponderar(const ACuentas: TArray<TArray<TPesoTermino>>; ATerminos: Integer): TArray<TArray<TPesoTermino>>; static;
  end;

implementation

uses
  System.Diagnostics,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.StrUtils,
  FireDAC.Comp.Client,
  MiGuguel.Busqueda.Duplicados,
  MiGuguel.Datos.Conexion,
  MiGuguel.Nucleo.Perfil;

{ TMapaSemantico }

function TMapaSemantico.Indice(AArchivoId: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to Integer(High(Archivos)) do
    if Archivos[I].Id = AArchivoId then
      Exit(I);
  Result := -1;
end;

function TMapaSemantico.UsaA(I, J: Integer): Boolean;
var
  K: Integer;
begin
  Result := False;
  if (I < 0) or (I > Integer(High(Usa))) then
    Exit;
  for K in Usa[I] do
    if K = J then
      Exit(True);
end;

function TMapaSemantico.TieneUses: Boolean;
var
  I: Integer;
begin
  for I := 0 to Integer(High(Usa)) do
    if Length(Usa[I]) > 0 then
      Exit(True);
  Result := False;
end;

function TMapaSemantico.RutaRelativa(I: Integer): string;
begin
  Result := Archivos[I].Ruta;
  if (Raiz <> '') and StartsText(IncludeTrailingPathDelimiter(Raiz), Result) then
    Result := Copy(Result, Length(IncludeTrailingPathDelimiter(Raiz)) + 1, MaxInt);
end;

{ Cálculo }

class function TMapasSemanticos.Ponderar(const ACuentas: TArray<TArray<TPesoTermino>>;
  ATerminos: Integer): TArray<TArray<TPesoTermino>>;
var
  LDf: TArray<Integer>;
  LPeso, LNuevo: TPesoTermino;
  LLista: TList<TPesoTermino>;
  LNorma: Double;
  N, I, K, LMaxDf: Integer;
begin
  N := Integer(Length(ACuentas));
  SetLength(LDf, ATerminos);
  for I := 0 to N - 1 do
    for LPeso in ACuentas[I] do
      Inc(LDf[LPeso.Termino]);
  // Un término de un solo archivo no acerca a nadie; uno que está en más de la mitad (Result, Create, Free...) no
  // distingue. Fuera los dos.
  LMaxDf := Max(2, N div 2);
  SetLength(Result, N);
  LLista := TList<TPesoTermino>.Create;
  try
    for I := 0 to N - 1 do
    begin
      LLista.Clear;
      LNorma := 0;
      for LPeso in ACuentas[I] do
      begin
        K := LDf[LPeso.Termino];
        if (K < 2) or (K > LMaxDf) then
          Continue;
        LNuevo.Termino := LPeso.Termino;
        LNuevo.Peso := (1 + Ln(Max(1, LPeso.Peso))) * Ln(N / K);
        LNorma := LNorma + Sqr(LNuevo.Peso);
        LLista.Add(LNuevo);
      end;
      if LNorma > 0 then
      begin
        LNorma := Sqrt(LNorma);
        for K := 0 to Integer(LLista.Count) - 1 do
          LLista.List[K].Peso := LLista.List[K].Peso / LNorma;
      end;
      Result[I] := LLista.ToArray;
    end;
  finally
    LLista.Free;
  end;
end;

function MatrizVacia(N: Integer): TArray<TArray<Single>>;
var
  I: Integer;
begin
  SetLength(Result, N);
  for I := 0 to N - 1 do
  begin
    SetLength(Result[I], N);
    Result[I][I] := 1;
  end;
end;

class function TMapasSemanticos.SimilitudDispersa(const APesos: TArray<TArray<TPesoTermino>>): TArray<TArray<Single>>;
var
  LListas: TDictionary<Integer, TList<TVecinoMapa>>;
  LLista: TList<TVecinoMapa>;
  LPeso: TPesoTermino;
  LEntrada: TVecinoMapa;
  LTodas: TArray<TVecinoMapa>;
  N, I, A, B: Integer;
  LValor: Single;
begin
  N := Integer(Length(APesos));
  Result := MatrizVacia(N);
  // Índice invertido: por cada término, los archivos que lo nombran y con qué peso. Solo se suman los pares que
  // comparten algún término.
  LListas := TObjectDictionary<Integer, TList<TVecinoMapa>>.Create([doOwnsValues]);
  try
    for I := 0 to N - 1 do
      for LPeso in APesos[I] do
      begin
        if not LListas.TryGetValue(LPeso.Termino, LLista) then
        begin
          LLista := TList<TVecinoMapa>.Create;
          LListas.Add(LPeso.Termino, LLista);
        end;
        LEntrada.Indice := I;
        LEntrada.Similitud := LPeso.Peso;
        LLista.Add(LEntrada);
      end;
    for LLista in LListas.Values do
    begin
      LTodas := LLista.ToArray;
      for A := 0 to Integer(High(LTodas)) - 1 do
        for B := A + 1 to Integer(High(LTodas)) do
        begin
          LValor := LTodas[A].Similitud * LTodas[B].Similitud;
          Result[LTodas[A].Indice][LTodas[B].Indice] := Result[LTodas[A].Indice][LTodas[B].Indice] + LValor;
          Result[LTodas[B].Indice][LTodas[A].Indice] := Result[LTodas[B].Indice][LTodas[A].Indice] + LValor;
        end;
    end;
  finally
    LListas.Free;
  end;
end;

class function TMapasSemanticos.SimilitudDensa(const AVectores: TArray<TArray<Single>>): TArray<TArray<Single>>;
var
  N, I, J: Integer;
  LValor: Single;
begin
  N := Integer(Length(AVectores));
  Result := MatrizVacia(N);
  for I := 0 to N - 2 do
    for J := I + 1 to N - 1 do
    begin
      if Length(AVectores[I]) <> Length(AVectores[J]) then
        Continue;
      LValor := TDuplicados.Producto(AVectores[I], AVectores[J]);
      Result[I][J] := LValor;
      Result[J][I] := LValor;
    end;
end;

class function TMapasSemanticos.CalcularVecinos(const ASimilitud: TArray<TArray<Single>>;
  AMaximo: Integer): TArray<TArray<TVecinoMapa>>;
var
  LLista: TList<TVecinoMapa>;
  LVecino: TVecinoMapa;
  LOrden: IComparer<TVecinoMapa>;
  N, I, J: Integer;
begin
  N := Integer(Length(ASimilitud));
  SetLength(Result, N);
  LOrden := TComparer<TVecinoMapa>.Construct(
    function(const X, Y: TVecinoMapa): Integer
    begin
      Result := CompareValue(Y.Similitud, X.Similitud);
      if Result = 0 then
        Result := CompareValue(X.Indice, Y.Indice);
    end);
  LLista := TList<TVecinoMapa>.Create;
  try
    for I := 0 to N - 1 do
    begin
      LLista.Clear;
      for J := 0 to N - 1 do
        if (J <> I) and (ASimilitud[I][J] > 0) then
        begin
          LVecino.Indice := J;
          LVecino.Similitud := ASimilitud[I][J];
          LLista.Add(LVecino);
        end;
      LLista.Sort(LOrden);
      if LLista.Count > AMaximo then
        LLista.DeleteRange(AMaximo, LLista.Count - AMaximo);
      Result[I] := LLista.ToArray;
    end;
  finally
    LLista.Free;
  end;
end;

/// <summary>Reparte AArchivos en hasta AGrupos grupos alrededor de sus archivos más centrales (k-medoides).</summary>
function Repartir(const ASimilitud: TArray<TArray<Single>>; const AArchivos: TArray<Integer>;
  AGrupos: Integer): TArray<TArray<Integer>>;
var
  LCentros: TArray<Integer>;
  LGrupo: TArray<Integer>;
  LMiembros: TArray<TList<Integer>>;
  LSuma, LMejor, LCercania, LMaxCercania, LMedia: Double;
  M, I, J, K, LVuelta, LElegido: Integer;
  LCambio: Boolean;
begin
  M := Integer(Length(AArchivos));
  // Primer centro: el más parecido a todos los demás. Los siguientes: el más lejos de los centros ya elegidos.
  LElegido := 0;
  LMejor := -MaxDouble;
  for I := 0 to M - 1 do
  begin
    LSuma := 0;
    for J := 0 to M - 1 do
      LSuma := LSuma + ASimilitud[AArchivos[I]][AArchivos[J]];
    if LSuma > LMejor then
    begin
      LMejor := LSuma;
      LElegido := I;
    end;
  end;
  LCentros := [AArchivos[LElegido]];
  // Parecido medio entre dos archivos del tema. A partir del tercer centro, solo se añade otro si el archivo más
  // alejado se parece a los centros menos que esa media: así un tema coherente no se parte por pedir más hijos.
  LSuma := 0;
  for I := 0 to M - 1 do
    for J := 0 to M - 1 do
      if I <> J then
        LSuma := LSuma + ASimilitud[AArchivos[I]][AArchivos[J]];
  LMedia := LSuma / Max(1, M * (M - 1));
  while Length(LCentros) < AGrupos do
  begin
    LElegido := -1;
    LMejor := MaxDouble;
    for I := 0 to M - 1 do
    begin
      LMaxCercania := -MaxDouble;
      for K in LCentros do
        LMaxCercania := Max(LMaxCercania, ASimilitud[AArchivos[I]][K]);
      if LMaxCercania < LMejor then
      begin
        LMejor := LMaxCercania;
        LElegido := I;
      end;
    end;
    if (LElegido < 0) or (LMejor >= 0.999) or ((Length(LCentros) >= 2) and (LMejor >= LMedia)) then
      Break;
    LCentros := LCentros + [AArchivos[LElegido]];
  end;

  SetLength(LMiembros, Length(LCentros));
  for K := 0 to Integer(High(LMiembros)) do
    LMiembros[K] := TList<Integer>.Create;
  try
    for LVuelta := 1 to TMapasSemanticos.Vueltas do
    begin
      for K := 0 to Integer(High(LMiembros)) do
        LMiembros[K].Clear;
      // Cada archivo va con el centro al que más se parece.
      for I := 0 to M - 1 do
      begin
        LElegido := 0;
        LMejor := -MaxDouble;
        for K := 0 to Integer(High(LCentros)) do
        begin
          LCercania := ASimilitud[AArchivos[I]][LCentros[K]];
          if LCercania > LMejor then
          begin
            LMejor := LCercania;
            LElegido := K;
          end;
        end;
        LMiembros[LElegido].Add(AArchivos[I]);
      end;
      // El nuevo centro de cada grupo es su archivo más parecido a los demás del grupo.
      LCambio := False;
      for K := 0 to Integer(High(LCentros)) do
      begin
        if LMiembros[K].Count = 0 then
          Continue;
        LElegido := LCentros[K];
        LMejor := -MaxDouble;
        for I in LMiembros[K] do
        begin
          LSuma := 0;
          for J in LMiembros[K] do
            LSuma := LSuma + ASimilitud[I][J];
          if LSuma > LMejor then
          begin
            LMejor := LSuma;
            LElegido := I;
          end;
        end;
        if LElegido <> LCentros[K] then
        begin
          LCentros[K] := LElegido;
          LCambio := True;
        end;
      end;
      if not LCambio then
        Break;
    end;
    Result := nil;
    for K := 0 to Integer(High(LMiembros)) do
      if LMiembros[K].Count > 0 then
      begin
        LGrupo := LMiembros[K].ToArray;
        Result := Result + [LGrupo];
      end;
  finally
    for K := 0 to Integer(High(LMiembros)) do
      LMiembros[K].Free;
  end;
end;

class function TMapasSemanticos.Agrupar(const ASimilitud: TArray<TArray<Single>>): TArray<TTemaMapa>;
var
  LTemas: TList<TTemaMapa>;
  LPendientes: TQueue<Integer>;
  LTema, LHijo: TTemaMapa;
  LGrupos: TArray<TArray<Integer>>;
  LTodos: TArray<Integer>;
  N, I, LActual, LCuantos: Integer;
begin
  N := Integer(Length(ASimilitud));
  SetLength(LTodos, N);
  for I := 0 to N - 1 do
    LTodos[I] := I;
  LTemas := TList<TTemaMapa>.Create;
  LPendientes := TQueue<Integer>.Create;
  try
    LTema := Default(TTemaMapa);
    LTema.Padre := -1;
    LTema.Archivos := LTodos;
    LTemas.Add(LTema);
    LPendientes.Enqueue(0);
    while LPendientes.Count > 0 do
    begin
      LActual := LPendientes.Dequeue;
      LTema := LTemas[LActual];
      if (Length(LTema.Archivos) <= HojaMaxima) or (LTema.Profundidad >= ProfundidadMaxima) then
        Continue;
      // Más hijos cuanto más grande es el tema: unos 4 archivos por hijo al cuadrado, entre 2 y MaxHijos.
      LCuantos := EnsureRange(Integer(Round(Sqrt(Length(LTema.Archivos) / 4))), 2, MaxHijos);
      LGrupos := Repartir(ASimilitud, LTema.Archivos, LCuantos);
      if Length(LGrupos) < 2 then
        Continue;
      // Los grupos grandes primero; a igual tamaño, el que empieza por el archivo de menor posición.
      TArray.Sort<TArray<Integer>>(LGrupos, TComparer<TArray<Integer>>.Construct(
        function(const X, Y: TArray<Integer>): Integer
        begin
          Result := CompareValue(Length(Y), Length(X));
          if Result = 0 then
            Result := CompareValue(X[0], Y[0]);
        end));
      for I := 0 to Integer(High(LGrupos)) do
      begin
        TArray.Sort<Integer>(LGrupos[I]);
        LHijo := Default(TTemaMapa);
        LHijo.Padre := LActual;
        LHijo.Profundidad := LTema.Profundidad + 1;
        LHijo.Archivos := LGrupos[I];
        LTemas.Add(LHijo);
        LTema.Hijos := LTema.Hijos + [Integer(LTemas.Count) - 1];
        LPendientes.Enqueue(Integer(LTemas.Count) - 1);
      end;
      LTemas[LActual] := LTema;
    end;
    Result := LTemas.ToArray;
  finally
    LPendientes.Free;
    LTemas.Free;
  end;
end;

class procedure TMapasSemanticos.Etiquetar(var ATemas: TArray<TTemaMapa>; const APesos: TArray<TArray<TPesoTermino>>;
  const ANombres: TArray<string>);
var
  LSumas: TArray<TDictionary<Integer, Double>>;
  LPar: TPair<Integer, Double>;
  LPuntos: TList<TPair<Integer, Double>>;
  LPeso: TPesoTermino;
  LValor, LMedia, LMediaPadre: Double;
  T, I, LArchivo, LPadre: Integer;
begin
  SetLength(LSumas, Length(ATemas));
  LPuntos := TList<TPair<Integer, Double>>.Create;
  try
    for T := 0 to Integer(High(ATemas)) do
    begin
      LSumas[T] := TDictionary<Integer, Double>.Create;
      for LArchivo in ATemas[T].Archivos do
        if LArchivo <= Integer(High(APesos)) then
          for LPeso in APesos[LArchivo] do
          begin
            if not LSumas[T].TryGetValue(LPeso.Termino, LValor) then
              LValor := 0;
            LSumas[T].AddOrSetValue(LPeso.Termino, LValor + LPeso.Peso);
          end;
    end;
    for T := 0 to Integer(High(ATemas)) do
    begin
      LPuntos.Clear;
      LPadre := ATemas[T].Padre;
      for LPar in LSumas[T] do
      begin
        LMedia := LPar.Value / Max(1, Length(ATemas[T].Archivos));
        // Lo que distingue al tema de su padre: cuánto más pesa aquí que en el conjunto del que sale.
        if LPadre >= 0 then
        begin
          if not LSumas[LPadre].TryGetValue(LPar.Key, LMediaPadre) then
            LMediaPadre := 0;
          LMediaPadre := LMediaPadre / Max(1, Length(ATemas[LPadre].Archivos));
          LMedia := LMedia - LMediaPadre;
        end;
        if LMedia > 0 then
          LPuntos.Add(TPair<Integer, Double>.Create(LPar.Key, LMedia));
      end;
      LPuntos.Sort(TComparer<TPair<Integer, Double>>.Construct(
        function(const X, Y: TPair<Integer, Double>): Integer
        begin
          Result := CompareValue(Y.Value, X.Value);
          if Result = 0 then
            Result := CompareText(ANombres[X.Key], ANombres[Y.Key]);
        end));
      ATemas[T].Terminos := nil;
      for I := 0 to Min(TerminosPorTema, Integer(LPuntos.Count)) - 1 do
        ATemas[T].Terminos := ATemas[T].Terminos + [ANombres[LPuntos[I].Key]];
    end;
  finally
    LPuntos.Free;
    for T := 0 to Integer(High(LSumas)) do
      LSumas[T].Free;
  end;
end;

{ Lectura de la base }

type
  TDatosMapa = record
    Archivos: TArray<TArchivoMapa>;
    /// <summary>Cuentas de cada término por archivo (Peso = veces).</summary>
    Cuentas: TArray<TArray<TPesoTermino>>;
    Nombres: TArray<string>;
    Vectores: TArray<TArray<Single>>;
    Usa: TArray<TArray<Integer>>;
    Raiz: string;
    Truncado: Boolean;
    Candidatos: Integer;
  end;

/// <summary>Subconsulta con los nombres que declara el trabajo (un parámetro: el trabajo), sin las unidades.</summary>
function Declarados: string;
begin
  Result := 'SELECT s.nombre_minusculas FROM simbolos s JOIN archivos b ON b.id = s.archivo_id WHERE b.trabajo_id = ? ' +
    'AND s.tipo <> ''unit'' AND LENGTH(s.nombre) >= 3';
end;

function ListaIds(const AIds: TArray<Integer>; ADesde, AHasta: Integer): string;
var
  I: Integer;
begin
  Result := '';
  for I := ADesde to AHasta do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + IntToStr(AIds[I]);
  end;
end;

function VectorDeBytes(const ABytes: TBytes): TArray<Single>;
begin
  SetLength(Result, Length(ABytes) div SizeOf(Single));
  if Length(Result) > 0 then
    Move(ABytes[0], Result[0], Length(Result) * SizeOf(Single));
end;

/// <summary>Un TFDQuery nuevo para cada consulta: reutilizar uno con parámetros distintos deja listas vacías.</summary>
function Renovar(var AConsulta: TFDQuery): TFDQuery;
begin
  AConsulta.Free;
  AConsulta := TFDQuery.Create(nil);
  AConsulta.Connection := TFabricaConexiones.Conexion;
  Result := AConsulta;
end;

/// <summary>Lee de la base lo que necesita el mapa. La conexión de lectura se toma una vez para todo.</summary>
function LeerDatos(ATrabajo: Integer; AModo: TModoMapa; const AModelo: string): TDatosMapa;
const
  // Los ids van como enteros en el texto del SQL (no vienen del usuario), por tandas para no hacer el SQL enorme.
  Tanda = 500;
var
  LConsulta: TFDQuery;
  LCandidatos: TList<TPair<Integer, Integer>>;
  LIds: TArray<Integer>;
  LPosicion: TDictionary<Integer, Integer>;
  LPorNombre, LTerminoDe: TDictionary<string, Integer>;
  LCuentas: TArray<TList<TPesoTermino>>;
  LNombres: TList<string>;
  LSuma: TArray<Double>;
  LSumas: TArray<TArray<Double>>;
  LCuantos: TArray<Integer>;
  LVector: TArray<Single>;
  LUsa: TArray<TList<Integer>>;
  LPeso: TPesoTermino;
  LBase: string;
  I, J, K, LArchivo, LTermino, LDesde: Integer;
begin
  Result := Default(TDatosMapa);
  LCandidatos := TList<TPair<Integer, Integer>>.Create;
  LPosicion := TDictionary<Integer, Integer>.Create;
  LPorNombre := TDictionary<string, Integer>.Create;
  LTerminoDe := TDictionary<string, Integer>.Create;
  LNombres := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    Renovar(LConsulta).Open('SELECT ruta_raiz FROM trabajos WHERE id = ?', [ATrabajo]);
    if not LConsulta.Eof then
      Result.Raiz := LConsulta.Fields[0].AsString;
    LConsulta.Close;

    // 1. Candidatos, con una medida de cuánto contenido tienen para quedarse con los mayores si sobran.
    if AModo = mmSemantico then
      Renovar(LConsulta).Open('SELECT f.archivo_id, COUNT(*) FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id ' +
        'JOIN embeddings e ON e.fragmento_id = f.id WHERE a.trabajo_id = ? AND e.modelo = ? GROUP BY f.archivo_id',
        [ATrabajo, AModelo])
    else
      Renovar(LConsulta).Open('SELECT r.archivo_id, COUNT(DISTINCT r.nombre) FROM referencias r ' +
        'JOIN archivos a ON a.id = r.archivo_id WHERE a.trabajo_id = ? AND r.nombre IN (' + Declarados + ') ' +
        'GROUP BY r.archivo_id HAVING COUNT(DISTINCT r.nombre) >= ?', [ATrabajo, ATrabajo, TMapasSemanticos.MinTerminos]);
    while not LConsulta.Eof do
    begin
      LCandidatos.Add(TPair<Integer, Integer>.Create(LConsulta.Fields[0].AsInteger, LConsulta.Fields[1].AsInteger));
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result.Candidatos := Integer(LCandidatos.Count);
    if LCandidatos.Count > TMapasSemanticos.MaxArchivos then
    begin
      Result.Truncado := True;
      LCandidatos.Sort(TComparer<TPair<Integer, Integer>>.Construct(
        function(const X, Y: TPair<Integer, Integer>): Integer
        begin
          Result := CompareValue(Y.Value, X.Value);
          if Result = 0 then
            Result := CompareValue(X.Key, Y.Key);
        end));
      LCandidatos.DeleteRange(TMapasSemanticos.MaxArchivos, LCandidatos.Count - TMapasSemanticos.MaxArchivos);
    end;
    SetLength(LIds, LCandidatos.Count);
    for I := 0 to Integer(LCandidatos.Count) - 1 do
      LIds[I] := LCandidatos[I].Key;
    TArray.Sort<Integer>(LIds);

    // 2. Rutas, en el orden de la ruta para que el mapa salga igual cada vez.
    LDesde := 0;
    while LDesde < Integer(Length(LIds)) do
    begin
      Renovar(LConsulta).Open('SELECT id, ruta FROM archivos WHERE id IN (' +
        ListaIds(LIds, LDesde, Min(LDesde + Tanda, Integer(Length(LIds))) - 1) + ')');
      while not LConsulta.Eof do
      begin
        Result.Archivos := Result.Archivos + [Default(TArchivoMapa)];
        Result.Archivos[High(Result.Archivos)].Id := LConsulta.Fields[0].AsInteger;
        Result.Archivos[High(Result.Archivos)].Ruta := LConsulta.Fields[1].AsString;
        LConsulta.Next;
      end;
      LConsulta.Close;
      Inc(LDesde, Tanda);
    end;
    TArray.Sort<TArchivoMapa>(Result.Archivos, TComparer<TArchivoMapa>.Construct(
      function(const X, Y: TArchivoMapa): Integer
      begin
        Result := CompareText(X.Ruta, Y.Ruta);
      end));
    for I := 0 to Integer(High(Result.Archivos)) do
    begin
      LPosicion.Add(Result.Archivos[I].Id, I);
      // Nombre de la unidad o módulo, para reconocer los uses: MiGuguel.Web.Rutas.pas -> miguguel.web.rutas.
      LBase := LowerCase(ChangeFileExt(ExtractFileName(Result.Archivos[I].Ruta), ''));
      if not LPorNombre.ContainsKey(LBase) then
        LPorNombre.Add(LBase, I);
    end;

    // 3. Identificadores de cada archivo (también en el modo semántico: dan nombre a los temas). Solo cuentan los
    // que el trabajo declara (clases, rutinas, constantes...): las variables locales, los parámetros y la RTL son
    // ruido para saber qué hace un archivo. referencias los guarda en minúsculas; la forma escrita sale de simbolos.
    Renovar(LConsulta).Open('SELECT s.nombre_minusculas, MIN(s.nombre) FROM simbolos s JOIN archivos a ON ' +
      'a.id = s.archivo_id WHERE a.trabajo_id = ? AND s.tipo <> ''unit'' AND LENGTH(s.nombre) >= 3 ' +
      'GROUP BY s.nombre_minusculas', [ATrabajo]);
    while not LConsulta.Eof do
    begin
      LTerminoDe.Add(LConsulta.Fields[0].AsString, Integer(LNombres.Count));
      LNombres.Add(LConsulta.Fields[1].AsString);
      LConsulta.Next;
    end;
    LConsulta.Close;
    SetLength(LCuentas, Length(Result.Archivos));
    for I := 0 to Integer(High(LCuentas)) do
      LCuentas[I] := TList<TPesoTermino>.Create;
    LDesde := 0;
    while LDesde < Integer(Length(LIds)) do
    begin
      Renovar(LConsulta).Open('SELECT archivo_id, nombre, COUNT(*) FROM referencias WHERE archivo_id IN (' +
        ListaIds(LIds, LDesde, Min(LDesde + Tanda, Integer(Length(LIds))) - 1) + ') GROUP BY archivo_id, nombre');
      while not LConsulta.Eof do
      begin
        if LTerminoDe.TryGetValue(LowerCase(LConsulta.Fields[1].AsString), LTermino) then
        begin
          LArchivo := LPosicion[LConsulta.Fields[0].AsInteger];
          LPeso.Termino := LTermino;
          LPeso.Peso := LConsulta.Fields[2].AsInteger;
          LCuentas[LArchivo].Add(LPeso);
        end;
        LConsulta.Next;
      end;
      LConsulta.Close;
      Inc(LDesde, Tanda);
    end;
    SetLength(Result.Cuentas, Length(LCuentas));
    for I := 0 to Integer(High(LCuentas)) do
      Result.Cuentas[I] := LCuentas[I].ToArray;
    Result.Nombres := LNombres.ToArray;

    // 4. Uses entre archivos del mapa.
    SetLength(LUsa, Length(Result.Archivos));
    for I := 0 to Integer(High(LUsa)) do
      LUsa[I] := TList<Integer>.Create;
    LDesde := 0;
    while LDesde < Integer(Length(LIds)) do
    begin
      Renovar(LConsulta).Open('SELECT DISTINCT archivo_id, unidad FROM dependencias WHERE archivo_id IN (' +
        ListaIds(LIds, LDesde, Min(LDesde + Tanda, Integer(Length(LIds))) - 1) + ')');
      while not LConsulta.Eof do
      begin
        LArchivo := LPosicion[LConsulta.Fields[0].AsInteger];
        if LPorNombre.TryGetValue(LowerCase(LConsulta.Fields[1].AsString), J) and (J <> LArchivo) and
          not LUsa[LArchivo].Contains(J) then
          LUsa[LArchivo].Add(J);
        LConsulta.Next;
      end;
      LConsulta.Close;
      Inc(LDesde, Tanda);
    end;
    SetLength(Result.Usa, Length(LUsa));
    for I := 0 to Integer(High(LUsa)) do
      Result.Usa[I] := LUsa[I].ToArray;

    // 5. Vectores: la media de los de sus fragmentos.
    if AModo = mmSemantico then
    begin
      SetLength(LSumas, Length(Result.Archivos));
      SetLength(LCuantos, Length(Result.Archivos));
      LDesde := 0;
      while LDesde < Integer(Length(LIds)) do
      begin
        Renovar(LConsulta).Open('SELECT f.archivo_id, e.vector FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id ' +
          'WHERE e.modelo = ? AND f.archivo_id IN (' + ListaIds(LIds, LDesde, Min(LDesde + Tanda, Integer(Length(LIds))) - 1) +
          ')', [AModelo]);
        while not LConsulta.Eof do
        begin
          LArchivo := LPosicion[LConsulta.Fields[0].AsInteger];
          LVector := TDuplicados.Normalizar(VectorDeBytes(LConsulta.Fields[1].AsBytes));
          if Length(LVector) > 0 then
          begin
            if Length(LSumas[LArchivo]) = 0 then
              SetLength(LSumas[LArchivo], Length(LVector));
            if Length(LSumas[LArchivo]) = Length(LVector) then
            begin
              LSuma := LSumas[LArchivo];
              for K := 0 to Integer(High(LVector)) do
                LSuma[K] := LSuma[K] + LVector[K];
              Inc(LCuantos[LArchivo]);
            end;
          end;
          LConsulta.Next;
        end;
        LConsulta.Close;
        Inc(LDesde, Tanda);
      end;
      SetLength(Result.Vectores, Length(LSumas));
      for I := 0 to Integer(High(LSumas)) do
      begin
        SetLength(LVector, Length(LSumas[I]));
        for K := 0 to Integer(High(LVector)) do
          LVector[K] := LSumas[I][K];
        Result.Vectores[I] := TDuplicados.Normalizar(LVector);
      end;
    end;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    for I := 0 to Integer(High(LCuentas)) do
      LCuentas[I].Free;
    for I := 0 to Integer(High(LUsa)) do
      LUsa[I].Free;
    LNombres.Free;
    LTerminoDe.Free;
    LPorNombre.Free;
    LPosicion.Free;
    LCandidatos.Free;
  end;
end;

/// <summary>Firma de los archivos indexados del trabajo: si cambia, el mapa guardado ya no vale.</summary>
function Firma(ATrabajo: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT COUNT(*), COALESCE(MAX(id), 0), COALESCE(MAX(fecha_indexado), '''') FROM archivos ' +
      'WHERE trabajo_id = ?', [ATrabajo]);
    Result := LConsulta.Fields[0].AsString + '|' + LConsulta.Fields[1].AsString + '|' + LConsulta.Fields[2].AsString;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

function Calcular(ATrabajo: Integer; AModo: TModoMapa; const AModelo: string): TMapaSemantico;
var
  LDatos: TDatosMapa;
  LPesos: TArray<TArray<TPesoTermino>>;
  LSimilitud: TArray<TArray<Single>>;
  LConectados: TList<TVecinoMapa>;
  LPares: TList<TParMapa>;
  LVecino: TVecinoMapa;
  LPar: TParMapa;
  LReloj: TStopwatch;
  LConUses: Boolean;
  N, I, J: Integer;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('mapa-semantico', ATrabajo);
  LReloj := TStopwatch.StartNew;
  Result := Default(TMapaSemantico);
  Result.Modo := AModo;
  Result.Modelo := AModelo;
  LDatos := LeerDatos(ATrabajo, AModo, AModelo);
  Result.Raiz := LDatos.Raiz;
  Result.Archivos := LDatos.Archivos;
  Result.Usa := LDatos.Usa;
  Result.Truncado := LDatos.Truncado;
  Result.Candidatos := LDatos.Candidatos;
  N := Integer(Length(LDatos.Archivos));
  LPesos := TMapasSemanticos.Ponderar(LDatos.Cuentas, Integer(Length(LDatos.Nombres)));
  if AModo = mmSemantico then
    LSimilitud := TMapasSemanticos.SimilitudDensa(LDatos.Vectores)
  else
    LSimilitud := TMapasSemanticos.SimilitudDispersa(LPesos);
  Result.Vecinos := TMapasSemanticos.CalcularVecinos(LSimilitud, TMapasSemanticos.MaxVecinos);
  Result.Temas := TMapasSemanticos.Agrupar(LSimilitud);
  TMapasSemanticos.Etiquetar(Result.Temas, LPesos, LDatos.Nombres);

  LConUses := Result.TieneUses;
  SetLength(Result.Conectados, N);
  LConectados := TList<TVecinoMapa>.Create;
  LPares := TList<TParMapa>.Create;
  try
    for I := 0 to N - 1 do
    begin
      LConectados.Clear;
      for J := 0 to N - 1 do
        if (J <> I) and (Result.UsaA(I, J) or Result.UsaA(J, I)) then
        begin
          LVecino.Indice := J;
          LVecino.Similitud := LSimilitud[I][J];
          LConectados.Add(LVecino);
        end;
      LConectados.Sort(TComparer<TVecinoMapa>.Construct(
        function(const X, Y: TVecinoMapa): Integer
        begin
          Result := CompareValue(X.Similitud, Y.Similitud);
        end));
      Result.Conectados[I] := LConectados.ToArray;
      // Los pares más parecidos de todo el trabajo están entre los vecinos de cada archivo.
      for LVecino in Result.Vecinos[I] do
        if (LVecino.Indice > I) and not (LConUses and (Result.UsaA(I, LVecino.Indice) or Result.UsaA(LVecino.Indice, I))) then
        begin
          LPar.A := I;
          LPar.B := LVecino.Indice;
          LPar.Similitud := LVecino.Similitud;
          LPares.Add(LPar);
        end;
    end;
    LPares.Sort(TComparer<TParMapa>.Construct(
      function(const X, Y: TParMapa): Integer
      begin
        Result := CompareValue(Y.Similitud, X.Similitud);
      end));
    if LPares.Count > TMapasSemanticos.MaxPares then
      LPares.DeleteRange(TMapasSemanticos.MaxPares, LPares.Count - TMapasSemanticos.MaxPares);
    Result.Pares := LPares.ToArray;
  finally
    LPares.Free;
    LConectados.Free;
  end;
  Result.Milisegundos := LReloj.ElapsedMilliseconds;
end;

{ Caché }

type
  TEntradaMapa = record
    Firma: string;
    Mapa: TMapaSemantico;
  end;

var
  GCache: TDictionary<string, TEntradaMapa>;
  GCerrojo: TObject;

class function TMapasSemanticos.Obtener(ATrabajo: Integer; AModo: TModoMapa; const AModelo: string): TMapaSemantico;
var
  LClave, LFirma: string;
  LEntrada: TEntradaMapa;
  LEncontrada: Boolean;
begin
  LClave := IntToStr(ATrabajo) + '|' + IntToStr(Ord(AModo)) + '|' + IfThen(AModo = mmSemantico, AModelo, '');
  LFirma := Firma(ATrabajo);
  TMonitor.Enter(GCerrojo);
  try
    LEncontrada := GCache.TryGetValue(LClave, LEntrada) and (LEntrada.Firma = LFirma);
  finally
    TMonitor.Exit(GCerrojo);
  end;
  if LEncontrada then
    Exit(LEntrada.Mapa);
  // El cálculo va fuera del cerrojo: dos peticiones a la vez pueden calcularlo dos veces, pero no se esperan.
  LEntrada.Firma := LFirma;
  LEntrada.Mapa := Calcular(ATrabajo, AModo, AModelo);
  TMonitor.Enter(GCerrojo);
  try
    GCache.AddOrSetValue(LClave, LEntrada);
  finally
    TMonitor.Exit(GCerrojo);
  end;
  Result := LEntrada.Mapa;
end;

class function TMapasSemanticos.HayEmbeddings(ATrabajo: Integer; const AModelo: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  Result := False;
  if AModelo = '' then
    Exit;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT 1 FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id ' +
      'JOIN archivos a ON a.id = f.archivo_id WHERE a.trabajo_id = ? AND e.modelo = ? LIMIT 1', [ATrabajo, AModelo]);
    Result := not LConsulta.Eof;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

class procedure TMapasSemanticos.Olvidar;
begin
  TMonitor.Enter(GCerrojo);
  try
    GCache.Clear;
  finally
    TMonitor.Exit(GCerrojo);
  end;
end;

initialization
  GCerrojo := TObject.Create;
  GCache := TDictionary<string, TEntradaMapa>.Create;

finalization
  GCache.Free;
  GCerrojo.Free;

end.
