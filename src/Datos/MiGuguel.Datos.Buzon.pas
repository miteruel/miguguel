// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Datos.Buzon;

interface

type
  /// <summary>Un mensaje del buzón de una sesión de IA.</summary>
  TMensajeBuzon = record
    Id: Integer;
    /// <summary>Nombre que la sesión emisora declaró. No está autenticado: cualquier cliente local puede usar cualquier nombre.</summary>
    Origen: string;
    Cuerpo: string;
    Creado: string;
    /// <summary>False si el mensaje era nuevo cuando se leyó el buzón.</summary>
    Leido: Boolean;
    /// <summary>Id del mensaje al que responde, o 0 si no responde a ninguno.</summary>
    EnRespuestaA: Integer;
  end;

  /// <summary>Una sesión que figura en el buzón: registrada con registrar_sesion, o solo conocida por haber escrito o recibido.</summary>
  TParticipanteBuzon = record
    Nombre: string;
    /// <summary>claude, codex...; vacío si no está registrada.</summary>
    Tipo: string;
    Proyecto: string;
    /// <summary>Última vez que registró, envió o leyó, «AAAA-MM-DD hh:nn:ss». Vacío si no está registrada.</summary>
    Actividad: string;
    /// <summary>Mensajes de su buzón que aún no ha leído.</summary>
    SinLeer: Integer;
    Registrada: Boolean;
    /// <summary>True si la sesión tiene token: enviar como ella y leer su buzón exigen pasarlo.</summary>
    Protegida: Boolean;
  end;

  /// <summary>
  /// Buzón de mensajes entre sesiones de IA. Cada nombre tiene su buzón; no hace falta registrarlo, existe desde
  /// el primer mensaje. Cada buzón conserva los últimos MaximoMensajes; al pasar el límite se descartan los más
  /// antiguos. Las sesiones pueden registrarse (Registrar) con su tipo y proyecto para que se vea quién es quién y
  /// para que dos no usen el mismo nombre a la vez. Cada método toma el lock de la conexión compartida.
  /// </summary>
  TBuzon = class sealed
  strict private
    class var FTokens: Boolean;
  public const
    MaximoMensajes = 200;
    MaximoCaracteres = 20000;
    MaximoLongitudNombre = 40;
    MaximoLongitudProyecto = 80;
    /// <summary>Nombre con el que la web escribe en el buzón: la persona, no una sesión de IA.</summary>
    NombreHumano = 'humano';
    /// <summary>Minutos sin actividad a partir de los cuales una sesión registrada se da por libre.</summary>
    MinutosActiva = 15;
  public
    /// <summary>Nombre en minúsculas y sin espacios de los extremos.</summary>
    class function Normalizar(const ANombre: string): string; static;
    /// <summary>1 a 40 caracteres: letras sin acento, números, guion, punto o guion bajo.</summary>
    class function NombreValido(const ANombre: string): Boolean; static;
    /// <summary>
    /// Deja el mensaje en el buzón del destino. AEnRespuestaA es el id del mensaje al que responde (0: ninguno).
    /// Anota la actividad del remitente si está registrado. Lanza EArgumentException si algo no es válido.
    /// </summary>
    class procedure Enviar(const AOrigen, ADestino, ACuerpo: string; AEnRespuestaA: Integer = 0); static;
    /// <summary>
    /// Mensajes del buzón, del más antiguo al más nuevo. Con ATodos=False solo los nuevos. Después de leerlos
    /// quedan marcados como leídos.
    /// </summary>
    class function Leer(const ANombre: string; ATodos: Boolean): TArray<TMensajeBuzon>; static;
    /// <summary>Nombres que han enviado o recibido algún mensaje, en orden alfabético.</summary>
    class function Participantes: TArray<string>; static;
    /// <summary>Los últimos ALimite mensajes, del más antiguo al más nuevo, leídos o no. No los marca como leídos.</summary>
    class function Ultimos(const ANombre: string; ALimite: Integer): TArray<TMensajeBuzon>; static;

    /// <summary>
    /// Registra una sesión con su tipo y proyecto. Si otra sesión registrada con ese nombre ha tenido actividad hace
    /// menos de MinutosActiva minutos y ARetomar es False, no la toca: devuelve False y en AAviso quién la usa. Con
    /// ARetomar, o si estaba libre, la deja a nombre de quien llama y devuelve True.
    /// </summary>
    class function Registrar(const ANombre, ATipo, AProyecto: string; ARetomar: Boolean; const AToken: string;
      out ATokenNuevo, AAviso: string): Boolean; static;
    /// <summary>
    /// Con True (por defecto en el servidor), una sesión que se registra recibe un token y enviar como ella o leer su
    /// buzón lo exige. Las sesiones sin token (sin registrar, o registradas antes) siguen abiertas.
    /// </summary>
    class procedure FijarTokens(AActivo: Boolean); static;
    class function TokensActivos: Boolean; static;
    /// <summary>True si el nombre puede usarse con ese token: no tiene token, o es el suyo. Siempre True con los tokens apagados.</summary>
    class function Autoriza(const ANombre, AToken: string): Boolean; static;
    /// <summary>True si el nombre está registrado con token.</summary>
    class function EstaProtegida(const ANombre: string): Boolean; static;
    /// <summary>True si el nombre está registrado o ya ha escrito o recibido algún mensaje.</summary>
    class function EsConocido(const ANombre: string): Boolean; static;
    /// <summary>True si el nombre está registrado con Registrar.</summary>
    class function EstaRegistrada(const ANombre: string): Boolean; static;
    /// <summary>Hasta ALimite nombres conocidos que se parecen a ANombre (por si lo escribió mal), los más cercanos primero.</summary>
    class function Parecidos(const ANombre: string; ALimite: Integer): TArray<string>; static;
    /// <summary>Todas las sesiones registradas y los nombres conocidos, con su tipo, proyecto, actividad y mensajes sin leer.</summary>
    class function Resumen: TArray<TParticipanteBuzon>; static;
    /// <summary>
    /// Quién escribió el mensaje AId, si estaba dirigido a AQuien o lo escribió AQuien. False si no existe o no es de
    /// esa conversación. Sirve para validar y completar una respuesta.
    /// </summary>
    class function RemitenteDeLaConversacion(AId: Integer; const AQuien: string; out AOtro: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.DateUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.SysUtils,
  FireDAC.Comp.Client,
  MiGuguel.Datos.Conexion;

const
  MaximoParticipantes = 200;
  FormatoFecha = 'yyyy-mm-dd hh:nn:ss';

function Min3(A, B, C: Integer): Integer;
begin
  Result := A;
  if B < Result then
    Result := B;
  if C < Result then
    Result := C;
end;

/// <summary>Huella (SHA-256) de un token: es lo único que se guarda de él.</summary>
function HuellaDe(const AToken: string): string;
begin
  Result := THashSHA2.GetHashString(AToken);
end;

/// <summary>Token nuevo: 64 caracteres hexadecimales sacados de dos GUID aleatorios.</summary>
function NuevoToken: string;
begin
  Result := LowerCase(StringReplace(StringReplace(StringReplace(TGUID.NewGuid.ToString + TGUID.NewGuid.ToString, '{', '', [rfReplaceAll]), '}', '', [rfReplaceAll]), '-', '', [rfReplaceAll]));
end;

/// <summary>Huella del token de una sesión registrada, o vacío si no tiene.</summary>
function PrimerHuella(const ANombre: string): string;
var
  LConsulta: TFDQuery;
begin
  Result := '';
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT COALESCE(token_hash, '''') FROM sesiones WHERE nombre = ?', [ANombre]);
    if not LConsulta.Eof then
      Result := LConsulta.Fields[0].AsString;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

/// <summary>Distancia de edición entre dos textos: cuántos caracteres hay que cambiar, quitar o añadir.</summary>
function Distancia(const A, B: string): Integer;
var
  LAnterior, LActual: TArray<Integer>;
  I, J, LCoste: Integer;
begin
  SetLength(LAnterior, Length(B) + 1);
  SetLength(LActual, Length(B) + 1);
  for J := 0 to Length(B) do
    LAnterior[J] := J;
  for I := 1 to Length(A) do
  begin
    LActual[0] := I;
    for J := 1 to Length(B) do
    begin
      if A[I] = B[J] then
        LCoste := 0
      else
        LCoste := 1;
      LActual[J] := Min3(LAnterior[J] + 1, LActual[J - 1] + 1, LAnterior[J - 1] + LCoste);
    end;
    LAnterior := Copy(LActual);
  end;
  Result := LAnterior[Length(B)];
end;

class function TBuzon.Normalizar(const ANombre: string): string;
begin
  Result := LowerCase(Trim(ANombre));
end;

class function TBuzon.NombreValido(const ANombre: string): Boolean;
var
  LCaracter: Char;
begin
  Result := (ANombre <> '') and (Length(ANombre) <= MaximoLongitudNombre);
  if not Result then
    Exit;
  for LCaracter in ANombre do
    if not CharInSet(LCaracter, ['a'..'z', '0'..'9', '-', '_', '.']) then
      Exit(False);
end;

class procedure TBuzon.Enviar(const AOrigen, ADestino, ACuerpo: string; AEnRespuestaA: Integer);
var
  LOrigen, LDestino: string;
begin
  LOrigen := Normalizar(AOrigen);
  LDestino := Normalizar(ADestino);
  if not NombreValido(LOrigen) then
    raise EArgumentException.Create(Tr('Nombre de remitente no válido: usa de 1 a 40 letras sin acento, números, ' +
      'guiones, puntos o guiones bajos.'));
  if not NombreValido(LDestino) then
    raise EArgumentException.Create(Tr('Nombre de destino no válido: usa de 1 a 40 letras sin acento, números, ' +
      'guiones, puntos o guiones bajos.'));
  if Trim(ACuerpo) = '' then
    raise EArgumentException.Create(Tr('El mensaje está vacío.'));
  if Length(ACuerpo) > MaximoCaracteres then
    raise EArgumentException.Create(TrF('El mensaje supera los %d caracteres.', [MaximoCaracteres]));

  TFabricaConexiones.Bloquear;
  try
    TFabricaConexiones.Conexion.StartTransaction;
    try
      // Sin respuesta no se pasa el parámetro: un Null sin tipo no lo admite FireDAC.
      if AEnRespuestaA > 0 then
        TFabricaConexiones.Conexion.ExecSQL(
          'INSERT INTO buzon (origen, destino, cuerpo, creado, en_respuesta_a) VALUES (?, ?, ?, ?, ?)',
          [LOrigen, LDestino, ACuerpo, FormatDateTime(FormatoFecha, Now), AEnRespuestaA])
      else
        TFabricaConexiones.Conexion.ExecSQL('INSERT INTO buzon (origen, destino, cuerpo, creado) VALUES (?, ?, ?, ?)',
          [LOrigen, LDestino, ACuerpo, FormatDateTime(FormatoFecha, Now)]);
      // Se descartan los más antiguos que pasen del límite del buzón.
      TFabricaConexiones.Conexion.ExecSQL('DELETE FROM buzon WHERE destino = ? AND id NOT IN ' +
        '(SELECT id FROM buzon WHERE destino = ? ORDER BY id DESC LIMIT ' + IntToStr(MaximoMensajes) + ')',
        [LDestino, LDestino]);
      // Quien envía está activo: si está registrado, se anota.
      TFabricaConexiones.Conexion.ExecSQL('UPDATE sesiones SET actividad = ? WHERE nombre = ?',
        [FormatDateTime(FormatoFecha, Now), LOrigen]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
  finally
    TFabricaConexiones.Desbloquear;
  end;
end;

class function TBuzon.Leer(const ANombre: string; ATodos: Boolean): TArray<TMensajeBuzon>;
var
  LDestino, LSql, LAhora: string;
  LConsulta: TFDQuery;
  LLista: TList<TMensajeBuzon>;
  LMensaje: TMensajeBuzon;
begin
  LDestino := Normalizar(ANombre);
  if not NombreValido(LDestino) then
    raise EArgumentException.Create(Tr('Nombre de buzón no válido.'));
  LAhora := FormatDateTime(FormatoFecha, Now);
  LLista := TList<TMensajeBuzon>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LSql := 'SELECT id, origen, cuerpo, creado, leido, COALESCE(en_respuesta_a, 0) FROM buzon WHERE destino = ?';
    if not ATodos then
      LSql := LSql + ' AND leido IS NULL';
    LConsulta.Open(LSql + ' ORDER BY id LIMIT ' + IntToStr(MaximoMensajes), [LDestino]);
    while not LConsulta.Eof do
    begin
      LMensaje.Id := LConsulta.Fields[0].AsInteger;
      LMensaje.Origen := LConsulta.Fields[1].AsString;
      LMensaje.Cuerpo := LConsulta.Fields[2].AsString;
      LMensaje.Creado := LConsulta.Fields[3].AsString;
      LMensaje.Leido := not LConsulta.Fields[4].IsNull;
      LMensaje.EnRespuestaA := LConsulta.Fields[5].AsInteger;
      LLista.Add(LMensaje);
      LConsulta.Next;
    end;
    LConsulta.Close;

    // Lo que se ha devuelto queda leído: solo hasta el último id devuelto, para no marcar lo que llegue después.
    TFabricaConexiones.Conexion.StartTransaction;
    try
      if LLista.Count > 0 then
        TFabricaConexiones.Conexion.ExecSQL('UPDATE buzon SET leido = ? WHERE destino = ? AND leido IS NULL AND id <= ?',
          [LAhora, LDestino, LLista[LLista.Count - 1].Id]);
      // Quien lee está activo: si está registrado, se anota.
      TFabricaConexiones.Conexion.ExecSQL('UPDATE sesiones SET actividad = ? WHERE nombre = ?', [LAhora, LDestino]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TBuzon.Ultimos(const ANombre: string; ALimite: Integer): TArray<TMensajeBuzon>;
var
  LDestino: string;
  LConsulta: TFDQuery;
  LLista: TList<TMensajeBuzon>;
  LMensaje: TMensajeBuzon;
  I: Integer;
begin
  LDestino := Normalizar(ANombre);
  if not NombreValido(LDestino) then
    raise EArgumentException.Create(Tr('Nombre de buzón no válido.'));
  LLista := TList<TMensajeBuzon>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT id, origen, cuerpo, creado, leido, COALESCE(en_respuesta_a, 0) FROM buzon WHERE destino = ? ' +
      'ORDER BY id DESC LIMIT ' + IntToStr(ALimite), [LDestino]);
    while not LConsulta.Eof do
    begin
      LMensaje.Id := LConsulta.Fields[0].AsInteger;
      LMensaje.Origen := LConsulta.Fields[1].AsString;
      LMensaje.Cuerpo := LConsulta.Fields[2].AsString;
      LMensaje.Creado := LConsulta.Fields[3].AsString;
      LMensaje.Leido := not LConsulta.Fields[4].IsNull;
      LMensaje.EnRespuestaA := LConsulta.Fields[5].AsInteger;
      LLista.Add(LMensaje);
      LConsulta.Next;
    end;
    LConsulta.Close;
    // La consulta va del más nuevo al más antiguo; se devuelve al revés.
    for I := 0 to Integer(LLista.Count) div 2 - 1 do
    begin
      LMensaje := LLista[I];
      LLista[I] := LLista[Integer(LLista.Count) - 1 - I];
      LLista[Integer(LLista.Count) - 1 - I] := LMensaje;
    end;
    Result := LLista.ToArray;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
    LLista.Free;
  end;
end;

class function TBuzon.Participantes: TArray<string>;
var
  LConsulta: TFDQuery;
  LLista: TList<string>;
begin
  LLista := TList<string>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT origen FROM buzon UNION SELECT destino FROM buzon ORDER BY 1 LIMIT ' +
      IntToStr(MaximoParticipantes));
    while not LConsulta.Eof do
    begin
      LLista.Add(LConsulta.Fields[0].AsString);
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

class function TBuzon.Registrar(const ANombre, ATipo, AProyecto: string; ARetomar: Boolean; const AToken: string;
  out ATokenNuevo, AAviso: string): Boolean;
var
  LNombre, LTipo, LProyecto, LAhora, LLimite, LHashActual, LHashNuevo: string;
  LConsulta: TFDQuery;
  LOcupada, LTokenValido: Boolean;
  LTipoActual, LProyectoActual, LActividad: string;
begin
  AAviso := '';
  ATokenNuevo := '';
  LNombre := Normalizar(ANombre);
  LTipo := Normalizar(ATipo);
  LProyecto := Trim(AProyecto);
  if not NombreValido(LNombre) then
    raise EArgumentException.Create(Tr('Nombre de sesión no válido: usa de 1 a 40 letras sin acento, números, guiones, ' +
      'puntos o guiones bajos.'));
  if Length(LTipo) > MaximoLongitudNombre then
    raise EArgumentException.Create(TrF('El tipo no puede pasar de %d caracteres.', [MaximoLongitudNombre]));
  if Length(LProyecto) > MaximoLongitudProyecto then
    raise EArgumentException.Create(TrF('El proyecto no puede pasar de %d caracteres.', [MaximoLongitudProyecto]));
  LAhora := FormatDateTime(FormatoFecha, Now);
  LLimite := FormatDateTime(FormatoFecha, IncMinute(Now, -MinutosActiva));

  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.Bloquear;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT tipo, proyecto, actividad, COALESCE(token_hash, '''') FROM sesiones WHERE nombre = ?', [LNombre]);
    LOcupada := False;
    LTipoActual := '';
    LProyectoActual := '';
    LActividad := '';
    LHashActual := '';
    if not LConsulta.Eof then
    begin
      LTipoActual := LConsulta.Fields[0].AsString;
      LProyectoActual := LConsulta.Fields[1].AsString;
      LActividad := LConsulta.Fields[2].AsString;
      LHashActual := LConsulta.Fields[3].AsString;
      LOcupada := LActividad >= LLimite;
    end;
    LConsulta.Close;
    LTokenValido := (AToken <> '') and (LHashActual <> '') and (HuellaDe(AToken) = LHashActual);

    if LOcupada and (LHashActual <> '') and (not LTokenValido) then
    begin
      // Una sesión activa con token solo la vuelve a registrar quien lo tiene: retomar=true no basta.
      AAviso := TrF('El nombre «%s» lo usa una sesión activa (tipo «%s», proyecto «%s», última actividad %s) y está ' +
        'protegido con token. Si eres tú, pasa tu token. Si lo perdiste, espera %d minutos sin actividad para registrarlo ' +
        'de nuevo, o elige otro nombre.', [LNombre, LTipoActual, LProyectoActual, LActividad, MinutosActiva]);
      Exit(False);
    end;
    if LOcupada and (LHashActual = '') and (not ARetomar) then
    begin
      AAviso := TrF('El nombre «%s» lo usa otra sesión registrada (tipo «%s», proyecto «%s», última actividad %s). Elige ' +
        'otro nombre; si eres tú de nuevo, por ejemplo tras perder el contexto, repite con retomar=true.',
        [LNombre, LTipoActual, LProyectoActual, LActividad]);
      Exit(False);
    end;

    // Con el token válido se conserva el que ya tenía; si no, y si los tokens están activos, se emite uno nuevo.
    if LTokenValido then
    begin
      ATokenNuevo := AToken;
      LHashNuevo := LHashActual;
    end
    else if FTokens then
    begin
      ATokenNuevo := NuevoToken;
      LHashNuevo := HuellaDe(ATokenNuevo);
    end
    else
      LHashNuevo := '';

    TFabricaConexiones.Conexion.StartTransaction;
    try
      TFabricaConexiones.Conexion.ExecSQL('INSERT OR IGNORE INTO sesiones (nombre, tipo, proyecto, registrada, actividad) ' +
        'VALUES (?, ?, ?, ?, ?)', [LNombre, LTipo, LProyecto, LAhora, LAhora]);
      if LHashNuevo <> '' then
        TFabricaConexiones.Conexion.ExecSQL(
          'UPDATE sesiones SET tipo = ?, proyecto = ?, actividad = ?, token_hash = ? WHERE nombre = ?',
          [LTipo, LProyecto, LAhora, LHashNuevo, LNombre])
      else
        TFabricaConexiones.Conexion.ExecSQL(
          'UPDATE sesiones SET tipo = ?, proyecto = ?, actividad = ?, token_hash = NULL WHERE nombre = ?',
          [LTipo, LProyecto, LAhora, LNombre]);
      TFabricaConexiones.Conexion.Commit;
    except
      TFabricaConexiones.Conexion.Rollback;
      raise;
    end;
    Result := True;
  finally
    TFabricaConexiones.Desbloquear;
    LConsulta.Free;
  end;
end;

class function TBuzon.Autoriza(const ANombre, AToken: string): Boolean;
var
  LHash: string;
begin
  Result := True;
  if not FTokens then
    Exit;
  LHash := PrimerHuella(Normalizar(ANombre));
  // Sin token registrado (nombre sin registrar, o registrado antes de que hubiera tokens) el buzón sigue abierto.
  if LHash = '' then
    Exit;
  Result := (AToken <> '') and (HuellaDe(AToken) = LHash);
end;

class procedure TBuzon.FijarTokens(AActivo: Boolean);
begin
  FTokens := AActivo;
end;

class function TBuzon.TokensActivos: Boolean;
begin
  Result := FTokens;
end;

class function TBuzon.EstaProtegida(const ANombre: string): Boolean;
begin
  Result := PrimerHuella(Normalizar(ANombre)) <> '';
end;

class function TBuzon.EsConocido(const ANombre: string): Boolean;
var
  LNombre: string;
  LConsulta: TFDQuery;
begin
  LNombre := Normalizar(ANombre);
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT 1 FROM sesiones WHERE nombre = ? UNION SELECT 1 FROM buzon WHERE origen = ? OR destino = ? ' +
      'LIMIT 1', [LNombre, LNombre, LNombre]);
    Result := not LConsulta.Eof;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

