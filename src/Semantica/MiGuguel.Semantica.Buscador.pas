// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Buscador;

interface

uses
  System.SysUtils,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>
  /// Búsqueda por similitud sobre la tabla embeddings: el vector de la consulta se compara con todos los
  /// trozos del ámbito del mismo modelo (coseno). Cada fragmento cuenta con su trozo más parecido.
  /// Se carga en memoria: pensado para uso personal, no para índices enormes.
  /// </summary>
  TBuscadorSemantico = class(TInterfacedObject, IBuscadorSemantico)
  strict private
    FProveedor: IProveedorEmbeddings;
  public
    constructor Create(AProveedor: IProveedorEmbeddings);
    function Buscar(const AConsulta: string; const AAmbito: TAmbitoBusqueda; AInicio, ACuenta: Integer;
      out ATotal: Integer): TArray<TResultadoSemantico>;
  end;

/// <summary>Coseno entre dos vectores de la misma dimensión. Cero si alguno es nulo.</summary>
function Coseno(const A, B: TArray<Single>): Single;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  Data.DB,
  FireDAC.Comp.Client,
  System.SyncObjs,
  MiGuguel.Datos.Conexion,
  MiGuguel.Semantica.Trozos,
  MiGuguel.Semantica.Vectores;

type
  /// <summary>Un trozo puntuado: de qué fragmento es, qué trozo es y su similitud.</summary>
  TCandidato = record
    Resultado: TResultadoSemantico;
    Indice: Integer;
  end;

const
  /// <summary>Consultas distintas guardadas. Al llegar al límite se vacía la caché entera: basta para uso personal.</summary>
  LimiteCacheConsultas = 64;

var
  /// <summary>Vectores de las consultas ya calculadas, por modelo y texto. Compartida por todas las búsquedas.</summary>
  GCacheConsultas: TDictionary<string, TArray<Single>>;
  GCerrojoCache: TCriticalSection;

/// <summary>
/// Vector de la consulta: de la caché si ya se calculó, o pidiéndolo al proveedor. Una consulta repetida
/// no vuelve a llamar a Ollama. Si el proveedor falla, la excepción sale y no se guarda nada.
/// </summary>
function ObtenerVectorConsulta(AProveedor: IProveedorEmbeddings; const ATexto: string): TArray<Single>;
var
  LClave: string;
  LVectores: TArray<TArray<Single>>;
begin
  LClave := AProveedor.NombreModelo + #1 + ATexto;

  GCerrojoCache.Enter;
  try
    if GCacheConsultas.TryGetValue(LClave, Result) then
      Exit;
  finally
    GCerrojoCache.Leave;
  end;

  // La llamada al proveedor se hace sin el cerrojo de la caché.
  LVectores := AProveedor.GenerarEmbeddings([ATexto]);
  if Length(LVectores) = 0 then
    Exit(nil);
  Result := LVectores[0];

  GCerrojoCache.Enter;
  try
    if GCacheConsultas.Count >= LimiteCacheConsultas then
      GCacheConsultas.Clear;
    GCacheConsultas.AddOrSetValue(LClave, Result);
  finally
    GCerrojoCache.Leave;
  end;
end;

function Coseno(const A, B: TArray<Single>): Single;
var
  I: Integer;
  LProducto, LNormaA, LNormaB: Double;
begin
  LProducto := 0;
  LNormaA := 0;
  LNormaB := 0;
  for I := 0 to Integer(Length(A)) - 1 do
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

/// <summary>Nombre de una rutina con su clase: 'TCliente.Guardar', o solo 'Guardar' si no tiene clase.</summary>
function NombreCompleto(const APadre, ANombre: string): string;
begin
  if ANombre = '' then
    Result := ''
  else if APadre <> '' then
    Result := APadre + '.' + ANombre
  else
    Result := ANombre;
end;

/// <summary>Convierte el BLOB guardado (Single en orden) en un vector.</summary>
function VectorDeBytes(const ABytes: TBytes): TArray<Single>;
begin
  SetLength(Result, Length(ABytes) div SizeOf(Single));
  if Length(Result) > 0 then
    Move(ABytes[0], Result[0], Length(Result) * SizeOf(Single));
end;

