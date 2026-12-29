// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.GuguLlmSobre;

// Sobres de GuGu-LLM. Un sobre dice quién lo manda, a quién va, en qué sesión y con qué número de secuencia, lleva un
// contenido (texto o datos estructurados) y dos pruebas: el SHA-256 del contenido y una firma HMAC-SHA256 de la cabecera.
// Nivel 1: el contenido va en claro y Cifrado vale «PLAINTEXT». Nivel 2: Cifrado vale «AES-256-GCM» y el contenido canónico va
// cifrado (nonce, ciphertext y tag en el payload) con la clave que deriva TCifradoGuguLlm.ClaveDeSesion; la cabecera son los
// datos asociados del GCM y el hash es el del contenido cifrado, así que no revela nada del texto. Funciones puras: no tocan
// la base de datos ni la red.
//
// Forma canónica del contenido (la que se resume con SHA-256, en UTF-8):
//   texto:  {"contentType":"text","text":"..."}
//   datos:  {"contentType":"structured_data","data":<JSON con las claves ordenadas>,"schemaUri":"..."}
// Las cadenas escapan solo «"», «\» y los caracteres de control. Los números se escriben tal como llegaron.

interface

uses
  System.SysUtils;

type
  TSobreGuguLlm = record
    Protocolo: string;
    IdSobre: string;
    IdSesion: string;
    Secuencia: Int64;
    /// <summary>Instante de creación, en milisegundos desde 1970 (UTC).</summary>
    UnixMs: Int64;
    Emisor: string;
    Receptor: string;
    Intencion: string;
    Prioridad: string;
    /// <summary>«text» o «structured_data».</summary>
    TipoContenido: string;
    Texto: string;
    EsquemaUri: string;
    /// <summary>Los datos estructurados, como JSON.</summary>
    DatosJson: string;
    Cifrado: string;
    HashContenido: string;
    Firma: string;
    /// <summary>Nivel 2: nonce de GCM (24 caracteres hexadecimales), el contenido canónico cifrado (base64) y la etiqueta (32).</summary>
    Nonce: string;
    CifradoBase64: string;
    Etiqueta: string;
  end;

  TSobresGuguLlm = class sealed
  public const
    Protocolo = 'GuguLlm/1';
    /// <summary>Valor de Cifrado en el nivel 1: el contenido va en claro.</summary>
    SinCifrar = 'PLAINTEXT';
    /// <summary>Valor de Cifrado en el nivel 2: el contenido va cifrado con AES-256-GCM.</summary>
    CifradoAes = 'AES-256-GCM';
    TipoTexto = 'text';
    TipoDatos = 'structured_data';
    /// <summary>Tamaño máximo del contenido canónico, en bytes.</summary>
    MaxBytesContenido = 65536;
  public
    class function Intenciones: TArray<string>; static;
    class function Prioridades: TArray<string>; static;
    class function IntencionValida(const AIntencion: string): Boolean; static;
    class function PrioridadValida(const APrioridad: string): Boolean; static;
    class function NuevoIdSobre: string; static;
    class function NuevoIdSesion: string; static;
    /// <summary>Milisegundos desde 1970 (UTC) de un instante local.</summary>
    class function UnixMsDe(AInstante: TDateTime): Int64; static;
    /// <summary>Contenido en forma canónica. Vacío si el tipo no se admite o si los datos no son JSON válido.</summary>
    class function ContenidoCanonico(const ASobre: TSobreGuguLlm): string; static;
    /// <summary>SHA-256 (64 caracteres hexadecimales en minúsculas) del contenido canónico.</summary>
    class function HashDe(const ASobre: TSobreGuguLlm): string; static;
    /// <summary>Texto que se firma: la cabecera completa, incluido el hash del contenido y el tipo de cifrado.</summary>
    class function MensajeAFirmar(const ASobre: TSobreGuguLlm): string; static;
    class function FirmaDe(const ASobre: TSobreGuguLlm; const AClave: string): string; static;
    /// <summary>Rellena protocolo (si falta), cifrado, hash y firma. El resto de campos los pone quien lo crea.</summary>
    class procedure Sellar(var ASobre: TSobreGuguLlm; const AClave: string); static;
    /// <summary>
    /// Como Sellar; con ACifrar, cifra el contenido (nivel 2) con un nonce nuevo y lo quita del registro, que queda igual que
    /// lo que viaja (para leerlo, Descifrar). Lanza ECifradoGuguLlm si la clave o el contenido no valen.
    /// </summary>
    class procedure SellarCon(var ASobre: TSobreGuguLlm; const AClave: string; ACifrar: Boolean); static;
    /// <summary>
    /// Descifra un sobre de nivel 2 y rellena Texto, o DatosJson y EsquemaUri. Un sobre sin cifrar se queda como está. False y
    /// el motivo si la clave no vale o la etiqueta no cuadra (clave distinta, o cabecera o contenido alterados).
    /// </summary>
    class function Descifrar(var ASobre: TSobreGuguLlm; const AClave: string; out AError: string): Boolean; static;
    /// <summary>La cabecera que el GCM autentica (datos asociados): los campos de la firma, sin el hash.</summary>
    class function DatosAsociados(const ASobre: TSobreGuguLlm): string; static;
    /// <summary>El contenido cifrado en forma canónica (claves ordenadas): lo que resume el hash en el nivel 2.</summary>
    class function CargaCifradaCanonica(const ASobre: TSobreGuguLlm): string; static;
    class function ComoJson(const ASobre: TSobreGuguLlm): string; static;
    /// <summary>Lee un sobre. Los campos que faltan quedan vacíos para que el validador los señale. False si no es un sobre.</summary>
    class function DesdeJson(const AJson: string; out ASobre: TSobreGuguLlm; out AError: string): Boolean; static;
    /// <summary>Huella pública de una clave: «sha256:» y los 16 primeros caracteres de su SHA-256. No revela la clave.</summary>
    class function Huella(const AClave: string): string; static;
    /// <summary>Compara dos textos sin que el tiempo dependa de en qué posición difieren.</summary>
    class function IgualesConstante(const A, B: string): Boolean; static;
    /// <summary>Primeros caracteres del contenido, para listas y auditoría.</summary>
    class function Resumen(const ASobre: TSobreGuguLlm; AMaxCaracteres: Integer): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Hash,
  System.JSON,
  System.DateUtils,
  System.NetEncoding,
  System.RegularExpressions,
  MiGuguel.Nucleo.Gugu,
  MiGuguel.Nucleo.GuguLlmCifrado;