class function TBuzon.EstaRegistrada(const ANombre: string): Boolean;
var
  LConsulta: TFDQuery;
begin
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT 1 FROM sesiones WHERE nombre = ?', [Normalizar(ANombre)]);
    Result := not LConsulta.Eof;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

class function TBuzon.Parecidos(const ANombre: string; ALimite: Integer): TArray<string>;
type
  TCandidato = record
    Nombre: string;
    Distancia: Integer;
  end;
var
  LNombre, LOtro: string;
  LCandidatos: TList<TCandidato>;
  LCandidato: TCandidato;
  LResultado: TList<string>;
  LParticipante: TParticipanteBuzon;
  I: Integer;
begin
  LNombre := Normalizar(ANombre);
  LCandidatos := TList<TCandidato>.Create;
  LResultado := TList<string>.Create;
  try
    for LParticipante in Resumen do
    begin
      LOtro := LParticipante.Nombre;
      LCandidato.Nombre := LOtro;
      LCandidato.Distancia := Distancia(LNombre, LOtro);
      // Se parece si cambia poco al escribirlo, o si uno contiene al otro (miguel / claude-miguel).
      if (LCandidato.Distancia <= 2) or (Pos(LNombre, LOtro) > 0) or (Pos(LOtro, LNombre) > 0) then
      begin
        if ((Pos(LNombre, LOtro) > 0) or (Pos(LOtro, LNombre) > 0)) and (LCandidato.Distancia > 1) then
          LCandidato.Distancia := 1;
        LCandidatos.Add(LCandidato);
      end;
    end;
    LCandidatos.Sort(TComparer<TCandidato>.Construct(
      function(const A, B: TCandidato): Integer
      begin
        Result := A.Distancia - B.Distancia;
        if Result = 0 then
          Result := CompareStr(A.Nombre, B.Nombre);
      end));
    for I := 0 to Integer(LCandidatos.Count) - 1 do
    begin
      if I >= ALimite then
        Break;
      LResultado.Add(LCandidatos[I].Nombre);
    end;
    Result := LResultado.ToArray;
  finally
    LResultado.Free;
    LCandidatos.Free;
  end;
