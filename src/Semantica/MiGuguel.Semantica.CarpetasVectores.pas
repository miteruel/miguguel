// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.CarpetasVectores;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Una carpeta encontrada por su significado: su ultraresumen y lo parecido que es a la consulta.</summary>
  TCarpetaSemejante = record
    CarpetaId: Integer;
    Trabajo: string;
    Ruta: string;
    Texto: string;
    Similitud: Single;
  end;

  /// <summary>
  /// Vectores de los ultraresúmenes de las carpetas, para buscar carpetas por lo que hacen y no solo por su nombre.
  /// Son incrementales: solo se vuelve a vectorizar una carpeta cuando cambia su ultraresumen o el modelo.
  /// </summary>
  TVectoresCarpetas = class sealed
  public
    /// <summary>Vectoriza los ultraresúmenes del trabajo que no tienen vector al día. Devuelve cuántos ha calculado.</summary>
    class function Generar(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings; ATrabajoId: Integer;
      AContinuar: TFunc<Boolean>): Integer; static;
    /// <summary>Las carpetas de todos los trabajos cuyo ultraresumen se parece más a la consulta, de más a menos.</summary>
    class function Buscar(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings; const AConsulta: string;
      ALimite: Integer): TArray<TCarpetaSemejante>; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rafagas,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Ramas,
  MiGuguel.Semantica.Buscador;

const
  TamanoLote = 16;

type
  TPendiente = record
    CarpetaId: Integer;
    Texto: string;
    Hash: string;
  end;

/// <summary>Convierte el BLOB guardado (Single en orden) en un vector.</summary>
function VectorDeBlob(const ABytes: TBytes): TArray<Single>;
begin
  SetLength(Result, Length(ABytes) div SizeOf(Single));
  if Length(Result) > 0 then
    Move(ABytes[0], Result[0], Length(Result) * SizeOf(Single));
end;

class function TVectoresCarpetas.Generar(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings; ATrabajoId: Integer;
  AContinuar: TFunc<Boolean>): Integer;
var
  LConsulta: TFDQuery;
  LPendientes: TList<TPendiente>;
  LPendiente: TPendiente;
  LLote: TArray<TPendiente>;
  LTextos: TArray<string>;
  LVectores: TArray<TArray<Single>>;
  LBytes: TBytes;
  LHashGuardado, LModeloGuardado: string;
  I, J, Inicio, Fin: Integer;
  LTarea: ITarea;
  LRafaga: IRafaga;