const
  ListaIntenciones: array[0..8] of string = ('HANDSHAKE', 'QUERY', 'RESPONSE', 'NEGOTIATE', 'CONSENSUS', 'TOOL_CALL',
    'TOOL_RESULT', 'VERIFICATION', 'TERMINATE');
  ListaPrioridades: array[0..3] of string = ('low', 'normal', 'high', 'critical');

function Sha256Hex(const ATexto: string): string;
var
  LHash: THashSHA2;
begin
  LHash := THashSHA2.Create;
  LHash.Update(TEncoding.UTF8.GetBytes(ATexto));
  Result := LowerCase(LHash.HashAsString);
end;

/// <summary>Cadena JSON entre comillas: escapa «"», «\» y los caracteres de control; el resto va tal cual.</summary>
function CadenaJson(const ATexto: string): string;
var
  LCaracter: Char;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    LSalida.Append('"');
    for LCaracter in ATexto do
      case LCaracter of
        '"': LSalida.Append('\"');
        '\': LSalida.Append('\\');
        #8: LSalida.Append('\b');
        #9: LSalida.Append('\t');
        #10: LSalida.Append('\n');
        #12: LSalida.Append('\f');
        #13: LSalida.Append('\r');
      else
        if LCaracter < ' ' then
          LSalida.Append('\u').Append(IntToHex(Ord(LCaracter), 4).ToLower)
        else
          LSalida.Append(LCaracter);
      end;
    LSalida.Append('"');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Un valor JSON con las claves de cada objeto ordenadas, sin espacios.</summary>
