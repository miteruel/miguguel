// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Entidades;

interface

uses
  System.Diagnostics,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>Una entidad nombrada que el modelo encuentra en el texto (persona, sistema, organización, concepto...).</summary>
  TEntidadExtraida = record
    Nombre: string;
    Tipo: string;
  end;

  /// <summary>Una relación entre dos entidades del mismo documento, con una descripción corta.</summary>
  TRelacionExtraida = record
    Origen: string;
    Relacion: string;
    Destino: string;
  end;

  TExtraccionEntidades = record
    Entidades: TArray<TEntidadExtraida>;
    Relaciones: TArray<TRelacionExtraida>;
  end;

  /// <summary>
  /// Extrae entidades y relaciones de los documentos de texto (md, txt, docx) con el modelo de chat. Es la opción
  /// EntidadesActivas: sin ella no se llama al modelo. Cada documento se trocea en peticiones de hasta
  /// MaxTextoPeticion caracteres, cortadas en un salto de línea y con SolapeTrozo de solape para no partir una entidad;
  /// como mucho se analizan MaxPeticionesPorArchivo trozos y el resto del documento se ignora. Los
  /// resultados se guardan por archivo, sustituyendo los anteriores, y un archivo solo se vuelve a extraer cuando
  /// cambia su hash.
  /// </summary>
  TExtractorEntidades = class sealed
  public const
    MaxEntidades = 60;
    MaxRelaciones = 120;
    /// <summary>4000 caracteres: con llama3.2 en local, peticiones más grandes superan el tiempo de espera de Ollama.</summary>
    MaxTextoPeticion = 4000;
    /// <summary>Caracteres repetidos al final de un trozo y al principio del siguiente.</summary>
    SolapeTrozo = 400;
    MaxPeticionesPorArchivo = 12;
    MaxTextoArchivo = MaxTextoPeticion * MaxPeticionesPorArchivo;
  public
    /// <summary>Mensaje de sistema: fija el formato JSON que debe devolver el modelo.</summary>
    class function Sistema: string; static;
    /// <summary>Texto de la petición: el trozo del documento.</summary>
    class function Peticion(const ATexto: string): string; static;
    /// <summary>
    /// Trozo que empieza en AInicio (1-based). Corta en el último salto de línea de la segunda mitad del trozo, si lo
    /// hay. ASiguiente es donde empieza el trozo siguiente: SolapeTrozo caracteres antes del final de este.
    /// </summary>
    class function Troceo(const ATexto: string; AInicio: Integer; out ASiguiente: Integer): string; static;
    /// <summary>
    /// Lee el objeto JSON de la respuesta del modelo, aunque venga rodeado de texto. Devuelve False si no hay
    /// ningún objeto JSON válido. Descarta las entidades sin nombre y las relaciones sin extremos.
    /// </summary>
    class function Interpretar(const ARespuesta: string; out AResultado: TExtraccionEntidades): Boolean; static;
    /// <summary>
    /// Extrae las entidades de los documentos pendientes del trabajo y devuelve cuántos archivos ha guardado. Si
    /// AContinuar devuelve False, para sin guardar el archivo en curso. Los errores del modelo se propagan.
    /// </summary>
    class function Generar(AConexion: TFDConnection; AChat: IProveedorChat; ATrabajoId: Integer;
      AContinuar: TFunc<Boolean>; AProgreso: TProc<string, Integer, Integer> = nil): Integer; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rafagas,
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  Data.DB,
  MiGuguel.Adaptadores.Interfaz,
  MiGuguel.Adaptadores.Registro,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Ramas,
  MiGuguel.Indexador.Codificacion;

const
  MaxNombre = 120;
  MaxTipo = 40;
  MaxRelacion = 60;
  TipoPorDefecto = 'otro';

type
  TArchivoPendiente = record
    Id: Integer;
    Ruta: string;
    Hash: string;
  end;

function Campo(AObjeto: TJSONObject; const AClave: string): string;
var
  LValor: TJSONValue;
