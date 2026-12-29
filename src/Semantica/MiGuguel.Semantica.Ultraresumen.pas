// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Semantica.Ultraresumen;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Semantica.Interfaces;

type
  /// <summary>
  /// Ultraresumen: resume cada carpeta a partir de los resúmenes de sus unidades y de sus subcarpetas, de abajo
  /// arriba. La carpeta raíz del trabajo queda con el resumen de todo el trabajo. Es incremental: la entrada de cada
  /// carpeta se identifica por su hash, y solo se vuelve a pedir al modelo si ese hash ha cambiado.
  /// Requiere los resúmenes de unidades (ResumenesActivos=1 y un modelo de chat).
  /// </summary>
  TGeneradorUltraresumen = class sealed
  public
    /// <summary>Mensaje de sistema que fija el estilo del ultraresumen.</summary>
    class function Sistema: string; static;
    /// <summary>Texto que se envía al modelo: la ruta de la carpeta y la lista de sus elementos con su resumen.</summary>
    class function Peticion(const ARuta, AEntradas: string): string; static;
    /// <summary>
    /// Parecido entre dos textos (0..1): palabras comunes sobre palabras distintas en total, sin distinguir mayúsculas.
    /// Dos textos vacíos valen 1. Sirve para no pedir al modelo la frase de cambio cuando el resumen apenas varía.
    /// </summary>
    class function Parecido(const AUno, ADos: string): Double; static;
    /// <summary>
    /// Resume las carpetas del trabajo de abajo arriba. Devuelve cuántos resúmenes ha guardado. AProgreso recibe
    /// (resumidas, total). No mantiene el lock mientras espera al modelo.
    /// </summary>
    class function Generar(AConexion: TFDConnection; AChat: IProveedorChat; ATrabajoId: Integer;
      AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer> = nil): Integer; static;
    /// <summary>Ultraresumen guardado de una carpeta, o vacío si no tiene. Toma el lock de la conexión compartida.</summary>
    class function Texto(ACarpetaId: Integer): string; static;
    /// <summary>Fecha «AAAA-MM-DDThh:nn:ss» en que se generó el ultraresumen de la carpeta, o vacío.</summary>
    class function Fecha(ACarpetaId: Integer): string; static;
    /// <summary>Id de la carpeta de un trabajo por su ruta (sin distinguir mayúsculas), o 0 si no existe.</summary>
    class function IdCarpeta(ATrabajoId: Integer; const ARuta: string): Integer; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Rutas,
  MiGuguel.Semantica.Prompts,
  MiGuguel.Nucleo.Perfil,
  MiGuguel.Nucleo.Rafagas,
  System.Classes,
  System.Generics.Collections,
  System.Hash,
  MiGuguel.Datos.Buzon,
  MiGuguel.Datos.Conexion,
  MiGuguel.Datos.Ramas,
  MiGuguel.Nucleo.Registro,
  MiGuguel.Semantica.Resumenes,
  System.Diagnostics;

const
  /// <summary>Tamaño máximo de la lista de elementos que se envía al modelo por carpeta.</summary>
  MaxEntradas = 6000;
  /// <summary>Con este parecido o más entre la versión anterior y la nueva, el cambio no merece una llamada al modelo.</summary>
  UmbralParecido = 0.9;
  /// <summary>Frase que se guarda en la historia cuando el cambio es menor; Relevante la reconoce como «sin cambio».</summary>
  CambioMenor = 'Sin cambio relevante (redacción casi idéntica).';

type
  TCarpetaUltra = record
    Id: Integer;
    Ruta: string;
  end;

/// <summary>Carpetas del trabajo, de las más profundas a la raíz: así cada carpeta ve ya resumidas sus subcarpetas.</summary>
function LeerCarpetas(AConexion: TFDConnection; ATrabajoId: Integer): TArray<TCarpetaUltra>;
var
  LConsulta: TFDQuery;
  LLista: TList<TCarpetaUltra>;
  LCarpeta: TCarpetaUltra;
begin
  LLista := TList<TCarpetaUltra>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT id, ruta FROM carpetas WHERE trabajo_id = ? ORDER BY LENGTH(ruta) DESC, ruta', [ATrabajoId]);
        while not LConsulta.Eof do
        begin
          LCarpeta.Id := LConsulta.Fields[0].AsInteger;
          LCarpeta.Ruta := LConsulta.Fields[1].AsString;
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
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

