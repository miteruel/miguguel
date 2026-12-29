// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Busqueda.IndexadorEnlaces;

// Indexador de enlaces: descarga una página que la persona escribe, saca su título, su descripción y su texto, y pide un
// resumen al modelo de chat si está activo (si no, usa la descripción de la página o su primer texto y lo dice). No sigue
// enlaces ni rastrea la web: solo la dirección que se le da, y no sigue redirecciones (una redirección podría llevar a la
// red interna). No guarda nada: eso lo hace la página de enlaces.

interface

type
  TResultadoIndexado = record
    Url: string;
    Titulo: string;
    Descripcion: string;
    Resumen: string;
    /// <summary>True si el resumen lo escribió el modelo; False si es el texto de la propia página.</summary>
    ConModelo: Boolean;
    /// <summary>Pasos de instalación o de primer uso, si la página los tiene; vacío si no.</summary>
    Instrucciones: string;
  end;

  TIndexadorEnlaces = class sealed
  public
    /// <summary>Título, descripción y texto visible de una página HTML. Sin scripts ni estilos; el texto va recortado.</summary>
    class procedure ExtraerDatos(const AHtml: string; out ATitulo, ADescripcion, ATexto: string); static;
    /// <summary>
    /// Texto de las secciones de instalación o de primeros pasos (encabezados como «Instalación», «Install», «Getting started»,
    /// «Primeros pasos»...), con los comandos de los bloques de código. Vacío si la página no tiene ninguna.
    /// </summary>
    class function ExtraerInstrucciones(const AHtml: string): string; static;
    /// <summary>Descarga la página (solo 200 a 299, HTML o texto, hasta 2 MB). False con AError si no se puede.</summary>
    class function Descargar(const AUrl: string; out AHtml, AError: string): Boolean; static;
    /// <summary>Indexa una dirección: descarga, extrae y resume. False con AError si la dirección no se permite o falla.</summary>
    class function Indexar(const AUrl: string; out AResultado: TResultadoIndexado; out AError: string): Boolean; static;
  end;

implementation

uses
  MiGuguel.Nucleo.Idioma,
  System.Net.HttpClient,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Semantica.Proveedores,
  MiGuguel.Nucleo.Enlaces,
  MiGuguel.Semantica.Interfaces;

const
  MaximoBytes = 2 * 1024 * 1024;
  MaximoTexto = 4000;
  MaximoPorModelo = 6000;
  MaximoMs = 30000;