begin
  LValor := AObjeto.GetValue(AClave);
  if LValor = nil then
    Result := ''
  else
    Result := Trim(LValor.Value);
end;

function YaExiste(const ANombre: string; AEntidades: TList<TEntidadExtraida>): Boolean;
var
  LEntidad: TEntidadExtraida;
begin
  Result := False;
  for LEntidad in AEntidades do
    if SameText(LEntidad.Nombre, ANombre) then
      Exit(True);
end;

class function TExtractorEntidades.Sistema: string;
begin
  Result := MiGuguel.Semantica.Prompts.TCatalogoPrompts.Texto(TCatalogoPrompts.Entidades);
end;

class function TExtractorEntidades.Peticion(const ATexto: string): string;
begin
  Result := 'Texto:' + sLineBreak + ATexto;
end;

class function TExtractorEntidades.Troceo(const ATexto: string; AInicio: Integer; out ASiguiente: Integer): string;
var
  LFin, LCorte, I: Integer;
begin
  LFin := AInicio + MaxTextoPeticion - 1;
  if LFin > Length(ATexto) then
    LFin := Length(ATexto);
  if LFin < Length(ATexto) then
  begin
    LCorte := 0;
    for I := LFin downto AInicio + MaxTextoPeticion div 2 do
      if ATexto[I] = #10 then
      begin
        LCorte := I;
        Break;
      end;
    if LCorte > 0 then
      LFin := LCorte;
  end;
  Result := Copy(ATexto, AInicio, LFin - AInicio + 1);
  if LFin >= Length(ATexto) then
    ASiguiente := Length(ATexto) + 1
  else
  begin
    ASiguiente := LFin + 1 - SolapeTrozo;
    if ASiguiente <= AInicio then
      ASiguiente := AInicio + 1;
  end;
end;

class function TExtractorEntidades.Interpretar(const ARespuesta: string; out AResultado: TExtraccionEntidades): Boolean;
var
  LInicio, LFin, I: Integer;
  LValor: TJSONValue;
  LObjeto: TJSONObject;
  LLista: TJSONArray;
  LEntidades: TList<TEntidadExtraida>;
  LRelaciones: TList<TRelacionExtraida>;
  LEntidad: TEntidadExtraida;
  LRelacion: TRelacionExtraida;
begin
  AResultado := Default(TExtraccionEntidades);
  Result := False;
  // El modelo a veces añade texto antes o después del JSON: se toma desde la primera llave hasta la última.
  LInicio := Pos('{', ARespuesta);
  LFin := LastDelimiter('}', ARespuesta);
  if (LInicio = 0) or (LFin < LInicio) then
    Exit;

  try
    LValor := TJSONObject.ParseJSONValue(Copy(ARespuesta, LInicio, LFin - LInicio + 1));
  except
    LValor := nil;
  end;
  if not (LValor is TJSONObject) then
  begin
    LValor.Free;
    Exit;
  end;

  LObjeto := TJSONObject(LValor);
  LEntidades := TList<TEntidadExtraida>.Create;
  LRelaciones := TList<TRelacionExtraida>.Create;
  try
    if LObjeto.GetValue('entidades') is TJSONArray then
    begin
      LLista := TJSONArray(LObjeto.GetValue('entidades'));
      for I := 0 to LLista.Count - 1 do
      begin
        if (LEntidades.Count >= TExtractorEntidades.MaxEntidades) or (not (LLista.Items[I] is TJSONObject)) then
          Continue;
        LEntidad.Nombre := Copy(Campo(TJSONObject(LLista.Items[I]), 'nombre'), 1, MaxNombre);
        LEntidad.Tipo := Copy(LowerCase(Campo(TJSONObject(LLista.Items[I]), 'tipo')), 1, MaxTipo);
        if LEntidad.Tipo = '' then
          LEntidad.Tipo := TipoPorDefecto;
        if (LEntidad.Nombre <> '') and (not YaExiste(LEntidad.Nombre, LEntidades)) then
          LEntidades.Add(LEntidad);
      end;
    end;

    if LObjeto.GetValue('relaciones') is TJSONArray then
    begin
      LLista := TJSONArray(LObjeto.GetValue('relaciones'));
      for I := 0 to LLista.Count - 1 do
      begin
        if (LRelaciones.Count >= TExtractorEntidades.MaxRelaciones) or (not (LLista.Items[I] is TJSONObject)) then
          Continue;
        LRelacion.Origen := Copy(Campo(TJSONObject(LLista.Items[I]), 'origen'), 1, MaxNombre);
        LRelacion.Relacion := Copy(Campo(TJSONObject(LLista.Items[I]), 'relacion'), 1, MaxRelacion);
        LRelacion.Destino := Copy(Campo(TJSONObject(LLista.Items[I]), 'destino'), 1, MaxNombre);
        if (LRelacion.Origen <> '') and (LRelacion.Relacion <> '') and (LRelacion.Destino <> '') then
          LRelaciones.Add(LRelacion);
      end;
    end;

    AResultado.Entidades := LEntidades.ToArray;
    AResultado.Relaciones := LRelaciones.ToArray;
    Result := True;
  finally
    LRelaciones.Free;
    LEntidades.Free;
    LObjeto.Free;
  end;
