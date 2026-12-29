// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.Redaccion;

// Quita los secretos de un texto antes de guardarlo en un registro: lo que se anota de las llamadas al MCP (la auditoría y el
// registro opcional de mensajes) no debe llevar tokens, claves ni contraseñas. Es una red de seguridad por nombres y formas
// conocidas, no una garantía: un secreto con otra forma pasa. Por eso la auditoría guarda solo un resumen corto y un hash de
// los argumentos, y el registro de mensajes sigue siendo opcional.

interface

type
  TRedaccion = class sealed
  public const
    Marca = '[redactado]';
  public
    /// <summary>True si el nombre de un campo suena a secreto (token, clave, contraseña, firma...).</summary>
    class function EsClaveSecreta(const ANombre: string): Boolean; static;
    /// <summary>
    /// El texto sin los secretos que reconoce: valores de campos JSON con nombre secreto, «Tu token es «...»» y parámetros
    /// firma, token, clave o sig de una URL.
    /// </summary>
    class function Texto(const ATexto: string): string; static;
  end;

implementation

uses
  System.RegularExpressions,
  System.SysUtils;

const
  // Fragmentos que delatan un campo secreto. «key» a secas no está: sale en nombres que no lo son.
  Fragmentos: array[0..8] of string = ('token', 'clave', 'secret', 'password', 'passwd', 'contrasena', 'contraseña',
    'apikey', 'authorization');

class function TRedaccion.EsClaveSecreta(const ANombre: string): Boolean;
var
  LNombre, LFragmento: string;
begin
  LNombre := LowerCase(StringReplace(ANombre, '_', '', [rfReplaceAll]));
  LNombre := StringReplace(LNombre, '-', '', [rfReplaceAll]);
  Result := LNombre = 'firma';
  if Result then
    Exit;
  for LFragmento in Fragmentos do
    if Pos(LFragmento, LNombre) > 0 then
      Exit(True);
  Result := False;
end;

class function TRedaccion.Texto(const ATexto: string): string;
begin
  Result := ATexto;
  if Result = '' then
    Exit;
  // "token": "valor" (y clave, firma, password...): se conserva el nombre y se quita el valor. «firma» no puede ir precedida de una
  // letra: sin eso se llevaba por delante "confirmar" y "afirmacion" (que contienen «firma») y no se podía repetir ni leer su valor.
  Result := TRegEx.Replace(Result,
    '("[^"\\]*(?:token|clave|secret|password|passwd|contrase[nñ]a|api_?key|authorization|(?<![a-z])firma)[^"\\]*"\s*:\s*)"(?:[^"\\]|\\.)*"',
    '$1"' + Marca + '"', [roIgnoreCase]);
  // El texto que devuelve registrar_sesion: Tu token es «...». Dentro de un JSON las comillas angulares viajan escapadas
  // (« y »), así que se reconocen las dos formas.
  Result := TRegEx.Replace(Result, '(token\s+(?:es\s+)?)(?:«|\\u00AB)(?:(?!»|\\u00BB).)+(?:»|\\u00BB)', '$1«' + Marca + '»',
    [roIgnoreCase]);
  // Enlaces firmados y parecidos: ?firma=..., &token=... (con el & escapado como & si va dentro de un JSON).
  Result := TRegEx.Replace(Result, '((?:[?&]|\\u0026)(?:firma|token|clave|sig)=)[^&\s"''»)\\]+', '$1' + Marca, [roIgnoreCase]);
end;

end.
