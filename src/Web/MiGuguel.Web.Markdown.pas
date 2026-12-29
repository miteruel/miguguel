// Copyright: Antonio Alcazar Ruiz 2026
unit MiGuguel.Web.Markdown;

interface

/// <summary>
/// Convierte a HTML un subconjunto de Markdown: títulos, párrafos, listas (con viñetas o numeradas, también
/// indentadas), tablas, bloques de código, citas, separadores, negrita, cursiva con asterisco, código en línea y enlaces.
/// Todo el texto se escapa. Solo se permiten enlaces http, https, rutas absolutas del sitio, anclas y relativos.
/// </summary>
function MarkdownAHtml(const ATexto: string): string;

implementation

uses
  System.Character,
  System.Classes,
  System.Math,
  System.RegularExpressions,
  System.StrUtils,
  System.SysUtils,
  MiGuguel.Web.Plantillas;

/// <summary>Identificador de ancla para un título: minúsculas, letras y cifras, espacios a guiones.</summary>
function Slug(const ATexto: string): string;
var
  I: Integer;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    for I := 1 to Length(ATexto) do
      if ATexto[I].IsLetterOrDigit then
        LSalida.Append(ATexto[I].ToLower)
      else if (ATexto[I] = ' ') or (ATexto[I] = '-') then
        LSalida.Append('-');
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

function EsUrlPermitida(const AUrl: string): Boolean;
var
  LMinusculas: string;
begin
  LMinusculas := LowerCase(AUrl);
  Result := LMinusculas.StartsWith('http://') or LMinusculas.StartsWith('https://') or
    LMinusculas.StartsWith('/') or LMinusculas.StartsWith('#') or (Pos(':', LMinusculas) = 0);
end;

/// <summary>Enlaces [texto](url) sobre texto ya escapado. Una URL no permitida deja solo el texto.</summary>
function Enlaces(const ATexto: string): string;
var
  I, J, K: Integer;
  LTexto, LUrl: string;
  LSalida: TStringBuilder;
begin
  LSalida := TStringBuilder.Create;
  try
    I := 1;
    while I <= Length(ATexto) do
    begin
      // ![texto](imagen): solo rutas sin esquema o http(s), como los enlaces.
      if (ATexto[I] = '!') and (I < Length(ATexto)) and (ATexto[I + 1] = '[') then
      begin
        J := PosEx(']', ATexto, I + 2);
        if (J > 0) and (J < Length(ATexto)) and (ATexto[J + 1] = '(') then
        begin
          K := PosEx(')', ATexto, J + 2);
          if K > 0 then
          begin
            LTexto := Copy(ATexto, I + 2, J - I - 2);
            LUrl := Copy(ATexto, J + 2, K - J - 2);
            if EsUrlPermitida(LUrl) then
              LSalida.Append('<img src="' + LUrl + '" alt="' + LTexto + '" loading="lazy">')
            else
              LSalida.Append(LTexto);
            I := K + 1;
            Continue;
          end;
        end;
      end;
      if ATexto[I] = '[' then
      begin
        J := PosEx(']', ATexto, I + 1);
        if (J > 0) and (J < Length(ATexto)) and (ATexto[J + 1] = '(') then
        begin
          K := PosEx(')', ATexto, J + 2);
          if K > 0 then
          begin
            LTexto := Copy(ATexto, I + 1, J - I - 1);
            LUrl := Copy(ATexto, J + 2, K - J - 2);
            if EsUrlPermitida(LUrl) then
              LSalida.Append('<a href="' + LUrl + '">' + LTexto + '</a>')
            else
              LSalida.Append(LTexto);
            I := K + 1;
            Continue;
          end;
        end;
      end;
      LSalida.Append(ATexto[I]);
      Inc(I);
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

/// <summary>Pares de delimitadores (por ejemplo **) convertidos a una etiqueta.</summary>
function Pares(const ATexto, ADelimitador, AEtiqueta: string): string;
var
  LPos, LFin: Integer;
  LResto: string;
begin
  Result := '';
  LResto := ATexto;
  while True do
  begin
    LPos := Pos(ADelimitador, LResto);
    if LPos = 0 then
      Break;
    LFin := PosEx(ADelimitador, LResto, LPos + Length(ADelimitador));
    if LFin = 0 then
      Break;
    Result := Result + Copy(LResto, 1, LPos - 1) + '<' + AEtiqueta + '>' +
      Copy(LResto, LPos + Length(ADelimitador), LFin - LPos - Length(ADelimitador)) + '</' + AEtiqueta + '>';
    LResto := Copy(LResto, LFin + Length(ADelimitador), MaxInt);
  end;
  Result := Result + LResto;
