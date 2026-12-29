// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Generador;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>
  /// Rellena la tabla embeddings con un vector por trozo de cada fragmento que aún no lo tiene para el
  /// modelo del proveedor. Es incremental: los fragmentos de archivos re-indexados son nuevos y se procesan;
  /// el resto se salta. El progreso se cuenta en fragmentos. Si sqlite-vec está disponible, los vectores
  /// también se guardan en su tabla vec0 (ver MiGuguel.Semantica.Vectores).
  /// </summary>
  TGeneradorEmbeddings = class sealed
  public
    /// <summary>
    /// Procesa en lotes hasta que no quedan fragmentos pendientes o AContinuar devuelve False. ATrabajoId limita la
    /// generación a los fragmentos de ese trabajo; 0, a todos (solo para pruebas y herramientas globales).
    /// AProgreso (opcional) recibe (fragmentos procesados, total) al empezar y tras cada lote.
    /// Devuelve el número de vectores guardados. No mantiene el lock mientras espera al proveedor.
    /// </summary>
    class function Generar(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings; ATrabajoId: Integer;
      AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer> = nil): Integer; static;
  end;

const
  /// <summary>Fragmentos por lote. Cada lote envía a Ollama todos sus trozos en una sola petición.</summary>
  TamanoLoteEmbeddings = 16;
  /// <summary>
  /// Trozos que se vectorizan de un mismo fragmento como mucho. Un fragmento que es un archivo entero de datos (una
  /// tabla de iconos de 1,8 MB son 1800 trozos) hacía que un lote tardara más que el tiempo de espera de Ollama y el
  /// trabajo se quedara en 0 para siempre. Los primeros trozos bastan para situar un archivo así; el buscador recupera el
  /// texto de un trozo por su índice, así que los vectores que se guardan siguen siendo válidos.
  /// </summary>
  MaxTrozosPorFragmento = 24;
  /// <summary>Trozos que se envían a Ollama en una sola petición: un lote grande se parte en varias.</summary>
  MaxTrozosPorPeticion = 64;

implementation

uses
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rafagas,
  System.Classes,
  System.Generics.Collections,
  System.SyncObjs,
  Data.DB,
  FireDAC.Stan.Param,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Ramas,
  MiGuguel.Semantica.Trozos,
  MiGuguel.Semantica.Vectores;

var
  /// <summary>
  /// Solo una generación a la vez, para no cargar a Ollama con dos trabajos a la vez. Cada una procesa solo los
  /// fragmentos de su trabajo. Mientras espera no se puede cancelar.
  /// </summary>
  GCerrojoGeneracion: TCriticalSection;

type
  TFragmentoPendiente = record
    Id: Integer;
    Texto: string;
  end;

  /// <summary>Un trozo de un fragmento, listo para pedir su vector.</summary>
  TTrozoPendiente = record
    FragmentoId: Integer;
    Indice: Integer;
    Texto: string;
  end;

/// <summary>
/// Condición que limita los fragmentos a los del trabajo, o vacía con 0. Sin ella, la fase de embeddings de un
/// trabajo procesaba los fragmentos de todos: uno de 24 archivos contaba 49847 pendientes de otro trabajo cancelado.
/// </summary>
function FiltroTrabajo(ATrabajoId: Integer): string;
begin
  if ATrabajoId > 0 then
    Result := ' AND f.archivo_id IN (SELECT id FROM archivos WHERE trabajo_id = ' + IntToStr(ATrabajoId) + ')'
  else
    Result := '';
end;

