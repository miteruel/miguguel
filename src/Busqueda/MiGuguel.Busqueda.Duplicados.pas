// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.Duplicados;

interface

uses
  System.SysUtils;

type
  /// <summary>Una rutina (fragmento con símbolo) candidata a estar duplicada.</summary>
  TFragmentoDuplicado = record
    FragmentoId: Integer;
    ArchivoId: Integer;
    Ruta: string;
    /// <summary>'TCliente.Guardar', o vacío si el fragmento no tiene nombre.</summary>
    Simbolo: string;
    LineaInicio: Integer;
    LineaFin: Integer;
    Caracteres: Integer;
  end;

  /// <summary>Fragmentos con exactamente el mismo texto.</summary>
  TGrupoExacto = record
    Fragmentos: TArray<TFragmentoDuplicado>;
    Caracteres: Integer;
  end;

  /// <summary>Dos fragmentos casi iguales según sus vectores.</summary>
  TParParecido = record
    A: TFragmentoDuplicado;
    B: TFragmentoDuplicado;
    Similitud: Single;
  end;

  TResultadoParecidos = record
    Pares: TArray<TParParecido>;
    /// <summary>Fragmentos comparados entre sí.</summary>
    Analizados: Integer;
    /// <summary>True si había más fragmentos de los que se comparan: conviene acotar con raíz o carpeta.</summary>
    Truncado: Boolean;
  end;

  /// <summary>
  /// Detección de código duplicado: copias exactas (mismo texto, sin necesitar embeddings) y fragmentos muy parecidos
  /// (coseno de sus vectores). Solo se consideran rutinas de cierto tamaño, para no listar getters triviales.
  /// </summary>
  TDuplicados = class sealed
  public const
    /// <summary>Fragmentos que se comparan como máximo (la comparación es cuadrática).</summary>
    MaxFragmentos = 3000;
    MaxGrupos = 50;
    MaxPares = 100;
    /// <summary>Un grupo de copias exactas se corta a estos fragmentos.</summary>
    MaxPorGrupo = 20;
    /// <summary>Coseno de dos vectores normalizados (su producto escalar).</summary>
    class function Producto(const A, B: TArray<Single>): Single; static;
    /// <summary>Divide el vector por su norma. Nulo (todo ceros) devuelve un vector vacío.</summary>
    class function Normalizar(const AVector: TArray<Single>): TArray<Single>; static;
    class function Exactos(const ARaiz, ADentro: string; AMinCaracteres: Integer): TArray<TGrupoExacto>; static;
    class function Parecidos(const AModelo, ARaiz, ADentro: string; AUmbral: Single;
      AMinCaracteres: Integer): TResultadoParecidos; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Perfil,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Trabajos,
  MiGuguel.Nucleo.Rutas;

const
  // Mismo escape que la búsqueda por nombre (las rutas usan '\').
  EscapeLike = '~';

/// <summary>Condición de ámbito sobre archivos (alias a) y sus valores, en el orden de los '?'.</summary>
procedure AmbitoSql(const ARaiz, ADentro: string; out ASql: string; out AValores: TArray<Variant>);
var
  LRuta: string;
