// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Nucleo.AyudaDelphi;

// La ayuda de Delphi, lo que no toca el disco: cómo se llama cada página, qué puntos saca en una búsqueda y cómo queda su
// HTML para enseñarlo dentro de MiGuguel. Quien la lee es MiGuguel.Busqueda.AyudaDelphi.

interface

uses
  System.SysUtils;

type
  TNombresAyuda = class sealed
  public const
    /// <summary>Los .chm de Delphi que se consultan. Los de C++, TeeChart e Indy tienen otro formato.</summary>
    Libros: array[0..6] of string = ('system', 'vcl', 'fmx', 'data', 'libraries', 'topics', 'codeexamples');
    /// <summary>Los que llevan páginas de unidades, tipos y rutinas.</summary>
    LibrosDeCodigo = 5;
  public
    /// <summary>
    /// Archivo de la página de un nombre completo (System.Classes.TStringList). La ayuda escribe «-Col» donde el nombre
    /// lleva «.Col»: System.Generics-Collections.TList.htm.
    /// </summary>
    class function PaginaDe(const ANombre: string): string; static;
    /// <summary>Nombre legible de una página: lo contrario de PaginaDe, con los guiones bajos de los temas como espacios.</summary>
    class function NombreDe(const ALibro, APagina: string): string; static;
    /// <summary>
    /// Parte «libro:pagina». False si el libro no es de los conocidos, si la página lleva carpetas o si su extensión no es
    /// de página o de imagen.
    /// </summary>
    class function Partir(const AId: string; out ALibro, APagina: string): Boolean; static;
    class function EsImagen(const APagina: string): Boolean; static;
    /// <summary>False para las listas de miembros, los ejemplos de C++ y las páginas internas, que solo estorban al buscar.</summary>
    class function SeBusca(const APagina: string): Boolean; static;
    /// <summary>
    /// Puntos de un nombre frente a lo buscado: su última parte igual o igual entero, empieza por ello o lo contiene; gana el más
    /// corto. 0 si le falta alguna palabra.
    /// </summary>
    class function Puntos(const ANombre, ABuscado: string): Integer; static;
    /// <summary>Unidad completa posible para una del uses: ella misma o, si no lleva punto, con cada ámbito (Vcl.Forms).</summary>
    class function ConAmbito(const AUnidad: string): TArray<string>; static;
  end;

  TPaginaAyuda = record
    Titulo: string;
    /// <summary>HTML limpio: solo etiquetas de texto, y enlaces a la propia ayuda o a la web.</summary>
    Html: string;
    /// <summary>La declaración en Delphi, como texto. Vacía en los temas.</summary>
    Declaracion: string;
    /// <summary>El primer párrafo de la descripción, como texto.</summary>
    Resumen: string;
  end;

  TPaginasAyuda = class sealed
  public
    /// <summary>Texto de una página con el juego de caracteres que declara (casi siempre Windows-1252).</summary>
    class function Texto(const ABytes: TBytes): string; static;
    /// <summary>Saca de una página lo que se enseña. ALibro es el .chm en que está: sus enlaces sin libro van a él.</summary>
    class function Leer(const AHtml, ALibro: string): TPaginaAyuda; static;
    /// <summary>Antecesores de una clase, del más cercano al más lejano, como «libro:pagina». Vacío si la página no los dibuja.</summary>
    class function Antecesores(const AHtml, ALibro: string): TArray<string>; static;
    /// <summary>Dirección en MiGuguel de un enlace de la ayuda, o vacía si no lleva a nada que se pueda enseñar.</summary>
    class function Direccion(const AEnlace, ALibro: string): string; static;
  end;

implementation

uses
  System.Character,
  System.Generics.Collections,
  System.Math,
  System.NetEncoding,
  System.RegularExpressions,
  System.StrUtils;

{ TNombresAyuda }

class function TNombresAyuda.PaginaDe(const ANombre: string): string;
begin
  Result := StringReplace(ANombre, '.Col', '-Col', [rfReplaceAll, rfIgnoreCase]) + '.htm';
end;