function Canonico(AValor: TJSONValue): string;
var
  LObjeto: TJSONObject;
  LNombres: TList<string>;
  LSalida: TStringBuilder;
  LNombre: string;
  I: Integer;
begin
  if AValor is TJSONObject then
  begin
    LObjeto := TJSONObject(AValor);
    LNombres := TList<string>.Create;
    LSalida := TStringBuilder.Create;
    try
      for I := 0 to LObjeto.Count - 1 do
        LNombres.Add(LObjeto.Pairs[I].JsonString.Value);
      LNombres.Sort(TComparer<string>.Construct(
        function(const A, B: string): Integer
        begin
          Result := CompareStr(A, B);
        end));
      LSalida.Append('{');
      for I := 0 to Integer(LNombres.Count) - 1 do
      begin
        LNombre := LNombres[I];
        if I > 0 then
          LSalida.Append(',');
        LSalida.Append(CadenaJson(LNombre)).Append(':').Append(Canonico(LObjeto.GetValue(LNombre)));
      end;
      LSalida.Append('}');
      Result := LSalida.ToString;
    finally
      LSalida.Free;
      LNombres.Free;
    end;
  end
  else if AValor is TJSONArray then
  begin
    LSalida := TStringBuilder.Create;
    try
      LSalida.Append('[');
      for I := 0 to TJSONArray(AValor).Count - 1 do
      begin
        if I > 0 then
          LSalida.Append(',');
        LSalida.Append(Canonico(TJSONArray(AValor).Items[I]));
      end;
      LSalida.Append(']');
      Result := LSalida.ToString;
    finally
      LSalida.Free;
    end;
  end
  else if AValor is TJSONNumber then
    Result := AValor.ToString
  else if AValor is TJSONString then
    Result := CadenaJson(TJSONString(AValor).Value)
  else if AValor is TJSONTrue then
    Result := 'true'
  else if AValor is TJSONFalse then
    Result := 'false'
  else
    Result := 'null';
end;

class function TSobresGuguLlm.Intenciones: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(ListaIntenciones));
  for I := 0 to High(ListaIntenciones) do
    Result[I] := ListaIntenciones[I];
end;

class function TSobresGuguLlm.Prioridades: TArray<string>;
var
  I: Integer;
begin
  SetLength(Result, Length(ListaPrioridades));
  for I := 0 to High(ListaPrioridades) do
    Result[I] := ListaPrioridades[I];
end;

class function TSobresGuguLlm.IntencionValida(const AIntencion: string): Boolean;
var
  LIntencion: string;
begin
  for LIntencion in ListaIntenciones do
    if LIntencion = AIntencion then
      Exit(True);
  Result := False;
end;

class function TSobresGuguLlm.PrioridadValida(const APrioridad: string): Boolean;
var
  LPrioridad: string;
begin
  for LPrioridad in ListaPrioridades do
    if LPrioridad = APrioridad then
      Exit(True);
  Result := False;
end;

class function TSobresGuguLlm.NuevoIdSobre: string;
begin
  Result := 'env_' + TGugu.NuevoNonce;
end;

class function TSobresGuguLlm.NuevoIdSesion: string;
begin
  Result := 'ses_' + TGugu.NuevoNonce;
end;

class function TSobresGuguLlm.UnixMsDe(AInstante: TDateTime): Int64;
begin
  Result := DateTimeToUnix(TTimeZone.Local.ToUniversalTime(AInstante)) * 1000 + MilliSecondOf(AInstante);
end;

class function TSobresGuguLlm.ContenidoCanonico(const ASobre: TSobreGuguLlm): string;
var
  LDatos: TJSONValue;
