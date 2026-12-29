// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Controladores.Idioma;

interface

uses
  Web.HTTPApp;

type
  /// <summary>
  /// GET /idioma.js: las funciones tr y trf del navegador y las traducciones, al idioma de la petición, de los textos
  /// que usan los JS de estaticos\ (el primer argumento literal de cada tr('...') y trf('...', ...)). El layout lo carga
  /// sin defer y antes que los demás scripts. Las claves se leen de los propios JS, así que no hay otra lista que
  /// mantener; tools\extraer-textos.py las lee igual para el catálogo.
  /// </summary>
  TControladorIdioma = class sealed
  strict private
    class var FCarpetaLeida: string;
    class var FClavesLeidas: TArray<string>;
  public
    class procedure Js(ARequest: TWebRequest; AResponse: TWebResponse); static;
    /// <summary>
    /// Claves de las llamadas tr('...') y trf('...', ...) de un texto JS: literales con comilla simple, en los que \'
    /// y \\ se deshacen. Sin repetir, en el orden en que aparecen.
    /// </summary>
    class function ClavesDeJs(const ATexto: string): TArray<string>; static;
    /// <summary>Claves de los .js de la carpeta (sin subcarpetas ni htmx.min.js). Se leen una vez y se recuerdan.</summary>
    class function ClavesDeCarpeta(const ACarpeta: string): TArray<string>; static;
    /// <summary>El script: tr, trf y las traducciones a AIdioma de AClaves (solo las que existen).</summary>
    class function Script(const AIdioma: string; const AClaves: TArray<string>): string; static;
  end;

implementation

uses
  System.Generics.Collections,
  System.IOUtils,
  System.JSON,
  System.RegularExpressions,
  System.SysUtils,
  MiGuguel.Aplicacion.Aplicacion,
  MiGuguel.Nucleo.Idioma;

const
  // tr('...') o trf('...': ni obj.tr( ni otra función que acabe en tr.
  PatronLlamada = '(?<![\w.$])trf?\(\s*''((?:[^''\\\r\n]|\\.)*)''';

  // trf sigue a Format: %s y %d en orden, o %0:s, %1:d... para cambiar el orden en la traducción.
  Funciones =
    '  window.tr = function (texto) {' + sLineBreak +
    '    var t = textos[texto];' + sLineBreak +
    '    return typeof t === ''string'' && t !== '''' ? t : texto;' + sLineBreak +
    '  };' + sLineBreak +
    '  window.trf = function (texto) {' + sLineBreak +
    '    var args = arguments, siguiente = 1;' + sLineBreak +
    '    return window.tr(texto).replace(/%(?:(\d+):)?[sd]/g, function (marca, n) {' + sLineBreak +
    '      var i = n !== undefined ? Number(n) + 1 : siguiente++;' + sLineBreak +
    '      return i < args.length ? String(args[i]) : marca;' + sLineBreak +
    '    });' + sLineBreak +
    '  };' + sLineBreak;

var
  GCerrojo: TObject;

class function TControladorIdioma.ClavesDeJs(const ATexto: string): TArray<string>;
var
  LLista: TList<string>;
  LCoincidencia: TMatch;
  LClave: string;
begin
  LLista := TList<string>.Create;
  try
    for LCoincidencia in TRegEx.Matches(ATexto, PatronLlamada) do
    begin
      LClave := TRegEx.Replace(LCoincidencia.Groups[1].Value, '\\(.)', '$1');
      if not LLista.Contains(LClave) then
        LLista.Add(LClave);
    end;
    Result := LLista.ToArray;
  finally
    LLista.Free;
  end;
end;

class function TControladorIdioma.ClavesDeCarpeta(const ACarpeta: string): TArray<string>;
var
  LLista: TList<string>;
  LArchivo, LClave: string;
begin
  TMonitor.Enter(GCerrojo);
  try
    if (FCarpetaLeida <> '') and SameText(FCarpetaLeida, ACarpeta) then
      Exit(FClavesLeidas);
    LLista := TList<string>.Create;
    try
      if TDirectory.Exists(ACarpeta) then
        for LArchivo in TDirectory.GetFiles(ACarpeta, '*.js') do
          if not SameText(ExtractFileName(LArchivo), 'htmx.min.js') then
            for LClave in ClavesDeJs(TFile.ReadAllText(LArchivo, TEncoding.UTF8)) do
              if not LLista.Contains(LClave) then
                LLista.Add(LClave);
      FClavesLeidas := LLista.ToArray;
      FCarpetaLeida := ACarpeta;
      Result := FClavesLeidas;
    finally
      LLista.Free;
    end;
  finally
    TMonitor.Exit(GCerrojo);
  end;
end;

class function TControladorIdioma.Script(const AIdioma: string; const AClaves: TArray<string>): string;
var
  LTextos: TJSONObject;
  LClave, LTraduccion: string;
begin
  LTextos := TJSONObject.Create;
  try
    for LClave in AClaves do
    begin
      LTraduccion := TIdioma.Traducir(LClave, AIdioma);
      if LTraduccion <> LClave then
        LTextos.AddPair(LClave, LTraduccion);
    end;
    Result := '// MiGuguel: textos de la interfaz en «' + AIdioma + '» (generado por el servidor).' + sLineBreak +
      '(function () {' + sLineBreak +
      '  ''use strict'';' + sLineBreak +
      '  var textos = ' + LTextos.ToJSON + ';' + sLineBreak +
      Funciones +
      '})();' + sLineBreak;
  finally
    LTextos.Free;
  end;
end;

class procedure TControladorIdioma.Js(ARequest: TWebRequest; AResponse: TWebResponse);
begin
  AResponse.StatusCode := 200;
  AResponse.ContentType := 'application/javascript; charset=utf-8';
  // Con Idioma=auto cambia según la cabecera de cada petición: el navegador no debe reutilizar el de otro idioma.
  AResponse.SetCustomHeader('Cache-Control', 'no-cache');
  AResponse.SetCustomHeader('Vary', 'Accept-Language');
  AResponse.Content := Script(TIdioma.Actual, ClavesDeCarpeta(TAplicacion.RutaEstaticos));
end;

initialization
  GCerrojo := TObject.Create;

finalization
  GCerrojo.Free;

end.