/// <summary>Número de fragmentos sin vector para el modelo. Se llama con el lock tomado por el llamador.</summary>
function ContarPendientes(AConexion: TFDConnection; const AModelo: string; ATrabajoId: Integer): Integer;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT COUNT(*) FROM fragmentos f ' +
      'WHERE NOT EXISTS (SELECT 1 FROM embeddings e WHERE e.fragmento_id = f.id AND e.modelo = ?)' +
      FiltroTrabajo(ATrabajoId), [AModelo]);
    Result := Integer(LConsulta.Fields[0].AsLargeInt);
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>Fragmentos sin vector para el modelo, en un lote. Se llama con el lock tomado por el llamador.</summary>
function LeerPendientes(AConexion: TFDConnection; const AModelo: string; ATrabajoId: Integer): TArray<TFragmentoPendiente>;
var
  LConsulta: TFDQuery;
  LLista: TList<TFragmentoPendiente>;
  LFragmento: TFragmentoPendiente;
begin
  LLista := TList<TFragmentoPendiente>.Create;
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    // El tamaño del lote va literal: un LIMIT con parámetro no devolvía filas en esta combinación.
    LConsulta.Open('SELECT f.id, f.texto FROM fragmentos f ' +
      'WHERE NOT EXISTS (SELECT 1 FROM embeddings e WHERE e.fragmento_id = f.id AND e.modelo = ?)' +
      FiltroTrabajo(ATrabajoId) + ' ORDER BY f.id LIMIT ' + IntToStr(TamanoLoteEmbeddings), [AModelo]);
    while not LConsulta.Eof do
    begin
      LFragmento.Id := LConsulta.Fields[0].AsInteger;
      LFragmento.Texto := LConsulta.Fields[1].AsString;
      LLista.Add(LFragmento);
      LConsulta.Next;
    end;
    LConsulta.Close;
    Result := LLista.ToArray;
  finally
    LConsulta.Free;
    LLista.Free;
  end;
end;

/// <summary>Reparte los fragmentos de un lote en trozos, en el orden en que aparecen.</summary>
function TrozosDeLote(const ALote: TArray<TFragmentoPendiente>): TArray<TTrozoPendiente>;
var
  LLista: TList<TTrozoPendiente>;
  LTrozos: TArray<string>;
  LTrozo: TTrozoPendiente;
  LFragmento: TFragmentoPendiente;
  I: Integer;
begin
  LLista := TList<TTrozoPendiente>.Create;
  try
    for LFragmento in ALote do
    begin
      LTrozos := TrozosDeTexto(LFragmento.Texto);
      if Length(LTrozos) > MaxTrozosPorFragmento then
        SetLength(LTrozos, MaxTrozosPorFragmento);
      for I := 0 to Integer(Length(LTrozos)) - 1 do
      begin
        LTrozo.FragmentoId := LFragmento.Id;
        LTrozo.Indice := I;
        LTrozo.Texto := LTrozos[I];
        LLista.Add(LTrozo);
      end;
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>Rowid de la fila de embeddings de un trozo, o 0 si no existe. El llamador tiene el lock.</summary>
function RowidDelTrozo(AConsulta: TFDQuery; AFragmentoId: Integer; const AModelo: string; AIndice: Integer): Int64;
begin
  AConsulta.Close;
  AConsulta.Open('SELECT rowid FROM embeddings WHERE fragmento_id = ? AND modelo = ? AND indice = ?',
    [AFragmentoId, AModelo, AIndice]);
  if AConsulta.Eof then
    Result := 0
  else
    Result := AConsulta.Fields[0].AsLargeInt;
  AConsulta.Close;
end;

/// <summary>
/// Guarda los vectores de un lote en una transacción: en embeddings y, si hay extensión, en la tabla vec0
/// del modelo, con el mismo rowid. El llamador toma el lock.
/// </summary>
procedure GuardarLote(AConexion: TFDConnection; const ATrozos: TArray<TTrozoPendiente>;
  const AVectores: TArray<TArray<Single>>; const AModelo: string);
var
  LComando: TFDCommand;
  LConsultaRowid: TFDQuery;
  LBytes: TBytes;
  LFecha: string;
  LAnterior, LNuevo: Int64;
  LVec, LSigue: Boolean;
  I, LFragmento: Integer;
