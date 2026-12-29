// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Gemelas;

interface

type
  /// <summary>
  /// Qué tienen que cumplir dos archivos con el mismo nombre para contar como coincidentes. Sin ningún criterio
  /// basta el nombre. Los porcentajes van de 1 a 100.
  /// </summary>
  TCriteriosGemelas = record
    /// <summary>La misma fecha de modificación.</summary>
    Fecha: Boolean;
    /// <summary>El mismo tamaño en bytes.</summary>
    Tamano: Boolean;
    /// <summary>El mismo contenido (mismo hash SHA-256).</summary>
    Contenido: Boolean;
    /// <summary>Contenido parecido: similitud de líneas igual o superior a UmbralParecido.</summary>
    Parecido: Boolean;
    UmbralParecido: Integer;
    /// <summary>Porcentaje mínimo de coincidencia para mostrar una pareja de carpetas.</summary>
    MinimoPorcentaje: Integer;
  end;

  /// <summary>Una carpeta propuesta para eliminar, con el motivo por el que no se puede (vacío si sí).</summary>
  TCarpetaEliminable = record
    Id: Integer;
    Ruta: string;
    Motivo: string;
  end;

  /// <summary>Un archivo con el mismo nombre en las dos carpetas de una pareja.</summary>
  TArchivoComun = record
    IdA, IdB: Integer;
    Nombre: string;
    /// <summary>True si los dos tienen el mismo hash (contenido idéntico).</summary>
    Identico: Boolean;
  end;

  /// <summary>Dos carpetas con archivos del mismo nombre, y cuánto se parecen.</summary>
  TPareja = record
    CarpetaA, CarpetaB: Integer;
    RutaA, RutaB: string;
    TrabajoA, TrabajoB: string;
    /// <summary>Archivos directos de cada carpeta.</summary>
    ArchivosA, ArchivosB: Integer;
    /// <summary>Nombres que aparecen en las dos carpetas.</summary>
    ArchivosComunes: Integer;
    /// <summary>Nombres en común que cumplen los criterios elegidos.</summary>
    Coincidentes: Integer;
    /// <summary>Coincidentes sobre la unión de los archivos de las dos carpetas (Jaccard): los que no tienen pareja bajan el porcentaje en los dos lados.</summary>
    Porcentaje: Integer;
    /// <summary>True si una de las carpetas tiene muy pocos archivos: el parecido no es concluyente.</summary>
    PocaEvidencia: Boolean;
    /// <summary>Entre los nombres en común: cuántos tienen la misma fecha, el mismo tamaño y el mismo contenido.</summary>
    MismaFecha, MismoTamano, MismoContenido: Integer;
    /// <summary>Similitud media de contenido entre los nombres en común, en porcentaje.</summary>
    SimilitudMedia: Integer;
  end;

  /// <summary>
  /// Búsqueda de carpetas gemelas: parejas de carpetas (de cualquier trabajo visible) con archivos del mismo nombre.
  /// Solo se comparan las carpetas que comparten al menos un nombre, y se toman las MaxCandidatos con más nombres en común.
  /// </summary>
  TGemelas = class sealed
  public
    /// <summary>Similitud de Jaccard entre dos listas ordenadas y sin repetidos, en porcentaje.</summary>
    class function Jaccard(const A, B: TArray<Integer>): Integer; static;
    /// <summary>Parejas que cumplen el mínimo, de mayor a menor porcentaje. ATotal cuenta todas; AMaximo acota la lista.</summary>
    class function Buscar(const ACriterios: TCriteriosGemelas; AMaximo: Integer; out ATotal: Integer;
      out ATruncado: Boolean): TArray<TPareja>; static;
    /// <summary>Archivos con el mismo nombre en las dos carpetas, solo de trabajos visibles.</summary>
    class function ArchivosEnComun(ACarpetaA, ACarpetaB: Integer): TArray<TArchivoComun>; static;
    /// <summary>Ruta del archivo si su trabajo es visible; cadena vacía si no existe o está oculto.</summary>
    class function RutaVisible(AArchivo: Integer): string; static;
    /// <summary>
    /// Decide para cada carpeta si puede enviarse a la Papelera. Solo se permiten carpetas de trabajos visibles,
    /// que existan, que estén dentro de la raíz indexada y que no sean la raíz misma. Motivo vacío = se puede.
    /// </summary>
    class function CarpetasEliminables(const AIds: TArray<Integer>): TArray<TCarpetaEliminable>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.Math,
  System.StrUtils,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos;

