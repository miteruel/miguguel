// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.GuguLlmValidador;

// Validación estricta de un sobre de GuGu-LLM. Recalcula el hash del contenido sobre su forma canónica y la firma con la
// clave de la sesión, y exige secuencia creciente y fecha dentro de la ventana. No acepta nada «por parecerse»: un hash o una
// firma que no coinciden con lo recalculado son un error. Un sobre válido prueba de quién viene y que no se alteró; no prueba
// que lo que dice sea cierto ni que deba ejecutarse. Funciones puras.

interface

uses
  MiGuguel.Nucleo.GuguLlmSobre;

type
  TResultadoValidacionGuguLlm = record
    Valido: Boolean;
    HashValido: Boolean;
    FirmaValida: Boolean;
    /// <summary>Fecha del receptor menos fecha del sobre, en milisegundos.</summary>
    DerivaMs: Int64;
    Errores: TArray<string>;
    Avisos: TArray<string>;
    /// <summary>Los errores en una sola línea, separados por «; ». Vacío si es válido.</summary>
    function ErroresEnTexto: string;
    function ComoJson: string;
  end;

  TValidadorGuguLlm = class sealed
  public const
    /// <summary>Diferencia máxima aceptada entre la fecha del sobre y la del receptor (la misma ventana que las parejas).</summary>
    ToleranciaMsDefecto = 300000;
    MaxCaracteresNombre = 80;
  public
    /// <summary>
    /// Valida un sobre con la clave de su sesión. AUltimaSecuencia es la mayor secuencia ya aceptada de ese emisor en esa sesión
    /// (0 si no hay ninguna); la del sobre tiene que ser mayor. AAhoraMs es el reloj del receptor, en milisegundos desde 1970 (UTC).
    /// ACifradoPermitido (GuguLlmCifrado=1): acepta también sobres AES-256-GCM; para ellos comprueba el hash del contenido
    /// cifrado y la firma, y después lo descifra (la etiqueta GCM lo autentica) y valida el contenido en claro. Sin él, un sobre
    /// cifrado se rechaza.
    /// </summary>
    class function Validar(const ASobre: TSobreGuguLlm; const AClave: string; AUltimaSecuencia, AAhoraMs: Int64;
      AToleranciaMs: Int64 = ToleranciaMsDefecto; ACifradoPermitido: Boolean = False): TResultadoValidacionGuguLlm; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.JSON,
  System.SysUtils;

function TResultadoValidacionGuguLlm.ErroresEnTexto: string;
begin
  Result := string.Join('; ', Errores);
end;

function TResultadoValidacionGuguLlm.ComoJson: string;
var
  LRaiz: TJSONObject;
  LLista: TJSONArray;
  LTexto: string;
begin
  LRaiz := TJSONObject.Create;
  try
    LRaiz.AddPair('valid', TJSONBool.Create(Valido));
    LRaiz.AddPair('payloadHashValid', TJSONBool.Create(HashValido));
    LRaiz.AddPair('signatureValid', TJSONBool.Create(FirmaValida));
    LRaiz.AddPair('driftMs', TJSONNumber.Create(DerivaMs));
    LLista := TJSONArray.Create;
    for LTexto in Errores do
      LLista.Add(LTexto);
    LRaiz.AddPair('errors', LLista);
    LLista := TJSONArray.Create;
    for LTexto in Avisos do
      LLista.Add(LTexto);
    LRaiz.AddPair('warnings', LLista);
    Result := LRaiz.ToJSON;
  finally
    LRaiz.Free;
  end;
end;

/// <summary>True si es un SHA-256 en hexadecimal minúsculo (64 caracteres).</summary>
function EsHashHex(const ATexto: string): Boolean;
var
  LCaracter: Char;