end;

/// <summary>Texto de una línea o párrafo: escapado, código en línea, enlaces, negrita y cursiva.</summary>
function EnLinea(const ATexto: string): string;
const
  // Guardan el sitio de cada trozo de código mientras se da formato: así la negrita o un enlace pueden llevar código dentro.
  MarcaInicio = #1;
  MarcaFin = #2;
var
  LTrozos: TArray<string>;
  I: Integer;
  LSalida: TStringBuilder;
begin
  LTrozos := TPlantillas.Escapar(ATexto.Replace(MarcaInicio, '').Replace(MarcaFin, '')).Split(['`']);
  LSalida := TStringBuilder.Create;
  try
    for I := 0 to Integer(Length(LTrozos)) - 1 do
      // Los trozos impares están entre comillas invertidas: son código, sin más formato.
      if Odd(I) then
        LSalida.Append(MarcaInicio + IntToStr(I) + MarcaFin)
      else
        LSalida.Append(LTrozos[I]);
    Result := Pares(Enlaces(LSalida.ToString), '**', 'strong');
    if Pos('*', Result) > 0 then
      Result := TRegEx.Replace(Result, '(?<![\w*/.])\*(?=[^\s*])([^*<>\n]*[^\s*<>(/])\*(?![\w*])', '<em>$1</em>');
    for I := 0 to Integer(Length(LTrozos)) - 1 do
      if Odd(I) then
        Result := Result.Replace(MarcaInicio + IntToStr(I) + MarcaFin, '<code>' + LTrozos[I] + '</code>');
  finally
    LSalida.Free;
  end;
end;

function EsSeparadorTabla(const ALinea: string): Boolean;
var
  LLinea: string;
  I: Integer;
begin
  LLinea := Trim(ALinea);
  Result := (LLinea <> '') and (LLinea[1] = '|') and (Pos('-', LLinea) > 0);
  if Result then
    for I := 1 to Length(LLinea) do
      if not CharInSet(LLinea[I], ['|', '-', ':', ' ']) then
        Exit(False);
end;

function CeldasDeFila(const ALinea: string): TArray<string>;
var
  LLinea: string;
  LPartes: TArray<string>;
  I: Integer;