begin
  Result := '';
  if ASobre.TipoContenido = TipoTexto then
    Result := '{"contentType":"text","text":' + CadenaJson(ASobre.Texto) + '}'
  else if ASobre.TipoContenido = TipoDatos then
  begin
    LDatos := TJSONObject.ParseJSONValue(ASobre.DatosJson);
    if LDatos = nil then
      Exit;
    try
      Result := '{"contentType":"structured_data","data":' + Canonico(LDatos) + ',"schemaUri":' +
        CadenaJson(ASobre.EsquemaUri) + '}';
    finally
      LDatos.Free;
    end;
  end;
end;

class function TSobresGuguLlm.HashDe(const ASobre: TSobreGuguLlm): string;
var
  LCanonico: string;
begin
  // Nivel 2: el hash es el del contenido cifrado (resumir el texto en claro revelaría si dos sobres dicen lo mismo).
  if ASobre.Cifrado = CifradoAes then
    Exit(Sha256Hex(CargaCifradaCanonica(ASobre)));
  LCanonico := ContenidoCanonico(ASobre);
  if LCanonico = '' then
    Exit('');
  Result := Sha256Hex(LCanonico);
end;

class function TSobresGuguLlm.MensajeAFirmar(const ASobre: TSobreGuguLlm): string;
begin
  Result := string.Join(#10, [ASobre.Protocolo, ASobre.IdSobre, ASobre.IdSesion, IntToStr(ASobre.Secuencia),
    IntToStr(ASobre.UnixMs), ASobre.Emisor, ASobre.Receptor, ASobre.Intencion, ASobre.Prioridad, ASobre.TipoContenido,
    ASobre.Cifrado, ASobre.HashContenido]);
end;

class function TSobresGuguLlm.FirmaDe(const ASobre: TSobreGuguLlm; const AClave: string): string;
begin
  Result := LowerCase(TGugu.HMAC(AClave, MensajeAFirmar(ASobre)));
end;

class procedure TSobresGuguLlm.Sellar(var ASobre: TSobreGuguLlm; const AClave: string);
begin
  SellarCon(ASobre, AClave, False);
end;

class function TSobresGuguLlm.DatosAsociados(const ASobre: TSobreGuguLlm): string;
begin
  Result := string.Join(#10, [ASobre.Protocolo, ASobre.IdSobre, ASobre.IdSesion, IntToStr(ASobre.Secuencia),
    IntToStr(ASobre.UnixMs), ASobre.Emisor, ASobre.Receptor, ASobre.Intencion, ASobre.Prioridad, ASobre.TipoContenido,
    ASobre.Cifrado]);
end;

class function TSobresGuguLlm.CargaCifradaCanonica(const ASobre: TSobreGuguLlm): string;
begin
  Result := '{"ciphertext":' + CadenaJson(ASobre.CifradoBase64) + ',"contentType":' + CadenaJson(ASobre.TipoContenido) +
    ',"nonce":' + CadenaJson(ASobre.Nonce) + ',"tag":' + CadenaJson(ASobre.Etiqueta) + '}';
end;

class procedure TSobresGuguLlm.SellarCon(var ASobre: TSobreGuguLlm; const AClave: string; ACifrar: Boolean);
var
  LCanonico: string;
  LClave, LNonce, LCifrado, LEtiqueta: TBytes;
  LBase64: TBase64Encoding;