end;

class function TBuzon.Resumen: TArray<TParticipanteBuzon>;
var
  LConsulta: TFDQuery;
  LLista: TList<TParticipanteBuzon>;
  LParticipante: TParticipanteBuzon;
begin
  LLista := TList<TParticipanteBuzon>.Create;
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    // Los registrados y los que solo han escrito o recibido, cada nombre una vez, con lo que tienen sin leer.
    LConsulta.Open('SELECT n.nombre, COALESCE(s.tipo, ''''), COALESCE(s.proyecto, ''''), COALESCE(s.actividad, ''''), ' +
      '(SELECT COUNT(*) FROM buzon b WHERE b.destino = n.nombre AND b.leido IS NULL), s.nombre IS NOT NULL, ' +
      'COALESCE(s.token_hash, '''') <> '''' ' +
      'FROM (SELECT nombre FROM sesiones UNION SELECT origen FROM buzon UNION SELECT destino FROM buzon) n ' +
      'LEFT JOIN sesiones s ON s.nombre = n.nombre ORDER BY n.nombre LIMIT ' + IntToStr(MaximoParticipantes));
    while not LConsulta.Eof do
    begin
      LParticipante.Nombre := LConsulta.Fields[0].AsString;
      LParticipante.Tipo := LConsulta.Fields[1].AsString;
      LParticipante.Proyecto := LConsulta.Fields[2].AsString;
      LParticipante.Actividad := LConsulta.Fields[3].AsString;
      LParticipante.SinLeer := LConsulta.Fields[4].AsInteger;
      LParticipante.Registrada := LConsulta.Fields[5].AsInteger <> 0;
      LParticipante.Protegida := LConsulta.Fields[6].AsInteger <> 0;
      LLista.Add(LParticipante);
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

class function TBuzon.RemitenteDeLaConversacion(AId: Integer; const AQuien: string; out AOtro: string): Boolean;
var
  LQuien: string;
  LConsulta: TFDQuery;
begin
  AOtro := '';
  LQuien := Normalizar(AQuien);
  LConsulta := TFDQuery.Create(nil);
  TFabricaConexiones.BloquearLectura;
  try
    LConsulta.Connection := TFabricaConexiones.Conexion;
    LConsulta.Open('SELECT origen, destino FROM buzon WHERE id = ?', [AId]);
    Result := False;
    if not LConsulta.Eof then
    begin
      // Si era para AQuien, el otro es quien lo escribió; si lo escribió AQuien, el otro es el destinatario.
      if LConsulta.Fields[1].AsString = LQuien then
      begin
        AOtro := LConsulta.Fields[0].AsString;
        Result := True;
      end
      else if LConsulta.Fields[0].AsString = LQuien then
      begin
        AOtro := LConsulta.Fields[1].AsString;
        Result := True;
      end;
    end;
    LConsulta.Close;
  finally
    TFabricaConexiones.DesbloquearLectura;
    LConsulta.Free;
  end;
end;

end.