begin
  LLinea := Trim(ALinea);
  if (LLinea <> '') and (LLinea[1] = '|') then
    Delete(LLinea, 1, 1);
  if (LLinea <> '') and (LLinea[Length(LLinea)] = '|') then
    Delete(LLinea, Length(LLinea), 1);
  // «\|» es una barra dentro de la celda, no una columna.
  LPartes := LLinea.Replace('\|', #3).Split(['|']);
  SetLength(Result, Length(LPartes));
  for I := 0 to Integer(Length(LPartes)) - 1 do
    Result[I] := Trim(LPartes[I]).Replace(#3, '|');
end;

function EsVineta(const ALinea: string): Boolean;
var
  LLinea: string;
begin
  LLinea := TrimLeft(ALinea);
  Result := LLinea.StartsWith('- ') or LLinea.StartsWith('* ');
end;

/// <summary>Posición del punto de una lista numerada ('1. texto'), o 0 si la línea no lo es.</summary>
function PosicionNumerada(const ALinea: string): Integer;
var
  LLinea: string;
  I: Integer;
begin
  LLinea := TrimLeft(ALinea);
  I := 1;
  while (I <= Length(LLinea)) and CharInSet(LLinea[I], ['0' .. '9']) do
    Inc(I);
  if (I > 1) and (Copy(LLinea, I, 2) = '. ') then
    Result := I
  else
    Result := 0;
end;

function EsInicioBloque(const ALinea: string): Boolean;
var
  LLinea: string;
begin
  LLinea := TrimLeft(ALinea);
  Result := LLinea.StartsWith('```') or ALinea.StartsWith('#') or ALinea.StartsWith('|') or
    ALinea.StartsWith('>') or EsVineta(ALinea) or (PosicionNumerada(ALinea) > 0);
end;

function MarkdownAHtml(const ATexto: string): string;
var
  LLineas: TArray<string>;
  LSalida: TStringBuilder;
  LCeldas: TArray<string>;
  LLinea, LTexto: string;
  I, J, Nivel, LPos: Integer;
begin
  LLineas := ATexto.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  LSalida := TStringBuilder.Create;
  try
    I := 0;
    while I <= High(LLineas) do
    begin
      LLinea := LLineas[I];

      if LowerCase(Copy(TrimLeft(LLinea), 1, 3)) = '```' then
      begin
        // Bloque de código: todo hasta la línea de cierre, sin formato.
        Inc(I);
        LTexto := '';
        while (I <= High(LLineas)) and (Copy(TrimLeft(LLineas[I]), 1, 3) <> '```') do
        begin
          if LTexto <> '' then
            LTexto := LTexto + #10;
          LTexto := LTexto + LLineas[I];
          Inc(I);
        end;
        Inc(I);
        LSalida.Append('<pre><code>' + TPlantillas.Escapar(LTexto) + '</code></pre>');
      end
      else if Trim(LLinea) = '' then
        Inc(I)
      else if LLinea.StartsWith('#') then
      begin
        Nivel := 0;
        while (Nivel < Length(LLinea)) and (LLinea[Nivel + 1] = '#') do
          Inc(Nivel);
        Nivel := Min(Nivel, 6);
        LTexto := Trim(Copy(LLinea, Nivel + 1, MaxInt));
        LSalida.Append('<h' + IntToStr(Nivel) + ' id="' + Slug(LTexto) + '">' + EnLinea(LTexto) +
          '</h' + IntToStr(Nivel) + '>');
        Inc(I);
      end
      else if LLinea.StartsWith('|') and (I < High(LLineas)) and EsSeparadorTabla(LLineas[I + 1]) then
      begin
        LSalida.Append('<table><thead><tr>');
        LCeldas := CeldasDeFila(LLinea);
        for J := 0 to Integer(Length(LCeldas)) - 1 do
          LSalida.Append('<th>' + EnLinea(LCeldas[J]) + '</th>');
        LSalida.Append('</tr></thead><tbody>');
        Inc(I, 2);
        while (I <= High(LLineas)) and (Trim(LLineas[I]) <> '') and (Trim(LLineas[I]).StartsWith('|')) do
        begin
          LSalida.Append('<tr>');
          LCeldas := CeldasDeFila(LLineas[I]);
          for J := 0 to Integer(Length(LCeldas)) - 1 do
            LSalida.Append('<td>' + EnLinea(LCeldas[J]) + '</td>');
          LSalida.Append('</tr>');
          Inc(I);
        end;
        LSalida.Append('</tbody></table>');
      end
      else if LLinea.StartsWith('>') then
      begin
        // Un «>» solo separa párrafos.
        LTexto := '';
        LSalida.Append('<blockquote>');
        while (I <= High(LLineas)) and LLineas[I].StartsWith('>') do
        begin
          LLinea := Trim(Copy(LLineas[I], 2, MaxInt));
          if (LLinea = '') and (LTexto <> '') then
          begin
            LSalida.Append('<p>' + EnLinea(LTexto) + '</p>');
            LTexto := '';
          end
          else
            LTexto := Trim(LTexto + ' ' + LLinea);
          Inc(I);
        end;
        if LTexto <> '' then
          LSalida.Append('<p>' + EnLinea(LTexto) + '</p>');
        LSalida.Append('</blockquote>');
      end
      else if Trim(LLinea) = '---' then
      begin
        LSalida.Append('<hr>');
        Inc(I);
      end
      else if EsVineta(LLinea) then
      begin
        LSalida.Append('<ul>');
        while (I <= High(LLineas)) and EsVineta(LLineas[I]) do
        begin
          LSalida.Append('<li>' + EnLinea(Trim(Copy(TrimLeft(LLineas[I]), 3, MaxInt))) + '</li>');
          Inc(I);
        end;
        LSalida.Append('</ul>');
      end
      else if PosicionNumerada(LLinea) > 0 then
      begin
        LSalida.Append('<ol>');
        while (I <= High(LLineas)) and (PosicionNumerada(LLineas[I]) > 0) do
        begin
          LPos := PosicionNumerada(LLineas[I]);
          LSalida.Append('<li>' + EnLinea(Trim(Copy(TrimLeft(LLineas[I]), LPos + 2, MaxInt))) + '</li>');
          Inc(I);
        end;
        LSalida.Append('</ol>');
      end
      else
      begin
        // Párrafo: la primera línea siempre se consume, aunque parezca un bloque no reconocido.
        LTexto := Trim(LLinea);
        Inc(I);
        while (I <= High(LLineas)) and (Trim(LLineas[I]) <> '') and not EsInicioBloque(LLineas[I]) do
        begin
          LTexto := LTexto + ' ' + Trim(LLineas[I]);
          Inc(I);
        end;
        LSalida.Append('<p>' + EnLinea(LTexto) + '</p>');
      end;
    end;
    Result := LSalida.ToString;
  finally
    LSalida.Free;
  end;
end;

end.