begin
  Result := Length(ATexto) = 64;
  if not Result then
    Exit;
  for LCaracter in ATexto do
    if not CharInSet(LCaracter, ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

class function TValidadorGuguLlm.Validar(const ASobre: TSobreGuguLlm; const AClave: string; AUltimaSecuencia,
  AAhoraMs, AToleranciaMs: Int64; ACifradoPermitido: Boolean): TResultadoValidacionGuguLlm;
var
  LErrores, LAvisos: TList<string>;
  LCanonico, LHashCalculado, LFirmaCalculada, LError: string;
  LCifrado: Boolean;
  LClaro: TSobreGuguLlm;
begin
  Result := Default(TResultadoValidacionGuguLlm);
  LErrores := TList<string>.Create;
  LAvisos := TList<string>.Create;
  try
    // Cabecera
    if ASobre.Protocolo <> TSobresGuguLlm.Protocolo then
      LErrores.Add(Format('Protocolo «%s»: se espera %s.', [ASobre.Protocolo, TSobresGuguLlm.Protocolo]));
    if (not ASobre.IdSobre.StartsWith('env_')) or (Length(ASobre.IdSobre) < 8) then
      LErrores.Add('El identificador del sobre tiene que empezar por «env_».');
    if (not ASobre.IdSesion.StartsWith('ses_')) or (Length(ASobre.IdSesion) < 8) then
      LErrores.Add('El identificador de la sesión tiene que empezar por «ses_».');
    if (ASobre.Emisor = '') or (Length(ASobre.Emisor) > MaxCaracteresNombre) then
      LErrores.Add('El emisor tiene que tener entre 1 y 80 caracteres.');
    if (ASobre.Receptor = '') or (Length(ASobre.Receptor) > MaxCaracteresNombre) then
      LErrores.Add('El receptor tiene que tener entre 1 y 80 caracteres.');
    if not TSobresGuguLlm.IntencionValida(ASobre.Intencion) then
      LErrores.Add(Format('Intención «%s» desconocida.', [ASobre.Intencion]));
    if not TSobresGuguLlm.PrioridadValida(ASobre.Prioridad) then
      LErrores.Add(Format('Prioridad «%s» desconocida (low, normal, high o critical).', [ASobre.Prioridad]));

    // Secuencia: estrictamente creciente, así una repetición o un desorden no pasan.
    if ASobre.Secuencia <= AUltimaSecuencia then
      LErrores.Add(Format('Secuencia %d no es mayor que la última aceptada (%d): repetición o desorden.',
        [ASobre.Secuencia, AUltimaSecuencia]));

    // Fecha
    if ASobre.UnixMs <= 0 then
      LErrores.Add('Falta la fecha del sobre.')
    else
    begin
      Result.DerivaMs := AAhoraMs - ASobre.UnixMs;
      if Abs(Result.DerivaMs) > AToleranciaMs then
        LErrores.Add(Format('La fecha del sobre difiere %d s de la del receptor (máximo %d s).',
          [Abs(Result.DerivaMs) div 1000, AToleranciaMs div 1000]));
    end;

    // Cifrado: PLAINTEXT siempre; AES-256-GCM solo con el cifrado activado. Otro valor, nunca.
    LCifrado := ASobre.Cifrado = TSobresGuguLlm.CifradoAes;
    if LCifrado and not ACifradoPermitido then
      LErrores.Add(Format('Cifrado «%s»: este MiGuguel no tiene el cifrado activado (GuguLlmCifrado=1); solo admite sobres %s.',
        [ASobre.Cifrado, TSobresGuguLlm.SinCifrar]))
    else if not LCifrado and (ASobre.Cifrado <> TSobresGuguLlm.SinCifrar) then
      LErrores.Add(Format('Cifrado «%s» desconocido: se admite %s o %s.',
        [ASobre.Cifrado, TSobresGuguLlm.SinCifrar, TSobresGuguLlm.CifradoAes]));

    // Contenido. Cifrado: lo que se valida es lo descifrado, y solo si la firma y el hash del cifrado cuadran (más abajo); aquí
    // basta con que el cifrado tenga forma de AES-256-GCM.
    LClaro := ASobre;
    if LCifrado then
    begin
      if (Length(ASobre.Nonce) <> 24) or (Length(ASobre.Etiqueta) <> 32) or (ASobre.CifradoBase64 = '') then
        LErrores.Add('El contenido cifrado tiene que llevar nonce (24 hexadecimales), ciphertext y tag (32 hexadecimales).');
      if (ASobre.Texto <> '') or (ASobre.DatosJson <> '') then
        LErrores.Add('Un sobre cifrado no puede llevar también el contenido en claro.');
    end;
    LCanonico := TSobresGuguLlm.ContenidoCanonico(ASobre);
    if LCifrado then
      LCanonico := TSobresGuguLlm.CargaCifradaCanonica(ASobre);
    if (ASobre.TipoContenido <> TSobresGuguLlm.TipoTexto) and (ASobre.TipoContenido <> TSobresGuguLlm.TipoDatos) then
      LErrores.Add(Format('Tipo de contenido «%s» no admitido (text o structured_data).', [ASobre.TipoContenido]))
    else if LCanonico = '' then
      LErrores.Add('Los datos estructurados no son JSON válido.')
    else if (not LCifrado) and (Length(TEncoding.UTF8.GetBytes(LCanonico)) > TSobresGuguLlm.MaxBytesContenido) then
      LErrores.Add(Format('El contenido supera los %d bytes.', [TSobresGuguLlm.MaxBytesContenido]));
    if not LCifrado then
    begin
      if (ASobre.TipoContenido = TSobresGuguLlm.TipoTexto) and (Trim(ASobre.Texto) = '') then
        LErrores.Add('El texto no puede estar vacío.');
      if (ASobre.TipoContenido = TSobresGuguLlm.TipoDatos) and (Trim(ASobre.EsquemaUri) = '') then
        LErrores.Add('Los datos estructurados necesitan un schemaUri.');
    end;

    // Hash: se recalcula; el del sobre tiene que coincidir exactamente.
    if not EsHashHex(ASobre.HashContenido) then
      LErrores.Add('El hash del contenido no es un SHA-256 en hexadecimal minúsculo.')
    else if LCanonico <> '' then
    begin
      LHashCalculado := TSobresGuguLlm.HashDe(ASobre);
      Result.HashValido := TSobresGuguLlm.IgualesConstante(LHashCalculado, ASobre.HashContenido);
      if not Result.HashValido then
        LErrores.Add('El hash no coincide con el contenido: el sobre se alteró o no es de quien dice.');
    end;

    // Firma: sin clave no se puede comprobar, y un sobre sin comprobar no se da por bueno.
    if AClave = '' then
      LErrores.Add('Falta la clave de la sesión: no se puede comprobar la firma.')
    else if not EsHashHex(ASobre.Firma) then
      LErrores.Add('La firma no es un HMAC-SHA256 en hexadecimal minúsculo.')
    else
    begin
      LFirmaCalculada := TSobresGuguLlm.FirmaDe(ASobre, AClave);
      Result.FirmaValida := TSobresGuguLlm.IgualesConstante(LFirmaCalculada, ASobre.Firma);
      if not Result.FirmaValida then
        LErrores.Add('La firma no coincide: clave distinta o cabecera alterada.');
    end;

    // Cifrado y bien firmado: se descifra (la etiqueta autentica cabecera y contenido) y se valida lo de dentro, como en claro.
    if LCifrado and ACifradoPermitido and Result.HashValido and Result.FirmaValida then
    begin
      if not TSobresGuguLlm.Descifrar(LClaro, AClave, LError) then
        LErrores.Add(LError)
      else
      begin
        LCanonico := TSobresGuguLlm.ContenidoCanonico(LClaro);
        if LCanonico = '' then
          LErrores.Add('Los datos estructurados descifrados no son JSON válido.')
        else if Length(TEncoding.UTF8.GetBytes(LCanonico)) > TSobresGuguLlm.MaxBytesContenido then
          LErrores.Add(Format('El contenido descifrado supera los %d bytes.', [TSobresGuguLlm.MaxBytesContenido]));
        if (LClaro.TipoContenido = TSobresGuguLlm.TipoTexto) and (Trim(LClaro.Texto) = '') then
          LErrores.Add('El texto descifrado está vacío.');
        if (LClaro.TipoContenido = TSobresGuguLlm.TipoDatos) and (Trim(LClaro.EsquemaUri) = '') then
          LErrores.Add('Los datos estructurados descifrados necesitan un schemaUri.');
      end;
    end;

    if ASobre.Emisor = ASobre.Receptor then
      LAvisos.Add('El emisor y el receptor son el mismo.');

    Result.Valido := LErrores.Count = 0;
    Result.Errores := LErrores.ToArray;
    Result.Avisos := LAvisos.ToArray;
  finally
    LAvisos.Free;
    LErrores.Free;
  end;
end;

end.