end;

/// <summary>Documentos del trabajo sin extracción o con el hash cambiado. El llamador no tiene el lock.</summary>
function LeerPendientes(AConexion: TFDConnection; ATrabajoId: Integer): TArray<TArchivoPendiente>;
var
  LConsulta: TFDQuery;
  LLista: TList<TArchivoPendiente>;
  LArchivo: TArchivoPendiente;
begin
  LLista := TList<TArchivoPendiente>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT a.id, a.ruta, COALESCE(a.hash, '''') FROM archivos a ' +
      'LEFT JOIN entidades_archivos ea ON ea.archivo_id = a.id ' +
      'WHERE a.trabajo_id = ? AND a.extension IN (''md'', ''txt'', ''docx'') ' +
      'AND (ea.archivo_id IS NULL OR ea.hash <> COALESCE(a.hash, '''')) ORDER BY a.id', [ATrabajoId]);
    while not LConsulta.Eof do
    begin
      LArchivo.Id := LConsulta.Fields[0].AsInteger;
      LArchivo.Ruta := LConsulta.Fields[1].AsString;
      LArchivo.Hash := LConsulta.Fields[2].AsString;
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

/// <summary>Texto del documento: los fragmentos de su adaptador si tiene, o el contenido del archivo si es texto.</summary>
function LeerTexto(const ARuta: string): string;
var
  LAdaptador: IAdaptadorFormato;
  LFragmentos: TArray<TFragmentoExtraido>;
  LFragmento: TFragmentoExtraido;
  LBytes: TBytes;
  LSalida: TStringBuilder;
begin
  LAdaptador := TAdaptadores.Obtener(Copy(ExtractFileExt(ARuta), 2, MaxInt));
  if LAdaptador <> nil then
  begin
    LFragmentos := LAdaptador.Extraer(ARuta);
    LSalida := TStringBuilder.Create;
    try
      for LFragmento in LFragmentos do
        LSalida.AppendLine(LFragmento.Texto);
      Result := LSalida.ToString;
    finally
      LSalida.Free;
    end;
  end
  else
  begin
    LBytes := TFile.ReadAllBytes(ARuta);
    TDetectorCodificacion.Detectar(LBytes, Result);
  end;
  Result := Copy(Result, 1, TExtractorEntidades.MaxTextoArchivo);
end;

/// <summary>
/// Texto del documento o False si no se puede leer. Un archivo que falla no debe parar a los demás: se queda
/// pendiente y se intenta en la siguiente indexación.
/// </summary>
function IntentarLeerTexto(const ARuta: string; out ATexto: string): Boolean;
begin
  Result := True;
  try
    ATexto := LeerTexto(ARuta);
  except
    Result := False;
  end;