begin
  // Los trabajos ocultos no salen en los duplicados.
  ASql := ' AND ' + CondicionTrabajoVisible('a.trabajo_id');
  AValores := nil;
  if ARaiz <> '' then
  begin
    ASql := ASql + ' AND a.trabajo_id IN (SELECT id FROM trabajos WHERE nombre = ? COLLATE NOCASE)';
    AValores := [ARaiz];
  end;
  if ADentro <> '' then
  begin
    try
      LRuta := TRutas.Minusculas(TRutas.Normalizar(ADentro));
    except
      LRuta := TRutas.Minusculas(ADentro);
    end;
    if not LRuta.EndsWith('\') then
      LRuta := LRuta + '\';
    LRuta := StringReplace(LRuta, EscapeLike, EscapeLike + EscapeLike, [rfReplaceAll]);
    LRuta := StringReplace(LRuta, '%', EscapeLike + '%', [rfReplaceAll]);
    LRuta := StringReplace(LRuta, '_', EscapeLike + '_', [rfReplaceAll]);
    ASql := ASql + ' AND a.ruta_minusculas LIKE ? ESCAPE ''' + EscapeLike + '''';
    AValores := AValores + [LRuta + '%'];
  end;
end;

const
  CamposFragmento =
    'f.id, f.archivo_id, a.ruta, COALESCE(s.padre, ''''), COALESCE(s.nombre, ''''), f.linea_inicio, f.linea_fin, ' +
    'LENGTH(f.texto)';
  DesdeFragmento =
    ' FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id LEFT JOIN simbolos s ON s.id = f.simbolo_id';

function LeerFragmento(AConsulta: TFDQuery): TFragmentoDuplicado;
var
  LPadre, LNombre: string;
begin
  Result.FragmentoId := AConsulta.Fields[0].AsInteger;
  Result.ArchivoId := AConsulta.Fields[1].AsInteger;
  Result.Ruta := AConsulta.Fields[2].AsString;
  LPadre := AConsulta.Fields[3].AsString;
  LNombre := AConsulta.Fields[4].AsString;
  if (LPadre <> '') and (LNombre <> '') then
    Result.Simbolo := LPadre + '.' + LNombre
  else
    Result.Simbolo := LNombre;
  Result.LineaInicio := AConsulta.Fields[5].AsInteger;
  Result.LineaFin := AConsulta.Fields[6].AsInteger;
  Result.Caracteres := AConsulta.Fields[7].AsInteger;
end;

class function TDuplicados.Producto(const A, B: TArray<Single>): Single;
var
  I, N: Integer;
  LSuma: Single;
begin
  N := Min(Integer(Length(A)), Integer(Length(B)));
  LSuma := 0;
  for I := 0 to N - 1 do
    LSuma := LSuma + A[I] * B[I];
  Result := LSuma;
end;

class function TDuplicados.Normalizar(const AVector: TArray<Single>): TArray<Single>;
var
  I: Integer;
  LNorma: Double;
begin
  LNorma := 0;
  for I := 0 to Integer(Length(AVector)) - 1 do
    LNorma := LNorma + AVector[I] * AVector[I];
  if LNorma = 0 then
    Exit(nil);
  LNorma := Sqrt(LNorma);
  SetLength(Result, Length(AVector));
  for I := 0 to Integer(Length(AVector)) - 1 do
    Result[I] := AVector[I] / LNorma;
end;

class function TDuplicados.Exactos(const ARaiz, ADentro: string; AMinCaracteres: Integer): TArray<TGrupoExacto>;
var
  LAmbito: string;
  LValoresAmbito: TArray<Variant>;
  LHashes: TList<string>;
  LGrupos: TList<TGrupoExacto>;
  LGrupo: TGrupoExacto;
  LFragmentos: TList<TFragmentoDuplicado>;
  LConsulta: TFDQuery;
  LValores: TArray<Variant>;
  LHash: string;
  I: Integer;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('duplicados.exactos', 0);
  AmbitoSql(ARaiz, ADentro, LAmbito, LValoresAmbito);
  LHashes := TList<string>.Create;
  LGrupos := TList<TGrupoExacto>.Create;
  TFabricaConexiones.Bloquear;
  try
    // 1. Textos que se repiten: los más largos y más repetidos primero.
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      SetLength(LValores, Length(LValoresAmbito) + 1);
      LValores[0] := AMinCaracteres;
      for I := 0 to Integer(Length(LValoresAmbito)) - 1 do
        LValores[I + 1] := LValoresAmbito[I];
      LConsulta.Open('SELECT f.hash FROM fragmentos f JOIN archivos a ON a.id = f.archivo_id ' +
        'WHERE f.simbolo_id IS NOT NULL AND LENGTH(f.texto) >= ?' + LAmbito +
        ' GROUP BY f.hash HAVING COUNT(*) > 1 ORDER BY LENGTH(MAX(f.texto)) * COUNT(*) DESC LIMIT ' + IntToStr(MaxGrupos),
        LValores);
      while not LConsulta.Eof do
      begin
        LHashes.Add(LConsulta.Fields[0].AsString);
        LConsulta.Next;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;

    // 2. Los fragmentos de cada texto repetido (una consulta propia por grupo).
    for LHash in LHashes do
    begin
      LFragmentos := TList<TFragmentoDuplicado>.Create;
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        SetLength(LValores, Length(LValoresAmbito) + 1);
        LValores[0] := LHash;
        for I := 0 to Integer(Length(LValoresAmbito)) - 1 do
          LValores[I + 1] := LValoresAmbito[I];
        LConsulta.Open('SELECT ' + CamposFragmento + DesdeFragmento + ' WHERE f.hash = ? AND f.simbolo_id IS NOT NULL' +
          LAmbito + ' ORDER BY a.ruta_minusculas, f.linea_inicio LIMIT ' + IntToStr(TDuplicados.MaxPorGrupo), LValores);
        while not LConsulta.Eof do
        begin
          LFragmentos.Add(LeerFragmento(LConsulta));
          LConsulta.Next;
        end;
        LConsulta.Close;
        if LFragmentos.Count > 1 then
        begin
          LGrupo.Fragmentos := LFragmentos.ToArray;
          LGrupo.Caracteres := LFragmentos[0].Caracteres;
          LGrupos.Add(LGrupo);
        end;
      finally
        LConsulta.Free;
        LFragmentos.Free;
      end;
    end;
    Result := LGrupos.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LGrupos.Free;
    LHashes.Free;
  end;
end;

type
  /// <summary>Un fragmento con su vector normalizado y su hash (para no repetir las copias exactas).</summary>
  TFragmentoVector = record
    Datos: TFragmentoDuplicado;
    Hash: string;
    Vector: TArray<Single>;
  end;

function VectorDeBytes(const ABytes: TBytes): TArray<Single>;
begin
  SetLength(Result, Length(ABytes) div SizeOf(Single));
  if Length(Result) > 0 then
    Move(ABytes[0], Result[0], Length(Result) * SizeOf(Single));
end;

function SeSolapan(const A, B: TFragmentoDuplicado): Boolean;
begin
  Result := (A.ArchivoId = B.ArchivoId) and (A.LineaInicio <= B.LineaFin) and (B.LineaInicio <= A.LineaFin);
end;

class function TDuplicados.Parecidos(const AModelo, ARaiz, ADentro: string; AUmbral: Single;
  AMinCaracteres: Integer): TResultadoParecidos;
var
  LAmbito: string;
  LValoresAmbito, LValores: TArray<Variant>;
  LConsulta: TFDQuery;
  LLista: TList<TFragmentoVector>;
  LDatos: TArray<TFragmentoVector>;
  LFragmento: TFragmentoVector;
  LPares: TList<TParParecido>;
  LPar: TParParecido;
  LNormalizado: TArray<Single>;
  LSimilitud: Single;
  I, J, N: Integer;
  LTarea: ITarea;
begin
  LTarea := TPerfil.Tarea('duplicados.parecidos', 0);
  Result := Default(TResultadoParecidos);
  AmbitoSql(ARaiz, ADentro, LAmbito, LValoresAmbito);
  LLista := TList<TFragmentoVector>.Create;
  LPares := TList<TParParecido>.Create;
  try
    // Los vectores se leen con el lock; la comparación se hace sin él.
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := TFabricaConexiones.Conexion;
        SetLength(LValores, Length(LValoresAmbito) + 2);
        LValores[0] := AModelo;
        LValores[1] := AMinCaracteres;
        for I := 0 to Integer(Length(LValoresAmbito)) - 1 do
          LValores[I + 2] := LValoresAmbito[I];
        // Un trozo por fragmento (el primero). Se pide uno de más para saber si hubo que recortar.
        LConsulta.Open('SELECT ' + CamposFragmento + ', f.hash, e.vector ' + DesdeFragmento +
          ' JOIN embeddings e ON e.fragmento_id = f.id AND e.indice = 0 WHERE e.modelo = ? AND ' +
          'f.simbolo_id IS NOT NULL AND LENGTH(f.texto) >= ?' + LAmbito + ' ORDER BY f.id LIMIT ' +
          IntToStr(MaxFragmentos + 1), LValores);
        while not LConsulta.Eof do
        begin
          if LLista.Count >= MaxFragmentos then
          begin
            Result.Truncado := True;
            Break;
          end;
          LFragmento.Datos := LeerFragmento(LConsulta);
          LFragmento.Hash := LConsulta.Fields[8].AsString;
          LNormalizado := Normalizar(VectorDeBytes(LConsulta.Fields[9].AsBytes));
          if Length(LNormalizado) > 0 then
          begin
            LFragmento.Vector := LNormalizado;
            LLista.Add(LFragmento);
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

    // Se compara sobre un array: indexar la lista copiaría cada registro (y su vector) en cada vuelta.
    LDatos := LLista.ToArray;
    N := Integer(Length(LDatos));
    Result.Analizados := N;
    for I := 0 to N - 2 do
      for J := I + 1 to N - 1 do
      begin
        if Length(LDatos[I].Vector) <> Length(LDatos[J].Vector) then
          Continue;
        LSimilitud := Producto(LDatos[I].Vector, LDatos[J].Vector);
        if LSimilitud < AUmbral then
          Continue;
        // Las copias exactas ya salen en su propia lista; y dos trozos solapados del mismo archivo no son un duplicado.
        if (LDatos[I].Hash = LDatos[J].Hash) or SeSolapan(LDatos[I].Datos, LDatos[J].Datos) then
          Continue;
        LPar.A := LDatos[I].Datos;
        LPar.B := LDatos[J].Datos;
        LPar.Similitud := LSimilitud;
        LPares.Add(LPar);
      end;

    LPares.Sort(TComparer<TParParecido>.Construct(
      function(const X, Y: TParParecido): Integer
      begin
        Result := CompareValue(Y.Similitud, X.Similitud);
      end));
    if LPares.Count > MaxPares then
      LPares.DeleteRange(MaxPares, LPares.Count - MaxPares);
    Result.Pares := LPares.ToArray;
  finally
    LPares.Free;
    LLista.Free;
  end;
end;

end.