/// <summary>
/// Lista de la carpeta: primero sus unidades con su resumen, luego sus subcarpetas con su ultraresumen.
/// Vacía si la carpeta no tiene ningún resumen todavía.
/// </summary>
function Entradas(AConexion: TFDConnection; ACarpetaId: Integer): string;
var
  LConsulta: TFDQuery;
  LTexto: TStringBuilder;
begin
  LTexto := TStringBuilder.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT a.nombre, r.texto FROM archivos a JOIN resumenes r ON r.archivo_id = a.id ' +
          'WHERE a.carpeta_id = ? ORDER BY a.nombre', [ACarpetaId]);
        while (not LConsulta.Eof) and (LTexto.Length < MaxEntradas) do
        begin
          LTexto.AppendLine('- ' + LConsulta.Fields[0].AsString + ': ' + LConsulta.Fields[1].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;

      // Otra consulta: reutilizar el mismo TFDQuery con distinto número de parámetros da resultados vacíos.
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT k.nombre, rc.texto FROM carpetas k JOIN resumenes_carpetas rc ON rc.carpeta_id = k.id ' +
          'WHERE k.carpeta_padre_id = ? ORDER BY k.nombre', [ACarpetaId]);
        while (not LConsulta.Eof) and (LTexto.Length < MaxEntradas) do
        begin
          LTexto.AppendLine('- Subcarpeta ' + LConsulta.Fields[0].AsString + ': ' + LConsulta.Fields[1].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    Result := LTexto.ToString;
  finally
    LTexto.Free;
  end;
end;

/// <summary>Hash de la entrada guardado para la carpeta, o vacío si no tiene ultraresumen.</summary>
function HashGuardado(AConexion: TFDConnection; ACarpetaId: Integer): string;
var
  LConsulta: TFDQuery;
begin
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := AConexion;
      LConsulta.Open('SELECT entradas_hash FROM resumenes_carpetas WHERE carpeta_id = ?', [ACarpetaId]);
      if LConsulta.Eof then
        Result := ''
      else
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure GuardarUltraresumen(AConexion: TFDConnection; ATrabajoId, ACarpetaId: Integer; const AModelo, ATexto,
  AHash: string);
begin
  TFabricaConexiones.Bloquear;
  try
    // La carpeta pudo quitarse del índice mientras el modelo respondía.
    if not TRamas.SigueCarpeta(AConexion, ACarpetaId) then
      Exit;
    AConexion.ExecSQL('INSERT OR REPLACE INTO resumenes_carpetas (carpeta_id, trabajo_id, modelo, texto, entradas_hash, ' +
      'fecha) VALUES (?, ?, ?, ?, ?, ?)',
      [ACarpetaId, ATrabajoId, AModelo, ATexto, AHash, FormatDateTime('yyyy-mm-dd"T"hh:nn:ss', Now)]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

/// <summary>Texto y fecha del ultraresumen guardado de la carpeta. Vacío si no tiene.</summary>
function TextoAnterior(ACarpetaId: Integer; out AFecha: string): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  AFecha := '';
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT texto, fecha FROM resumenes_carpetas WHERE carpeta_id = ?', [ACarpetaId]);
      if not LConsulta.Eof then
      begin
        Result := LConsulta.Fields[0].AsString;
        AFecha := LConsulta.Fields[1].AsString;
      end;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

procedure GuardarHistorial(AConexion: TFDConnection; ATrabajoId, ACarpetaId: Integer; const ATexto, ACambio, AModelo,
  AFecha: string);
begin
  TFabricaConexiones.Bloquear;
  try
    if not TRamas.SigueCarpeta(AConexion, ACarpetaId) then
      Exit;
    AConexion.ExecSQL('INSERT INTO resumenes_carpetas_historial (carpeta_id, trabajo_id, texto, cambio, modelo, fecha) ' +
      'VALUES (?, ?, ?, ?, ?, ?)', [ACarpetaId, ATrabajoId, ATexto, ACambio, AModelo, AFecha]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

/// <summary>Frase del modelo sobre lo que cambió entre dos versiones. Vacío si el modelo no responde.</summary>
function CambioEntre(AChat: IProveedorChat; const AAnterior, ANuevo: string): string;
begin
  try
    Result := TGeneradorResumenes.Limpiar(AChat.Responder(
      TCatalogoPrompts.Texto(TCatalogoPrompts.UltraresumenComparar),
      'Resumen anterior: ' + AAnterior + sLineBreak + 'Resumen nuevo: ' + ANuevo));
  except
    on E: Exception do
      Result := '';
  end;
end;

function Relevante(const ACambio: string): Boolean;
var
  LMinusculas: string;
begin
  LMinusculas := LowerCase(ACambio);
  Result := (Trim(LMinusculas) <> '') and (Pos('sin cambio', LMinusculas) = 0) and
    (Pos('no hay cambio', LMinusculas) = 0) and (Pos('no ha cambiado', LMinusculas) = 0) and
    (Pos('no cambia', LMinusculas) = 0);
end;

/// <summary>Avisa por el buzón a cada sesión suscrita a la carpeta. Un fallo al avisar no para la generación.</summary>
procedure NotificarDeriva(AConexion: TFDConnection; ACarpetaId: Integer; const ARuta, ACambio: string);
var
  LConsulta: TFDQuery;
  LSesiones: TList<string>;
  LSesion: string;
begin
  LSesiones := TList<string>.Create;
  try
    TFabricaConexiones.Bloquear;
    try
      LConsulta := TFDQuery.Create(nil);
      try
        LConsulta.Connection := AConexion;
        LConsulta.Open('SELECT sesion FROM suscripciones_carpeta WHERE carpeta_id = ? ORDER BY sesion', [ACarpetaId]);
        while not LConsulta.Eof do
        begin
          LSesiones.Add(LConsulta.Fields[0].AsString);
          LConsulta.Next;
        end;
        LConsulta.Close;
      finally
        LConsulta.Free;
      end;
    finally
      TFabricaConexiones.Desbloquear;
    end;
    for LSesion in LSesiones do
      try
        TBuzon.Enviar('miguguel', LSesion, 'Ha cambiado el significado de la carpeta ' + ARuta + ': ' + ACambio);
      except
        on E: Exception do
          ;
      end;
  finally
    LSesiones.Free;
  end;
end;

procedure BorrarUltraresumen(AConexion: TFDConnection; ACarpetaId: Integer);
begin
  TFabricaConexiones.Bloquear;
  try
    AConexion.ExecSQL('DELETE FROM resumenes_carpetas WHERE carpeta_id = ?', [ACarpetaId]);
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TGeneradorUltraresumen.Texto(ACarpetaId: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT texto FROM resumenes_carpetas WHERE carpeta_id = ?', [ACarpetaId]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TGeneradorUltraresumen.Fecha(ACarpetaId: Integer): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT fecha FROM resumenes_carpetas WHERE carpeta_id = ?', [ACarpetaId]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsString;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TGeneradorUltraresumen.IdCarpeta(ATrabajoId: Integer; const ARuta: string): Integer;
var
  LConsulta: TFDQuery;
begin
  Result := 0;
  TFabricaConexiones.Bloquear;
  try
    LConsulta := TFDQuery.Create(nil);
    try
      LConsulta.Connection := TFabricaConexiones.Conexion;
      LConsulta.Open('SELECT id FROM carpetas WHERE trabajo_id = ? AND ruta_minusculas = ?',
        [ATrabajoId, TRutas.Minusculas(ExcludeTrailingPathDelimiter(ARuta))]);
      if not LConsulta.Eof then
        Result := LConsulta.Fields[0].AsInteger;
      LConsulta.Close;
    finally
      LConsulta.Free;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TGeneradorUltraresumen.Sistema: string;
begin
  Result := MiGuguel.Semantica.Prompts.TCatalogoPrompts.Texto(TCatalogoPrompts.ResumenCarpeta);
end;

class function TGeneradorUltraresumen.Peticion(const ARuta, AEntradas: string): string;
begin
  Result := 'Carpeta: ' + ARuta + sLineBreak + 'Contenido (cada elemento con su resumen):' + sLineBreak + AEntradas;
end;

class function TGeneradorUltraresumen.Parecido(const AUno, ADos: string): Double;
var
  LA, LB, LUnion: TDictionary<string, Boolean>;
  LPalabra: string;
  LComunes: Integer;

  function Palabras(const ATexto: string): TDictionary<string, Boolean>;
  var
    LTrozo: string;
  begin
    Result := TDictionary<string, Boolean>.Create;
    for LTrozo in LowerCase(ATexto).Split([' ', #9, #10, #13, ',', '.', ';', ':', '(', ')', '"', '«', '»']) do
      if LTrozo <> '' then
        Result.AddOrSetValue(LTrozo, True);
  end;

begin
  LA := Palabras(AUno);
  LB := Palabras(ADos);
  LUnion := TDictionary<string, Boolean>.Create;
  try
    LComunes := 0;
    for LPalabra in LA.Keys do
    begin
      LUnion.AddOrSetValue(LPalabra, True);
      if LB.ContainsKey(LPalabra) then
        Inc(LComunes);
    end;
    for LPalabra in LB.Keys do
      LUnion.AddOrSetValue(LPalabra, True);
    if LUnion.Count = 0 then
      Result := 1
    else
      Result := LComunes / LUnion.Count;
  finally
    LUnion.Free;
    LB.Free;
    LA.Free;
  end;
end;

class function TGeneradorUltraresumen.Generar(AConexion: TFDConnection; AChat: IProveedorChat; ATrabajoId: Integer;
  AContinuar: TFunc<Boolean>; AProgreso: TProc<Integer, Integer>): Integer;
var
  LCarpetas: TArray<TCarpetaUltra>;
  LCarpeta: TCarpetaUltra;
  LEntradas, LHash, LResumen, LAnterior, LFechaAnterior, LCambio: string;
  I, LOmitidas, LSinEntradas: Integer;
  LTarea: ITarea;
  LReloj, LCronometro: TStopwatch;
  LMsModelo: Double;
  LRafaga: IRafaga;
begin
  LTarea := TPerfil.Tarea('resumenes.ultraresumen', ATrabajoId);
  LRafaga := TRafagas.Chat(AContinuar);
  LReloj := TStopwatch.StartNew;
  LOmitidas := 0;
  LSinEntradas := 0;
  Result := 0;
  LCarpetas := LeerCarpetas(AConexion, ATrabajoId);
  for I := 0 to Integer(High(LCarpetas)) do
  begin
    if Assigned(AContinuar) and not AContinuar() then
      Break;
    LCarpeta := LCarpetas[I];
    LEntradas := Entradas(AConexion, LCarpeta.Id);
    if LEntradas = '' then
    begin
      // Sin resúmenes debajo: no hay nada que resumir, y se quita el que pudiera quedar de antes.
      BorrarUltraresumen(AConexion, LCarpeta.Id);
      Inc(LSinEntradas);
      Continue;
    end;

    LHash := THashSHA2.GetHashString(LEntradas);
    if HashGuardado(AConexion, LCarpeta.Id) = LHash then
    begin
      Inc(LOmitidas);
      Continue;
    end;

    // Entre ráfagas se descansa (ResumenesRafaga); si se cancela durante el descanso, se para.
    if not LRafaga.Turno then
      Break;
    // La llamada al modelo va sin lock: puede tardar mucho.
    LCronometro := TStopwatch.StartNew;
    LResumen := TGeneradorResumenes.Limpiar(AChat.Responder(Sistema, Peticion(LCarpeta.Ruta, LEntradas)));
    LMsModelo := LCronometro.Elapsed.TotalMilliseconds;
    TPerfil.Registrar('ultraresumen.modelo', LMsModelo);
    // La versión que se reemplaza pasa a la historia, con la frase de lo que cambió hasta la nueva.
    LAnterior := TextoAnterior(LCarpeta.Id, LFechaAnterior);
    if (LAnterior <> '') and (LAnterior <> LResumen) then
    begin
      if Parecido(LAnterior, LResumen) >= UmbralParecido then
        LCambio := CambioMenor
      else if LRafaga.Turno then
        LCambio := CambioEntre(AChat, LAnterior, LResumen)
      else
        LCambio := '';
      GuardarHistorial(AConexion, ATrabajoId, LCarpeta.Id, LAnterior, LCambio, AChat.NombreModelo, LFechaAnterior);
      if Relevante(LCambio) then
        NotificarDeriva(AConexion, LCarpeta.Id, LCarpeta.Ruta, LCambio);
    end;
    GuardarUltraresumen(AConexion, ATrabajoId, LCarpeta.Id, AChat.NombreModelo, LResumen, LHash);
    Inc(Result);
    TRegistro.Info(Format('ultraresumen: %s | entradas %d car. | modelo %.0f ms | resumen %d car.',
      [LCarpeta.Ruta, Length(LEntradas), LMsModelo, Length(LResumen)]));
    if Assigned(AProgreso) then
      AProgreso(I + 1, Integer(Length(LCarpetas)));
  end;
  TRegistro.Info(Format('ultraresumen: %d carpetas resumidas, %d omitidas sin cambios, %d sin resúmenes debajo, %.1f s en total',
    [Result, LOmitidas, LSinEntradas, LReloj.Elapsed.TotalSeconds]));
end;

end.