begin
  if ASobre.Protocolo = '' then
    ASobre.Protocolo := Protocolo;
  ASobre.Nonce := '';
  ASobre.CifradoBase64 := '';
  ASobre.Etiqueta := '';
  if not ACifrar then
    ASobre.Cifrado := SinCifrar
  else
  begin
    LCanonico := ContenidoCanonico(ASobre);
    if LCanonico = '' then
      raise ECifradoGuguLlm.Create('El contenido del sobre no es válido: no se puede cifrar.');
    if not TCifradoGuguLlm.ClaveDeSesion(AClave, LClave) then
      raise ECifradoGuguLlm.Create('La clave de la sesión no son 64 caracteres hexadecimales: no se puede cifrar.');
    // Primero el tipo de cifrado: forma parte de los datos asociados.
    ASobre.Cifrado := CifradoAes;
    // Un nonce nuevo en cada sellado (también al renovar la fecha): con la misma clave, repetir uno rompería GCM.
    LNonce := TCifradoGuguLlm.Aleatorios(TCifradoGuguLlm.BytesNonce);
    TCifradoGuguLlm.CifrarAesGcm(LClave, LNonce, TEncoding.UTF8.GetBytes(LCanonico),
      TEncoding.UTF8.GetBytes(DatosAsociados(ASobre)), LCifrado, LEtiqueta);
    LBase64 := TBase64Encoding.Create(0);
    try
      ASobre.CifradoBase64 := LBase64.EncodeBytesToString(LCifrado);
    finally
      LBase64.Free;
    end;
    ASobre.Nonce := TCifradoGuguLlm.AHex(LNonce);
    ASobre.Etiqueta := TCifradoGuguLlm.AHex(LEtiqueta);
    // El registro queda como lo que viaja: el texto en claro no se queda en memoria para salir por error en una lista.
    ASobre.Texto := '';
    ASobre.DatosJson := '';
    ASobre.EsquemaUri := '';
  end;
  ASobre.HashContenido := HashDe(ASobre);
  ASobre.Firma := FirmaDe(ASobre, AClave);
end;

class function TSobresGuguLlm.Descifrar(var ASobre: TSobreGuguLlm; const AClave: string; out AError: string): Boolean;
var
  LClave, LNonce, LEtiqueta, LCifrado, LClaro: TBytes;
  LValor: TJSONValue;
  LObjeto: TJSONObject;
  LCampo: TJSONValue;
begin
  AError := '';
  if ASobre.Cifrado <> CifradoAes then
    Exit(True);
  Result := False;
  if not TCifradoGuguLlm.ClaveDeSesion(AClave, LClave) then
  begin
    AError := 'Falta la clave de la sesión o no es válida: no se puede descifrar.';
    Exit;
  end;
  if (Length(ASobre.Nonce) <> 2 * TCifradoGuguLlm.BytesNonce) or not TCifradoGuguLlm.DeHex(ASobre.Nonce, LNonce) or
    (Length(ASobre.Etiqueta) <> 2 * TCifradoGuguLlm.BytesEtiqueta) or not TCifradoGuguLlm.DeHex(ASobre.Etiqueta, LEtiqueta) then
  begin
    AError := 'El nonce o la etiqueta del contenido cifrado no tienen el tamaño de AES-256-GCM.';
    Exit;
  end;
  // Base64 estricto: sin saltos ni caracteres de más (el decodificador de la RTL los ignoraría en silencio).
  if (ASobre.CifradoBase64 = '') or (Length(ASobre.CifradoBase64) mod 4 <> 0) or
    not TRegEx.IsMatch(ASobre.CifradoBase64, '^[A-Za-z0-9+/]+={0,2}$') then
  begin
    AError := 'El contenido cifrado no es base64 válido.';
    Exit;
  end;
  LCifrado := TNetEncoding.Base64.DecodeStringToBytes(ASobre.CifradoBase64);
  if not TCifradoGuguLlm.DescifrarAesGcm(LClave, LNonce, LCifrado, TEncoding.UTF8.GetBytes(DatosAsociados(ASobre)), LEtiqueta,
    LClaro) then
  begin
    AError := 'La etiqueta de AES-256-GCM no cuadra: clave distinta, o cabecera o contenido alterados.';
    Exit;
  end;
  LValor := TJSONObject.ParseJSONValue(TEncoding.UTF8.GetString(LClaro));
  try
    if not (LValor is TJSONObject) then
    begin
      AError := 'El contenido descifrado no es un objeto JSON.';
      Exit;
    end;
    LObjeto := TJSONObject(LValor);
    // El tipo de contenido de dentro tiene que ser el de la cabecera (que va autenticada).
    if LObjeto.GetValue<string>('contentType', '') <> ASobre.TipoContenido then
    begin
      AError := 'El tipo de contenido descifrado no es el de la cabecera.';
      Exit;
    end;
    if ASobre.TipoContenido = TipoTexto then
      ASobre.Texto := LObjeto.GetValue<string>('text', '')
    else
    begin
      ASobre.EsquemaUri := LObjeto.GetValue<string>('schemaUri', '');
      LCampo := LObjeto.GetValue('data');
      if LCampo <> nil then
        ASobre.DatosJson := LCampo.ToJSON;
    end;
    Result := True;
  finally
    LValor.Free;
  end;