begin
  LSigue := False;
  LFragmento := 0;
  LFecha := FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now);
  LVec := (Length(AVectores) > 0) and TVectoresVec.Vigente(AConexion, AModelo, Integer(Length(AVectores[0])));

  LComando := TFDCommand.Create(nil);
  LConsultaRowid := TFDQuery.Create(nil);
  try
    LComando.Connection := AConexion;
    LComando.CommandText.Text :=
      'INSERT OR REPLACE INTO embeddings (fragmento_id, modelo, indice, dimension, vector, fecha) ' +
      'VALUES (:f, :m, :i, :d, :v, :t)';
    LConsultaRowid.Connection := AConexion;
    AConexion.StartTransaction;
    try
      for I := 0 to Integer(Length(ATrozos)) - 1 do
      begin
        // Su archivo pudo quitarse del índice mientras Ollama respondía. Los trozos de un fragmento van seguidos.
        if ATrozos[I].FragmentoId <> LFragmento then
        begin
          LFragmento := ATrozos[I].FragmentoId;
          LSigue := TRamas.SigueFragmento(AConexion, LFragmento);
        end;
        if not LSigue then
          Continue;
        SetLength(LBytes, Length(AVectores[I]) * SizeOf(Single));
        if Length(LBytes) > 0 then
          Move(AVectores[I][0], LBytes[0], Length(LBytes));

        // Al sustituir la fila de embeddings cambia su rowid: el vector antiguo de vec0 se quita antes.
        if LVec then
        begin
          LAnterior := RowidDelTrozo(LConsultaRowid, ATrozos[I].FragmentoId, AModelo, ATrozos[I].Indice);
          if LAnterior > 0 then
            TVectoresVec.Borrar(AConexion, AModelo, Integer(Length(AVectores[I])), LAnterior);
        end;

        LComando.ParamByName('f').AsInteger := ATrozos[I].FragmentoId;
        LComando.ParamByName('m').AsString := AModelo;
        LComando.ParamByName('i').AsInteger := ATrozos[I].Indice;
        LComando.ParamByName('d').AsInteger := Integer(Length(AVectores[I]));
        LComando.ParamByName('v').DataType := ftBlob;
        LComando.ParamByName('v').Value := LBytes;
        LComando.ParamByName('t').AsString := LFecha;
        LComando.Execute;

        if LVec then
        begin
          LNuevo := RowidDelTrozo(LConsultaRowid, ATrozos[I].FragmentoId, AModelo, ATrozos[I].Indice);
          TVectoresVec.Insertar(AConexion, AModelo, Integer(Length(AVectores[I])), LNuevo, LBytes);
        end;
      end;
      AConexion.Commit;
    except
      AConexion.Rollback;
      raise;
    end;
  finally
    LConsultaRowid.Free;
    LComando.Free;
  end;
end;

/// <summary>
/// Pide los vectores de los textos en peticiones de MaxTrozosPorPeticion como mucho, para que ninguna tarde más que el
/// tiempo de espera de Ollama. Si se cancela entre peticiones, devuelve menos vectores que textos.
/// </summary>
function VectoresEnPeticiones(AProveedor: IProveedorEmbeddings; const ATextos: TArray<string>;
  AContinuar: TFunc<Boolean>): TArray<TArray<Single>>;
var
  LInicio, LCuantos, I: Integer;
  LTrozo: TArray<string>;
  LVectores: TArray<TArray<Single>>;
  LMedida: IMedida;