end;

/// <summary>
/// Pide al modelo las entidades de cada trozo del documento y las junta sin repetidos. False si AContinuar
/// pidió parar a mitad.
/// </summary>
function ExtraerDeTexto(AChat: IProveedorChat; const ATexto: string; AContinuar: TFunc<Boolean>; ARafaga: IRafaga;
  AInforme: TProc<string>;
  out AResultado: TExtraccionEntidades): Boolean;
var
  LEntidades: TList<TEntidadExtraida>;
  LRelaciones: TList<TRelacionExtraida>;
  LParcial: TExtraccionEntidades;
  LRespuesta: string;
  LInicio, LSiguiente, LTrozo: Integer;
  LCronometro: TStopwatch;
  LEntidad: TEntidadExtraida;
  LRelacion: TRelacionExtraida;
begin
  AResultado := Default(TExtraccionEntidades);
  Result := True;
  LEntidades := TList<TEntidadExtraida>.Create;
  LRelaciones := TList<TRelacionExtraida>.Create;
  try
    LInicio := 1;
    LTrozo := 0;
    while (LInicio <= Length(ATexto)) and (LTrozo < TExtractorEntidades.MaxPeticionesPorArchivo) do
    begin
      if Assigned(AContinuar) and (not AContinuar()) then
        Exit(False);
      // Entre ráfagas se descansa (ResumenesRafaga); False si se canceló durante el descanso.
      if not ARafaga.Turno then
        Exit(False);
      // La llamada al modelo puede tardar: quien llama no tiene el lock en este punto.
      if Assigned(AInforme) then
        AInforme(TrF('trozo %d (llamando al modelo)', [LTrozo + 1]));
      LCronometro := TStopwatch.StartNew;
      LRespuesta := AChat.Responder(TExtractorEntidades.Sistema,
        TExtractorEntidades.Peticion(TExtractorEntidades.Troceo(ATexto, LInicio, LSiguiente)));
      if Assigned(AInforme) then
        AInforme(TrF('trozo %d listo en %d ms', [LTrozo + 1, LCronometro.ElapsedMilliseconds]));
      if TExtractorEntidades.Interpretar(LRespuesta, LParcial) then
      begin
        for LEntidad in LParcial.Entidades do
          if (LEntidades.Count < TExtractorEntidades.MaxEntidades) and (not YaExiste(LEntidad.Nombre, LEntidades)) then
            LEntidades.Add(LEntidad);
        for LRelacion in LParcial.Relaciones do
          if LRelaciones.Count < TExtractorEntidades.MaxRelaciones then
            LRelaciones.Add(LRelacion);
      end;
      LInicio := LSiguiente;
      Inc(LTrozo);
    end;
    AResultado.Entidades := LEntidades.ToArray;
    AResultado.Relaciones := LRelaciones.ToArray;
  finally
    LRelaciones.Free;
    LEntidades.Free;
  end;
end;

/// <summary>Último rowid insertado en la conexión. El llamador tiene el lock.</summary>
function UltimoId(AConexion: TFDConnection): Int64;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  try
    LConsulta.Connection := AConexion;
    LConsulta.Open('SELECT last_insert_rowid()');
    Result := LConsulta.Fields[0].AsLargeInt;
    LConsulta.Close;
  finally
    LConsulta.Free;
  end;
end;

/// <summary>
/// Sustituye las entidades del archivo por las extraídas. Las relaciones se guardan solo si sus dos extremos
/// están en la lista de entidades. Todo en una transacción.
/// </summary>
procedure GuardarExtraccion(AConexion: TFDConnection; const AArchivo: TArchivoPendiente; const AModelo: string;
  const AResultado: TExtraccionEntidades);
var
  LIds: TDictionary<string, Int64>;
  LEntidad: TEntidadExtraida;
  LRelacion: TRelacionExtraida;
  LOrigen, LDestino: Int64;