class function TNombresAyuda.NombreDe(const ALibro, APagina: string): string;
begin
  Result := ChangeFileExt(APagina, '');
  if (ALibro = 'topics') or (ALibro = 'codeexamples') then
    Result := Result.Replace('_', ' ')
  else
    Result := Result.Replace('-Col', '.Col');
end;

class function TNombresAyuda.EsImagen(const APagina: string): Boolean;
begin
  Result := MatchText(ExtractFileExt(APagina), ['.png', '.jpg', '.gif']);
end;

class function TNombresAyuda.Partir(const AId: string; out ALibro, APagina: string): Boolean;
var
  LPos: Integer;
  C: Char;
begin
  LPos := Pos(':', AId);
  ALibro := LowerCase(Copy(AId, 1, LPos - 1));
  APagina := Copy(AId, LPos + 1, MaxInt);
  Result := (LPos > 1) and MatchStr(ALibro, Libros) and (Length(APagina) <= 250) and
    (SameText(ExtractFileExt(APagina), '.htm') or EsImagen(APagina));
  for C in APagina do
    if (C < ' ') or CharInSet(C, ['\', '/', ':']) then
      Exit(False);
end;

class function TNombresAyuda.SeBusca(const APagina: string): Boolean;
const
  Listas: array[0..11] of string = ('_Methods', '_Properties', '_Events', '_Fields', '_Functions', '_Classes', '_Types',
    '_Constants', '_Variables', '_Procedures', '_Index', '_Structs');
var
  LNombre, LLista: string;
begin
  if not APagina.EndsWith('.htm', True) or (Pos('''3A', APagina) > 0) then
    Exit(False);
  LNombre := ChangeFileExt(APagina, '');
  if LNombre.EndsWith('_(C++)') then
    Exit(False);
  for LLista in Listas do
    if LNombre.EndsWith(LLista) and (Pos('.', LNombre) > 0) then
      Exit(False);
  Result := True;
end;

class function TNombresAyuda.Puntos(const ANombre, ABuscado: string): Integer;
var
  LNombre, LBuscado, LPalabra: string;
  LPos: Integer;
begin
  LNombre := LowerCase(ANombre);
  LBuscado := LowerCase(Trim(ABuscado));
  if LBuscado = '' then
    Exit(0);
  for LPalabra in LBuscado.Split([' ']) do
    if Pos(LPalabra, LNombre) = 0 then
      Exit(0);
  LPos := Pos(LBuscado, LNombre);
  // Antes la página de TStringList que un tema que se llame igual.
  if LNombre.EndsWith('.' + LBuscado) then
    Result := 1100
  else if LNombre = LBuscado then
    Result := 1000
  else if LPos = 1 then
    Result := 600
  else if (LPos > 1) and not LNombre[LPos - 1].IsLetterOrDigit then
    Result := 500
  else if LPos > 1 then
    Result := 300
  else
    Result := 200;
  if Length(LNombre) < 100 then
    Inc(Result, 100 - Integer(Length(LNombre)));
end;

class function TNombresAyuda.ConAmbito(const AUnidad: string): TArray<string>;
const
  Ambitos: array[0..11] of string = ('System.', 'Vcl.', 'Winapi.', 'Data.', 'System.Win.', 'FMX.', 'Xml.', 'Web.', 'Soap.',
    'Datasnap.', 'Vcl.Imaging.', 'REST.');
var
  LAmbito: string;
begin
  Result := [AUnidad];
  if Pos('.', AUnidad) = 0 then
    for LAmbito in Ambitos do
      Result := Result + [LAmbito + AUnidad];
end;

{ TPaginasAyuda }

class function TPaginasAyuda.Texto(const ABytes: TBytes): string;
var
  LCodificacion: TEncoding;
begin
  LCodificacion := TEncoding.GetEncoding(1252);
  try
    Result := LCodificacion.GetString(ABytes);
  finally
    LCodificacion.Free;
  end;
  if ContainsText(Copy(Result, 1, 1000), 'charset=utf-8') then
    try
      Result := TEncoding.UTF8.GetString(ABytes);
    except
      on EEncodingError do; // Dice UTF-8 y no lo es: queda la lectura en Windows-1252.
    end;
end;

/// <summary>Parte un enlace a otra página de la ayuda. False si no lleva a ninguna.</summary>
function PartirEnlace(const AEnlace, ALibro: string; out ALibroDestino, APagina, AAncla: string): Boolean;
const
  Ayuda = 'ms-its:';
var
  LEnlace, LLibro: string;
  LPos: Integer;
begin
  LEnlace := AEnlace;
  LLibro := ALibro;
  if LEnlace.StartsWith(Ayuda, True) then
  begin
    LPos := Pos('::/', LEnlace);
    if LPos = 0 then
      Exit(False);
    LLibro := ChangeFileExt(Copy(LEnlace, Length(Ayuda) + 1, LPos - Length(Ayuda) - 1), '');
    Delete(LEnlace, 1, LPos + 2);
  end;
  AAncla := '';
  LPos := Pos('#', LEnlace);
  if LPos > 0 then
  begin
    AAncla := Copy(LEnlace, LPos, MaxInt);
    LEnlace := Copy(LEnlace, 1, LPos - 1);
  end;
  Result := TNombresAyuda.Partir(LLibro + ':' + LEnlace, ALibroDestino, APagina);
end;

class function TPaginasAyuda.Direccion(const AEnlace, ALibro: string): string;
var
  LEnlace, LLibro, LPagina, LAncla: string;
begin
  LEnlace := Trim(AEnlace);
  if LEnlace.StartsWith('http://', True) or LEnlace.StartsWith('https://', True) or LEnlace.StartsWith('#') then
    Exit(LEnlace);
  if not PartirEnlace(LEnlace, ALibro, LLibro, LPagina, LAncla) then
    Exit('');
  Result := IfThen(TNombresAyuda.EsImagen(LPagina), '/ayuda-delphi/imagen', '/ayuda-delphi') + '?pagina=' +
    TNetEncoding.URL.Encode(LLibro + ':' + LPagina) + LAncla;
end;

function Atributo(const AAtributos, ANombre: string): string;
var
  LHallado: TMatch;
begin
  LHallado := TRegEx.Match(AAtributos, '(?i)(?:^|\s)' + ANombre + '\s*=\s*(?:"([^"]*)"|''([^'']*)''|([^\s"''>]+))');
  if not LHallado.Success then
    Exit('');
  Result := TNetEncoding.HTML.Decode(LHallado.Groups[LHallado.Groups.Count - 1].Value);
end;

class function TPaginasAyuda.Antecesores(const AHtml, ALibro: string): TArray<string>;
var
  LMapa, LHallado: TMatch;
  LLibro, LPagina, LAncla: string;
begin
  Result := nil;
  LMapa := TRegEx.Match(AHtml, '(?is)<map\s[^>]*>(.*?)</map>');
  if LMapa.Success then
    for LHallado in TRegEx.Matches(LMapa.Groups[1].Value, '(?i)<area\s([^>]*)>') do
      if PartirEnlace(Atributo(LHallado.Groups[1].Value, 'href'), ALibro, LLibro, LPagina, LAncla) then
        Result := Result + [LLibro + ':' + LPagina];
end;

/// <summary>Lo que no se enseña: guiones, el índice de la página, lo que solo es de C++ y el rótulo «Delphi».</summary>
function SeSalta(const AEtiqueta, AAtributos: string): Boolean;
var
  LClases: string;
begin
  if MatchStr(AEtiqueta, ['script', 'style', 'head', 'title', 'object', 'iframe', 'svg', 'form', 'select', 'button',
    'textarea', 'map']) then
    Exit(True);
  LClases := ' ' + LowerCase(Atributo(AAtributos, 'class')) + ' ';
  Result := ContainsStr(LClases, ' cpp ') or ContainsStr(LClases, ' lang ') or ContainsStr(LClases, ' toc ') or
    SameText(Atributo(AAtributos, 'id'), 'toc');
end;

/// <summary>
/// Copia el HTML dejando solo etiquetas de texto, sin estilos ni guiones, y cerrando todo lo que abre. El texto ya viene
/// escapado; un «&lt;» suelto se escapa aquí.
/// </summary>
function Limpiar(const AHtml, ALibro: string): string;
const
  Permitidas: array[0..29] of string = ('p', 'h1', 'h2', 'h3', 'h4', 'h5', 'ul', 'ol', 'li', 'dl', 'dt', 'dd', 'table',
    'tbody', 'thead', 'tr', 'td', 'th', 'pre', 'code', 'b', 'i', 'strong', 'em', 'sub', 'sup', 'a', 'span', 'div', 'br');
var
  LSalida: TStringBuilder;
  LAbiertas: TList<string>;
  I, LFin, LSaltos: Integer;
  LEtiqueta, LAtributos, LSaltada, LValor: string;
  LCierra: Boolean;
  LComilla: Char;

  procedure Abrir;
  var
    LMedida: string;
  begin
    LSalida.Append('<').Append(LEtiqueta);
    if LEtiqueta = 'a' then
    begin
      LValor := TPaginasAyuda.Direccion(Atributo(LAtributos, 'href'), ALibro);
      if LValor <> '' then
        LSalida.Append(' href="').Append(TNetEncoding.HTML.Encode(LValor)).Append('"');
      if LValor.StartsWith('http', True) then
        LSalida.Append(' target="_blank" rel="noopener noreferrer"');
    end
    else if (LEtiqueta = 'td') or (LEtiqueta = 'th') then
      for LMedida in TArray<string>.Create('colspan', 'rowspan') do
        if StrToIntDef(Atributo(LAtributos, LMedida), 0) > 1 then
          LSalida.Append(' ').Append(LMedida).Append('="').Append(StrToInt(Atributo(LAtributos, LMedida))).Append('"');
    LValor := Atributo(LAtributos, 'id');
    if LValor <> '' then
      LSalida.Append(' id="').Append(TNetEncoding.HTML.Encode(LValor)).Append('"');
    LSalida.Append('>');
    if LEtiqueta <> 'br' then
      LAbiertas.Add(LEtiqueta);
  end;

  procedure Cerrar;
  var
    LUltima: string;
  begin
    if not LAbiertas.Contains(LEtiqueta) then
      Exit;
    repeat
      LUltima := LAbiertas.Last;
      LAbiertas.Delete(LAbiertas.Count - 1);
      LSalida.Append('</').Append(LUltima).Append('>');
    until LUltima = LEtiqueta;
  end;

begin
  LSalida := TStringBuilder.Create;
  LAbiertas := TList<string>.Create;
  try
    I := 1;
    LSaltos := 0;
    LSaltada := '';
    while I <= Length(AHtml) do
    begin
      if AHtml[I] <> '<' then
      begin
        if LSaltos = 0 then
          LSalida.Append(AHtml[I]);
        Inc(I);
        Continue;
      end;
      if Copy(AHtml, I, 4) = '<!--' then
      begin
        LFin := PosEx('-->', AHtml, I + 4);
        if LFin = 0 then
          Break;
        I := LFin + 3;
        Continue;
      end;
      LFin := I + 1;
      LCierra := (LFin <= Length(AHtml)) and (AHtml[LFin] = '/');
      if LCierra then
        Inc(LFin);
      LEtiqueta := '';
      while (LFin <= Length(AHtml)) and CharInSet(AHtml[LFin], ['a'..'z', 'A'..'Z', '0'..'9']) do
      begin
        LEtiqueta := LEtiqueta + AHtml[LFin].ToLower;
        Inc(LFin);
      end;
      if (LEtiqueta = '') and not ((LFin <= Length(AHtml)) and (AHtml[LFin] = '!')) then
      begin
        if LSaltos = 0 then
          LSalida.Append('&lt;');
        Inc(I);
        Continue;
      end;
      // Hasta el «>» que cierra la etiqueta, sin contar los que van entre comillas.
      I := LFin;
      LComilla := #0;
      while (LFin <= Length(AHtml)) and ((LComilla <> #0) or (AHtml[LFin] <> '>')) do
      begin
        if AHtml[LFin] = LComilla then
          LComilla := #0
        else if (LComilla = #0) and CharInSet(AHtml[LFin], ['"', '''']) then
          LComilla := AHtml[LFin];
        Inc(LFin);
      end;
      LAtributos := Copy(AHtml, I, LFin - I);
      I := LFin + 1;

      if LSaltos > 0 then
      begin
        if LEtiqueta = LSaltada then
          Inc(LSaltos, IfThen(LCierra, -1, 1));
      end
      else if LCierra then
        Cerrar
      else if SeSalta(LEtiqueta, LAtributos) then
      begin
        LSaltada := LEtiqueta;
        LSaltos := 1;
      end
      else if LEtiqueta = 'img' then
      begin
        LValor := TPaginasAyuda.Direccion(Atributo(LAtributos, 'src'), ALibro);
        if LValor.StartsWith('/ayuda-delphi/imagen') then
          LSalida.Append('<img src="').Append(TNetEncoding.HTML.Encode(LValor)).Append('" alt="')
            .Append(TNetEncoding.HTML.Encode(Atributo(LAtributos, 'alt'))).Append('" loading="lazy">');
      end
      else if MatchStr(LEtiqueta, Permitidas) then
        Abrir;
    end;
    for I := Integer(LAbiertas.Count) - 1 downto 0 do
      LSalida.Append('</').Append(LAbiertas[I]).Append('>');
    Result := LSalida.ToString;
  finally
    LAbiertas.Free;
    LSalida.Free;
  end;
end;

/// <summary>El texto de un trozo de HTML limpio, en una línea o, con ALineas, con sus saltos.</summary>
function SoloTexto(const AHtml: string; ALineas: Boolean): string;
begin
  Result := TNetEncoding.HTML.Decode(TRegEx.Replace(AHtml, '<[^>]*>', '')).Replace(#160, ' ');
  if ALineas then
    Result := Trim(Result)
  else
    Result := Trim(TRegEx.Replace(Result, '\s+', ' '));
end;

class function TPaginasAyuda.Leer(const AHtml, ALibro: string): TPaginaAyuda;
var
  LHallado: TMatch;
  LInicio, LFin: Integer;
  LCuerpo: string;
begin
  Result := Default(TPaginaAyuda);
  LHallado := TRegEx.Match(AHtml, '(?is)<title[^>]*>(.*?)</title>');
  if LHallado.Success then
    Result.Titulo := SoloTexto(LHallado.Groups[1].Value, False);
  LHallado := TRegEx.Match(AHtml, '(?i)<div\s[^>]*id="?mw-content-text"?[^>]*>');
  if LHallado.Success then
    LInicio := LHallado.Index + LHallado.Length
  else
  begin
    LHallado := TRegEx.Match(AHtml, '(?i)<body[^>]*>');
    LInicio := IfThen(LHallado.Success, LHallado.Index + LHallado.Length, 1);
  end;
  LHallado := TRegEx.Match(AHtml, '(?i)<div\s[^>]*id="?(?:catlinks|footer)"?[\s>]');
  LFin := IfThen(LHallado.Success and (LHallado.Index > LInicio), LHallado.Index, Integer(Length(AHtml)) + 1);
  LCuerpo := Limpiar(Copy(AHtml, LInicio, LFin - LInicio), ALibro);
  // El rótulo «Delphi» se quita y deja su párrafo vacío.
  Result.Html := Trim(TRegEx.Replace(LCuerpo, '<p>\s*</p>', ''));

  LFin := Pos('id="Description"', Result.Html);
  if (ALibro <> 'topics') and (ALibro <> 'codeexamples') then
  begin
    LHallado := TRegEx.Match(Result.Html, '(?s)<pre>(.*?)</pre>');
    if LHallado.Success and ((LFin = 0) or (LHallado.Index < LFin)) then
      Result.Declaracion := SoloTexto(LHallado.Groups[1].Value, True);
  end;
  if LFin = 0 then
    LFin := 1;
  LHallado := TRegEx.Match(Copy(Result.Html, LFin, MaxInt), '(?s)<p>(.*?)</p>');
  while LHallado.Success and (Result.Resumen = '') do
  begin
    // «Go Up to…» y «Up to Parent» son navegación.
    Result.Resumen := SoloTexto(LHallado.Groups[1].Value, False);
    if Result.Resumen.StartsWith('Go Up to') then
      Result.Resumen := '';
    LHallado := LHallado.NextMatch;
  end;
end;

end.