begin
  SetLength(Result, 0);
  LInicio := 0;
  while LInicio < Integer(Length(ATextos)) do
  begin
    if Assigned(AContinuar) and not AContinuar() then
      Exit(Result);
    LCuantos := Integer(Length(ATextos)) - LInicio;
    if LCuantos > MaxTrozosPorPeticion then
      LCuantos := MaxTrozosPorPeticion;
    SetLength(LTrozo, LCuantos);
    for I := 0 to LCuantos - 1 do
      LTrozo[I] := ATextos[LInicio + I];
    // Una petición a Ollama: su tiempo sale en el perfil como embeddings.peticion (fuera del cerrojo, como siempre).
    LMedida := TPerfil.Medir('embeddings.peticion');
    LVectores := AProveedor.GenerarEmbeddings(LTrozo);
    LMedida := nil;
    Result := Result + LVectores;
    Inc(LInicio, LCuantos);
  end;
end;

function GenerarEnLotes(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings; ATrabajoId: Integer;
  AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer>): Integer; forward;

class function TGeneradorEmbeddings.Generar(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings;
  ATrabajoId: Integer; AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer>): Integer;
var
  LMedida: IMedida;
begin
  LMedida := TPerfil.Medir('embeddings.generar');
  GCerrojoGeneracion.Enter;
  try
    Result := GenerarEnLotes(AConexion, AProveedor, ATrabajoId, AContinuar, AProgreso);
  finally
    GCerrojoGeneracion.Leave;
  end;
end;

function GenerarEnLotes(AConexion: TFDConnection; AProveedor: IProveedorEmbeddings; ATrabajoId: Integer;
  AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer>): Integer;
var
  LPendientes: TArray<TFragmentoPendiente>;
  LTrozos: TArray<TTrozoPendiente>;
  LTextos: TArray<string>;
  LVectores: TArray<TArray<Single>>;
  LTotal, LProcesados, I: Integer;
  LRafaga: IRafaga;
begin
  Result := 0;
  LProcesados := 0;
  LRafaga := TRafagas.Embeddings(AContinuar);
  TFabricaConexiones.Bloquear;
  try
    LTotal := ContarPendientes(AConexion, AProveedor.NombreModelo, ATrabajoId);
  finally
    TFabricaConexiones.Desbloquear;
  end;
  if Assigned(AProgreso) then
    AProgreso(0, LTotal);

  while (not Assigned(AContinuar)) or AContinuar() do
  begin
    TFabricaConexiones.Bloquear;
    try
      LPendientes := LeerPendientes(AConexion, AProveedor.NombreModelo, ATrabajoId);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    if Length(LPendientes) = 0 then
      Break;

    // Los trozos se calculan fuera del lock; la llamada al proveedor puede tardar y se hace sin lock.
    LTrozos := TrozosDeLote(LPendientes);
    SetLength(LTextos, Integer(Length(LTrozos)));
    for I := 0 to Integer(Length(LTrozos)) - 1 do
      LTextos[I] := LTrozos[I].Texto;
    // Entre ráfagas se descansa (EmbeddingsRafaga, contada en trozos); si se cancela durante el descanso, se para.
    if not LRafaga.Turno(Integer(Length(LTextos))) then
      Break;
    LVectores := VectoresEnPeticiones(AProveedor, LTextos, AContinuar);
    if Length(LVectores) < Length(LTextos) then
      Break;

    TFabricaConexiones.Bloquear;
    try
      GuardarLote(AConexion, LTrozos, LVectores, AProveedor.NombreModelo);
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Inc(Result, Integer(Length(LTrozos)));
    Inc(LProcesados, Integer(Length(LPendientes)));
    if Assigned(AProgreso) then
      AProgreso(LProcesados, LTotal);
  end;

  // Al terminar, vec0 queda igual que embeddings: se quitan los fragmentos borrados (la cascada no llega
  // a la tabla virtual) y se completan los vectores que faltaran. Toma el lock por pasos.
  if (Result > 0) and (AProveedor.Dimension > 0) then
    TVectoresVec.Sincronizar(AConexion, AProveedor.NombreModelo, AProveedor.Dimension);
end;

initialization
  GCerrojoGeneracion := TCriticalSection.Create;

finalization
  GCerrojoGeneracion.Free;

end.