/// <summary>Texto del trozo AIndice de un fragmento. Se lee con el lock tomado por el llamador.</summary>
function TextoDelTrozo(AConexion: TFDConnection; AFragmentoId, AIndice: Integer): string;
var
  LConsulta: TFDQuery;
  LTrozos: TArray<string>;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT texto FROM fragmentos WHERE id = ?', [AFragmentoId]);
    if not LConsulta.Eof then
    begin
      LTrozos := TrozosDeTexto(LConsulta.Fields[0].AsString);
      if (AIndice >= 0) and (AIndice < Integer(Length(LTrozos))) then
        Result := LTrozos[AIndice];
    end;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>
/// Búsqueda con la tabla vec0: los vecinos más cercanos por el índice de sqlite-vec, y después los filtros
/// de ámbito y la agrupación por fragmento. Solo se usa si caben todos los vectores en
/// una consulta (TVectoresVec.Vigente), así que no se pierde ninguno. AUsada: False si la tabla ha dejado de existir mientras
/// tanto, y hay que buscar por el otro camino.
/// </summary>
function BuscarConVec(const AModelo: string; const AVector: TArray<Single>; const AAmbito: TAmbitoBusqueda;
  AInicio, ACuenta: Integer; out ATotal: Integer; out AUsada: Boolean): TArray<TResultadoSemantico>;
var
  LBytes: TBytes;
  LVecinos: TArray<TVecino>;
  LDistancias: TDictionary<Int64, Double>;
  LPorFragmento: TDictionary<Integer, TCandidato>;
  LConsulta: TFDQuery;
  LLista: TList<TCandidato>;
  LLista2: TList<TResultadoSemantico>;
  LCandidato, LExistente: TCandidato;
  LResultado: TResultadoSemantico;
  LRowids, LDentro, LRutaMin: string;
  LDistancia: Double;
  LFragmentoId, LRowid, I: Integer;