end;

class function TSobresGuguLlm.ComoJson(const ASobre: TSobreGuguLlm): string;
var
  LRaiz, LMeta, LSeg, LCarga: TJSONObject;
  LDatos: TJSONValue;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('protocol', ASobre.Protocolo);
    LMeta := TJSONObject.Create;
    LMeta.AddPair('envelopeId', ASobre.IdSobre);
    LMeta.AddPair('sessionId', ASobre.IdSesion);
    LMeta.AddPair('sequenceNumber', TJSONNumber.Create(ASobre.Secuencia));
    LMeta.AddPair('unixMs', TJSONNumber.Create(ASobre.UnixMs));
    LMeta.AddPair('sender', ASobre.Emisor);
    LMeta.AddPair('recipient', ASobre.Receptor);
    LMeta.AddPair('intent', ASobre.Intencion);
    LMeta.AddPair('priority', ASobre.Prioridad);
    LRaiz.AddPair('metadata', LMeta);
    LSeg := TJSONObject.Create;
    LSeg.AddPair('cipher', ASobre.Cifrado);
    LSeg.AddPair('payloadHash', ASobre.HashContenido);
    LSeg.AddPair('signature', ASobre.Firma);
    LRaiz.AddPair('security', LSeg);
    LCarga := TJSONObject.Create;
    LCarga.AddPair('contentType', ASobre.TipoContenido);
    // Nivel 2: solo lo cifrado; el texto en claro que el emisor conserva en memoria no sale.
    if ASobre.Cifrado = CifradoAes then
    begin
      LCarga.AddPair('nonce', ASobre.Nonce);
      LCarga.AddPair('ciphertext', ASobre.CifradoBase64);
      LCarga.AddPair('tag', ASobre.Etiqueta);
    end
    else if ASobre.TipoContenido = TipoDatos then
    begin
      LCarga.AddPair('schemaUri', ASobre.EsquemaUri);
      LDatos := TJSONObject.ParseJSONValue(ASobre.DatosJson);
      if LDatos = nil then
        LDatos := TJSONNull.Create;
      LCarga.AddPair('data', LDatos);
    end
    else
      LCarga.AddPair('text', ASobre.Texto);
    LRaiz.AddPair('payload', LCarga);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

class function TSobresGuguLlm.DesdeJson(const AJson: string; out ASobre: TSobreGuguLlm; out AError: string): Boolean;
var
  LValor: TJSONValue;
  LRaiz, LMeta, LSeg, LCarga: TJSONObject;
  LDatos: TJSONValue;

  function Cadena(AObjeto: TJSONObject; const ANombre: string): string;
  var
    LCampo: TJSONValue;
  begin
    Result := '';
    if AObjeto = nil then
      Exit;
    LCampo := AObjeto.GetValue(ANombre);
    if (LCampo is TJSONString) and not (LCampo is TJSONNumber) then
      Result := TJSONString(LCampo).Value;
  end;

  function Entero(AObjeto: TJSONObject; const ANombre: string): Int64;
  var
    LCampo: TJSONValue;
  begin
    Result := 0;
    if AObjeto = nil then
      Exit;
    LCampo := AObjeto.GetValue(ANombre);
    if LCampo is TJSONNumber then
      Result := TJSONNumber(LCampo).AsInt64;
  end;

  function Objeto(AObjeto: TJSONObject; const ANombre: string): TJSONObject;
  var
    LCampo: TJSONValue;
  begin
    Result := nil;
    if AObjeto = nil then
      Exit;
    LCampo := AObjeto.GetValue(ANombre);
    if LCampo is TJSONObject then
      Result := TJSONObject(LCampo);
  end;