function DecodificarEntidades(const ATexto: string): string;
begin
  Result := ATexto.Replace('&nbsp;', ' ', [rfReplaceAll]).Replace('&amp;', '&', [rfReplaceAll])
    .Replace('&lt;', '<', [rfReplaceAll]).Replace('&gt;', '>', [rfReplaceAll]).Replace('&quot;', '"', [rfReplaceAll])
    .Replace('&#39;', '''', [rfReplaceAll]).Replace('&#x27;', '''', [rfReplaceAll]);
end;

function ColapsarEspacios(const ATexto: string): string;
begin
  Result := TRegEx.Replace(ATexto, '\s+', ' ').Trim;
end;

function SinAcentos(const ATexto: string): string;
begin
  Result := LowerCase(ATexto);
  Result := Result.Replace('á', 'a').Replace('é', 'e').Replace('í', 'i').Replace('ó', 'o').Replace('ú', 'u').Replace('ñ', 'n');
end;

/// <summary>Texto de un fragmento de HTML: los saltos de línea de los bloques, los elementos de lista como guiones, y las
/// líneas sin relleno. Los bloques pre (comandos) se conservan línea a línea.</summary>
function HtmlATexto(const AHtml: string): string;
var
  LSalida, LLinea: string;
  LLineas: TArray<string>;
  LLinea2: string;
  LResultado: TStringBuilder;
begin
  LSalida := TRegEx.Replace(AHtml, '<br[^>]*>|</p>|</li>|</div>|</h[1-6]>|</tr>|</pre>|<pre[^>]*>', #10, [roIgnoreCase]);
  LSalida := TRegEx.Replace(LSalida, '<li[^>]*>', '- ', [roIgnoreCase]);
  LSalida := TRegEx.Replace(LSalida, '<[^>]+>', '');
  LSalida := DecodificarEntidades(LSalida);
  LLineas := LSalida.Split([#10]);
  LResultado := TStringBuilder.Create;
  try
    for LLinea in LLineas do
    begin
      LLinea2 := ColapsarEspacios(LLinea);
      if LLinea2 <> '' then
        LResultado.Append(LLinea2).Append(#10);
    end;
    Result := LResultado.ToString.TrimRight;
  finally
    LResultado.Free;
  end;
end;

class function TIndexadorEnlaces.ExtraerInstrucciones(const AHtml: string): string;
const
  PalabrasClave: array[0..8] of string = ('instalac', 'install', 'getting started', 'quick start', 'quickstart', 'empez',
    'primeros pasos', 'setup', 'puesta en marcha');
  MaximoSeccion = 4000;
  MaximoTotal = 1500;
var
  LSinBloques: string;
  LEncabezados: TMatchCollection;
  LEncabezado, LClave: string;
  I, LInicio, LFin, LPalabra: Integer;
  LTexto, LTituloSeccion, LCuerpo: string;
  LSalida: TStringBuilder;
  LHayClave: Boolean;
begin
  Result := '';
  LSinBloques := TRegEx.Replace(AHtml, '<(script|style|noscript)[^>]*>.*?</\1>', ' ', [roIgnoreCase, roSingleLine]);
  LEncabezados := TRegEx.Matches(LSinBloques, '<h[1-4][^>]*>(.*?)</h[1-4]>', [roIgnoreCase, roSingleLine]);
  LSalida := TStringBuilder.Create;
  try
    for I := 0 to Integer(LEncabezados.Count) - 1 do
    begin
      LEncabezado := HtmlATexto(LEncabezados[I].Groups[1].Value);
      LHayClave := False;
      for LPalabra := Low(PalabrasClave) to High(PalabrasClave) do
      begin
        LClave := PalabrasClave[LPalabra];
        if Pos(LClave, SinAcentos(LEncabezado)) > 0 then
        begin
          LHayClave := True;
          Break;
        end;
      end;
      if not LHayClave then
        Continue;
      LInicio := LEncabezados[I].Index + LEncabezados[I].Length;
      if I + 1 < Integer(LEncabezados.Count) then
        LFin := LEncabezados[I + 1].Index
      else
        LFin := Length(LSinBloques) + 1;
      if LFin - LInicio > MaximoSeccion then
        LFin := LInicio + MaximoSeccion;
      LCuerpo := HtmlATexto(Copy(LSinBloques, LInicio, LFin - LInicio));
      if LCuerpo <> '' then
      begin
        LTituloSeccion := LEncabezado;
        LSalida.Append(LTituloSeccion).Append(#10).Append(LCuerpo).Append(#10).Append(#10);
      end;
    end;
    LTexto := LSalida.ToString.TrimRight;
    if Length(LTexto) > MaximoTotal then
      LTexto := Copy(LTexto, 1, MaximoTotal);
    Result := LTexto;
  finally
    LSalida.Free;
  end;
end;

class procedure TIndexadorEnlaces.ExtraerDatos(const AHtml: string; out ATitulo, ADescripcion, ATexto: string);
var
  LSinBloques: string;
  LMatch: TMatch;
begin
  ATitulo := '';
  ADescripcion := '';
  ATexto := '';
  LMatch := TRegEx.Match(AHtml, '<title[^>]*>(.*?)</title>', [roIgnoreCase, roSingleLine]);
  if LMatch.Success then
    ATitulo := ColapsarEspacios(DecodificarEntidades(LMatch.Groups[1].Value));

  // La descripción: la meta «description»; si no, la de Open Graph.
  LMatch := TRegEx.Match(AHtml, '<meta[^>]+name\s*=\s*["'']description["''][^>]*content\s*=\s*["'']([^"'']*)["'']',
    [roIgnoreCase]);
  if not LMatch.Success then
    LMatch := TRegEx.Match(AHtml, '<meta[^>]+property\s*=\s*["'']og:description["''][^>]*content\s*=\s*["'']([^"'']*)["'']',
      [roIgnoreCase]);
  if LMatch.Success then
    ADescripcion := ColapsarEspacios(DecodificarEntidades(LMatch.Groups[1].Value));

  LSinBloques := TRegEx.Replace(AHtml, '<(script|style|noscript)[^>]*>.*?</\1>', ' ', [roIgnoreCase, roSingleLine]);
  LSinBloques := TRegEx.Replace(LSinBloques, '<!--.*?-->', ' ', [roSingleLine]);
  LSinBloques := TRegEx.Replace(LSinBloques, '<[^>]+>', ' ');
  ATexto := ColapsarEspacios(DecodificarEntidades(LSinBloques));
  if Length(ATexto) > MaximoTexto then
    ATexto := Copy(ATexto, 1, MaximoTexto);
end;

class function TIndexadorEnlaces.Descargar(const AUrl: string; out AHtml, AError: string): Boolean;
var
  LCliente: THTTPClient;
  LRespuesta: IHTTPResponse;
  LTipo: string;
begin
  Result := False;
  AHtml := '';
  AError := '';
  LCliente := THTTPClient.Create;
  try
    // Sin seguir redirecciones: la dirección que se indexa es la que se escribió.
    LCliente.HandleRedirects := False;
    LCliente.ConnectionTimeout := MaximoMs;
    LCliente.ResponseTimeout := MaximoMs;
    try
      LRespuesta := LCliente.Get(AUrl);
    except
      on E: Exception do
      begin
        AError := TrF('No se pudo descargar la página: %s', [E.Message]);
        Exit;
      end;
    end;
    if (LRespuesta.StatusCode < 200) or (LRespuesta.StatusCode > 299) then
    begin
      if (LRespuesta.StatusCode >= 300) and (LRespuesta.StatusCode <= 399) then
        AError := TrF('La página respondió %d (redirección: indexa la dirección final).', [LRespuesta.StatusCode])
      else
        AError := TrF('La página respondió %d.', [LRespuesta.StatusCode]);
      Exit;
    end;
    LTipo := LRespuesta.MimeType;
    if (LTipo <> '') and not LTipo.StartsWith('text/', True) then
    begin
      AError := TrF('El contenido no es texto ni HTML (%s).', [LTipo]);
      Exit;
    end;
    if (LRespuesta.ContentStream <> nil) and (LRespuesta.ContentStream.Size > MaximoBytes) then
    begin
      AError := Tr('La página pesa más de 2 MB.');
      Exit;
    end;
    AHtml := LRespuesta.ContentAsString(TEncoding.UTF8);
    Result := True;
  finally
    LCliente.Free;
  end;
end;

class function TIndexadorEnlaces.Indexar(const AUrl: string; out AResultado: TResultadoIndexado; out AError: string): Boolean;
var
  LHtml, LTexto, LDescripcion, LTitulo, LResumen, LInstrucciones, LRespuesta: string;
  LChat: IProveedorChat;
begin
  Result := False;
  AResultado := Default(TResultadoIndexado);
  AError := '';
  if not TEnlaces.UrlPermitida(AUrl) then
  begin
    AError := Tr('La dirección no se permite: usa http o https, sin credenciales, y no apuntes a esta máquina ni a la red interna.');
    Exit;
  end;
  if not Descargar(Trim(AUrl), LHtml, AError) then
    Exit;
  ExtraerDatos(LHtml, LTitulo, LDescripcion, LTexto);
  LInstrucciones := ExtraerInstrucciones(LHtml);
  if (LTitulo = '') and (LTexto = '') then
  begin
    AError := Tr('La página no tiene texto que resumir.');
    Exit;
  end;

  LChat := TProveedoresActuales.Chat;
  AResultado.ConModelo := False;
  if LChat <> nil then
  begin
    try
      LResumen := LChat.Responder(
        TIdioma.ParaModelo('Eres un asistente que describe herramientas y páginas técnicas. Responde en {idioma}, en ' +
        'como mucho cuatro frases, diciendo para qué sirve la página y qué encontrará quien la abra. No inventes datos ' +
        'que no estén en el texto.'),
        'Título: ' + LTitulo + sLineBreak + 'Descripción: ' + LDescripcion + sLineBreak + 'Texto:' + sLineBreak +
        Copy(LTexto, 1, MaximoPorModelo));
      LResumen := Trim(LResumen);
      AResultado.ConModelo := LResumen <> '';
    except
      on Exception do
        LResumen := '';
    end;
  end;
  if not AResultado.ConModelo then
  begin
    // Sin modelo: la descripción de la página o su primer texto, y se avisa de que no es un resumen.
    if LDescripcion <> '' then
      LResumen := LDescripcion
    else
      LResumen := Copy(LTexto, 1, 400) + IfThen(Length(LTexto) > 400, '…', '');
    LResumen := LResumen + ' (texto de la página; sin resumen del modelo)';
  end;

  // Con modelo, los pasos se ordenan y se limpian; si el modelo dice que no hay instalación, no se guarda nada.
  if (LChat <> nil) and (LTexto <> '') then
  begin
    try
      LRespuesta := Trim(LChat.Responder(
        TIdioma.ParaModelo('Eres un asistente que extrae instrucciones de instalación. Responde en {idioma} con pasos ' +
        'numerados (como mucho ocho), conservando los comandos tal cual. Si el texto no describe ninguna instalación ni ' +
        'primer uso, responde exactamente SIN_INSTRUCCIONES.'),
        Copy(IfThen(LInstrucciones <> '', LInstrucciones, LTexto), 1, MaximoPorModelo)));
      if (LRespuesta = '') or SameText(LRespuesta, 'SIN_INSTRUCCIONES') then
        LInstrucciones := ''
      else
        LInstrucciones := LRespuesta;
    except
      on Exception do
      begin
      end;
    end;
  end;
  AResultado.Instrucciones := LInstrucciones;
  AResultado.Url := Trim(AUrl);
  AResultado.Titulo := LTitulo;
  AResultado.Descripcion := LDescripcion;
  AResultado.Resumen := LResumen;
  Result := True;
end;

end.