begin
  TFabricaConexiones.Bloquear;
  try
    // El archivo pudo quitarse del índice mientras el modelo respondía.
    if not TRamas.SigueArchivo(AConexion, AArchivo.Id) then
      Exit;
    LIds := TDictionary<string, Int64>.Create;
    try
      AConexion.StartTransaction;
      try
        AConexion.ExecSQL('DELETE FROM entidades_relaciones WHERE archivo_id = ?', [AArchivo.Id]);
        AConexion.ExecSQL('DELETE FROM entidades WHERE archivo_id = ?', [AArchivo.Id]);
        AConexion.ExecSQL('DELETE FROM entidades_archivos WHERE archivo_id = ?', [AArchivo.Id]);
        for LEntidad in AResultado.Entidades do
        begin
          AConexion.ExecSQL('INSERT INTO entidades (archivo_id, nombre, nombre_minusculas, tipo) VALUES (?, ?, ?, ?)',
            [AArchivo.Id, LEntidad.Nombre, LowerCase(LEntidad.Nombre), LEntidad.Tipo]);
          LIds.Add(LowerCase(LEntidad.Nombre), UltimoId(AConexion));
        end;
        for LRelacion in AResultado.Relaciones do
        begin
          if (not LIds.TryGetValue(LowerCase(LRelacion.Origen), LOrigen)) or
            (not LIds.TryGetValue(LowerCase(LRelacion.Destino), LDestino)) then
            Continue;
          AConexion.ExecSQL('INSERT INTO entidades_relaciones (archivo_id, origen_id, destino_id, relacion) ' +
            'VALUES (?, ?, ?, ?)', [AArchivo.Id, LOrigen, LDestino, LRelacion.Relacion]);
        end;
        AConexion.ExecSQL('INSERT INTO entidades_archivos (archivo_id, hash, modelo, fecha) VALUES (?, ?, ?, ?)',
          [AArchivo.Id, AArchivo.Hash, AModelo, FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
        AConexion.Commit;
      except
        AConexion.Rollback;
        raise;
      end;
    finally
      LIds.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TExtractorEntidades.Generar(AConexion: TFDConnection; AChat: IProveedorChat; ATrabajoId: Integer;
  AContinuar: TFunc<Boolean>; AProgreso: TProc<string, Integer, Integer>): Integer;
var
  LPendientes: TArray<TArchivoPendiente>;
  LArchivo: TArchivoPendiente;
  LTexto, LRuta: string;
  LHechas: Integer;
  LResultado: TExtraccionEntidades;
  LTarea: ITarea;
  LRafaga: IRafaga;
begin
  LTarea := TPerfil.Tarea('entidades', ATrabajoId);
  LRafaga := TRafagas.Chat(AContinuar);
  Result := 0;
  LHechas := 0;
  LPendientes := LeerPendientes(AConexion, ATrabajoId);
  if Assigned(AProgreso) then
    AProgreso('', 0, Integer(Length(LPendientes)));
  for LArchivo in LPendientes do
  begin
    if Assigned(AContinuar) and (not AContinuar()) then
      Break;
    if not IntentarLeerTexto(LArchivo.Ruta, LTexto) then
      Continue;
    LRuta := LArchivo.Ruta;
    if not ExtraerDeTexto(AChat, LTexto, AContinuar, LRafaga,
      procedure(AMensaje: string)
      begin
        TRegistro.Info('Entidades: ' + LRuta + ': ' + AMensaje);
        if Assigned(AProgreso) then
          AProgreso(LRuta + ' · ' + AMensaje, LHechas, Integer(Length(LPendientes)));
      end, LResultado) then
      Break;
    GuardarExtraccion(AConexion, LArchivo, AChat.NombreModelo, LResultado);
    Inc(Result);
    Inc(LHechas);
    if Assigned(AProgreso) then
      AProgreso(LArchivo.Ruta, Result, Integer(Length(LPendientes)));
  end;
end;

end.