const
  MaxCandidatos = 2000;
  /// <summary>rowid de lineas_fts = archivo_id * 4194304 + num_linea (ver el esquema).</summary>
  MultiplicadorArchivo = 4194304;
  /// <summary>Con menos archivos que esto en una carpeta, el parecido se marca como no concluyente.</summary>
  UmbralArchivosEvidencia = 3;
  /// <summary>Líneas más cortas que esto (tras quitar espacios) no cuentan para la similitud.</summary>
  LongitudMinimaLinea = 3;

type
  TParCarpetas = record
    A, B: Integer;
    Comunes: Integer;
  end;

  TArchivoGemelo = record
    Id: Integer;
    /// <summary>Nombre en minúsculas: Windows no distingue mayúsculas.</summary>
    Nombre: string;
    Tamano: Int64;
    Fecha: string;
    Hash: string;
  end;

  TCarpetaGemela = record
    Ruta: string;
    Trabajo: string;
    Archivos: Integer;
  end;

  /// <summary>Datos leídos de la base para una búsqueda: se piden una vez y se reutilizan entre parejas.</summary>
  TCache = class sealed
  strict private
    FCarpetas: TDictionary<Integer, TCarpetaGemela>;
    FArchivos: TDictionary<Integer, TArray<TArchivoGemelo>>;
    FLineas: TDictionary<Integer, TArray<Integer>>;
  public
    constructor Create;
    destructor Destroy; override;
    function Carpeta(ACarpeta: Integer): TCarpetaGemela;
    function Archivos(ACarpeta: Integer): TArray<TArchivoGemelo>;
    /// <summary>Hash de cada línea no vacía del archivo, ordenados y sin repetir.</summary>
    function Lineas(AArchivo: Integer): TArray<Integer>;
  end;

constructor TCache.Create;
begin
  inherited Create;
  FCarpetas := TDictionary<Integer, TCarpetaGemela>.Create;
  FArchivos := TDictionary<Integer, TArray<TArchivoGemelo>>.Create;
  FLineas := TDictionary<Integer, TArray<Integer>>.Create;
end;

destructor TCache.Destroy;
begin
  FLineas.Free;
  FArchivos.Free;
  FCarpetas.Free;
  inherited;
end;

function TCache.Carpeta(ACarpeta: Integer): TCarpetaGemela;
var
  LConsulta: TFDQuery;
begin
  if FCarpetas.TryGetValue(ACarpeta, Result) then
    Exit;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT c.ruta, t.nombre, (SELECT COUNT(*) FROM archivos x WHERE x.carpeta_id = c.id) ' +
      'FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id WHERE c.id = ?', [ACarpeta]);
    Result := Default(TCarpetaGemela);
    if not LConsulta.Eof then
    begin
      Result.Ruta := LConsulta.Fields[0].AsString;
      Result.Trabajo := LConsulta.Fields[1].AsString;
      Result.Archivos := LConsulta.Fields[2].AsInteger;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
  FCarpetas.Add(ACarpeta, Result);
end;

function TCache.Archivos(ACarpeta: Integer): TArray<TArchivoGemelo>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoGemelo>;
  LArchivo: TArchivoGemelo;