begin
  ASobre := Default(TSobreGuguLlm);
  AError := '';
  LValor := nil;
  try
    try
      LValor := TJSONObject.ParseJSONValue(AJson);
    except
      LValor := nil;
    end;
    if LValor = nil then
    begin
      AError := 'El texto no es JSON válido.';
      Exit(False);
    end;
    if not (LValor is TJSONObject) then
    begin
      AError := 'Un sobre es un objeto JSON.';
      Exit(False);
    end;
    LRaiz := TJSONObject(LValor);
    LMeta := Objeto(LRaiz, 'metadata');
    LSeg := Objeto(LRaiz, 'security');
    LCarga := Objeto(LRaiz, 'payload');
    ASobre.Protocolo := Cadena(LRaiz, 'protocol');
    ASobre.IdSobre := Cadena(LMeta, 'envelopeId');
    ASobre.IdSesion := Cadena(LMeta, 'sessionId');
    ASobre.Secuencia := Entero(LMeta, 'sequenceNumber');
    ASobre.UnixMs := Entero(LMeta, 'unixMs');
    ASobre.Emisor := Cadena(LMeta, 'sender');
    ASobre.Receptor := Cadena(LMeta, 'recipient');
    ASobre.Intencion := Cadena(LMeta, 'intent');
    ASobre.Prioridad := Cadena(LMeta, 'priority');
    ASobre.Cifrado := Cadena(LSeg, 'cipher');
    ASobre.HashContenido := Cadena(LSeg, 'payloadHash');
    ASobre.Firma := Cadena(LSeg, 'signature');
    ASobre.TipoContenido := Cadena(LCarga, 'contentType');
    ASobre.Texto := Cadena(LCarga, 'text');
    ASobre.EsquemaUri := Cadena(LCarga, 'schemaUri');
    ASobre.Nonce := Cadena(LCarga, 'nonce');
    ASobre.CifradoBase64 := Cadena(LCarga, 'ciphertext');
    ASobre.Etiqueta := Cadena(LCarga, 'tag');
    if LCarga <> nil then
    begin
      LDatos := LCarga.GetValue('data');
      if LDatos <> nil then
        ASobre.DatosJson := LDatos.ToJSON;
    end;
    Result := True;
  finally
    LValor.Free;
  end;
end;

class function TSobresGuguLlm.Huella(const AClave: string): string;
begin
  Result := 'sha256:' + Copy(Sha256Hex(AClave), 1, 16);
end;

class function TSobresGuguLlm.IgualesConstante(const A, B: string): Boolean;
var
  LDiferencia: Integer;
  I: Integer;
begin
  LDiferencia := Length(A) xor Length(B);
  for I := 1 to Length(A) do
    if I <= Length(B) then
      LDiferencia := LDiferencia or (Ord(A[I]) xor Ord(B[I]));
  Result := LDiferencia = 0;
end;

class function TSobresGuguLlm.Resumen(const ASobre: TSobreGuguLlm; AMaxCaracteres: Integer): string;
begin
  // Un sobre cifrado no deja su texto en listas, en la base ni en la auditoría: para leerlo hay que descifrarlo.
  if ASobre.Cifrado = CifradoAes then
    Exit('(cifrado con ' + CifradoAes + ')');
  if ASobre.TipoContenido = TipoDatos then
    Result := ASobre.DatosJson
  else
    Result := ASobre.Texto;
  Result := Result.Replace(#13, ' ').Replace(#10, ' ');
  if Length(Result) > AMaxCaracteres then
    Result := Copy(Result, 1, AMaxCaracteres) + '…';
end;

end.