begin
  Result := nil;
  ATotal := 0;
  SetLength(LBytes, Length(AVector) * SizeOf(Single));
  if Length(LBytes) > 0 then
    Move(AVector[0], LBytes[0], Length(LBytes));

  LDistancias := TDictionary<Int64, Double>.Create;
  LPorFragmento := TDictionary<Integer, TCandidato>.Create;
  LLista := TList<TCandidato>.Create;
  LLista2 := TList<TResultadoSemantico>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      AUsada := TVectoresVec.Existe(TFabricaConexiones.Conexion, AModelo, Integer(Length(AVector)));
      if AUsada then
        LVecinos := TVectoresVec.Vecinos(TFabricaConexiones.Conexion, AModelo, Integer(Length(AVector)), LBytes,
          TVectoresVec.MaxVecinos);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    if Length(LVecinos) = 0 then
      Exit;

    LRowids := '';
    for I := 0 to Integer(Length(LVecinos)) - 1 do
    begin
      LDistancias.AddOrSetValue(LVecinos[I].Rowid, LVecinos[I].Distancia);
      if LRowids <> '' then
        LRowids := LRowids + ',';
      LRowids := LRowids + IntToStr(LVecinos[I].Rowid);
    end;

    LDentro := TRutas.Minusculas(AAmbito.Dentro);
    if LDentro.EndsWith('\') then
      LDentro := LDentro.Substring(0, Length(LDentro) - 1);

    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        // Los rowid son enteros de vec0: se pueden poner en el SQL sin riesgo.
        LConsulta.Open('SELECT e.rowid, e.indice, f.id, f.archivo_id, f.linea_inicio, f.linea_fin, a.ruta, ' +
          'a.ruta_minusculas, t.nombre, s.padre, s.nombre FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id ' +
          'JOIN archivos a ON a.id = f.archivo_id JOIN trabajos t ON t.id = a.trabajo_id ' +
          'LEFT JOIN simbolos s ON s.id = f.simbolo_id ' +
          'WHERE t.visible = 1 AND e.modelo = ? AND e.rowid IN (' + LRowids + ')', [AModelo]);
        while not LConsulta.Eof do
        begin
          LRowid := LConsulta.Fields[0].AsInteger;
          LRutaMin := LConsulta.Fields[7].AsString;
          // Filtros de ámbito en Pascal: sobre los candidatos, no sobre todo el índice.
          if ((AAmbito.Raiz = '') or SameText(LConsulta.Fields[8].AsString, AAmbito.Raiz)) and
            ((AAmbito.Dentro = '') or (LRutaMin = LDentro) or LRutaMin.StartsWith(LDentro + '\')) then
          begin
            LDistancia := LDistancias[LRowid];
            LFragmentoId := LConsulta.Fields[2].AsInteger;
            LCandidato := Default(TCandidato);
            LCandidato.Indice := LConsulta.Fields[1].AsInteger;
            LCandidato.Resultado.FragmentoId := LFragmentoId;
            LCandidato.Resultado.ArchivoId := LConsulta.Fields[3].AsInteger;
            LCandidato.Resultado.LineaInicio := LConsulta.Fields[4].AsInteger;
            LCandidato.Resultado.LineaFin := LConsulta.Fields[5].AsInteger;
            LCandidato.Resultado.Ruta := LConsulta.Fields[6].AsString;
            // vec0 con distance_metric=cosine devuelve 1 - similitud.
            LCandidato.Resultado.Similitud := 1 - LDistancia;
            LCandidato.Resultado.Simbolo := NombreCompleto(LConsulta.Fields[9].AsString, LConsulta.Fields[10].AsString);
            if (not LPorFragmento.TryGetValue(LFragmentoId, LExistente)) or
              (LCandidato.Resultado.Similitud > LExistente.Resultado.Similitud) then
              LPorFragmento.AddOrSetValue(LFragmentoId, LCandidato);
          end;
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LCandidato in LPorFragmento.Values do
      LLista.Add(LCandidato);
    LLista.Sort(TComparer<TCandidato>.Construct(
      function(const A, B: TCandidato): Integer
      begin
        Result := CompareValue(B.Resultado.Similitud, A.Resultado.Similitud);
        if Result = 0 then
          Result := CompareValue(A.Resultado.FragmentoId, B.Resultado.FragmentoId);
      end));

    ATotal := Integer(LLista.Count);
    if AInicio >= ATotal then
      Exit;

    TFabricaConexiones.Bloquear;
    try
      for I := AInicio to Min(AInicio + ACuenta, ATotal) - 1 do
      begin
        LResultado := LLista[I].Resultado;
        LResultado.Texto := TextoDelTrozo(TFabricaConexiones.Conexion, LResultado.FragmentoId, LLista[I].Indice);
        LLista2.Add(LResultado);
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista2.ToArray;
  finally
    LLista2.Free;
    LLista.Free;
    LPorFragmento.Free;
    LDistancias.Free;
  end;
end;

{ TBuscadorSemantico }

constructor TBuscadorSemantico.Create(AProveedor: IProveedorEmbeddings);
begin
  inherited Create;
  FProveedor := AProveedor;
end;

function TBuscadorSemantico.Buscar(const AConsulta: string; const AAmbito: TAmbitoBusqueda;
  AInicio, ACuenta: Integer; out ATotal: Integer): TArray<TResultadoSemantico>;
var
  LVectorConsulta: TArray<Single>;
  LUsarVec: Boolean;
  LConsulta: TFDQuery;
  LDentro, LSql: string;
  LValores: TArray<Variant>;
  LPorFragmento: TDictionary<Integer, TCandidato>;
  LCandidato, LExistente: TCandidato;
  LVector: TArray<Single>;
  LLista: TList<TCandidato>;
  LLista2: TList<TResultadoSemantico>;
  LResultado: TResultadoSemantico;
  LFragmentoId, I: Integer;
  LSimilitud: Single;
begin
  Result := nil;
  ATotal := 0;
  if (Trim(AConsulta) = '') or (ACuenta <= 0) or (AInicio < 0) then
    Exit;

  // Primero el vector de la consulta: es una llamada de red (o una lectura de la caché), así que va sin el lock.
  LVectorConsulta := ObtenerVectorConsulta(FProveedor, AConsulta);
  if Length(LVectorConsulta) = 0 then
    Exit;

  // Con sqlite-vec, la búsqueda usa el índice vec0, después de dejarlo igual que embeddings.
  // vec0 solo devuelve 4096 vecinos: si hay más vectores, se usa el camino de Pascal, que no se corta.
  if TVectoresVec.Sincronizar(TFabricaConexiones.Conexion, FProveedor.NombreModelo, Integer(Length(LVectorConsulta))) then
  begin
    Result := BuscarConVec(FProveedor.NombreModelo, LVectorConsulta, AAmbito, AInicio, ACuenta, ATotal, LUsarVec);
    if LUsarVec then
      Exit;
  end;

  LSql := 'SELECT e.vector, e.indice, f.id, f.archivo_id, f.linea_inicio, f.linea_fin, a.ruta, s.padre, s.nombre ' +
    'FROM embeddings e JOIN fragmentos f ON f.id = e.fragmento_id ' +
    'JOIN archivos a ON a.id = f.archivo_id JOIN trabajos t ON t.id = a.trabajo_id ' +
    'LEFT JOIN simbolos s ON s.id = f.simbolo_id ' +
    'WHERE t.visible = 1 AND e.modelo = ? AND e.dimension = ?';
  LValores := [FProveedor.NombreModelo, Length(LVectorConsulta)];

  if AAmbito.Raiz <> '' then
  begin
    LSql := LSql + ' AND t.nombre = ? COLLATE NOCASE';
    LValores := LValores + [AAmbito.Raiz];
  end;

  if AAmbito.Dentro <> '' then
  begin
    // Carpeta y todo lo que hay debajo; como en la búsqueda normal, 'bb' no entra con 'b'.
    LDentro := TRutas.Minusculas(AAmbito.Dentro);
    if LDentro.EndsWith('\') then
      LDentro := LDentro.Substring(0, Length(LDentro) - 1);
    LSql := LSql + ' AND (a.ruta_minusculas = ? OR substr(a.ruta_minusculas, 1, ?) = ?)';
    LValores := LValores + [LDentro, Length(LDentro) + 1, LDentro + '\'];
  end;

  LPorFragmento := TDictionary<Integer, TCandidato>.Create;
  LLista := TList<TCandidato>.Create;
  LLista2 := TList<TResultadoSemantico>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        LConsulta.Open(LSql, LValores);
        while not LConsulta.Eof do
        begin
          LVector := VectorDeBytes(LConsulta.Fields[0].AsBytes);
          LSimilitud := Coseno(LVectorConsulta, LVector);
          LFragmentoId := LConsulta.Fields[2].AsInteger;

          LCandidato := Default(TCandidato);
          LCandidato.Indice := LConsulta.Fields[1].AsInteger;
          LCandidato.Resultado.FragmentoId := LFragmentoId;
          LCandidato.Resultado.ArchivoId := LConsulta.Fields[3].AsInteger;
          LCandidato.Resultado.LineaInicio := LConsulta.Fields[4].AsInteger;
          LCandidato.Resultado.LineaFin := LConsulta.Fields[5].AsInteger;
          LCandidato.Resultado.Ruta := LConsulta.Fields[6].AsString;
          LCandidato.Resultado.Similitud := LSimilitud;
          LCandidato.Resultado.Simbolo := NombreCompleto(LConsulta.Fields[7].AsString, LConsulta.Fields[8].AsString);

          // Un fragmento cuenta con su trozo más parecido.
          if (not LPorFragmento.TryGetValue(LFragmentoId, LExistente)) or
            (LSimilitud > LExistente.Resultado.Similitud) then
            LPorFragmento.AddOrSetValue(LFragmentoId, LCandidato);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    for LCandidato in LPorFragmento.Values do
      LLista.Add(LCandidato);
    LLista.Sort(TComparer<TCandidato>.Construct(
      function(const A, B: TCandidato): Integer
      begin
        // Más parecido primero; a igual similitud, orden estable por id de fragmento.
        Result := CompareValue(B.Resultado.Similitud, A.Resultado.Similitud);
        if Result = 0 then
          Result := CompareValue(A.Resultado.FragmentoId, B.Resultado.FragmentoId);
      end));

    ATotal := Integer(LLista.Count);
    if AInicio >= ATotal then
      Exit;

    // Solo la página pedida: el texto del trozo se lee de la base únicamente para esos resultados.
    TFabricaConexiones.Bloquear;
    try
      for I := AInicio to Min(AInicio + ACuenta, ATotal) - 1 do
      begin
        LResultado := LLista[I].Resultado;
        LResultado.Texto := TextoDelTrozo(TFabricaConexiones.Conexion, LResultado.FragmentoId, LLista[I].Indice);
        LLista2.Add(LResultado);
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LLista2.ToArray;
  finally
    LLista2.Free;
    LLista.Free;
    LPorFragmento.Free;
  end;
end;

initialization
  GCerrojoCache := TCriticalSection.Create;
  GCacheConsultas := TDictionary<string, TArray<Single>>.Create;

finalization
  GCacheConsultas.Free;
  GCerrojoCache.Free;

end.