begin
  if FArchivos.TryGetValue(ACarpeta, Result) then
    Exit;
  LLista := TList<TArchivoGemelo>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT id, nombre, tamano, fecha_modificacion, COALESCE(hash, '''') FROM archivos ' +
      'WHERE carpeta_id = ? ORDER BY id', [ACarpeta]);
    while not LConsulta.Eof do
    begin
      LArchivo.Id := LConsulta.Fields[0].AsInteger;
      LArchivo.Nombre := LowerCase(LConsulta.Fields[1].AsString);
      LArchivo.Tamano := LConsulta.Fields[2].AsLargeInt;
      LArchivo.Fecha := LConsulta.Fields[3].AsString;
      LArchivo.Hash := LConsulta.Fields[4].AsString;
      LLista.Add(LArchivo);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
  FArchivos.Add(ACarpeta, Result);
end;

function TCache.Lineas(AArchivo: Integer): TArray<Integer>;
var
  LConsulta: TFDQuery;
  LLista: TList<Integer>;
  LTexto: string;
  I, LNumero: Integer;
begin
  if FLineas.TryGetValue(AArchivo, Result) then
    Exit;
  LLista := TList<Integer>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT texto FROM lineas_fts WHERE rowid >= ? AND rowid < ?',
      [Int64(AArchivo) * MultiplicadorArchivo, Int64(AArchivo + 1) * MultiplicadorArchivo]);
    while not LConsulta.Eof do
    begin
      LTexto := LowerCase(Trim(LConsulta.Fields[0].AsString));
      if Length(LTexto) >= LongitudMinimaLinea then
        LLista.Add(THashBobJenkins.GetHashValue(LTexto));
      LConsulta.Next;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;

  Result := LLista.ToArray;
  LLista.Free;
  TArray.Sort<Integer>(Result);
  LNumero := 0;
  for I := 0 to Integer(High(Result)) do
    if (LNumero = 0) or (Result[I] <> Result[LNumero - 1]) then
    begin
      Result[LNumero] := Result[I];
      Inc(LNumero);
    end;
  SetLength(Result, LNumero);
  FLineas.Add(AArchivo, Result);
end;

/// <summary>Carpetas que comparten al menos un nombre de archivo, con cuántos nombres comparten.</summary>
function Candidatas: TArray<TParCarpetas>;
var
  LConsulta: TFDQuery;
  LLista: TList<TParCarpetas>;
  LPar: TParCarpetas;
begin
  LLista := TList<TParCarpetas>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // b.carpeta_id > a.carpeta_id: cada pareja aparece una sola vez.
    LConsulta.Open('SELECT a.carpeta_id, b.carpeta_id, COUNT(*) FROM archivos a ' +
      'JOIN archivos b ON b.nombre = a.nombre COLLATE NOCASE AND b.carpeta_id > a.carpeta_id ' +
      'WHERE ' + CondicionTrabajoVisible('a.trabajo_id') + ' AND ' + CondicionTrabajoVisible('b.trabajo_id') +
      ' GROUP BY a.carpeta_id, b.carpeta_id ORDER BY COUNT(*) DESC LIMIT ' + IntToStr(MaxCandidatos));
    while not LConsulta.Eof do
    begin
      LPar.A := LConsulta.Fields[0].AsInteger;
      LPar.B := LConsulta.Fields[1].AsInteger;
      LPar.Comunes := LConsulta.Fields[2].AsInteger;
      LLista.Add(LPar);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

/// <summary>Compara dos carpetas. Devuelve False si no llega al porcentaje mínimo.</summary>
function Evaluar(const ACriterios: TCriteriosGemelas; ACache: TCache; AIdA, AIdB: Integer;
  out APareja: TPareja): Boolean;
var
  LArchivosA, LArchivosB: TArray<TArchivoGemelo>;
  LIndice: TDictionary<string, Integer>;
  LFileA, LFileB: TArchivoGemelo;
  LIndiceA: Integer;
  LMismaFecha, LMismoTamano, LMismoContenido, LCumple: Boolean;
  LSimilitud, LSumaSimilitud, J: Integer;
begin
  LArchivosA := ACache.Archivos(AIdA);
  LArchivosB := ACache.Archivos(AIdB);
  APareja := Default(TPareja);
  APareja.CarpetaA := AIdA;
  APareja.CarpetaB := AIdB;
  APareja.RutaA := ACache.Carpeta(AIdA).Ruta;
  APareja.TrabajoA := ACache.Carpeta(AIdA).Trabajo;
  APareja.ArchivosA := Integer(Length(LArchivosA));
  APareja.RutaB := ACache.Carpeta(AIdB).Ruta;
  APareja.TrabajoB := ACache.Carpeta(AIdB).Trabajo;
  APareja.ArchivosB := Integer(Length(LArchivosB));

  LIndice := TDictionary<string, Integer>.Create;
  try
    for J := 0 to Integer(High(LArchivosA)) do
      if not LIndice.ContainsKey(LArchivosA[J].Nombre) then
        LIndice.Add(LArchivosA[J].Nombre, J);

    LSumaSimilitud := 0;
    for J := 0 to Integer(High(LArchivosB)) do
    begin
      if not LIndice.TryGetValue(LArchivosB[J].Nombre, LIndiceA) then
        Continue;
      LFileA := LArchivosA[LIndiceA];
      LFileB := LArchivosB[J];
      Inc(APareja.ArchivosComunes);

      LMismaFecha := LFileA.Fecha = LFileB.Fecha;
      LMismoTamano := LFileA.Tamano = LFileB.Tamano;
      LMismoContenido := (LFileA.Hash <> '') and (LFileA.Hash = LFileB.Hash);
      if LMismaFecha then
        Inc(APareja.MismaFecha);
      if LMismoTamano then
        Inc(APareja.MismoTamano);
      if LMismoContenido then
        Inc(APareja.MismoContenido);

      if LMismoContenido then
        LSimilitud := 100
      else
        LSimilitud := TGemelas.Jaccard(ACache.Lineas(LFileA.Id), ACache.Lineas(LFileB.Id));
      Inc(LSumaSimilitud, LSimilitud);

      LCumple := (not ACriterios.Fecha or LMismaFecha) and (not ACriterios.Tamano or LMismoTamano) and
        (not ACriterios.Contenido or LMismoContenido) and
        (not ACriterios.Parecido or (LSimilitud >= ACriterios.UmbralParecido));
      if LCumple then
        Inc(APareja.Coincidentes);
    end;
  finally
    LIndice.Free;
  end;

  if APareja.ArchivosComunes = 0 then
    Exit(False);
  APareja.SimilitudMedia := LSumaSimilitud div APareja.ArchivosComunes;
  APareja.Porcentaje := APareja.Coincidentes * 100 div Max(1, APareja.ArchivosA + APareja.ArchivosB - APareja.Coincidentes);
  APareja.PocaEvidencia := Min(APareja.ArchivosA, APareja.ArchivosB) < UmbralArchivosEvidencia;
  Result := APareja.Porcentaje >= ACriterios.MinimoPorcentaje;
end;

class function TGemelas.Jaccard(const A, B: TArray<Integer>): Integer;
var
  I, J, LInterseccion: Integer;
begin
  if (Length(A) = 0) and (Length(B) = 0) then
    Exit(0);
  LInterseccion := 0;
  I := 0;
  J := 0;
  while (I < Length(A)) and (J < Length(B)) do
  begin
    if A[I] = B[J] then
    begin
      Inc(LInterseccion);
      Inc(I);
      Inc(J);
    end
    else if A[I] < B[J] then
      Inc(I)
    else
      Inc(J);
  end;
  Result := 100 * LInterseccion div (Integer(Length(A)) + Integer(Length(B)) - LInterseccion);
end;

class function TGemelas.Buscar(const ACriterios: TCriteriosGemelas; AMaximo: Integer; out ATotal: Integer;
  out ATruncado: Boolean): TArray<TPareja>;
var
  LCandidatas: TArray<TParCarpetas>;
  LCache: TCache;
  LLista: TList<TPareja>;
  LPareja: TPareja;
  I: Integer;
begin
  LCandidatas := Candidatas;
  ATruncado := Length(LCandidatas) >= MaxCandidatos;
  LCache := TCache.Create;
  LLista := TList<TPareja>.Create;
  try
    for I := 0 to Integer(High(LCandidatas)) do
      if Evaluar(ACriterios, LCache, LCandidatas[I].A, LCandidatas[I].B, LPareja) then
        LLista.Add(LPareja);

    LLista.Sort(TComparer<TPareja>.Construct(
      function(const AIzquierda, ADerecha: TPareja): Integer
      begin
        Result := ADerecha.Porcentaje - AIzquierda.Porcentaje;
        if Result = 0 then
          Result := ADerecha.SimilitudMedia - AIzquierda.SimilitudMedia;
        if Result = 0 then
          Result := ADerecha.Coincidentes - AIzquierda.Coincidentes;
      end));

    ATotal := Integer(LLista.Count);
    SetLength(Result, Min(AMaximo, ATotal));
    for I := 0 to Integer(High(Result)) do
      Result[I] := LLista[I];
  finally
    LLista.Free;
    LCache.Free;
  end;
end;

class function TGemelas.ArchivosEnComun(ACarpetaA, ACarpetaB: Integer): TArray<TArchivoComun>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoComun>;
  LArchivo: TArchivoComun;
begin
  LLista := TList<TArchivoComun>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.id, b.id, a.nombre, CASE WHEN a.hash = b.hash THEN 1 ELSE 0 END FROM archivos a ' +
      'JOIN archivos b ON b.nombre = a.nombre COLLATE NOCASE WHERE a.carpeta_id = ? AND b.carpeta_id = ? AND ' +
      CondicionTrabajoVisible('a.trabajo_id') + ' AND ' + CondicionTrabajoVisible('b.trabajo_id') +
      ' ORDER BY a.nombre LIMIT 500', [ACarpetaA, ACarpetaB]);
    while not LConsulta.Eof do
    begin
      LArchivo.IdA := LConsulta.Fields[0].AsInteger;
      LArchivo.IdB := LConsulta.Fields[1].AsInteger;
      LArchivo.Nombre := LConsulta.Fields[2].AsString;
      LArchivo.Identico := LConsulta.Fields[3].AsInteger = 1;
      LLista.Add(LArchivo);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TGemelas.CarpetasEliminables(const AIds: TArray<Integer>): TArray<TCarpetaEliminable>;
var
  LConsulta: TFDQuery;
  I: Integer;
  LRuta, LRaiz: string;
  LVisible: Boolean;
begin
  SetLength(Result, Integer(Length(AIds)));
  for I := 0 to Integer(High(AIds)) do
  begin
    LRuta := '';
    LRaiz := '';
    LVisible := False;
    LConsulta := TFDQuery.Create(nil);
    TFabricaConexiones.Bloquear;
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT c.ruta, t.ruta_raiz, t.visible FROM carpetas c JOIN trabajos t ON t.id = c.trabajo_id ' +
        'WHERE c.id = ?', [AIds[I]]);
      if not LConsulta.Eof then
      begin
        LRuta := LConsulta.Fields[0].AsString;
        LRaiz := LConsulta.Fields[1].AsString;
        LVisible := LConsulta.Fields[2].AsInteger <> 0;
      end;
      LConsulta.Close;
    finally
      TFabricaConexiones.Desbloquear;
      LConsulta.Free;
    end;

    Result[I].Id := AIds[I];
    Result[I].Ruta := LRuta;
    Result[I].Motivo := '';
    if LRuta = '' then
      Result[I].Motivo := Tr('no está en el índice')
    else if not LVisible then
      Result[I].Motivo := Tr('su trabajo está oculto')
    else if SameText(LRuta, LRaiz) then
      Result[I].Motivo := Tr('es la raíz de un trabajo: no se elimina')
    else if not StartsText(IncludeTrailingPathDelimiter(LRaiz), LRuta) then
      Result[I].Motivo := Tr('está fuera de la raíz indexada')
    else if not DirectoryExists(LRuta) then
      Result[I].Motivo := Tr('ya no existe en disco');
  end;
end;

class function TGemelas.RutaVisible(AArchivo: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT a.ruta FROM archivos a WHERE a.id = ? AND ' + CondicionTrabajoVisible('a.trabajo_id'),
      [AArchivo]);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

end.