begin
  LTarea := TPerfil.Tarea('vectores.carpetas', ATrabajoId);
  LRafaga := TRafagas.Embeddings(AContinuar);
  Result := 0;
  LPendientes := TList<TPendiente>.Create;
  try
    // Lo que falta o está desfasado: sin vector, con otro modelo o con un texto distinto del que se vectorizó.
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT rc.carpeta_id, rc.texto, COALESCE(ec.texto_hash, ''''), COALESCE(ec.modelo, '''') ' +
          'FROM resumenes_carpetas rc LEFT JOIN embeddings_carpetas ec ON ec.carpeta_id = rc.carpeta_id ' +
          'WHERE rc.trabajo_id = ?', [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LPendiente.CarpetaId := LConsulta.Fields[0].AsInteger;
          LPendiente.Texto := LConsulta.Fields[1].AsString;
          LPendiente.Hash := THashSHA2.GetHashString(LPendiente.Texto);
          LHashGuardado := LConsulta.Fields[2].AsString;
          LModeloGuardado := LConsulta.Fields[3].AsString;
          if (LHashGuardado <> LPendiente.Hash) or (LModeloGuardado <> AProveedor.NombreModelo) then
            LPendientes.Add(LPendiente);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
      // Las carpetas que ya no tienen ultraresumen dejan de tener vector.
      AConexion.ExecSQL('DELETE FROM embeddings_carpetas WHERE trabajo_id = ? AND carpeta_id NOT IN ' +
        '(SELECT carpeta_id FROM resumenes_carpetas WHERE trabajo_id = ?)', [ATrabajoId, ATrabajoId]);
    finally
      TFabricaConexiones.Desbloquear;
    end;

    // La llamada al modelo va por lotes y sin lock: puede tardar.
    Inicio := 0;
    while Inicio < LPendientes.Count do
    begin
      if Assigned(AContinuar) and not AContinuar() then
        Break;
      SetLength(LLote, 0);
      Fin := Inicio + TamanoLote;
      if Fin > Integer(LPendientes.Count) then
        Fin := Integer(LPendientes.Count);
      for I := Inicio to Fin - 1 do
      begin
        SetLength(LLote, Length(LLote) + 1);
        LLote[High(LLote)] := LPendientes[I];
      end;
      SetLength(LTextos, Length(LLote));
      for J := 0 to Integer(High(LLote)) do
        LTextos[J] := LLote[J].Texto;
      // Entre ráfagas se descansa (EmbeddingsRafaga); si se cancela durante el descanso, se para.
      if not LRafaga.Turno(Integer(Length(LTextos))) then
        Break;
      LVectores := AProveedor.GenerarEmbeddings(LTextos);

      TFabricaConexiones.Bloquear;
      try
        for J := 0 to Integer(High(LLote)) do
        begin
          // La carpeta pudo quitarse del índice mientras el modelo respondía.
          if not TRamas.SigueCarpeta(AConexion, LLote[J].CarpetaId) then
            Continue;
          SetLength(LBytes, Length(LVectores[J]) * SizeOf(Single));
          if Length(LBytes) > 0 then
            Move(LVectores[J][0], LBytes[0], Length(LBytes));
          AConexion.ExecSQL('INSERT OR REPLACE INTO embeddings_carpetas (carpeta_id, trabajo_id, modelo, dimension, ' +
            'vector, texto_hash, fecha) VALUES (?, ?, ?, ?, ?, ?, ?)',
            [LLote[J].CarpetaId, ATrabajoId, AProveedor.NombreModelo, Integer(Length(LVectores[J])), LBytes,
             LLote[J].Hash, FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
          Inc(Result);
        end;
      finally
        TFabricaConexiones.Desbloquear;
      end;
      Inc(Inicio, TamanoLote);
    end;
  finally
    LPendientes.Free;
  end;
end;

class function TVectoresCarpetas.Buscar(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings;
  const AConsulta: string; ALimite: Integer): TArray<TCarpetaSemejante>;
var
  LConsulta: TFDQuery;
  LVectorConsulta: TArray<Single>;
  LVectores: TArray<TArray<Single>>;
  LLista: TList<TCarpetaSemejante>;
  LCarpeta: TCarpetaSemejante;
  LLimpia: string;
  I, J: Integer;
begin
  Result := nil;
  LLimpia := Trim(AConsulta);
  if LLimpia = '' then
    Exit;
  LVectores := AProveedor.GenerarEmbeddings([LLimpia]);
  LVectorConsulta := LVectores[0];

  LLista := TList<TCarpetaSemejante>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT ec.carpeta_id, t.nombre, c.ruta, rc.texto, ec.vector FROM embeddings_carpetas ec ' +
          'JOIN carpetas c ON c.id = ec.carpeta_id JOIN trabajos t ON t.id = ec.trabajo_id ' +
          'JOIN resumenes_carpetas rc ON rc.carpeta_id = ec.carpeta_id ' +
          'WHERE ec.modelo = ?', [AProveedor.NombreModelo]);
        while not LConsulta.Eof do
        begin
          LCarpeta.CarpetaId := LConsulta.Fields[0].AsInteger;
          LCarpeta.Trabajo := LConsulta.Fields[1].AsString;
          LCarpeta.Ruta := LConsulta.Fields[2].AsString;
          LCarpeta.Texto := LConsulta.Fields[3].AsString;
          LCarpeta.Similitud := Coseno(LVectorConsulta, VectorDeBlob(LConsulta.Fields[4].AsBytes));
          LLista.Add(LCarpeta);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;

    // Orden de mayor a menor similitud; a igualdad, por ruta, para que el resultado sea estable.
    LLista.Sort(TComparer<TCarpetaSemejante>.Construct(
      function(const A, B: TCarpetaSemejante): Integer
      begin
        if A.Similitud > B.Similitud then
          Result := -1
        else if A.Similitud < B.Similitud then
          Result := 1
        else
          Result := CompareStr(A.Ruta, B.Ruta);
      end));
    I := Integer(LLista.Count);
    if I > ALimite then
      I := ALimite;
    SetLength(Result, I);
    for J := 0 to I - 1 do
      Result[J] := LLista[J];
  finally
    LLista.Free;
  end;
end;

end.
